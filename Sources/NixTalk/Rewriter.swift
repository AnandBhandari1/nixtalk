import Foundation
import llama

actor Rewriter {
    private var model: OpaquePointer?
    private var ctx: OpaquePointer?
    private var vocab: OpaquePointer?

    func load() {
        if ctx != nil { return }
        guard let path = Bundle.main.resourceURL?.appendingPathComponent("models/qwen2.5-1.5b-instruct-q4_k_m.gguf").path else { return }
        llama_backend_init()
        var mp = llama_model_default_params()
        mp.n_gpu_layers = 99
        guard let m = llama_model_load_from_file(path, mp) else { return }
        var cp = llama_context_default_params()
        cp.n_ctx = 4096
        cp.n_batch = 2048
        guard let c = llama_init_from_model(m, cp) else { llama_model_free(m); return }
        model = m
        ctx = c
        vocab = llama_model_get_vocab(m)
    }

    struct Result {
        var text: String
        var note: String?
    }

    func rewrite(_ text: String, tone: Tone) -> Result {
        let first = generate(text, tone: tone, retry: false)
        guard let out = first, tone != .fix, Rewriter.looksLikeReply(text, out) else { return Result(text: first ?? text, note: nil) }
        TextIO.log("rewrite \(tone.rawValue): reply check failed, retrying")
        if let again = generate(text, tone: tone, retry: true), !Rewriter.looksLikeReply(text, again) { return Result(text: again, note: nil) }
        TextIO.log("rewrite \(tone.rawValue): reply check failed twice, kept original text")
        return Result(text: text, note: "\(tone.rawValue) rewrite looked like a reply, so your text was kept as it was.")
    }

    static func looksLikeReply(_ input: String, _ out: String) -> Bool {
        let answerStarts = ["sure", "here's", "here is", "certainly", "of course", "okay, here", "absolutely", "oh, i'm sorry", "i'm sorry to hear", "sorry to hear", "i hope you", "no problem", "don't worry", "you're welcome", "you are welcome", "glad i could", "why don't", "why did"]
        let lo = out.lowercased(), li = input.lowercased()
        return answerStarts.contains(where: { lo.hasPrefix($0) && !li.hasPrefix($0) }) || overlap(input, out) < 0.34
    }

    static let connectors: Set<String> = ["since", "because", "if", "unless", "until", "when", "while", "although", "though", "before", "after", "so", "but", "otherwise"]

    static func keyClauses(_ text: String) -> [[String]] {
        var clauses: [[String]] = []
        var current: [String]?
        for raw in text.lowercased().components(separatedBy: .whitespacesAndNewlines) where !raw.isEmpty {
            let word = raw.filter { $0.isLetter || $0.isNumber }
            if connectors.contains(word) {
                if let c = current, !c.isEmpty { clauses.append(c) }
                current = []
                continue
            }
            if current != nil, word.count >= 4 || word.allSatisfy(\.isNumber) && !word.isEmpty { current?.append(word) }
            if raw.last.map({ ".,;:!?".contains($0) }) == true {
                if let c = current, !c.isEmpty { clauses.append(c) }
                current = nil
            }
        }
        if let c = current, !c.isEmpty { clauses.append(c) }
        return clauses
    }

    static func missingClauses(_ input: String, _ out: String) -> [String] {
        let have = Set(out.lowercased().replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "’", with: "").components(separatedBy: CharacterSet.alphanumerics.inverted))
        return keyClauses(input).filter { c in Double(c.filter { have.contains($0) }.count) / Double(c.count) < 0.6 }.map { $0.joined(separator: " ") }
    }

    private func generate(_ text: String, tone: Tone, retry: Bool) -> String? {
        load()
        guard let ctx, let vocab else { return nil }
        let system = tone.instruction + (retry ? " Your last answer replied to the text. Do not reply. Rewrite the text itself and keep every fact, reason and condition." : "")
        let prompt = "<|im_start|>system\n\(system)<|im_end|>\n\(tone.examples.map { "<|im_start|>user\n<text>\($0.0)</text><|im_end|>\n<|im_start|>assistant\n\($0.1)<|im_end|>\n" }.joined())<|im_start|>user\n<text>\(text)</text><|im_end|>\n<|im_start|>assistant\n"
        llama_memory_clear(llama_get_memory(ctx), true)
        var tokens = tokenize(prompt, vocab: vocab)
        if tokens.isEmpty || tokens.count > 3000 { return nil }
        let sparams = llama_sampler_chain_default_params()
        guard let sampler = llama_sampler_chain_init(sparams) else { return nil }
        defer { llama_sampler_free(sampler) }
        if retry {
            llama_sampler_chain_add(sampler, llama_sampler_init_temp(0.4))
            llama_sampler_chain_add(sampler, llama_sampler_init_dist(42))
        } else {
            llama_sampler_chain_add(sampler, llama_sampler_init_greedy())
        }
        if tokens.withUnsafeMutableBufferPointer({ llama_decode(ctx, llama_batch_get_one($0.baseAddress, Int32($0.count))) }) != 0 { return nil }
        var bytes: [UInt8] = []
        let maxNew = min(1000, tokens.count + 200)
        for _ in 0..<maxNew {
            var tok = llama_sampler_sample(sampler, ctx, -1)
            if llama_vocab_is_eog(vocab, tok) { break }
            bytes += piece(tok, vocab: vocab)
            if llama_decode(ctx, llama_batch_get_one(&tok, 1)) != 0 { break }
        }
        tokens.removeAll()
        let out = Rewriter.clean(String(decoding: bytes, as: UTF8.self))
        return out.isEmpty ? nil : out
    }

    static func overlap(_ a: String, _ b: String) -> Double {
        let words: (String) -> Set<String> = { Set($0.lowercased().components(separatedBy: CharacterSet.letters.inverted).filter { $0.count > 2 }) }
        let wa = words(a), wb = words(b)
        if wa.isEmpty { return 1 }
        return Double(wa.intersection(wb).count) / Double(wa.count)
    }

    static func clean(_ s: String) -> String {
        var t = s.replacingOccurrences(of: "<text>", with: "").replacingOccurrences(of: "</text>", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let quotes: [(Character, Character)] = [("\"", "\""), ("“", "”"), ("'", "'"), ("‘", "’")]
        for (a, b) in quotes where t.count > 1 && t.first == a && t.last == b {
            t = String(t.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return t
    }

    private func tokenize(_ s: String, vocab: OpaquePointer) -> [llama_token] {
        let n = Int32(s.utf8.count)
        var buf = [llama_token](repeating: 0, count: Int(n) + 16)
        let count = llama_tokenize(vocab, s, n, &buf, Int32(buf.count), false, true)
        return count < 0 ? [] : Array(buf.prefix(Int(count)))
    }

    private func piece(_ t: llama_token, vocab: OpaquePointer) -> [UInt8] {
        var buf = [CChar](repeating: 0, count: 256)
        let n = llama_token_to_piece(vocab, t, &buf, 256, 0, false)
        return n > 0 ? buf.prefix(Int(n)).map { UInt8(bitPattern: $0) } : []
    }
}
