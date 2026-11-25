import Foundation
import FluidAudio

actor Transcriber {
    private var manager: AsrManager?

    func load() async throws {
        if manager != nil { return }
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("models/parakeet") else { return }
        let models = try AsrModels.loadLocal(from: dir, version: .v3)
        manager = AsrManager(config: .default, models: models)
    }

    func transcribe(_ samples: [Float]) async throws -> String {
        try await load()
        guard let manager, samples.count > 8000 else { return "" }
        var padded = samples
        if padded.count < 16000 { padded += [Float](repeating: 0, count: 16000 - padded.count) }
        var state = TdtDecoderState.make()
        let r = try await manager.transcribe(padded, decoderState: &state)
        return r.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
