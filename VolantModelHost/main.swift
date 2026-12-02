import Foundation
import VolantCore

/// Accepts connections from Volant and hands each one its own model downloader.
final class ModelServiceDelegate: NSObject, NSXPCListenerDelegate {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        let host = ModelHost()
        connection.exportedInterface = NSXPCInterface(with: VolantModelHostProtocol.self)
        connection.exportedObject = host
        connection.invalidationHandler = { host.stop() }
        connection.interruptionHandler = connection.invalidationHandler
        connection.resume()
        return true
    }
}

let delegate = ModelServiceDelegate()
let listener = NSXPCListener.service()
listener.delegate = delegate
listener.resume()
