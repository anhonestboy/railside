#if os(Linux)
import Foundation
import Glibc

// Linux counterparts of libproc, Mach, sysctl and IOKit: everything comes from /proc and /sys.
// Like the macOS code, it needs no root: other users' processes simply return less information.

enum ProcFS {
    static func text(_ path: String) -> String? {
        // /proc and /sys files report a size of 0: read until EOF instead of trusting stat.
        guard let handle = FileHandle(forReadingAtPath: path) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.readToEnd() else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func trimmed(_ path: String) -> String? {
        text(path)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func number(_ path: String) -> Double? { trimmed(path).flatMap(Double.init) }

    static func link(_ path: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 4096)
        let length = readlink(path, &buffer, buffer.count - 1)
        guard length > 0 else { return nil }
        return String(decoding: buffer.prefix(length).map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }

    static func entries(_ directory: String) -> [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: directory)) ?? []
    }

    static let clockTicks = UInt64(max(sysconf(Int32(_SC_CLK_TCK)), 1))
    static let pageSize = UInt64(max(sysconf(Int32(_SC_PAGESIZE)), 1))

    /// Boot time in Unix seconds (`btime` in /proc/stat): process start times are relative to it.
    static let bootTime: UInt64 = {
        guard let stat = text("/proc/stat") else { return 0 }
        for line in stat.split(separator: "\n") where line.hasPrefix("btime ") {
            return UInt64(line.dropFirst(6).trimmingCharacters(in: .whitespaces)) ?? 0
        }
        return 0
    }()

    /// `/proc/meminfo` in bytes.
    static func memInfo() -> [String: UInt64] {
        var values: [String: UInt64] = [:]
        for line in (text("/proc/meminfo") ?? "").split(separator: "\n") {
            let parts = line.split(whereSeparator: { $0 == ":" || $0 == " " })
            guard parts.count >= 2, let value = UInt64(parts[1]) else { continue }
            values[String(parts[0])] = parts.count >= 3 && parts[2] == "kB" ? value * 1024 : value
        }
        return values
    }

    struct ProcessStat {
        let name: String
        let ppid: pid_t
        let cpuTicks: UInt64
        let startSeconds: UInt64
    }

    /// `/proc/<pid>/stat`. The name is in parentheses and may itself contain spaces or parentheses.
    static func stat(_ pid: pid_t) -> ProcessStat? {
        guard let text = text("/proc/\(pid)/stat"),
              let open = text.firstIndex(of: "("), let close = text.lastIndex(of: ")") else { return nil }
        let name = String(text[text.index(after: open)..<close])
        let fields = text[text.index(after: close)...].split(separator: " ")
        // fields[0] is field 3 (state) of proc(5).
        guard fields.count > 19, let ppid = Int32(fields[1]),
              let utime = UInt64(fields[11]), let stime = UInt64(fields[12]), let start = UInt64(fields[19]) else { return nil }
        return ProcessStat(name: name, ppid: ppid, cpuTicks: utime + stime, startSeconds: bootTime + start / clockTicks)
    }

    static func uid(_ pid: pid_t) -> uid_t? {
        guard let status = text("/proc/\(pid)/status") else { return nil }
        for line in status.split(separator: "\n") where line.hasPrefix("Uid:") {
            return line.split(whereSeparator: { $0 == "\t" || $0 == " " }).dropFirst().first.flatMap { uid_t($0) }
        }
        return nil
    }

    /// Private memory (resident minus shared pages): the closest match to macOS' physical footprint.
    static func privateMemory(_ pid: pid_t) -> UInt64? {
        guard let fields = trimmed("/proc/\(pid)/statm")?.split(separator: " "), fields.count >= 3,
              let resident = UInt64(fields[1]), let shared = UInt64(fields[2]) else { return nil }
        return (resident > shared ? resident - shared : 0) * pageSize
    }

    // MARK: Listening sockets

    private final class ListenerCache: @unchecked Sendable {
        let lock = NSLock()
        var date = Date.distantPast
        var portByInode: [UInt64: UInt16] = [:]
    }
    private static let listeners = ListenerCache()

