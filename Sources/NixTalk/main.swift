import AppKit
import AVFoundation

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--selftest"), i + 1 < args.count {
    let url = URL(fileURLWithPath: args[i + 1])
    Task {
        let file = try AVAudioFile(forReading: url)
        let fmt = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: file.fileFormat.sampleRate, channels: 1, interleaved: false)!
        let buf = AVAudioPCMBuffer(pcmFormat: fmt, frameCapacity: AVAudioFrameCount(file.length))!
        let mono = try AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false)
        try mono.read(into: buf)
        let s = Array(UnsafeBufferPointer(start: buf.floatChannelData![0], count: Int(buf.frameLength)))
        let t0 = Date()
        let text = try await Transcriber().transcribe(Recorder.resample(s, from: fmt.sampleRate, to: 16000))
        print("ASR (\(String(format: "%.2f", Date().timeIntervalSince(t0)))s): \(text)")
        let r = Rewriter()
        for tone in Tone.allCases {
            let t1 = Date()
            let out = await r.rewrite(text, tone: tone)
            print("\(tone.rawValue) (\(String(format: "%.2f", Date().timeIntervalSince(t1)))s): \(out.text)\(out.note.map { " [\($0)]" } ?? "")")
        }
        fflush(stdout)
        _exit(0)
    }
    RunLoop.main.run()
}

if let i = args.firstIndex(of: "--selftest-text") {
    let given = Array(args[(i + 1)...])
    let texts = given.isEmpty ? [
        "we need to push the launch to next week since the design isn't ready",
        "i can review the contract on monday unless legal sends their comments earlier",
        "please book the hotel now because prices go up after the conference opens",
        "can you tell me why the build failed this morning"
    ] : given
    Task {
        let r = Rewriter()
        var fails = 0, total = 0
        for text in texts {
            for tone in Tone.allCases {
                let out = await r.rewrite(text, tone: tone)
                let missing = Rewriter.missingClauses(text, out.text)
                let reply = tone != .fix && Rewriter.looksLikeReply(text, out.text)
                let ok = missing.isEmpty && !reply && out.note == nil
                total += 1
                if !ok { fails += 1 }
                var line = "\(ok ? "PASS" : "FAIL") [\(tone.rawValue)] \(text) => \(out.text)"
                if reply { line += " | reply" }
                if !missing.isEmpty { line += " | missing: \(missing.joined(separator: "; "))" }
                if let note = out.note { line += " | note: \(note)" }
                print(line)
            }
        }
        print("\(total - fails) of \(total) passed")
        fflush(stdout)
        _exit(fails == 0 ? 0 : 1)
    }
    RunLoop.main.run()
}

if let i = args.firstIndex(of: "--pastetest"), i + 1 < args.count {
    TextIO.paste(args[i + 1])
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { _exit(0) }
    RunLoop.main.run()
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
