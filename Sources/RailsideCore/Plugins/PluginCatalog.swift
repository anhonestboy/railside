import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The shared plugin catalog: `examples/plugins/index.json` in the Railside repository, built by
/// `scripts/plugin-index.py` from reviewed pull requests. Every file is listed with its SHA-256,
/// and installs are verified against it.
public struct PluginCatalog: Codable, Sendable, Equatable {
    public var version: Int
    public var plugins: [Entry]
    /// Where this index was read from: install its files from the same place (same commit).
    public var source: URL?

    enum CodingKeys: String, CodingKey { case version, plugins }

    public struct Entry: Codable, Sendable, Equatable, Identifiable {
        public var id: String
        public var name: String
        public var description: String
        public var author: String?
        public var symbol: String?
        public var tags: [String]?
        /// Image path relative to the catalog folder.
        public var screenshot: String?
        /// "macos" and/or "linux"; nil means every platform.
        public var platforms: [String]?
        public var files: [File]

        /// Whether the plugin runs on the platform Railside is running on.
        public var isAvailableHere: Bool {
            guard let platforms else { return true }
            #if os(Linux)
            return platforms.contains("linux")
            #else
            return platforms.contains("macos")
            #endif
        }

        public struct File: Codable, Sendable, Equatable {
            public var path: String
            public var sha256: String
        }
    }

    /// RAILSIDE_CATALOG_URL overrides it (a fork, a local folder for development).
    public static var url: URL {
        if let custom = ProcessInfo.processInfo.environment["RAILSIDE_CATALOG_URL"], let url = URL(string: custom) { return url }
        return URL(string: "https://raw.githubusercontent.com/anhonestboy/railside/main/examples/plugins/index.json")!
    }

    public static func fetch(from url: URL = url) async throws -> PluginCatalog {
        let pinned = await pinnedToLatestCommit(url) ?? url
        let data = try await download(pinned)
        var catalog = try JSONDecoder().decode(PluginCatalog.self, from: data)
        catalog.plugins = catalog.plugins.filter(\.isAvailableHere) // e.g. Time Machine is macOS-only
        catalog.source = pinned
        return catalog
    }

    /// raw.githubusercontent.com caches `main` for minutes (and keeps stale compressed copies), so an
    /// index and its files could come from different versions. Reading everything from the latest
    /// commit's immutable URLs keeps them consistent. Nil when it's not a GitHub `main` URL or the API
    /// doesn't answer (then `main` is used as is).
    static func pinnedToLatestCommit(_ url: URL) async -> URL? {
        guard url.host == "raw.githubusercontent.com" else { return nil }
        let parts = url.path.split(separator: "/").map(String.init) // owner, repo, branch, path…
        guard parts.count > 3 else { return nil }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(parts[0])/\(parts[1])/commits/\(parts[2])")!)
        request.setValue("application/vnd.github.sha", forHTTPHeaderField: "Accept")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        let sha = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard sha.count == 40, sha.allSatisfy(\.isHexDigit) else { return nil }
        return URL(string: "https://raw.githubusercontent.com/" + ([parts[0], parts[1], sha] + parts[3...]).joined(separator: "/"))
    }

    public static func fileURL(_ path: String, of entry: Entry, catalogURL: URL = url) -> URL {
        catalogURL.deletingLastPathComponent().appendingPathComponent(entry.id).appendingPathComponent(path)
    }

    public static func screenshotURL(of entry: Entry, catalogURL: URL = url) -> URL? {
        entry.screenshot.map { catalogURL.deletingLastPathComponent().appendingPathComponent($0) }
    }

    // MARK: Installing

    public enum InstallError: LocalizedError, Equatable {
        case invalidEntry(String)
        case download(String)
        case checksum(String)

        public var errorDescription: String? {
            switch self {
            case .invalidEntry(let detail): "Invalid catalog entry: \(detail)"
            case .download(let detail): "Download failed: \(detail)"
            case .checksum(let file): "\(file) doesn't match the catalog (checksum). Nothing was installed."
            }
        }
    }

    /// Record of what was installed from the catalog, kept in the plugin folder (hidden, so it's
    /// neither code nor shown): tells "update available" apart from "you edited the settings".
    static let recordName = ".catalog.json"

    struct Record: Codable {
        var files: [Entry.File]
    }

    /// Downloads every file, checks it against the catalog, and swaps the folder in at once.
    /// On an update `status.json` is kept, and files you changed are saved as `<name>.previous`.
    @discardableResult
    public static func install(_ entry: Entry, catalogURL: URL = url, root: URL = PluginStorage.root) async throws -> URL {
        guard PluginStorage.isValidID(entry.id) else { throw InstallError.invalidEntry("id \(entry.id)") }
        for file in entry.files where !isSafePath(file.path) { throw InstallError.invalidEntry("path \(file.path)") }

        var contents: [(file: Entry.File, data: Data)] = []
        for file in entry.files {
            let data = try await download(fileURL(file.path, of: entry, catalogURL: catalogURL))
            guard PluginStorage.sha256(data) == file.sha256.lowercased() else { throw InstallError.checksum(file.path) }
            contents.append((file, data))
        }

        let fm = FileManager.default
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = root.appendingPathComponent(entry.id, isDirectory: true)
        let staging = root.appendingPathComponent(".installing-\(entry.id)-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: staging, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: staging) }

        for (file, data) in contents {
            let target = staging.appendingPathComponent(file.path)
            try fm.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: target)
            if file.path.hasSuffix(".sh") || data.starts(with: Data("#!".utf8)) {
                try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: target.path)
            }
        }
        try JSONEncoder().encode(Record(files: entry.files)).write(to: staging.appendingPathComponent(recordName))

