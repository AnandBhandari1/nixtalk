import Foundation
import CoreML

enum ParakeetError: LocalizedError {
    case missingFile(String)
    case invalidVocab
    case invalidOutput(String)

    var errorDescription: String? {
        switch self {
        case .missingFile(let name): return "Missing model file: \(name)"
        case .invalidVocab: return "Could not read parakeet_vocab.json"
        case .invalidOutput(let name): return "Unexpected CoreML output: \(name)"
        }
    }
}

final class ParakeetASR {
    private static let windowSamples = 240_000 // 15s @ 16 kHz
    private static let blankId: Int32 = 8192
    private static let durations = [0, 1, 2, 3, 4]
    private static let maxSymbolsPerStep = 10
    private static let decoderHiddenDim = 640
    private static let encoderHiddenDim = 1024

    private let preprocessor: MLModel
    private let encoder: MLModel
    private let decoder: MLModel
    private let joint: MLModel
    private let vocab: [Int: String]

    static let requiredItems = [
        "Preprocessor.mlmodelc",
        "Encoder.mlmodelc",
        "Decoder.mlmodelc",
        "JointDecisionv3.mlmodelc",
        "parakeet_vocab.json"
    ]

    static func isComplete(at directory: URL) -> Bool {
        let fm = FileManager.default
        return requiredItems.allSatisfy { fm.fileExists(atPath: directory.appendingPathComponent($0).path) }
    }

    init(modelDirectory: URL) throws {
        guard Self.isComplete(at: modelDirectory) else {
            let missing = Self.requiredItems.first { !FileManager.default.fileExists(atPath: modelDirectory.appendingPathComponent($0).path) } ?? "model"
            throw ParakeetError.missingFile(missing)
        }

        let vocabData = try Data(contentsOf: modelDirectory.appendingPathComponent("parakeet_vocab.json"))
        guard let rawVocab = try JSONSerialization.jsonObject(with: vocabData) as? [String: String] else {
            throw ParakeetError.invalidVocab
        }
        var parsed: [Int: String] = [:]
        parsed.reserveCapacity(rawVocab.count)
        for (k, v) in rawVocab {
            if let id = Int(k) { parsed[id] = v }
        }
        self.vocab = parsed

        let cpuConfig = MLModelConfiguration()
        cpuConfig.computeUnits = .cpuOnly

        let aneConfig = MLModelConfiguration()
        aneConfig.computeUnits = .cpuAndNeuralEngine

        self.preprocessor = try MLModel(contentsOf: modelDirectory.appendingPathComponent("Preprocessor.mlmodelc"), configuration: cpuConfig)
        self.encoder = try MLModel(contentsOf: modelDirectory.appendingPathComponent("Encoder.mlmodelc"), configuration: aneConfig)
        self.decoder = try MLModel(contentsOf: modelDirectory.appendingPathComponent("Decoder.mlmodelc"), configuration: aneConfig)
        self.joint = try MLModel(contentsOf: modelDirectory.appendingPathComponent("JointDecisionv3.mlmodelc"), configuration: aneConfig)
    }

    func transcribe(_ samples: [Float]) throws -> String {
        guard samples.count > 4000 else { return "" }

        var allTokens: [Int32] = []
        var hState = try Self.makeZeroArray(shape: [2, 1, Self.decoderHiddenDim])
        var cState = try Self.makeZeroArray(shape: [2, 1, Self.decoderHiddenDim])

        var offset = 0
        while offset < samples.count {
            let maxEnd = min(offset + Self.windowSamples, samples.count)
            let end = (maxEnd < samples.count)
                ? Self.findSplitPoint(in: samples, start: offset, maxEnd: maxEnd)
                : maxEnd
            let chunk = Array(samples[offset..<end])
            let tokens = try transcribeChunk(chunk, hState: &hState, cState: &cState)
            allTokens.append(contentsOf: tokens)
            offset = end
        }

        return Self.decodeTokens(allTokens, vocab: vocab)
    }

