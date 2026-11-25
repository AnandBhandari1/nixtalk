import AVFoundation

final class Recorder {
    private let engine = AVAudioEngine()
    private var samples: [Float] = []
    private var sampleRate: Double = 48000
    private let lock = NSLock()
    var onLevel: ((Float) -> Void)?

    func start() throws {
        lock.lock(); samples.removeAll(); lock.unlock()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        sampleRate = format.sampleRate
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buf, _ in
            guard let self, let ch = buf.floatChannelData else { return }
            let n = Int(buf.frameLength)
            let p = UnsafeBufferPointer(start: ch[0], count: n)
            var sum: Float = 0
            for v in p { sum += v * v }
            self.lock.lock(); self.samples.append(contentsOf: p); self.lock.unlock()
            let rms = sqrt(sum / Float(max(n, 1)))
            self.onLevel?(min(1, rms * 12))
        }
        engine.prepare()
        try engine.start()
    }

    func stop() -> [Float] {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.lock(); let s = samples; samples.removeAll(); lock.unlock()
        return Recorder.resample(s, from: sampleRate, to: 16000)
    }

    static func resample(_ s: [Float], from: Double, to: Double) -> [Float] {
        guard from != to, !s.isEmpty else { return s }
        let ratio = from / to
        let n = Int(Double(s.count) / ratio)
        var out = [Float](repeating: 0, count: n)
        for i in 0..<n {
            let x = Double(i) * ratio
            let j = Int(x)
            let f = Float(x - Double(j))
            let a = s[min(j, s.count - 1)]
            let b = s[min(j + 1, s.count - 1)]
            out[i] = a + (b - a) * f
        }
        return out
    }
}
