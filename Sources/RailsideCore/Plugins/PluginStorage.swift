#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
import Foundation

/// Reading and writing the Plugins folder.
public enum PluginStorage {
    /// ~/Library/Application Support/Railside/Plugins (override with RAILSIDE_PLUGINS_DIR).
    public static var root: URL {
        if let custom = ProcessInfo.processInfo.environment["RAILSIDE_PLUGINS_DIR"], !custom.isEmpty {
            return URL(fileURLWithPath: (custom as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Railside/Plugins", isDirectory: true)
    }

    /// Lowercase letters, digits, `-` and `_`: the id doubles as a folder name and a module id.
    public static func isValidID(_ id: String) -> Bool {
        !id.isEmpty && id.count <= 64 && id.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber || $0 == "-" || $0 == "_") }
    }

    // MARK: JSON

    public static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()
            if let seconds = try? container.decode(Double.self) { return Date(timeIntervalSince1970: seconds) }
            let text = try container.decode(String.self)
            if let date = parseDate(text) { return date }
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Not an ISO 8601 date: \(text)")
        }
        return decoder
    }

    public static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .custom { date, encoder in
            var container = encoder.singleValueContainer()
            try container.encode(formatDate(date))
        }
        return encoder
    }

    /// ISO 8601 with or without fractional seconds, `Z` or an offset.
    public static func parseDate(_ text: String) -> Date? {
        let plain = ISO8601DateFormatter()
        if let date = plain.date(from: text) { return date }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text)
    }

    /// Local time with offset, e.g. 2026-12-14T03:30:00+01:00.
    public static func formatDate(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return formatter.string(from: date)
    }

    // MARK: Loading

    /// Every plugin folder, sorted by id. Unreadable files become errors on the plugin, never throws.
    public static func loadAll(root: URL = root) -> [Plugin] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: [.isDirectoryKey],
                                                        options: [.skipsHiddenFiles]) else { return [] }
        return entries
            .filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
            .filter { isValidID($0.lastPathComponent) }
            .map { load(directory: $0) }
            .sorted { $0.id < $1.id }
    }

    public static func load(directory: URL) -> Plugin {
        var plugin = Plugin(id: directory.lastPathComponent, directory: directory)
        let decoder = decoder()
        if let data = try? Data(contentsOf: plugin.manifestURL) {
            do {
                let manifest = try decoder.decode(PluginManifest.self, from: data)
                if let declared = manifest.id, declared != plugin.id {
                    plugin.manifestError = "manifest id \"\(declared)\" doesn't match the folder name \"\(plugin.id)\""
                } else {
                    plugin.manifest = manifest
                }
            } catch {
                plugin.manifestError = describe(error)
            }
        }
        if let data = try? Data(contentsOf: plugin.statusURL) {
            do {
                plugin.status = try decoder.decode(PluginStatus.self, from: data)
            } catch {
                plugin.statusError = describe(error)
            }
        }
        plugin.codeHash = codeHash(directory: directory)
        return plugin
    }

    // MARK: Code

    /// The plugin's code: every regular file except what scripts and Railside write (status.json,
    /// settings.json, logs, the catalog record) and manifest.json (its commands are part of the
    /// permission). Hidden files count: a script can source `./.lib.sh` or zsh can read `./.zshenv`.
    public static func codeFiles(directory: URL) -> [String] {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                                                              options: [.skipsPackageDescendants]) else { return [] }
        var files: [String] = []
        let base = directory.standardizedFileURL.path + "/"
        let ignored: Set<String> = ["status.json", "manifest.json", "settings.json", PluginCatalog.recordName, ".DS_Store"]
        for case let url as URL in enumerator {
            if url.lastPathComponent == ".git", (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
                enumerator.skipDescendants()
                continue
            }
            guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
            let relative = url.standardizedFileURL.path.replacingOccurrences(of: base, with: "")
            if ignored.contains(relative) || url.lastPathComponent == ".DS_Store" || relative.hasSuffix(".log") || relative.hasSuffix(".previous") { continue }
            files.append(relative)
            if files.count >= 500 { break }
        }
        return files.sorted()
    }

    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    public static func codeHash(directory: URL) -> String {
        var combined = ""
        for file in codeFiles(directory: directory) {
            let data = (try? Data(contentsOf: directory.appendingPathComponent(file))) ?? Data()
            combined += file + "\u{0}" + sha256(data) + "\n"
        }
        return sha256(Data(combined.utf8))
    }

    /// Cheap change detection: folder names plus size and modification date of the two files.
    /// Polled every couple of seconds, so a script never has to notify Railside.
    public static func fingerprint(root: URL = root) -> String {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(atPath: root.path) else { return "" }
        var parts: [String] = []
        for name in entries.sorted() where !name.hasPrefix(".") {
            parts.append(name)
            let directory = root.appendingPathComponent(name)
            for file in ["manifest.json", "status.json"] + codeFiles(directory: directory) {
                let path = directory.appendingPathComponent(file).path
                if let attributes = try? fm.attributesOfItem(atPath: path) {
                    let date = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
                    parts.append("\(file):\(attributes[.size] ?? 0):\(date)")
                }
            }
        }
        return parts.joined(separator: "|")
    }

    // MARK: Writing (used by `railside status`)

    /// Writes `status.json` atomically (temp file + rename), creating the folder if needed.
    public static func write(_ status: PluginStatus, pluginID: String, root: URL = root) throws -> URL {
        let directory = root.appendingPathComponent(pluginID, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("status.json")
        try encoder().encode(status).write(to: url, options: .atomic)
        return url
    }

    private static func describe(_ error: Error) -> String {
        guard let error = error as? DecodingError else { return error.localizedDescription }
        func path(_ context: DecodingError.Context) -> String {
            let keys = context.codingPath.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }
            return keys.isEmpty ? "" : " at " + keys.joined(separator: ".")
        }
        switch error {
        case .keyNotFound(let key, let context): return "missing \"\(key.stringValue)\"\(path(context))"
        case .typeMismatch(_, let context), .valueNotFound(_, let context): return "wrong type\(path(context))"
        case .dataCorrupted(let context):
            return context.codingPath.isEmpty ? "not valid JSON" : "\(context.debugDescription)\(path(context))"
        @unknown default: return "unreadable"
        }
    }
}