    private func transcribeChunk(
        _ chunk: [Float],
        hState: inout MLMultiArray,
        cState: inout MLMultiArray
    ) throws -> [Int32] {
        // 1. Preprocessor: pad to 15s (240,000 samples) so Encoder receives fixed [1, 128, 1501] mel
        let audioSignal = try MLMultiArray(shape: [1, NSNumber(value: Self.windowSamples)], dataType: .float32)
        let audioPtr = audioSignal.dataPointer.bindMemory(to: Float.self, capacity: Self.windowSamples)
        audioPtr.initialize(repeating: 0, count: Self.windowSamples)
        let count = min(chunk.count, Self.windowSamples)
        chunk.withUnsafeBufferPointer { src in
            if let base = src.baseAddress {
                audioPtr.update(from: base, count: count)
            }
        }

        let audioLength = try Self.makeInt32Scalar(Int32(count))
        let prepIn = try MLDictionaryFeatureProvider(dictionary: [
            "audio_signal": MLFeatureValue(multiArray: audioSignal),
            "audio_length": MLFeatureValue(multiArray: audioLength)
        ])
        let prepOut = try preprocessor.prediction(from: prepIn)
        guard let mel = prepOut.featureValue(for: "mel")?.multiArrayValue,
              let melLength = prepOut.featureValue(for: "mel_length")?.multiArrayValue else {
            throw ParakeetError.invalidOutput("mel")
        }

        // 2. Encoder
        let encIn = try MLDictionaryFeatureProvider(dictionary: [
            "mel": MLFeatureValue(multiArray: mel),
            "mel_length": MLFeatureValue(multiArray: melLength)
        ])
        let encOut = try encoder.prediction(from: encIn)
        guard let encoderArr = encOut.featureValue(for: "encoder")?.multiArrayValue,
              let encLenArr = encOut.featureValue(for: "encoder_length")?.multiArrayValue else {
            throw ParakeetError.invalidOutput("encoder")
        }

        let maxFrames = encoderArr.shape[2].intValue
        let validFrames = min(Int(encLenArr[0].int32Value), maxFrames)
        guard validFrames > 0 else { return [] }

        // 3. TDT greedy decoding
        var emitted: [Int32] = []
        let targetLen = try Self.makeInt32Scalar(1)
        let encStep = try MLMultiArray(shape: [1, NSNumber(value: Self.encoderHiddenDim), 1], dataType: .float32)
        let encStepPtr = encStep.dataPointer.bindMemory(to: Float.self, capacity: Self.encoderHiddenDim)
        let encBasePtr = encoderArr.dataPointer.bindMemory(to: Float.self, capacity: encoderArr.count)
        let encStrideC = encoderArr.strides[1].intValue
        let encStrideT = encoderArr.strides[2].intValue

        var (decStep, hNext, cNext) = try runDecoder(token: Self.blankId, targetLength: targetLen, hIn: hState, cIn: cState)

        var t = 0
        var symbolsOnFrame = 0

        while t < validFrames {
            for c in 0..<Self.encoderHiddenDim {
                encStepPtr[c] = encBasePtr[c * encStrideC + t * encStrideT]
            }

            let jointIn = try MLDictionaryFeatureProvider(dictionary: [
                "encoder_step": MLFeatureValue(multiArray: encStep),
                "decoder_step": MLFeatureValue(multiArray: decStep)
            ])
            let jointOut = try joint.prediction(from: jointIn)
            guard let tokenArr = jointOut.featureValue(for: "token_id")?.multiArrayValue,
                  let durArr = jointOut.featureValue(for: "duration")?.multiArrayValue else {
                throw ParakeetError.invalidOutput("joint")
            }

            let tokenId = tokenArr[0].int32Value
            let durIdx = Int(durArr[0].int32Value)
            let skip = (durIdx >= 0 && durIdx < Self.durations.count) ? Self.durations[durIdx] : 1

            if tokenId == Self.blankId {
                t += max(skip, 1)
                symbolsOnFrame = 0
            } else {
                emitted.append(tokenId)
                hState = hNext
                cState = cNext
                (decStep, hNext, cNext) = try runDecoder(token: tokenId, targetLength: targetLen, hIn: hState, cIn: cState)
                symbolsOnFrame += 1

                if skip > 0 {
                    t += skip
                    symbolsOnFrame = 0
                } else if symbolsOnFrame >= Self.maxSymbolsPerStep {
                    t += 1
                    symbolsOnFrame = 0
                }
            }
        }

        return emitted
    }

    private func runDecoder(
        token: Int32,
        targetLength: MLMultiArray,
        hIn: MLMultiArray,
        cIn: MLMultiArray
    ) throws -> (MLMultiArray, MLMultiArray, MLMultiArray) {
        let targets = try MLMultiArray(shape: [1, 1], dataType: .int32)
        targets[0] = NSNumber(value: token)
        let decIn = try MLDictionaryFeatureProvider(dictionary: [
            "targets": MLFeatureValue(multiArray: targets),
            "target_length": MLFeatureValue(multiArray: targetLength),
            "h_in": MLFeatureValue(multiArray: hIn),
            "c_in": MLFeatureValue(multiArray: cIn)
        ])
        let decOut = try decoder.prediction(from: decIn)
        guard let dec = decOut.featureValue(for: "decoder")?.multiArrayValue,
              let hOut = decOut.featureValue(for: "h_out")?.multiArrayValue,
              let cOut = decOut.featureValue(for: "c_out")?.multiArrayValue else {
            throw ParakeetError.invalidOutput("decoder")
        }
        return (dec, hOut, cOut)
    }

    static func findSplitPoint(in samples: [Float], start: Int, maxEnd: Int) -> Int {
        let searchStart = max(start + 192_000, maxEnd - 48_000) // search last 3s of the 15s window
        guard searchStart < maxEnd else { return maxEnd }
        let frameSize = 1600 // 100ms @ 16 kHz
        var bestPos = maxEnd
        var bestEnergy = Float.greatestFiniteMagnitude
        var pos = searchStart
        while pos + frameSize <= maxEnd {
            var energy: Float = 0
            for i in pos..<(pos + frameSize) {
                let s = samples[i]
                energy += s * s
            }
            if energy < bestEnergy {
                bestEnergy = energy
                bestPos = pos + frameSize / 2
            }
            pos += frameSize / 2
        }
        return bestPos
    }

    static func decodeTokens(_ tokens: [Int32], vocab: [Int: String]) -> String {
        var text = ""
        text.reserveCapacity(tokens.count * 4)
        for tok in tokens {
            guard let piece = vocab[Int(tok)] else { continue }
            if piece.hasPrefix("<|") || piece == "<unk>" || piece == "<pad>" { continue }
            text += piece
        }
        return text
            .replacingOccurrences(of: "\u{2581}", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func makeInt32Scalar(_ value: Int32) throws -> MLMultiArray {
        let arr = try MLMultiArray(shape: [1], dataType: .int32)
        arr[0] = NSNumber(value: value)
        return arr
    }

    private static func makeZeroArray(shape: [Int]) throws -> MLMultiArray {
        let arr = try MLMultiArray(shape: shape.map { NSNumber(value: $0) }, dataType: .float32)
        let ptr = arr.dataPointer.bindMemory(to: Float.self, capacity: arr.count)
        ptr.initialize(repeating: 0, count: arr.count)
        return arr
    }
}