    /// Socket inode → port for every listening TCP socket (IPv4 and IPv6), refreshed at most twice a second.
    static func listeningInodes() -> [UInt64: UInt16] {
        listeners.lock.lock()
        defer { listeners.lock.unlock() }
        if Date().timeIntervalSince(listeners.date) < 0.5 { return listeners.portByInode }
        var result: [UInt64: UInt16] = [:]
        for file in ["/proc/net/tcp", "/proc/net/tcp6"] {
            for line in (text(file) ?? "").split(separator: "\n").dropFirst() {
                let f = line.split(separator: " ")
                // sl local_address rem_address st ... inode(9); state 0A is LISTEN.
                guard f.count > 9, f[3] == "0A", let colon = f[1].lastIndex(of: ":"),
                      let port = UInt16(f[1][f[1].index(after: colon)...], radix: 16), let inode = UInt64(f[9]) else { continue }
                result[inode] = port
            }
        }
        listeners.portByInode = result
        listeners.date = Date()
        return result
    }

    static func socketInodes(_ pid: pid_t) -> [UInt64] {
        entries("/proc/\(pid)/fd").compactMap { fd in
            guard let target = link("/proc/\(pid)/fd/\(fd)"), target.hasPrefix("socket:[") else { return nil }
            return UInt64(target.dropFirst(8).dropLast())
        }
    }

    // MARK: Machine

    static func cpuName() -> String? {
        // Apple Silicon under Asahi: "Apple MacBook Pro (14-inch, M1 Pro, 2021)" → "Apple M1 Pro".
        if let model = trimmed("/proc/device-tree/model"),
           let range = model.range(of: #"\bM\d+(?: Pro| Max| Ultra)?\b"#, options: .regularExpression) {
            return "Apple " + model[range]
        }
        let info = text("/proc/cpuinfo") ?? ""
        for line in info.split(separator: "\n") where line.hasPrefix("model name") || line.hasPrefix("Model") {
            if let value = line.split(separator: ":", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces), !value.isEmpty {
                return value
            }
        }
        var system = utsname()
        uname(&system)
        let machine = withUnsafeBytes(of: system.machine) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
        return "\(machine), \(ProcessInfo.processInfo.activeProcessorCount) cores"
    }

    /// Performance and efficiency core counts on big.LITTLE CPUs, from `cpu_capacity` (nil when uniform).
    static func coreClusters() -> (performance: Int, efficiency: Int)? {
        let capacities = entries("/sys/devices/system/cpu").filter { $0.hasPrefix("cpu") && Int($0.dropFirst(3)) != nil }
            .compactMap { number("/sys/devices/system/cpu/\($0)/cpu_capacity") }
        guard let top = capacities.max(), Set(capacities).count > 1 else { return nil }
        let performance = capacities.filter { $0 == top }.count
        return (performance, capacities.count - performance)
    }

    static func machineModel() -> String? {
        for path in ["/sys/devices/virtual/dmi/id/product_name", "/proc/device-tree/model"] {
            if let value = trimmed(path)?.trimmingCharacters(in: CharacterSet(charactersIn: "\0")), !value.isEmpty { return value }
        }
        return nil
    }

    /// Memory pressure from PSI (`/proc/pressure/memory`), or from available memory on older kernels.
    static func memoryPressure() -> MemoryPressure {
        if let psi = text("/proc/pressure/memory") {
            func avg10(_ kind: String) -> Double {
                guard let line = psi.split(separator: "\n").first(where: { $0.hasPrefix(kind) }),
                      let field = line.split(separator: " ").first(where: { $0.hasPrefix("avg10=") }) else { return 0 }
                return Double(field.dropFirst(6)) ?? 0
            }
            if avg10("full") >= 10 || avg10("some") >= 40 { return .critical }
            if avg10("some") >= 10 { return .warning }
            return .normal
        }
        let info = memInfo()
        guard let total = info["MemTotal"], total > 0, let available = info["MemAvailable"] else { return .normal }
        let fraction = Double(available) / Double(total)
        return fraction < 0.05 ? .critical : (fraction < 0.12 ? .warning : .normal)
    }

    // MARK: Sensors (hwmon)

    struct HwmonChip {
        let path: String
        let name: String
    }

