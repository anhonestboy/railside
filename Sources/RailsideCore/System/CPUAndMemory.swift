#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

// MARK: - Models

public struct CPUUsage: Sendable, Hashable, Codable {
    /// 0...1 over all cores.
    public let total: Double
    public let user: Double
    public let system: Double
    public static let zero = CPUUsage(total: 0, user: 0, system: 0)
}

public struct MemoryStats: Sendable, Hashable, Codable {
    public let total: UInt64
    /// "App memory": anonymous pages minus purgeable.
    public let app: UInt64
    public let wired: UInt64
    public let compressed: UInt64
    /// File-backed + purgeable, reclaimable.
    public let cached: UInt64

    /// What Activity Monitor calls "Memory Used".
    public var used: UInt64 { app + wired + compressed }
    public var free: UInt64 { total > used + cached ? total - used - cached : 0 }
    public var usedFraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

public struct SwapStats: Sendable, Hashable, Codable {
    public let total: UInt64
    public let used: UInt64
}

public enum MemoryPressure: Int, Sendable, Codable {
    case normal = 1, warning = 2, critical = 4

    public var label: String {
        switch self {
        case .normal: L("normal")
        case .warning: L("elevated")
        case .critical: L("critical")
        }
    }
}

// MARK: - Samplers

struct CPUSampler {
#if !os(Linux)
    private let host = mach_host_self()
#endif
    private var previous: (user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)?

#if !os(Linux)
    mutating func sample() -> CPUUsage {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics(host, HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return .zero }

        let ticks = (user: info.cpu_ticks.0, system: info.cpu_ticks.1, idle: info.cpu_ticks.2, nice: info.cpu_ticks.3)
        defer { previous = ticks }
        guard let previous else { return .zero }

        let user = Double((ticks.user &- previous.user) &+ (ticks.nice &- previous.nice))
        let system = Double(ticks.system &- previous.system)
        let idle = Double(ticks.idle &- previous.idle)
        let total = user + system + idle
        guard total > 0 else { return .zero }
        return CPUUsage(total: (user + system) / total, user: user / total, system: system / total)
    }
#else
    // Linux: the aggregate "cpu" line of /proc/stat (user nice system idle iowait irq softirq steal).
    mutating func sample() -> CPUUsage {
        guard let line = ProcFS.text("/proc/stat")?.split(separator: "\n").first, line.hasPrefix("cpu ") else { return .zero }
        let v = line.split(separator: " ").dropFirst().compactMap { UInt64($0) }
        guard v.count >= 4 else { return .zero }
        func at(_ i: Int) -> UInt64 { i < v.count ? v[i] : 0 }
        let ticks = (user: UInt32(truncatingIfNeeded: at(0)), system: UInt32(truncatingIfNeeded: at(2) + at(5) + at(6) + at(7)),
                     idle: UInt32(truncatingIfNeeded: at(3) + at(4)), nice: UInt32(truncatingIfNeeded: at(1)))
        defer { previous = ticks }
        guard let previous else { return .zero }

        let user = Double((ticks.user &- previous.user) &+ (ticks.nice &- previous.nice))
        let system = Double(ticks.system &- previous.system)
        let idle = Double(ticks.idle &- previous.idle)
        let total = user + system + idle
        guard total > 0 else { return .zero }
        return CPUUsage(total: (user + system) / total, user: user / total, system: system / total)
    }
#endif
}

struct MemoryReader {
#if !os(Linux)
    private let host = mach_host_self()
#endif
    private let pageSize: UInt64
    private let totalMemory: UInt64

#if !os(Linux)
    init() {
        var size: vm_size_t = 0
        host_page_size(host, &size)
        pageSize = UInt64(size == 0 ? 16_384 : size)
        totalMemory = Sysctl.value("hw.memsize", as: UInt64.self) ?? 0
    }
#else
    init() { self.pageSize = ProcFS.pageSize; self.totalMemory = ProcFS.memInfo()["MemTotal"] ?? 0 }
#endif

#if !os(Linux)
    func memory() -> MemoryStats {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &stats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else {
            return MemoryStats(total: totalMemory, app: 0, wired: 0, compressed: 0, cached: 0)
        }
        let anonymous = UInt64(stats.internal_page_count)
        let purgeable = UInt64(stats.purgeable_count)
        let external = UInt64(stats.external_page_count)
        return MemoryStats(
            total: totalMemory,
            app: (anonymous > purgeable ? anonymous - purgeable : 0) * pageSize,
            wired: UInt64(stats.wire_count) * pageSize,
            compressed: UInt64(stats.compressor_page_count) * pageSize,
            cached: (external + purgeable) * pageSize
        )
    }
#else
    // Linux: /proc/meminfo mapped onto Activity Monitor's categories.
    func memory() -> MemoryStats {
        let m = ProcFS.memInfo()
        func v(_ key: String) -> UInt64 { m[key] ?? 0 }
        let shmem = v("Shmem")
        let fileCache = v("Cached") + v("Buffers") + v("SReclaimable")
        return MemoryStats(
            total: totalMemory,
            app: v("AnonPages") + shmem,                                              // process memory, tmpfs
            // Unevictable often holds locked shmem, already counted in `app`.
            wired: (v("Unevictable") > shmem ? v("Unevictable") - shmem : 0) + v("KernelStack") + v("PageTables") + v("SUnreclaim"),
            compressed: v("Zswap"),                                                  // zswap pool, when enabled
            cached: fileCache > shmem ? fileCache - shmem : 0
        )
    }
#endif

#if !os(Linux)
    func swap() -> SwapStats {
        guard let usage = Sysctl.value("vm.swapusage", as: xsw_usage.self) else { return SwapStats(total: 0, used: 0) }
        return SwapStats(total: usage.xsu_total, used: usage.xsu_used)
    }
#else
    func swap() -> SwapStats {
        let m = ProcFS.memInfo()
        let total = m["SwapTotal"] ?? 0, free = m["SwapFree"] ?? 0
        return SwapStats(total: total, used: total > free ? total - free : 0)
    }
#endif

    func pressure() -> MemoryPressure {
        #if os(Linux)
        return ProcFS.memoryPressure()
        #else
        let level = Sysctl.value("kern.memorystatus_vm_pressure_level", as: Int32.self) ?? 1
        return MemoryPressure(rawValue: Int(level)) ?? .normal
        #endif
    }
}
