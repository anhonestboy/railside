import Foundation

/// A set of processes that belong to the same app bundle (Chrome + its 40 helpers)
/// or share the same executable name (all `node` processes).
public struct AppGroup: Sendable, Identifiable, Hashable {
    public let id: String
    public let name: String
    /// Outermost `.app` bundle path, when the processes live inside one.
    public let bundlePath: String?
    public let processes: [ProcessRecord]
    public let memory: UInt64
    public let cpuPercent: Double

    public var processCount: Int { processes.count }
}

public enum AppGrouper {
    public static func group(_ processes: [ProcessRecord], limit: Int = 80) -> [AppGroup] {
        var buckets: [String: (name: String, bundle: String?, procs: [ProcessRecord])] = [:]
        for process in processes where process.memory > 0 || process.cpuPercent > 0 {
            let bundle = process.path.flatMap(outermostBundle(in:))
            let key = bundle ?? "proc:" + process.name
            let name = bundle.map { (($0 as NSString).lastPathComponent as NSString).deletingPathExtension }
                ?? readableName(process)
            buckets[key, default: (name, bundle, [])].procs.append(process)
        }
        return buckets.map { key, value in
            let sorted = value.procs.sorted { $0.memory > $1.memory }
            return AppGroup(
                id: key, name: value.name, bundlePath: value.bundle, processes: sorted,
                memory: sorted.reduce(0) { $0 + $1.memory },
                cpuPercent: sorted.reduce(0) { $0 + $1.cpuPercent }
            )
        }
        .sorted { $0.memory > $1.memory }
        .prefix(limit)
        .map { $0 }
    }

    /// Versioned binaries ("~/.local/share/claude/versions/2.1.329") are named after their tool folder.
    static func readableName(_ process: ProcessRecord) -> String {
        // Safari and every WKWebView spawn com.apple.WebKit.{WebContent,Networking,GPU} XPC services.
        if process.name.hasPrefix("com.apple.WebKit") { return "WebKit" }
        let looksLikeVersion = process.name.first?.isNumber == true && process.name.contains(".")
        guard looksLikeVersion, let path = process.path else { return process.name }
        let components = path.split(separator: "/").map(String.init)
        if let index = components.lastIndex(where: { $0 == "versions" }), index > 0 { return components[index - 1] }
        return components.dropLast().last ?? process.name
    }

    /// "/Applications/Google Chrome.app/Contents/Frameworks/.../Helper.app/Contents/MacOS/Helper"
    /// -> "/Applications/Google Chrome.app"
    public static func outermostBundle(in path: String) -> String? {
        guard let range = path.range(of: ".app/") else {
            return path.hasSuffix(".app") ? path : nil
        }
        return String(path[..<range.lowerBound]) + ".app"
    }
}