    static func hwmonChips() -> [HwmonChip] {
        entries("/sys/class/hwmon").sorted().map { entry in
            let path = "/sys/class/hwmon/\(entry)"
            return HwmonChip(path: path, name: trimmed("\(path)/name") ?? entry)
        }
    }

    static func category(chip: String, label: String) -> SensorCategory {
        let chip = chip.lowercased(), label = label.lowercased()
        if ["coretemp", "k10temp", "zenpower", "cpu_thermal", "cpu-thermal"].contains(chip) || label.hasPrefix("package") || label.hasPrefix("tctl") || label.hasPrefix("tdie") {
            return .cpuDie
        }
        if chip.contains("nvme") || chip == "drivetemp" { return .storage }
        if ["amdgpu", "nouveau", "radeon", "i915", "xe"].contains(chip) || chip.contains("gpu") { return .gpu }
        if chip.hasPrefix("bat") || chip.contains("battery") { return .battery }
        if chip.contains("soc") || chip.hasPrefix("pch") { return .soc }
        return .other
    }

    static func temperatures() -> [TemperatureReading] {
        var readings: [TemperatureReading] = []
        for chip in hwmonChips() {
            for file in entries(chip.path) where file.hasPrefix("temp") && file.hasSuffix("_input") {
                let index = file.dropFirst(4).dropLast(6)
                guard let milli = number("\(chip.path)/\(file)"), milli > 0 else { continue }
                let label = trimmed("\(chip.path)/temp\(index)_label") ?? "temp\(index)"
                var category = category(chip: chip.name, label: label)
                if category == .other { category = SensorCategory.classify(label) } // "NAND Flash Temperature", "Battery Hotspot"
                let name = label.hasPrefix("temp") ? chip.name : label
                readings.append(TemperatureReading(name: name, celsius: milli / 1000, category: category))
            }
        }
        if readings.isEmpty {
            // ARM boards often expose only thermal zones.
            for zone in entries("/sys/class/thermal") where zone.hasPrefix("thermal_zone") {
                guard let milli = number("/sys/class/thermal/\(zone)/temp"), milli > 0 else { continue }
                let type = trimmed("/sys/class/thermal/\(zone)/type") ?? zone
                readings.append(TemperatureReading(name: type, celsius: milli / 1000, category: category(chip: type, label: "")))
            }
        }
        // Several chips can share a name (e.g. one per speaker amplifier): average them, as macOS does.
        let grouped = Dictionary(grouping: readings, by: \.name)
        return grouped.map { name, group in
            TemperatureReading(name: name, celsius: group.map(\.celsius).reduce(0, +) / Double(group.count),
                               category: group[0].category)
        }
        .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func fans() -> [FanReading] {
        var fans: [FanReading] = []
        for chip in hwmonChips() {
            for file in entries(chip.path).sorted() where file.hasPrefix("fan") && file.hasSuffix("_input") {
                let index = file.dropFirst(3).dropLast(6)
                guard let rpm = number("\(chip.path)/\(file)") else { continue }
                fans.append(FanReading(id: fans.count, rpm: rpm, minRPM: number("\(chip.path)/fan\(index)_min"),
                                       maxRPM: number("\(chip.path)/fan\(index)_max")))
            }
        }
        return fans
    }

    // MARK: Power supply

    static func batteryDirectory() -> String? {
        entries("/sys/class/power_supply").sorted()
            .map { "/sys/class/power_supply/\($0)" }
            .first { trimmed("\($0)/type") == "Battery" && trimmed("\($0)/scope") != "Device" }
    }

    static func battery() -> BatteryStats? {
        guard let dir = batteryDirectory(), let capacity = number("\(dir)/capacity") else { return nil }
        let status = trimmed("\(dir)/status") ?? ""
        let mainsOnline = entries("/sys/class/power_supply").contains { supply in
            let path = "/sys/class/power_supply/\(supply)"
            return trimmed("\(path)/type") == "Mains" && trimmed("\(path)/online") == "1"
        }
        let full = number("\(dir)/energy_full") ?? number("\(dir)/charge_full")
        let design = number("\(dir)/energy_full_design") ?? number("\(dir)/charge_full_design")
        var health: Int?
        if let full, let design, design > 0 { health = min(100, Int((full / design * 100).rounded())) }
        return BatteryStats(
            chargePercent: Int(capacity), isCharging: status == "Charging",
            isPluggedIn: mainsOnline || status == "Charging" || status == "Full",
            cycleCount: number("\(dir)/cycle_count").map { Int($0) }.flatMap { $0 > 0 ? $0 : nil },
            healthPercent: health,
            temperature: number("\(dir)/temp").map { $0 / 10 }
        )
    }

    /// Whole-system power draw in watts. Asahi's SMC driver exposes "Total System Power" (macOS' PSTR key);
    /// elsewhere the battery discharge rate is the best estimate. hwmon and power_supply use µW,
    /// and drivers may report discharge as a negative value.
    static func systemPower() -> Double? {
        for chip in hwmonChips() {
            for file in entries(chip.path) where file.hasPrefix("power") && file.hasSuffix("_label") {
                guard trimmed("\(chip.path)/\(file)")?.lowercased() == "total system power",
                      let micro = number("\(chip.path)/\(file.dropLast(6))_input") else { continue }
                let watts = abs(micro) / 1_000_000
                if watts > 0, watts < 1000 { return watts }
            }
        }
        guard let dir = batteryDirectory(), trimmed("\(dir)/status") == "Discharging" else { return nil }
        if let micro = number("\(dir)/power_now"), micro != 0 { return abs(micro) / 1_000_000 }
        if let current = number("\(dir)/current_now"), let voltage = number("\(dir)/voltage_now"), current != 0 {
            return abs(current) * abs(voltage) / 1e12
        }
        return nil
    }

    static func disk() -> DiskStats? {
        var info = statvfs()
        guard statvfs("/", &info) == 0 else { return nil }
        let block = UInt64(info.f_frsize)
        return DiskStats(total: UInt64(info.f_blocks) * block, available: UInt64(info.f_bavail) * block)
    }

    // MARK: Trash

    /// Moves an item to the freedesktop.org Trash ($XDG_DATA_HOME/Trash). Throws when it can't.
    static func trash(_ url: URL) throws {
        let env = ProcessInfo.processInfo.environment
        let dataHome = env["XDG_DATA_HOME"].flatMap { $0.isEmpty ? nil : $0 } ?? NSHomeDirectory() + "/.local/share"
        let trash = URL(fileURLWithPath: dataHome).appendingPathComponent("Trash")
        let fm = FileManager.default
        try fm.createDirectory(at: trash.appendingPathComponent("files"), withIntermediateDirectories: true)
        try fm.createDirectory(at: trash.appendingPathComponent("info"), withIntermediateDirectories: true)
        var name = url.lastPathComponent
        var counter = 1
        while fm.fileExists(atPath: trash.appendingPathComponent("files/\(name)").path)
                || fm.fileExists(atPath: trash.appendingPathComponent("info/\(name).trashinfo").path) {
            counter += 1
            name = "\(url.lastPathComponent).\(counter)"
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let path = url.standardizedFileURL.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? url.path
        let info = "[Trash Info]\nPath=\(path)\nDeletionDate=\(formatter.string(from: Date()))\n"
        try info.write(to: trash.appendingPathComponent("info/\(name).trashinfo"), atomically: true, encoding: .utf8)
        try fm.moveItem(at: url, to: trash.appendingPathComponent("files/\(name)"))
    }

    // MARK: Opening files safely

    static let runnableExtensions: Set<String> = [
        "app", "command", "tool", "sh", "bash", "zsh", "fish", "csh", "ksh", "py", "rb", "pl", "php", "js", "mjs",
        "jar", "desktop", "appimage", "run", "bin", "deb", "rpm", "snap", "flatpak", "pkg", "mpkg", "dmg", "exe",
        "msi", "bat", "scpt", "scptd", "applescript", "workflow", "action", "terminal", "service", "bundle", "plugin",
    ]
    static let documentExtensions: Set<String> = [
        "txt", "text", "log", "md", "markdown", "json", "csv", "tsv", "xml", "yaml", "yml", "toml", "ini", "conf",
        "html", "htm", "rtf", "pdf", "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "tif", "tiff", "bmp",
        "mp3", "m4a", "aac", "wav", "flac", "ogg", "opus", "mp4", "m4v", "mov", "mkv", "webm", "avi",
    ]
}
#endif
