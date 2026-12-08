import CRailsidePrivate
import Foundation

public struct FanReading: Sendable, Hashable, Codable, Identifiable {
    public let id: Int
    public let rpm: Double
    public let minRPM: Double?
    public let maxRPM: Double?

    /// 0...1 between min and max, when the SMC exposes them.
    public var fraction: Double {
        guard let maxRPM, maxRPM > 0 else { return 0 }
        let minRPM = self.minRPM ?? 0
        return Swift.max(0, Swift.min(1, (rpm - minRPM) / Swift.max(maxRPM - minRPM, 1)))
    }
}

/// System Management Controller: fans, total power and (on Intel) CPU temperature.
enum SMCReader {
#if !os(Linux)
    static func value(_ key: String) -> Double? {
        var result = 0.0
        return key.withCString { sn_smc_read($0, &result) } == 0 ? result : nil
    }
#else
    // Linux has no SMC: fans and power are read from hwmon and power_supply below.
    static func value(_ key: String) -> Double? { nil }
#endif

    static func fans() -> [FanReading] {
        #if os(Linux)
        return ProcFS.fans()
        #else
        guard let count = value("FNum"), count > 0 else { return [] }
        return (0..<min(Int(count), 8)).compactMap { index in
            guard let rpm = value("F\(index)Ac") else { return nil }
            return FanReading(id: index, rpm: max(0, rpm), minRPM: value("F\(index)Mn"), maxRPM: value("F\(index)Mx"))
        }
        #endif
    }

    /// Whole-system power draw in watts (Apple Silicon: "PSTR").
    static func systemPower() -> Double? {
        #if os(Linux)
        return ProcFS.systemPower()
        #else
        guard let watts = value("PSTR"), watts > 0, watts < 1000 else { return nil }
        return watts
        #endif
    }

    /// Intel Macs have no HID temperature sensors: fall back to the classic SMC keys.
    static func intelCPUTemperatures() -> [TemperatureReading] {
        ["TC0P": "CPU proximity", "TC0D": "CPU die", "TC0E": "CPU die (E)", "TC0F": "CPU die (F)"]
            .compactMap { key, name in
                guard let celsius = value(key), celsius > 5, celsius < 130 else { return nil }
                return TemperatureReading(name: "SMC \(name)", celsius: celsius, category: .cpuDie)
            }
    }
}
