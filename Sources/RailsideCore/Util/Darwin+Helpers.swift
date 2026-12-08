#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

/// Decodes a fixed-size C char array imported as a Swift tuple (e.g. `pbi_name`).
func decodeCTuple<T>(_ tuple: T) -> String {
    withUnsafeBytes(of: tuple) { raw in
        String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
}

/// Decodes a NUL-terminated `[CChar]` buffer.
func decodeCString(_ chars: [CChar]) -> String {
    String(decoding: chars.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
}

enum Sysctl {
#if !os(Linux)
    static func value<T>(_ name: String, as type: T.Type = T.self) -> T? {
        var size = MemoryLayout<T>.size
        let buffer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<T>.alignment)
        defer { buffer.deallocate() }
        guard sysctlbyname(name, buffer, &size, nil, 0) == 0 else { return nil }
        return buffer.load(as: T.self)
    }
#else
    // Linux: the few keys Railside reads, from /proc and /sys.
    static func value<T>(_ name: String, as type: T.Type = T.self) -> T? {
        switch name {
        case "hw.memsize": return ProcFS.memInfo()["MemTotal"] as? T
        case "hw.perflevel0.physicalcpu": return ProcFS.coreClusters().map { Int32($0.performance) } as? T
        case "hw.perflevel1.physicalcpu": return ProcFS.coreClusters().map { Int32($0.efficiency) } as? T
        default: return nil
        }
    }
#endif

#if !os(Linux)
    static func text(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        return decodeCString(buffer)
    }
#else
    static func text(_ name: String) -> String? {
        switch name {
        case "machdep.cpu.brand_string": return ProcFS.cpuName()
        case "hw.model": return ProcFS.machineModel()
        default: return nil
        }
    }
#endif
}
