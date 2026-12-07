import Foundation

/// Human readable formatting shared by the app and the CLI.
public enum Format {
    private static let gib = 1_073_741_824.0
    private static let mib = 1_048_576.0

    /// "1,8 GB", "640 MB" (binary units, like Activity Monitor).
    public static func bytes(_ value: UInt64, fractionDigits: Int = 1) -> String {
        let gb = Double(value) / gib
        if gb >= 1 {
            return gb.formatted(.number.precision(.fractionLength(gb >= 100 ? 0 : fractionDigits))) + " GB"
        }
        if Double(value) >= mib {
            return (Double(value) / mib).formatted(.number.precision(.fractionLength(0))) + " MB"
        }
        if value >= 1024 { return (Double(value) / 1024).formatted(.number.precision(.fractionLength(0))) + " KB" }
        return "\(value) B"
    }

    /// Compact form for tight spaces: "7,8G", "640M".
    public static func bytesCompact(_ value: UInt64) -> String {
        let gb = Double(value) / gib
        if gb >= 1 {
            return gb.formatted(.number.precision(.fractionLength(gb >= 10 ? 0 : 1))) + "G"
        }
        return (Double(value) / mib).formatted(.number.precision(.fractionLength(0))) + "M"
    }

    /// Fraction (0...1) to "34%".
    public static func percent(_ fraction: Double) -> String {
        "\(Int((fraction * 100).rounded()))%"
    }

    /// Process CPU percent (can exceed 100 on multi-core) to "12%" / "<1%".
    public static func cpu(_ percent: Double) -> String {
        if percent > 0 && percent < 1 { return "<1%" }
        return "\(Int(percent.rounded()))%"
    }

    public static func temperature(_ celsius: Double) -> String {
        "\(Int(celsius.rounded()))°"
    }

    /// "45 s", "12 min", "2 h 14 min", "1 d 3 h".
    public static func duration(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        if s < 60 { return "\(s) s" }
        let m = s / 60
        if m < 60 { return "\(m) min" }
        let h = m / 60
        if h < 24 { return m % 60 == 0 ? "\(h) h" : "\(h) h \(m % 60) min" }
        let d = h / 24
        let day = L("d") // "day" unit abbreviation ("g" in Italian)
        return h % 24 == 0 ? "\(d) \(day)" : "\(d) \(day) \(h % 24) h"
    }

    /// Very short age for a rail label: "now", "12m", "5h", "3d".
    public static func compactAge(_ seconds: TimeInterval) -> String {
        let m = max(0, Int(seconds)) / 60
        if m < 1 { return L("now") }
        if m < 60 { return "\(m)m" }
        let h = m / 60
        if h < 48 { return "\(h)h" }
        return "\(h / 24)\(L("d"))"
    }

    /// "/Users/me/Dev/app" -> "~/Dev/app".
    public static func abbreviatingHome(_ path: String) -> String {
        let home = NSHomeDirectory()
        if path == home { return "~" }
        if path.hasPrefix(home + "/") { return "~" + path.dropFirst(home.count) }
        return path
    }
}
