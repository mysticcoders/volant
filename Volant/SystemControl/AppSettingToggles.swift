import Foundation
import VolantCore

/// Why an app setting toggle did not change.
enum AppSettingToggleFailure: Error, Equatable {
    /// The app has not saved the key as a boolean, so Volant does not know what it means here.
    case notSaved
    /// macOS refused the write, or reading it back shows the old value.
    case notApplied

    func message(for toggle: AppSettingToggle) -> String {
        switch self {
        case .notSaved: return String(localized: "\(toggle.appName, format: .verbatim) hasn’t saved this setting on this Mac. Open \(toggle.appName, format: .verbatim) once, then try again.", comment: "Launcher message when another app has not saved the setting Volant would change; the value is the app's name")
        case .notApplied: return String(localized: "macOS didn’t save the change to \(toggle.appName, format: .verbatim)’s settings.", comment: "Launcher message when writing another app's setting failed; the value is the app's name")
        }
    }
}

/// Reads and writes one value in another app's preferences domain. The release and Volant Dev
/// sandboxes allow this only for the domains in their shared-preference exception, so a domain
/// outside `AppSettingToggle` fails in macOS as well as in code.
protocol AppPreferencesAccessing {
    func value(forKey key: String, domain: String) -> Any?
    /// Writes and flushes the value so the running app sees it; false when macOS refused.
    func setValue(_ value: Bool, forKey key: String, domain: String) -> Bool
}

/// `CFPreferences` for the current user, any host: the same store `defaults` and the app use.
struct CFAppPreferences: AppPreferencesAccessing {
    func value(forKey key: String, domain: String) -> Any? {
        CFPreferencesCopyAppValue(key as CFString, domain as CFString)
    }

    func setValue(_ value: Bool, forKey key: String, domain: String) -> Bool {
        CFPreferencesSetAppValue(key as CFString, value as CFBoolean, domain as CFString)
        return CFPreferencesAppSynchronize(domain as CFString)
    }
}

/// Flips an `AppSettingToggle` by reading the saved boolean, writing the opposite and reading it
/// back, so a refused or ignored write is reported rather than shown as done. Running apps that
/// observe their defaults, as Stream does, apply the change at once.
struct AppSettingToggleService {
    var access: AppPreferencesAccessing = CFAppPreferences()

    /// The saved state, or nil when the app has not saved the key as a boolean; rows are listed
    /// only when this is known.
    func state(_ toggle: AppSettingToggle) -> Bool? {
        toggle.state(fromStoredValue: access.value(forKey: toggle.key, domain: toggle.domain))
    }

    /// Writes the opposite of the saved state and returns the new state.
    func toggle(_ toggle: AppSettingToggle) -> Result<Bool, AppSettingToggleFailure> {
        guard let current = state(toggle) else { return .failure(.notSaved) }
        guard access.setValue(!current, forKey: toggle.key, domain: toggle.domain), state(toggle) == !current else {
            return .failure(.notApplied)
        }
        return .success(!current)
    }
}
