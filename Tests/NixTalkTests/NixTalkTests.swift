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
        XCTAssertFalse(Transcriber.isComplete(at: tmp))
    }
}
