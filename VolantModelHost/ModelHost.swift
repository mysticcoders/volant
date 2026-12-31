import CryptoKit
import Foundation
import VolantCore

/// Downloads the files in `ParakeetModelManifest`, one at a time, from the pinned revision on Hugging
/// Face into Volant's app group, and reports how it is going. It takes nothing from the app but
/// start, status and cancel. Redirects are followed only to Hugging Face and its CDN over HTTPS, a
/// file is kept only when its size and SHA-256 match the manifest, files already verified are kept
/// across attempts, and the completion marker is written last. The model folder is excluded from
/// backups; it is 630 MB and can be downloaded again. No cookies, cache or credentials are used.
final class ModelHost: NSObject, VolantModelHostProtocol, URLSessionDownloadDelegate {
    private struct Transfer {
        let file: ParakeetModelManifest.File
        let destination: URL
        var moved: Result<Void, Error>?
        let continuation: CheckedContinuation<Void, Error>
    }

    private enum Failure: Error {
        case mismatch, refused
    }

    private let lock = NSLock()
    private var status = ParakeetDownloadStatus.idle
    private var task: Task<Void, Never>?
    private var transfers: [Int: Transfer] = [:]
    private var bytesBefore: Int64 = 0
    private var session: URLSession!

    override init() {
        super.init()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 60
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    func startParakeetDownload(reply: @escaping (String?) -> Void) {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ParakeetModelLocation.appGroup) else {
            return reply(HostMessage(.speechModelFolderUnavailable).wire)
        }
        lock.lock()
        guard !status.isRunning else {
            lock.unlock()
            return reply(nil)
        }
        status = ParakeetDownloadStatus(phase: .preparing, totalFiles: ParakeetModelManifest.files.count)
        lock.unlock()
        let directory = ParakeetModelLocation.directory(in: container)
        let started = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.download(into: directory)
                self.set(ParakeetDownloadStatus(phase: .finished, fraction: 1, completedFiles: ParakeetModelManifest.files.count,
                                                totalFiles: ParakeetModelManifest.files.count))
            } catch {
                self.set(Task.isCancelled ? .idle : ParakeetDownloadStatus(phase: .failed, failure: HostMessage(.speechModelDownloadFailed).wire))
            }
        }
        lock.lock()
        task = started
        lock.unlock()
        reply(nil)
    }

    func parakeetDownloadStatus(reply: @escaping (Data?) -> Void) {
        lock.lock()
        let current = status
        lock.unlock()
        reply(try? JSONEncoder().encode(current))
    }

    func cancelParakeetDownload() {
        lock.lock()
        let running = task
        task = nil
        lock.unlock()
        running?.cancel()
        session.getAllTasks { $0.forEach { $0.cancel() } }
    }

    /// Stops the download when the app's connection ends.
    func stop() {
        cancelParakeetDownload()
    }

    /// Fetches every file that is not already verified on disk, then writes the marker.
    private func download(into directory: URL) async throws {
        let models = directory.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var excluded = URLResourceValues()
        excluded.isExcludedFromBackup = true
        var modelsURL = models
        try modelsURL.setResourceValues(excluded)
        let marker = directory.appendingPathComponent(ParakeetModelLocation.marker)
        try? FileManager.default.removeItem(at: marker)
        let files = ParakeetModelManifest.files
        var done: Int64 = 0
        for (index, file) in files.enumerated() {
            try Task.checkCancellation()
            let destination = directory.appendingPathComponent(file.path)
            if Self.verified(destination, file) {
                done += file.size
            } else {
                setBytesBefore(done)
                set(ParakeetDownloadStatus(phase: .downloading, fraction: Double(done) / Double(ParakeetModelManifest.totalSize),
                                           completedFiles: index, totalFiles: files.count))
                try await fetch(file, to: destination)
                done += file.size
            }
            set(ParakeetDownloadStatus(phase: .downloading, fraction: Double(done) / Double(ParakeetModelManifest.totalSize),
                                       completedFiles: index + 1, totalFiles: files.count))
        }
        try ParakeetModelManifest.revision.write(to: marker, atomically: true, encoding: .utf8)
    }

    /// Downloads one file and moves it into place only once its size and hash match.
    private func fetch(_ file: ParakeetModelManifest.File, to destination: URL) async throws {
        try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                let download = session.downloadTask(with: URLRequest(url: ParakeetModelManifest.url(for: file)))
                lock.lock()
                transfers[download.taskIdentifier] = Transfer(file: file, destination: destination, continuation: continuation)
                lock.unlock()
                download.resume()
            }
        } onCancel: { [session] in
            session?.getAllTasks { $0.forEach { $0.cancel() } }
        }
    }

    /// Whether a file on disk already has the listed size and hash.
    static func verified(_ url: URL, _ file: ParakeetModelManifest.File) -> Bool {
        guard let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? NSNumber)?.int64Value,
              size == file.size else { return false }
        return (try? sha256(of: url)) == file.sha256
    }

    /// The file's SHA-256, read in 1 MB pieces so a 594 MB file is never held in memory.
    static func sha256(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while let piece = try handle.read(upToCount: 1 << 20), !piece.isEmpty {
            hasher.update(data: piece)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(ParakeetModelManifest.allowsRedirect(to: request.url) ? request : nil)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        lock.lock()
        let fraction = Double(bytesBefore + totalBytesWritten) / Double(ParakeetModelManifest.totalSize)
        if status.phase == .downloading { status.fraction = min(1, fraction) }
        lock.unlock()
    }

    /// Verifies the downloaded file where URLSession left it, which is only valid during this call,
    /// and moves it into place.
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        lock.lock()
        let transfer = transfers[downloadTask.taskIdentifier]
        lock.unlock()
        guard let transfer else { return }
        let outcome: Result<Void, Error>
        if let response = downloadTask.response as? HTTPURLResponse, response.statusCode != 200 {
            outcome = .failure(Failure.refused)
        } else if !Self.verified(location, transfer.file) {
            outcome = .failure(Failure.mismatch)
        } else {
            outcome = Result {
                try? FileManager.default.removeItem(at: transfer.destination)
                try FileManager.default.moveItem(at: location, to: transfer.destination)
            }
        }
        lock.lock()
        transfers[downloadTask.taskIdentifier]?.moved = outcome
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let transfer = transfers.removeValue(forKey: task.taskIdentifier)
        lock.unlock()
        guard let transfer else { return }
        if let error {
            transfer.continuation.resume(throwing: error)
        } else {
            transfer.continuation.resume(with: transfer.moved ?? .failure(Failure.refused))
        }
    }

    private func setBytesBefore(_ bytes: Int64) {
        lock.lock()
        bytesBefore = bytes
        lock.unlock()
    }

    private func set(_ next: ParakeetDownloadStatus) {
        lock.lock()
        status = next
        lock.unlock()
    }
}
