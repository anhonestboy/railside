#if canImport(CryptoKit)
import CryptoKit
#else
import Crypto
#endif
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#endif
import Foundation
#if canImport(UniformTypeIdentifiers)
import UniformTypeIdentifiers
#endif

/// What an action does once its placeholders are expanded.
public enum PluginActionTarget: Equatable, Sendable {
    case command(executable: URL, arguments: [String])
    case open(URL)
    case reveal(URL)
    case invalid(String)
}

public extension PluginAction {
    /// Expands `~/` (at the start of an argument), `{uid}` and `{dir}` (the plugin's folder), then validates.
    func target(directory: String = "", home: String = NSHomeDirectory(), uid: uid_t = getuid()) -> PluginActionTarget {
        func expand(_ text: String) -> String {
            var text = text.replacingOccurrences(of: "{uid}", with: String(uid))
                .replacingOccurrences(of: "{dir}", with: directory)
            if text == "~" { text = home } else if text.hasPrefix("~/") { text = home + text.dropFirst(1) }
            return text
        }
        let kinds = [command != nil, open != nil, reveal != nil].filter { $0 }.count
        guard kinds == 1 else { return .invalid("an action needs exactly one of command, open, reveal") }

        if let command {
            let parts = command.map(expand)
            guard let first = parts.first, !first.isEmpty else { return .invalid("empty command") }
            guard first.hasPrefix("/") else { return .invalid("the command must start with an absolute path: \(first)") }
            guard FileManager.default.isExecutableFile(atPath: first) else { return .invalid("not an executable file: \(first)") }
            return .command(executable: URL(fileURLWithPath: first), arguments: Array(parts.dropFirst()))
        }
        if let open {
            let value = expand(open)
            if let url = URL(string: value), let scheme = url.scheme, scheme != "file", value.contains(":") {
                return .open(url)
            }
            guard value.hasPrefix("/") else { return .invalid("not a URL or an absolute path: \(value)") }
            return .open(URL(fileURLWithPath: value))
        }
        let value = expand(reveal ?? "")
        guard value.hasPrefix("/") else { return .invalid("not an absolute path: \(value)") }
        return .reveal(URL(fileURLWithPath: value))
    }

    /// Commands always need the user's permission. Opening things doesn't, unless the target could
    /// run code (an app, a script, a `.command` file, a package, an unknown URL scheme…).
    func requiresPermission(directory: String = "", home: String = NSHomeDirectory(), uid: uid_t = getuid()) -> Bool {
        switch target(directory: directory, home: home, uid: uid) {
        case .command, .invalid: return true
        case .reveal: return false
        case .open(let url): return !PluginActionSafety.isHarmlessToOpen(url)
        }
    }

    /// Identifies *what* runs, not how it's labelled: renaming the button keeps the permission,
    /// changing the command — or the plugin's code (`codeHash`) — revokes it.
    func permissionKey(pluginID: String, codeHash: String = "") -> String {
        var canonical = pluginID + "\n"
        if let command {
            canonical += "command\n" + command.joined(separator: "\u{0}") + "\ncode\n" + codeHash
        } else if let open {
            canonical += "open\n" + open
            // A file of the plugin (a .desktop, a script…) runs its content: editing it asks again.
            if open.contains("{dir}") { canonical += "\ncode\n" + codeHash }
        } else if let reveal {
            canonical += "reveal\n" + reveal
        }
        return SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// The command as the user should read it before allowing it (shell-style quoting).
    func displayCommand(directory: String = "", home: String = NSHomeDirectory(), uid: uid_t = getuid()) -> String {
        switch target(directory: directory, home: home, uid: uid) {
        case .command(let executable, let arguments):
            return ([executable.path] + arguments).map(PluginActionSafety.shellQuoted).joined(separator: " ")
        case .open(let url): return url.isFileURL ? url.path : url.absoluteString
        case .reveal(let url): return url.path
        case .invalid(let reason): return reason
        }
    }
}

public enum PluginActionSafety {
    /// Web pages, plain folders, and documents that can't execute anything.
#if !os(Linux)
    public static func isHarmlessToOpen(_ url: URL) -> Bool {
        if !url.isFileURL {
            return url.scheme == "https" || url.scheme == "http"
        }
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        let exists = fm.fileExists(atPath: url.path, isDirectory: &isDirectory)
        let type = UTType(filenameExtension: url.pathExtension)
        if exists && isDirectory.boolValue {
            // Folders are fine; bundles (.app, .workflow, .pkg…) are not.
            if url.pathExtension.isEmpty { return true }
            guard let type else { return true }
            return !type.conforms(to: .package) && !type.conforms(to: .bundle) && !type.conforms(to: .application)
        }
        if exists && fm.isExecutableFile(atPath: url.path) { return false }
        guard let type else { return false }
        let runnable: [UTType] = [.script, .shellScript, .executable, .application, .applicationBundle, .package,
                                  .bundle, .unixExecutable, .appleScript, .osaScript]
        if runnable.contains(where: { type.conforms(to: $0) }) { return false }
        let documents: [UTType] = [.text, .image, .pdf, .audiovisualContent, .json]
        return documents.contains { type.conforms(to: $0) }
    }
#else
    // Linux: no UTType, so the same rules by file extension.
    public static func isHarmlessToOpen(_ url: URL) -> Bool {
        if !url.isFileURL {
            return url.scheme == "https" || url.scheme == "http"
        }
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        let exists = fm.fileExists(atPath: url.path, isDirectory: &isDirectory)
        let ext = url.pathExtension.lowercased()
        if exists && isDirectory.boolValue {
            return ext.isEmpty || !ProcFS.runnableExtensions.contains(ext)
        }
        if exists && fm.isExecutableFile(atPath: url.path) { return false }
        if ProcFS.runnableExtensions.contains(ext) { return false }
        return ProcFS.documentExtensions.contains(ext)
    }
#endif

    public static func shellQuoted(_ text: String) -> String {
        let safe = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "/._-:=+,@%"))
        if !text.isEmpty, text.unicodeScalars.allSatisfy({ safe.contains($0) }) { return text }
        return "'" + text.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
