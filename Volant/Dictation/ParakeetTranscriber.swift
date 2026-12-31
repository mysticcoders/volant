import Foundation
import VolantCore

/// Parakeet for dictation, through `VolantSpeechHost`, the only process that links the model's
/// runtime. One connection stays open while Parakeet is in use, so the helper keeps the model
/// loaded between dictations; the first load after the helper starts compiles the model for this
/// Mac and takes several seconds. `unload()` closes the connection, and the helper exits with it.
/// Samples cross XPC as 32-bit floats and are not kept on either side after a reply.
actor ParakeetTranscriber {
    static let shared = ParakeetTranscriber()
    static let serviceName = "com.mysticcoders.volant.SpeechHost"

    private var connection: NSXPCConnection?

    /// Asks the helper to load the model, so the first pass of a dictation does not wait for it.
    func load() async throws {
        try await call { proxy, done in proxy.prepareParakeet { failure in done(failure.map(Self.error)) } }
    }

    /// Transcribes 16 kHz mono samples; at least a second of audio is needed.
    func transcribe(_ samples: [Float]) async throws -> ParakeetReading {
        let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
        var reading: ParakeetReading?
        try await call { proxy, done in
            proxy.transcribeParakeet(samples: data) { reply, failure in
                if let reply, let decoded = try? JSONDecoder().decode(ParakeetReading.self, from: reply) {
                    reading = decoded
                    done(nil)
                } else {
                    done(failure.map(Self.error) ?? HostMessage(.speechTranscriptionFailed))
                }
            }
        }
        guard let reading else { throw HostMessage(.speechTranscriptionFailed) }
        return reading
    }

    /// Closes the connection, after the owner removes the model or switches back to Apple's engine.
    nonisolated func unload() {
        Task { await self.close() }
    }

    private func close() {
        connection?.invalidate()
        connection = nil
    }

    /// One call to the helper, answered exactly once whether it replies or the connection fails.
    private func call(_ body: (VolantSpeechHostProtocol, @escaping (Error?) -> Void) -> Void) async throws {
        let connection = open()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let once = Once()
            let done: (Error?) -> Void = { error in
                once.run { if let error { continuation.resume(throwing: error) } else { continuation.resume() } }
            }
            let proxy = connection.remoteObjectProxyWithErrorHandler { _ in done(HostMessage(.speechTranscriptionFailed)) }
            guard let proxy = proxy as? VolantSpeechHostProtocol else { return done(HostMessage(.speechTranscriptionFailed)) }
            body(proxy, done)
        }
    }

    private func open() -> NSXPCConnection {
        if let connection { return connection }
        let connection = NSXPCConnection(serviceName: Self.serviceName)
        connection.remoteObjectInterface = NSXPCInterface(with: VolantSpeechHostProtocol.self)
        connection.invalidationHandler = { [weak self] in Task { await self?.forget(connection) } }
        connection.resume()
        self.connection = connection
        return connection
    }

    private func forget(_ ended: NSXPCConnection) {
        if connection === ended { connection = nil }
    }

    private static func error(_ wire: String) -> Error {
        HostMessage(wire: wire) ?? HostMessage(.speechTranscriptionFailed)
    }
}

/// Runs its closure the first time only, from any thread.
private final class Once {
    private let lock = NSLock()
    private var done = false

    func run(_ body: () -> Void) {
        lock.lock()
        let first = !done
        done = true
        lock.unlock()
        if first { body() }
    }
}
