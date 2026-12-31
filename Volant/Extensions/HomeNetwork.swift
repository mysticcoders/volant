import CoreLocation
import CoreWLAN

/// The Wi-Fi network the Mac is on, by name, for choosing an extension server's local address
/// (docs/extension-servers.md). macOS shows the name only to apps with Location access, so without it
/// the network reads as unknown and the remote address is used. Reading never asks for access; only
/// Use Current Network does, because the owner chose it. Names are compared in memory and never logged
/// or stored, apart from the ones the owner saves as home networks.
enum HomeNetwork {
    /// The current Wi-Fi network's name, or nil when there's none or macOS hides it.
    static func current() -> String? {
        guard let name = CWWiFiClient.shared().interface()?.ssid(), !name.isEmpty else { return nil }
        return name
    }
}

/// Reads the current network's name for the owner's Use Current Network button, asking for Location
/// access first when macOS hasn't been asked yet.
@MainActor
final class HomeNetworkReader: NSObject, CLLocationManagerDelegate {
    enum Outcome: Equatable {
        case network(String)
        /// Location access is off or denied, so macOS hides the name.
        case denied
        /// Not on Wi-Fi, or no name is visible.
        case none
    }

    private var manager: CLLocationManager?
    private var completion: ((Outcome) -> Void)?

    /// Calls `completion` on the main queue with the current network, asking for Location access once if needed.
    func read(_ completion: @escaping (Outcome) -> Void) {
        let manager = self.manager ?? CLLocationManager()
        self.manager = manager
        manager.delegate = self
        switch manager.authorizationStatus {
        case .notDetermined:
            self.completion = completion
            manager.requestWhenInUseAuthorization()
        case .authorizedAlways, .authorizedWhenInUse: completion(Self.outcome())
        default: completion(.denied)
        }
    }

    private static func outcome() -> Outcome { HomeNetwork.current().map(Outcome.network) ?? .none }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated {
            guard let completion, status != .notDetermined else { return }
            self.completion = nil
            switch status {
            case .authorizedAlways, .authorizedWhenInUse: completion(Self.outcome())
            default: completion(.denied)
            }
        }
    }
}
