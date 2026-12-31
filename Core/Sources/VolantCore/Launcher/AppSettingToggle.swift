import Foundation

/// Settings another app keeps in its own macOS preferences that the launcher can switch on and off
/// (ADR 0017, docs/app-setting-toggles.md). Each case is one boolean key in one app's preferences
/// domain, and that domain is the only one the sandbox's shared-preference exception lists, so
/// Volant can change nothing else. Volant only flips a value the app has already saved as a
/// boolean; it never creates a key, writes another type or removes one.
public enum AppSettingToggle: String, CaseIterable, Identifiable, Hashable {
    /// Whether Sandbar's Stream app delivers dictation from the ring to this Mac.
    case streamConnection

    public var id: String { rawValue }

    /// The app's bundle identifier, which is also its preferences domain.
    public var domain: String {
        switch self {
        case .streamConnection: return "com.sandbar.dock"
        }
    }

    public var key: String {
        switch self {
        case .streamConnection: return "connectionEnabled"
        }
    }

    /// The app's product name, shown as written and never translated.
    public var appName: String {
        switch self {
        case .streamConnection: return "Stream"
        }
    }

    /// The configuration key of the global shortcut that flips this setting.
    public var hotKeyConfigurationKey: String {
        switch self {
        case .streamConnection: return "streamConnectionHotKey"
        }
    }

    public var title: String {
        switch self {
        case .streamConnection: return String(localized: "Toggle Stream Connection", table: "Core", comment: "Launcher command name: turn Sandbar Stream's dictation to this Mac on or off. Stream is an app name")
        }
    }

    /// The row's description for the setting's current state.
    public func detail(on: Bool) -> String {
        switch (self, on) {
        case (.streamConnection, true): return String(localized: "Connected now · stops Stream typing on this Mac", table: "Core", comment: "Stream connection row description while it is on. Stream is an app name")
        case (.streamConnection, false): return String(localized: "Off now · lets Stream type on this Mac again", table: "Core", comment: "Stream connection row description while it is off. Stream is an app name")
        }
    }

    /// The footer label for Return, naming what Return will do from the current state.
    public func actionTitle(on: Bool) -> String {
        switch (self, on) {
        case (.streamConnection, true): return String(localized: "Turn Off Connection", table: "Core", comment: "Footer label for Return on the Stream connection row while it is on")
        case (.streamConnection, false): return String(localized: "Turn On Connection", table: "Core", comment: "Footer label for Return on the Stream connection row while it is off")
        }
    }

    /// What the launcher reports after a successful change to `on`.
    public func confirmation(on: Bool) -> String {
        switch (self, on) {
        case (.streamConnection, true): return String(localized: "Stream is connected to this Mac", table: "Core", comment: "Footer feedback after turning the Stream connection on. Stream is an app name")
        case (.streamConnection, false): return String(localized: "Stream’s connection to this Mac is off", table: "Core", comment: "Footer feedback after turning the Stream connection off. Stream is an app name")
        }
    }

    public var symbol: String {
        switch self {
        case .streamConnection: return "waveform.badge.mic"
        }
    }

    private var keywords: [String] {
        switch self {
        case .streamConnection: return ["stream", "stream connection", "sandbar", "toggle stream", "stream off", "stream on", "ring"]
        }
    }

    /// Reads the setting from the value stored under `key`, or nil when it is missing or not a
    /// boolean. Property lists keep booleans as `CFBoolean`, which bridges to `NSNumber`; an
    /// `NSNumber` holding an integer is not accepted, so a key the app changed to a count or a
    /// level is left alone.
    public func state(fromStoredValue value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    /// Matches from the start of a name or keyword, from three characters, like system toggles.
    public static func search(_ query: String) -> [AppSettingToggle] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard term.count >= 3 else { return [] }
        return allCases.filter { toggle in
            ([toggle.title.lowercased()] + toggle.keywords).contains { $0.hasPrefix(term) }
        }
    }

    /// The toggle a shortcut configuration key belongs to.
    public static func forHotKey(configurationKey key: String) -> AppSettingToggle? {
        allCases.first { $0.hotKeyConfigurationKey == key }
    }
}
