import Foundation
import VolantCore

/// The Parakeet model on this Mac, as Settings shows it: whether it is downloaded, the download's
/// progress, and removal. The app cannot download it, having no network access, so the download
/// runs in `VolantModelHost` and this polls its status twice a second while one is running. The
/// connection opens only when the owner starts a download and closes when it ends. Removal
/// closes the speech helper first, so no process holds the files.
@MainActor
final class ParakeetModelStore: ObservableObject {
    enum State: Equatable {
        case notDownloaded
        case downloading(ParakeetDownloadStatus)
        case ready
        case failed(String)
    }

    static let shared = ParakeetModelStore()

    @Published private(set) var state: State

    private var connection: NSXPCConnection?
    private var poll: Timer?

    init() {
        state = Self.isDownloaded ? .ready : .notDownloaded
    }

    /// The model folder in the app group, or nil when the group is unavailable.
    nonisolated static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: ParakeetModelLocation.appGroup)
            .map(ParakeetModelLocation.directory(in:))
    }

    /// Whether the model was completely downloaded and verified; an interrupted download does not count.
    nonisolated static var isDownloaded: Bool {
        directory.map(ParakeetModelManifest.isComplete(at:)) ?? false
    }

    /// Starts the download in the model helper and follows it until it finishes or fails.
    func download() {
        guard !Self.isDownloaded else { return state = .ready }
        let connection = NSXPCConnection(serviceName: "com.mysticcoders.volant.ModelHost")
        connection.remoteObjectInterface = NSXPCInterface(with: VolantModelHostProtocol.self)
        connection.invalidationHandler = { [weak self] in
            Task { @MainActor in self?.connectionEnded() }
        }
        connection.resume()
        self.connection = connection
        state = .downloading(ParakeetDownloadStatus(phase: .preparing))
        let proxy = connection.remoteObjectProxyWithErrorHandler { [weak self] _ in
            Task { @MainActor in self?.fail(HostMessage(.speechModelDownloadFailed).wire) }
        } as? VolantModelHostProtocol
        proxy?.startParakeetDownload { [weak self] failure in
            Task { @MainActor in
                if let failure { self?.fail(failure) } else { self?.startPolling() }
            }
        }
    }

    /// Cancels a running download. Partial files stay, and the next download resumes them.
    func cancel() {
        (connection?.remoteObjectProxy as? VolantModelHostProtocol)?.cancelParakeetDownload()
        close()
        state = Self.isDownloaded ? .ready : .notDownloaded
    }

    /// Removes the downloaded model from this Mac.
    func delete() throws {
        cancel()
        ParakeetTranscriber.shared.unload()
        if let directory = Self.directory, FileManager.default.fileExists(atPath: directory.path) {
            try FileManager.default.removeItem(at: directory)
        }
        state = .notDownloaded
    }

    private func startPolling() {
        poll?.invalidate()
        poll = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    private func refresh() {
        guard let proxy = connection?.remoteObjectProxy as? VolantModelHostProtocol else { return }
        proxy.parakeetDownloadStatus { [weak self] data in
            let status = data.flatMap { try? JSONDecoder().decode(ParakeetDownloadStatus.self, from: $0) }
            Task { @MainActor in self?.apply(status) }
        }
    }

    private func apply(_ status: ParakeetDownloadStatus?) {
        guard connection != nil, let status else { return }
        switch status.phase {
        case .finished:
            close()
            state = Self.isDownloaded ? .ready : .failed(HostMessage(.speechModelDownloadFailed).wire)
        case .failed:
            fail(status.failure ?? HostMessage(.speechModelDownloadFailed).wire)
        case .idle:
            break
        default:
            state = .downloading(status)
        }
    }

    private func fail(_ wire: String) {
        close()
        state = .failed(HostMessage.display(wire))
    }

    /// The helper went away before reporting an end, for example after a crash.
    private func connectionEnded() {
        guard connection != nil else { return }
        fail(HostMessage(.speechModelDownloadFailed).wire)
    }

    private func close() {
        poll?.invalidate()
        poll = nil
        let ending = connection
        connection = nil
        ending?.invalidate()
    }
}