        if fm.fileExists(atPath: destination.path) {
            // Keep the last status and the user's settings, and their edits next to the new files.
            for kept in ["status.json", "settings.json"] {
                let file = destination.appendingPathComponent(kept)
                if fm.fileExists(atPath: file.path) {
                    try? fm.copyItem(at: file, to: staging.appendingPathComponent(kept))
                }
            }
            let installed = installedRecord(destination)?.files ?? []
            for file in entry.files {
                let local = destination.appendingPathComponent(file.path)
                guard let data = try? Data(contentsOf: local) else { continue }
                let original = installed.first { $0.path == file.path }?.sha256
                let edited = PluginStorage.sha256(data) != (original ?? file.sha256)
                if edited && PluginStorage.sha256(data) != file.sha256 {
                    try? data.write(to: staging.appendingPathComponent(file.path + ".previous"))
                }
            }
            try retire(destination, root: root)
        }
        try fm.moveItem(at: staging, to: destination)
        return destination
    }

    /// Moves a plugin folder to the Trash (or deletes it where there's no Trash).
    public static func remove(pluginID: String, root: URL = PluginStorage.root) throws {
        guard PluginStorage.isValidID(pluginID) else { throw InstallError.invalidEntry("id \(pluginID)") }
        let folder = root.appendingPathComponent(pluginID, isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return }
        try retire(folder, root: root)
    }

#if !os(Linux)
    private static func retire(_ folder: URL, root: URL) throws {
        let fm = FileManager.default
        // The user's plugins go to the Trash (recoverable); temporary folders (tests) are deleted.
        if folder.standardizedFileURL.path.hasPrefix(NSHomeDirectory() + "/"),
           (try? fm.trashItem(at: folder, resultingItemURL: nil)) != nil { return }
        let aside = root.appendingPathComponent(".removed-\(UUID().uuidString)")
        try fm.moveItem(at: folder, to: aside)
        try? fm.removeItem(at: aside)
    }
#else
    // Linux: the freedesktop.org Trash replaces FileManager.trashItem.
    private static func retire(_ folder: URL, root: URL) throws {
        let fm = FileManager.default
        if folder.standardizedFileURL.path.hasPrefix(NSHomeDirectory() + "/"), (try? ProcFS.trash(folder)) != nil { return }
        let aside = root.appendingPathComponent(".removed-\(UUID().uuidString)")
        try fm.moveItem(at: folder, to: aside)
        try? fm.removeItem(at: aside)
    }
#endif

    // MARK: Local state

    public enum LocalState: Equatable, Sendable {
        case notInstalled
        /// A folder with this id exists but wasn't installed from the catalog.
        case local
        case installed(updateAvailable: Bool, edited: Bool)
    }

    public static func localState(of entry: Entry, root: URL = PluginStorage.root) -> LocalState {
        let folder = root.appendingPathComponent(entry.id, isDirectory: true)
        guard FileManager.default.fileExists(atPath: folder.path) else { return .notInstalled }
        guard let record = installedRecord(folder) else { return .local }
        let updateAvailable = Set(record.files.map { "\($0.path)\u{0}\($0.sha256)" })
            != Set(entry.files.map { "\($0.path)\u{0}\($0.sha256)" })
        let edited = record.files.contains { file in
            let data = (try? Data(contentsOf: folder.appendingPathComponent(file.path))) ?? Data()
            return PluginStorage.sha256(data) != file.sha256
        }
        return .installed(updateAvailable: updateAvailable, edited: edited)
    }

    static func installedRecord(_ folder: URL) -> Record? {
        (try? Data(contentsOf: folder.appendingPathComponent(recordName))).flatMap { try? JSONDecoder().decode(Record.self, from: $0) }
    }

    // MARK: Helpers

    /// Relative, inside the plugin folder, no hidden files: "run.sh", "lib/helpers.sh".
    static func isSafePath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        return !path.isEmpty && !path.hasPrefix("/") && path.count < 200
            && parts.allSatisfy { !$0.isEmpty && !$0.hasPrefix(".") }
            && !["status.json", "settings.json"].contains(path)
    }

    private static func download(_ url: URL) async throws -> Data {
        #if os(Linux)
        // FoundationNetworking's URLSession has no file:// support (local catalogs, tests).
        if url.isFileURL {
            do { return try Data(contentsOf: url) } catch { throw InstallError.download(error.localizedDescription) }
        }
        #endif
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw InstallError.download("HTTP \(http.statusCode) for \(url.lastPathComponent)")
            }
            return data
        } catch let error as InstallError {
            throw error
        } catch {
            throw InstallError.download(error.localizedDescription)
        }
    }
}
