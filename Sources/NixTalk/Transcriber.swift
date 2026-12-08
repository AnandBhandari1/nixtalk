import Foundation
import AppKit
import FluidAudio

enum ModelStatus: Equatable {
    case notDownloaded
    case downloading(progress: Double, detail: String)
    case loading
    case ready(sizeBytes: Int64)
    case failed(String)

    var isReady: Bool {
        if case .ready = self { return true }
        return false
    }

    var menuTitle: String {
        switch self {
        case .notDownloaded:
            return "Model: Not downloaded"
        case .downloading(let p, _):
            return "Model: Downloading \(Int(p * 100))%…"
        case .loading:
            return "Model: Loading…"
        case .ready(let bytes):
            let formatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            return "Model: Ready (\(formatted))"
        case .failed:
            return "Model: Download failed"
        }
    }
}

private struct HFEntry: Decodable {
    let type: String
    let path: String
    let size: Int64?
}

private final class FileDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    private let onBytes: (Int64) -> Void
    private var continuation: CheckedContinuation<URL, Error>?

    init(onBytes: @escaping (Int64) -> Void) {
        self.onBytes = onBytes
    }

    func download(from url: URL) async throws -> URL {
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        let task = session.downloadTask(with: url)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { cont in
                self.continuation = cont
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        onBytes(totalBytesWritten)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let fm = FileManager.default
        let tempCopy = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            if let http = downloadTask.response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            try fm.moveItem(at: location, to: tempCopy)
            continuation?.resume(returning: tempCopy)
            continuation = nil
        } catch {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            continuation?.resume(throwing: error)
            continuation = nil
        }
    }
}

enum ModelDownloader {
    static let repoId = "FluidInference/parakeet-tdt-0.6b-v3-coreml"
    private static let modelDirs = [
        "Preprocessor.mlmodelc",
        "Encoder.mlmodelc",
        "Decoder.mlmodelc",
        "JointDecisionv3.mlmodelc"
    ]

    static func downloadModel(
        to destination: URL,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws {
        onProgress(0, "Checking model files…")

        var files: [(path: String, size: Int64)] = []
        for dir in modelDirs {
            try Task.checkCancellation()
            let apiURL = URL(string: "https://huggingface.co/api/models/\(repoId)/tree/main/\(dir)?recursive=true")!
            let (data, resp) = try await URLSession.shared.data(from: apiURL)
            if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                throw URLError(.badServerResponse)
            }
            let entries = try JSONDecoder().decode([HFEntry].self, from: data)
            for e in entries where e.type == "file" {
                files.append((e.path, e.size ?? 0))
            }
        }
        files.append(("parakeet_vocab.json", 151_122))

        let totalBytes = max(files.reduce(0) { $0 + $1.size }, 1)
        let totalLabel = ByteCountFormatter.string(fromByteCount: totalBytes, countStyle: .file)

        let fm = FileManager.default
        let staging = destination.deletingLastPathComponent().appendingPathComponent(destination.lastPathComponent + ".downloading")
        try? fm.removeItem(at: staging)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)

        do {
            var completedBytes: Int64 = 0

            for file in files {
                try Task.checkCancellation()
                let encodedPath = file.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? file.path
                let fileURL = URL(string: "https://huggingface.co/\(repoId)/resolve/main/\(encodedPath)")!
                let baseCompleted = completedBytes

                let tempFile = try await downloadWithRetry(from: fileURL, attempts: 3) { written in
                    let current = min(baseCompleted + written, totalBytes)
                    let frac = Double(current) / Double(totalBytes)
                    let doneLabel = ByteCountFormatter.string(fromByteCount: current, countStyle: .file)
                    onProgress(frac, "Downloading… \(doneLabel) / \(totalLabel)")
                }
                let targetFile = staging.appendingPathComponent(file.path)
                try fm.createDirectory(at: targetFile.deletingLastPathComponent(), withIntermediateDirectories: true)
                if fm.fileExists(atPath: targetFile.path) {
                    try fm.removeItem(at: targetFile)
                }
                try fm.moveItem(at: tempFile, to: targetFile)
                completedBytes += file.size
            }

            try Task.checkCancellation()
            onProgress(1.0, "Finalizing model…")

            try fm.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: staging, to: destination)
        } catch {
            try? fm.removeItem(at: staging)
            throw error
        }
    }

    private static func downloadWithRetry(
        from url: URL,
        attempts: Int,
        onBytes: @escaping (Int64) -> Void
    ) async throws -> URL {
        var lastError: Error = URLError(.unknown)
        for attempt in 1...max(attempts, 1) {
            try Task.checkCancellation()
            do {
                let delegate = FileDownloadDelegate(onBytes: onBytes)
                return try await delegate.download(from: url)
            } catch {
                if Task.isCancelled { throw error }
                lastError = error
                if attempt < attempts {
                    try await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000)
                }
            }
        }
        throw lastError
    }
}

