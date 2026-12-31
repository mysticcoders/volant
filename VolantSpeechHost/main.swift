import Foundation
import VolantCore

/// Accepts connections from Volant and hands each one its own speech transcriber.
final class SpeechServiceDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let host = SpeechHost()
        connection.exportedInterface = NSXPCInterface(with: VolantSpeechHostProtocol.self)
        connection.exportedObject = host
        connection.invalidationHandler = { host.stop() }
        connection.interruptionHandler = connection.invalidationHandler
        connection.resume()
        return true
    }
}

let delegate = SpeechServiceDelegate()
let listener = NSXPCListener.service()
listener.delegate = delegate
listener.resume()
