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
            print("\(tone.rawValue) (\(String(format: "%.2f", Date().timeIntervalSince(t1)))s): \(out)")
        }
        fflush(stdout)
        _exit(0)
    }
    RunLoop.main.run()
}

if let i = args.firstIndex(of: "--selftest-text"), i + 1 < args.count {
    Task {
        let r = Rewriter()
        for text in args[(i + 1)...] {
            for tone in Tone.allCases {
                let out = await r.rewrite(text, tone: tone)
                print("[\(tone.rawValue)] \(text) => \(out)")
            }
        }
        fflush(stdout)
        _exit(0)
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
