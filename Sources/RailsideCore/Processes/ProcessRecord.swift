#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

public struct ProcessRecord: Sendable, Hashable, Identifiable, Codable {
    public var id: pid_t { pid }
    public let pid: pid_t
    public let ppid: pid_t
    public let uid: uid_t
    public let name: String
    public let path: String?
    /// Unix seconds; 0 when unknown.
    public let startSeconds: UInt64
    /// Physical footprint in bytes (0 when not readable, e.g. other users' processes).
    public let memory: UInt64
    /// Percent of one core (can exceed 100, like Activity Monitor).
    public let cpuPercent: Double
    public let isOwnedByCurrentUser: Bool

    public init(pid: pid_t, ppid: pid_t, uid: uid_t, name: String, path: String?,
                startSeconds: UInt64, memory: UInt64, cpuPercent: Double, isOwnedByCurrentUser: Bool) {
        self.pid = pid
        self.ppid = ppid
        self.uid = uid
        self.name = name
        self.path = path
        self.startSeconds = startSeconds
        self.memory = memory
        self.cpuPercent = cpuPercent
        self.isOwnedByCurrentUser = isOwnedByCurrentUser
    }

    public var startDate: Date? {
        startSeconds > 0 ? Date(timeIntervalSince1970: TimeInterval(startSeconds)) : nil
    }
}

/// Samples the whole process table and derives per-process CPU% from the previous sample.
struct ProcessSampler {
    private struct Key: Hashable { let pid: pid_t; let start: UInt64 }

    private var previousCPU: [Key: UInt64] = [:]
    private var previousUptime: UInt64 = 0
    private var pathCache: [Key: String] = [:]
    private let numer: UInt64
    private let denom: UInt64
    private let currentUID = getuid()

#if !os(Linux)
    init() {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        numer = UInt64(max(timebase.numer, 1))
        denom = UInt64(max(timebase.denom, 1))
    }
#else
    // Linux: CPU time comes in clock ticks (usually 100 per second).
    // Divide first: ticks × 10⁹ would wrap after ~5.8 CPU-years.
    init() { self.numer = 1_000_000_000 / max(ProcFS.clockTicks, 1); self.denom = 1 }
#endif

    mutating func sample() -> [ProcessRecord] {
        let now = DispatchTime.now().uptimeNanoseconds
        let elapsed = previousUptime == 0 ? 0 : now &- previousUptime
        var nextCPU: [Key: UInt64] = [:]
        var nextPaths: [Key: String] = [:]
        var records: [ProcessRecord] = []

        for pid in LibProc.allPIDs() {
            guard let info = LibProc.bsdInfo(pid) else { continue }
            let key = Key(pid: pid, start: info.startSeconds)

            let path = pathCache[key] ?? LibProc.executablePath(pid)
            if let path { nextPaths[key] = path }

            var memory: UInt64 = 0
            var cpuPercent = 0.0
            if let usage = LibProc.usage(pid) {
                memory = usage.footprint
                let cpuNanos = usage.cpuTicks &* numer / denom
                nextCPU[key] = cpuNanos
                if elapsed > 0, let previous = previousCPU[key], cpuNanos >= previous {
                    cpuPercent = Double(cpuNanos - previous) / Double(elapsed) * 100
                }
            }

            records.append(ProcessRecord(
                pid: pid, ppid: info.ppid, uid: info.uid, name: info.name, path: path,
                startSeconds: info.startSeconds, memory: memory, cpuPercent: cpuPercent,
                isOwnedByCurrentUser: info.uid == currentUID
            ))
        }

        previousCPU = nextCPU
        pathCache = nextPaths
        previousUptime = now
        return records
    }
}
