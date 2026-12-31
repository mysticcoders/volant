import Foundation

/// Which Volant an extension needs. A manifest may declare `minimumVolant`, such as `"0.4.16"`, when it
/// uses something older versions refuse or ignore; the catalog repeats it in the signed listing. Volant
/// doesn't offer, install or load an extension that needs a newer version than its own, and says why.
/// Versions before this field existed ignore it.
public enum ExtensionCompatibility {
    /// The running app's version, such as `0.4.16`.
    public static let appVersion: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"

    /// Whether an extension needing `minimum` runs on `appVersion`.
    public static func isSupported(minimum: String?, appVersion: String = appVersion) -> Bool {
        guard let minimum else { return true }
        return !ReleaseNotes.isNewer(minimum, than: appVersion)
    }

    /// Two or three dot-separated numbers of at most four digits, such as `0.4.16`.
    public static func isValidVersion(_ version: String) -> Bool {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        return (2...3).contains(parts.count) && parts.allSatisfy { (1...4).contains($0.count) && $0.allSatisfy(\.isASCII) && $0.allSatisfy(\.isNumber) }
    }
}
