#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation

/// Thin, allocation-conscious wrappers over libproc / sysctl.
/// Everything here works without root for processes owned by the current user;
/// for other users' processes most calls fail gracefully and return nil.
enum LibProc {
    struct BSDInfo {
        let pid: pid_t
        let ppid: pid_t
        let uid: uid_t
        let name: String
        let startSeconds: UInt64
    }

#if !os(Linux)
    static func allPIDs() -> [pid_t] {
        let estimate = proc_listallpids(nil, 0)
        guard estimate > 0 else { return [] }
        var pids = [pid_t](repeating: 0, count: Int(estimate) + 128)
        let count = pids.withUnsafeMutableBufferPointer { buffer in
            proc_listallpids(buffer.baseAddress, Int32(buffer.count * MemoryLayout<pid_t>.size))
        }
        guard count > 0 else { return [] }
        return pids.prefix(Int(count)).filter { $0 > 0 }
    }
#else
    // Linux: /proc/<pid> directories.
    static func allPIDs() -> [pid_t] { ProcFS.entries("/proc").compactMap { pid_t($0) }.filter { $0 > 0 } }
#endif

#if !os(Linux)
    static func bsdInfo(_ pid: pid_t) -> BSDInfo? {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size {
            var name = decodeCTuple(info.pbi_name)
            if name.isEmpty { name = decodeCTuple(info.pbi_comm) }
            return BSDInfo(pid: pid, ppid: pid_t(info.pbi_ppid), uid: info.pbi_uid,
                           name: name, startSeconds: info.pbi_start_tvsec)
        }
        var short = proc_bsdshortinfo()
        let shortSize = Int32(MemoryLayout<proc_bsdshortinfo>.size)
        if proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &short, shortSize) == shortSize {
            return BSDInfo(pid: pid, ppid: pid_t(short.pbsi_ppid), uid: short.pbsi_uid,
                           name: decodeCTuple(short.pbsi_comm), startSeconds: 0)
        }
        return nil
    }
#else
    static func bsdInfo(_ pid: pid_t) -> BSDInfo? {
        guard let stat = ProcFS.stat(pid) else { return nil }
        return BSDInfo(pid: pid, ppid: stat.ppid, uid: ProcFS.uid(pid) ?? uid_t.max, name: stat.name, startSeconds: stat.startSeconds)
    }
#endif

#if !os(Linux)
    static func executablePath(_ pid: pid_t) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096) // PROC_PIDPATHINFO_MAXSIZE
        let length = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        return length > 0 ? decodeCString(buffer) : nil
    }
#else
    static func executablePath(_ pid: pid_t) -> String? {
        ProcFS.link("/proc/\(pid)/exe").map { $0.hasSuffix(" (deleted)") ? String($0.dropLast(10)) : $0 }
    }
#endif

    /// Physical footprint (what Activity Monitor calls "Memory") and total CPU time in mach ticks.
#if !os(Linux)
    static func usage(_ pid: pid_t) -> (footprint: UInt64, cpuTicks: UInt64)? {
        var info = rusage_info_v4()
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
            }
        }
        guard result == 0 else { return nil }
        return (info.ri_phys_footprint, info.ri_user_time &+ info.ri_system_time)
    }
#else
    static func usage(_ pid: pid_t) -> (footprint: UInt64, cpuTicks: UInt64)? {
        guard let stat = ProcFS.stat(pid), let memory = ProcFS.privateMemory(pid) else { return nil }
        return (memory, stat.cpuTicks)
    }
#endif

    /// Full argv of a process via `KERN_PROCARGS2`.
#if !os(Linux)
    static func arguments(_ pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0 else { return nil }
        return ProcArgsParser.parse(buffer.prefix(size))
    }
#else
    static func arguments(_ pid: pid_t) -> [String]? {
        guard let text = ProcFS.text("/proc/\(pid)/cmdline"), !text.isEmpty else { return nil }
        // npm & co. rewrite argv via process.title: then it's one space-separated string, as on macOS.
        var parts = text.split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
        while parts.last == "" { parts.removeLast() }
        return parts.isEmpty ? nil : parts
    }
#endif

#if !os(Linux)
    static func currentDirectory(_ pid: pid_t) -> String? {
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        let path = decodeCTuple(info.pvi_cdir.vip_path)
        return path.isEmpty ? nil : path
    }
#else
    static func currentDirectory(_ pid: pid_t) -> String? { ProcFS.link("/proc/\(pid)/cwd") }
#endif

    /// TCP ports the process is listening on (no `lsof` needed).
#if !os(Linux)
    static func listeningTCPPorts(_ pid: pid_t) -> [UInt16] {
        let bytes = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard bytes > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(bytes) / stride + 8)
        let used = fds.withUnsafeMutableBytes { raw in
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, raw.baseAddress, Int32(raw.count))
        }
        guard used > 0 else { return [] }

        var ports = Set<UInt16>()
        let socketSize = Int32(MemoryLayout<socket_fdinfo>.size)
        for fd in fds.prefix(Int(used) / stride) where fd.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            var socket = socket_fdinfo()
            guard proc_pidfdinfo(pid, fd.proc_fd, PROC_PIDFDSOCKETINFO, &socket, socketSize) == socketSize else { continue }
            guard Int(socket.psi.soi_kind) == Int(SOCKINFO_TCP) else { continue }
            let tcp = socket.psi.soi_proto.pri_tcp
            guard tcp.tcpsi_state == TSI_S_LISTEN else { continue }
            let port = UInt16(bigEndian: UInt16(truncatingIfNeeded: tcp.tcpsi_ini.insi_lport))
            if port > 0 { ports.insert(port) }
        }
        return ports.sorted()
    }
#else
    static func listeningTCPPorts(_ pid: pid_t) -> [UInt16] {
        let listening = ProcFS.listeningInodes()
        guard !listening.isEmpty else { return [] }
        return Set(ProcFS.socketInodes(pid).compactMap { listening[$0] }).sorted()
    }
#endif
}

/// Parses the `KERN_PROCARGS2` layout: `argc (int32) | exec_path\0 | \0 padding | argv[0]\0 ... argv[argc-1]\0 | env...`
enum ProcArgsParser {
    static func parse<C: Collection>(_ bytes: C) -> [String]? where C.Element == UInt8 {
        let data = Array(bytes)
        guard data.count > 4 else { return nil }
        let argc = Int(Int32(littleEndian: data.withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }))
        guard argc > 0, argc < 4096 else { return nil }

        var index = 4
        // Skip exec path.
        while index < data.count, data[index] != 0 { index += 1 }
        // Skip NUL padding.
        while index < data.count, data[index] == 0 { index += 1 }

        var arguments: [String] = []
        arguments.reserveCapacity(argc)
        var start = index
        while index < data.count, arguments.count < argc {
            if data[index] == 0 {
                arguments.append(String(decoding: data[start..<index], as: UTF8.self))
                start = index + 1
            }
            index += 1
        }
        return arguments.isEmpty ? nil : arguments
    }
}
