import Foundation

/// The owner's wall clock, for an extension that declares the `local-time` permission: how far the Mac's
/// time zone is from UTC at the request's `now`, and the day its calendar starts the week on. A module has
/// no clock of its own and gets only `now` in Unix seconds, so without this it can't tell when the
/// owner's day, week or year begins. The offset says roughly where the owner is, a band of longitude, so
/// it is a declared permission, shown when the owner turns the extension on and part of the approval
/// fingerprint. Volant never sends the time zone's name, which can name a city.
public struct ExtensionLocalTime: Codable, Equatable, Sendable {
    public static let permission = "local-time"

    /// Seconds east of UTC at `now`, such as -28800 for Pacific Standard Time. Daylight saving moves it,
    /// so a period that began under another offset is off by that difference, an hour at most.
    public var utcOffset: Int
    /// The calendar's first day of the week: 1 is Sunday, 2 Monday, through 7 for Saturday.
    public var firstWeekday: Int

    public init(utcOffset: Int, firstWeekday: Int) {
        self.utcOffset = utcOffset
        self.firstWeekday = firstWeekday
    }

    /// The offset and first weekday the owner's Mac uses at `now`.
    public static func current(at now: Date, timeZone: TimeZone = .current, calendar: Calendar = .current) -> ExtensionLocalTime {
        ExtensionLocalTime(utcOffset: timeZone.secondsFromGMT(for: now), firstWeekday: min(7, max(1, calendar.firstWeekday)))
    }
}

extension ExtensionManifest {
    public var wantsLocalTime: Bool { declaredPermissions.contains(ExtensionLocalTime.permission) }
}