actor Transcriber {
    private var manager: AsrManager?

    private static let requiredItems = [
        "Preprocessor.mlmodelc",
        "Encoder.mlmodelc",
        "Decoder.mlmodelc",
        "JointDecisionv3.mlmodelc",
        "parakeet_vocab.json"
    ]

    static func isComplete(at directory: URL) -> Bool {
        requiredItems.allSatisfy { FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path) }
    }

    static var cacheDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("NixTalk/models/parakeet-v3")
    }

    static var bundledModelURL: URL? {
        guard let dir = Bundle.main.resourceURL?.appendingPathComponent("models/parakeet"),
              isComplete(at: dir) else { return nil }
        return dir
    }

    static var activeModelURL: URL? {
        if let bundled = bundledModelURL { return bundled }
        if isComplete(at: cacheDirectory) { return cacheDirectory }
        return nil
    }

    static func installedSizeBytes() -> Int64 {
        guard let root = activeModelURL,
              let en = FileManager.default.enumerator(
                at: root,
                includingPropertiesForKeys: [.fileSizeKey],
                options: [.skipsHiddenFiles]
              ) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in en {
            if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    func load(from directory: URL? = nil) throws {
        if manager != nil { return }
        guard let dir = directory ?? Self.activeModelURL else {
            throw AsrModelsError.loadingFailed("Parakeet TDT v3 model is missing")
        }
        let models = try AsrModels.loadLocal(from: dir, version: .v3)
        manager = AsrManager(config: .default, models: models)
    }

    func unload() {
        manager = nil
    }

    func transcribe(_ samples: [Float], modelDirectory: URL? = nil) async throws -> String {
        try load(from: modelDirectory)
        guard let manager, samples.count > 4000 else { return "" }
        var padded = samples
        if padded.count < 16000 { padded += [Float](repeating: 0, count: 16000 - padded.count) }
        var state = TdtDecoderState.make()
        let result = try await manager.transcribe(padded, decoderState: &state)
        return result.text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

@MainActor
final class ModelStore: ObservableObject {
    static let shared = ModelStore()

    @Published var status: ModelStatus = .notDownloaded
    private var task: Task<Void, Never>?
    private weak var transcriber: Transcriber?

    var isBundled: Bool { Transcriber.bundledModelURL != nil }
    var cacheDirectory: URL { Transcriber.cacheDirectory }

    func attach(_ transcriber: Transcriber) {
        self.transcriber = transcriber
        if Transcriber.activeModelURL != nil {
            loadInstalled()
        } else {
            status = .notDownloaded
        }
    }

    func loadInstalled() {
        guard let transcriber else { return }
        status = .loading
        task?.cancel()
        task = Task {
            do {
                try await transcriber.load()
                self.status = .ready(sizeBytes: Transcriber.installedSizeBytes())
            } catch {
                if Task.isCancelled { return }
                TextIO.log("model load error: \(error)")
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    func startDownload() {
        guard let transcriber else { return }
        if case .downloading = status { return }
        status = .downloading(progress: 0, detail: "Preparing download…")
        task?.cancel()
        task = Task {
            do {
                try await ModelDownloader.downloadModel(to: Transcriber.cacheDirectory) { frac, detail in
                    Task { @MainActor in
                        if case .downloading = self.status {
                            self.status = .downloading(progress: frac, detail: detail)
                        }
                    }
                }
                if Task.isCancelled { return }
                self.status = .loading
                try await transcriber.load()
                self.status = .ready(sizeBytes: Transcriber.installedSizeBytes())
            } catch {
                if Task.isCancelled {
                    self.status = Transcriber.activeModelURL != nil
                        ? .ready(sizeBytes: Transcriber.installedSizeBytes())
                        : .notDownloaded
                    return
                }
                TextIO.log("model download error: \(error)")
                self.status = .failed(error.localizedDescription)
            }
        }
    }

    func cancelDownload() {
        task?.cancel()
        task = nil
        status = Transcriber.activeModelURL != nil
            ? .ready(sizeBytes: Transcriber.installedSizeBytes())
            : .notDownloaded
    }

    func deleteModel() {
        guard !isBundled else { return }
        task?.cancel()
        task = nil
        let t = transcriber
        Task {
            await t?.unload()
            try? FileManager.default.removeItem(at: Transcriber.cacheDirectory)
            self.status = .notDownloaded
        }
    }

    func revealInFinder() {
        let dir = Transcriber.activeModelURL ?? cacheDirectory
        if FileManager.default.fileExists(atPath: dir.path) {
            NSWorkspace.shared.activateFileViewerSelecting([dir])
        }
    }
}
