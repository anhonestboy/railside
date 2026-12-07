import Foundation

/// Seasonal easter egg: a string of big, old-fashioned colored bulbs around the notch,
/// from December 1 to January 7. Can be turned off in Settings → Side rail.
public enum HolidaySeason {
    public static func isActive(on date: Date = Date(), calendar: Calendar = .current) -> Bool {
        if ProcessInfo.processInfo.environment["RAILSIDE_HOLIDAY"] != nil { return true } // dev: force it
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        return month == 12 || (month == 1 && day <= 7)
    }
}
