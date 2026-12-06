import XCTest
import Carbon.HIToolbox
@testable import NixTalk

final class NixTalkTests: XCTestCase {
    func testResampleDownsamples48kTo16k() {
        let input = (0..<4800).map { sin(Float($0) * 0.05) }
        let out = Recorder.resample(input, from: 48000, to: 16000)
        XCTAssertEqual(out.count, 1600)
    }

    func testResampleIdentityReturnsSameSamples() {
        let input: [Float] = [0.1, -0.2, 0.3, 0.4]
        let out = Recorder.resample(input, from: 16000, to: 16000)
        XCTAssertEqual(out, input)
    }

    func testDecodeTokensStripsSpecialTokensAndFormatsSentencePiece() {
        let vocab: [Int: String] = [
            0: "<unk>",
            4: "<|startoftranscript|>",
            10: "\u{2581}Hello",
            11: ",",
            12: "\u{2581}world",
            13: "!"
        ]
        let text = ParakeetASR.decodeTokens([4, 10, 11, 0, 12, 13], vocab: vocab)
        XCTAssertEqual(text, "Hello, world!")
    }

    func testSmartSplitPointFindsQuietRegion() {
        var samples = [Float](repeating: 0.5, count: 260_000)
        // Put silence between 210_000 and 215_000 (inside the 192k..240k search window)
        for i in 210_000..<215_000 { samples[i] = 0.0 }
        let split = ParakeetASR.findSplitPoint(in: samples, start: 0, maxEnd: 240_000)
        XCTAssertGreaterThanOrEqual(split, 210_000)
        XCTAssertLessThanOrEqual(split, 215_000)
    }

    func testHotkeyComboDisplay() {
        let modOnly = HotkeyCombo(keyCode: UInt32(kVK_RightOption), modifiers: 0, label: "Right ⌥")
        XCTAssertTrue(modOnly.isModifierOnly)
        XCTAssertEqual(modOnly.display, "Right ⌥")

        let combo = HotkeyCombo(keyCode: 49, modifiers: UInt32(cmdKey | shiftKey), label: "Space")
        XCTAssertFalse(combo.isModifierOnly)
        XCTAssertEqual(combo.display, "⇧⌘Space")
    }

    func testModelCompletenessRejectsEmptyDirectory() throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tmp) }
        XCTAssertFalse(ParakeetASR.isComplete(at: tmp))
    }
}
