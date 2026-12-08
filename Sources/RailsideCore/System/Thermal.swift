import CRailsidePrivate
import Foundation

public enum SensorCategory: String, Sendable, Codable, CaseIterable {
    case cpuPerformance, cpuEfficiency, cpuDie, gpu, soc, storage, battery, other

    public var label: String {
        switch self {
        case .cpuPerformance: "CPU P-core"
        case .cpuEfficiency: "CPU E-core"
        case .cpuDie: "CPU die"
        case .gpu: "GPU"
        case .soc: "SoC"
        case .storage: "SSD"
        case .battery: L("Battery")
        case .other: L("Other")
        }
    }

    static func classify(_ name: String) -> SensorCategory {
        let n = name.lowercased()
        if n.contains("pacc") { return .cpuPerformance }
        if n.contains("eacc") { return .cpuEfficiency }
        if n.contains("tdie") { return .cpuDie }
        if n.contains("gpu") { return .gpu }
        if n.contains("nand") { return .storage }
        if n.contains("battery") || n.contains("gas gauge") { return .battery }
        if n.contains("soc") || n.contains("pmgr") || n.contains("ane") || n.contains("isp") { return .soc }
        return .other
    }
}

public struct TemperatureReading: Sendable, Hashable, Codable, Identifiable {
    public var id: String { name }
    public let name: String
    public let celsius: Double
    public let category: SensorCategory
}

public struct ThermalSummary: Sendable, Hashable, Codable {
    public let cpu: Double?
    public let cpuMax: Double?
    public let gpu: Double?
    public let soc: Double?
    public let storage: Double?
    public let battery: Double?

    public static let empty = ThermalSummary(cpu: nil, cpuMax: nil, gpu: nil, soc: nil, storage: nil, battery: nil)

    public func value(for category: SensorCategory) -> Double? {
        switch category {
        case .cpuPerformance, .cpuEfficiency, .cpuDie: cpu
        case .gpu: gpu
        case .soc: soc
        case .storage: storage
        case .battery: battery
        case .other: nil
        }
    }
}

/// `ProcessInfo.ThermalState`, mirrored so it can be Codable/Sendable and localized.
public enum ThermalLevel: Int, Sendable, Codable {
    case nominal, fair, serious, critical

#if !os(Linux)
    static var current: ThermalLevel {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: .nominal
        case .fair: .fair
        case .serious: .serious
        case .critical: .critical
        @unknown default: .nominal
        }
    }
#else
    // Linux has no system-wide thermal state: Health relies on the temperature sensors instead.
    static var current: ThermalLevel { .nominal }
#endif

    public var label: String {
        switch self {
        case .nominal: L("Nominal")
        case .fair: L("Fair")
        case .serious: L("Serious")
        case .critical: L("Critical")
        }
    }
}

enum ThermalSensorReader {
#if !os(Linux)
    static func read() -> [TemperatureReading] {
        var buffer = [SNTemperatureReading](repeating: SNTemperatureReading(), count: 160)
        let count = Int(sn_read_hid_temperatures(&buffer, Int32(buffer.count)))
        guard count > 0 else { return [] }

        // Several services can share a product name: average duplicates.
        var grouped: [String: [Double]] = [:]
        for reading in buffer.prefix(count) {
            let name = decodeCTuple(reading.name)
            guard !name.isEmpty, !name.lowercased().contains("tcal") else { continue }
            grouped[name, default: []].append(reading.celsius)
        }
        return grouped.map { name, values in
            TemperatureReading(name: name, celsius: values.reduce(0, +) / Double(values.count),
                               category: SensorCategory.classify(name))
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
#else
    // Linux: hwmon sensors (thermal zones as a fallback).
    static func read() -> [TemperatureReading] { ProcFS.temperatures() }
#endif

    static func summarize(_ readings: [TemperatureReading]) -> ThermalSummary {
        func values(_ categories: Set<SensorCategory>) -> [Double] {
            readings.filter { categories.contains($0.category) }.map(\.celsius)
        }
        func average(_ v: [Double]) -> Double? { v.isEmpty ? nil : v.reduce(0, +) / Double(v.count) }

        var cpu = values([.cpuPerformance, .cpuEfficiency])
        if cpu.isEmpty { cpu = values([.cpuDie]) }
        return ThermalSummary(
            cpu: average(cpu),
            cpuMax: cpu.max(),
            gpu: average(values([.gpu])),
            soc: average(values([.soc])),
            storage: average(values([.storage])),
            battery: average(values([.battery]))
        )
    }
}
