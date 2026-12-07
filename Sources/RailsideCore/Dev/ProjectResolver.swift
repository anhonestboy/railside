import Foundation

public struct ProjectInfo: Sendable, Hashable, Codable {
    /// Directory containing the nearest `package.json`.
    public let path: String
    /// `name` from package.json, or the folder name.
    public let name: String
    /// Directory containing `.git`, if any (may be above `path` in a monorepo).
    public let repoRoot: String?

    public init(path: String, name: String, repoRoot: String?) {
        self.path = path
        self.name = name
        self.repoRoot = repoRoot
    }

    /// "photobox-desktop › renderer" for monorepo packages, "photobox-web" otherwise.
    public var displayName: String {
        guard let repoRoot, repoRoot != path else { return name }
        let repoName = (repoRoot as NSString).lastPathComponent
        let folder = (path as NSString).lastPathComponent
        return "\(repoName) › \(folder)"
    }
}

public protocol ProjectResolving {
    mutating func project(forDirectory directory: String) -> ProjectInfo?
}

/// Walks up from a process' cwd to find the JS project it belongs to. Results are cached.
public struct ProjectResolver: ProjectResolving {
    private var cache: [String: ProjectInfo?] = [:]
    private let home = NSHomeDirectory()
    private let excludedPrefixes: [String]

    public init() {
        let home = NSHomeDirectory()
        excludedPrefixes = ["/System", "/usr", "/bin", "/sbin", "/opt/homebrew", "/Applications",
                            "/Library", "\(home)/Library", "\(home)/.npm", "\(home)/.nvm",
                            "\(home)/.bun", "\(home)/.volta", "\(home)/.local"]
    }

    public mutating func project(forDirectory directory: String) -> ProjectInfo? {
        if let cached = cache[directory] { return cached }
        let result = resolve(directory)
        if cache.count > 512 { cache.removeAll(keepingCapacity: true) }
        cache[directory] = result
        return result
    }

    private func resolve(_ directory: String) -> ProjectInfo? {
        guard directory != "/", directory != home,
              !excludedPrefixes.contains(where: { directory == $0 || directory.hasPrefix($0 + "/") })
        else { return nil }

        let fm = FileManager.default
        var url = URL(fileURLWithPath: directory, isDirectory: true)
        var packageDir: URL?
        while url.path.count > 1, url.path != home {
            if fm.fileExists(atPath: url.appendingPathComponent("package.json").path) { packageDir = url; break }
            url.deleteLastPathComponent()
        }
        guard let packageDir else { return nil }

        var repoRoot: String?
        var cursor = packageDir
        while cursor.path.count > 1, cursor.path != home {
            if fm.fileExists(atPath: cursor.appendingPathComponent(".git").path) { repoRoot = cursor.path; break }
            cursor.deleteLastPathComponent()
        }

        var name = packageDir.lastPathComponent
        if let data = fm.contents(atPath: packageDir.appendingPathComponent("package.json").path),
           let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let packageName = json["name"] as? String, !packageName.isEmpty {
            name = packageName
        }
        return ProjectInfo(path: packageDir.path, name: name, repoRoot: repoRoot)
    }
}

public enum GitInfo {
    /// Current branch (or short SHA when detached). Handles worktrees (`.git` file).
    public static func branch(repoRoot: String) -> String? {
        let fm = FileManager.default
        let dotGit = (repoRoot as NSString).appendingPathComponent(".git")
        var gitDir = dotGit
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: dotGit, isDirectory: &isDirectory) else { return nil }
        if !isDirectory.boolValue {
            guard let text = try? String(contentsOfFile: dotGit, encoding: .utf8),
                  let line = text.split(separator: "\n").first, line.hasPrefix("gitdir:") else { return nil }
            let path = line.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespaces)
            gitDir = path.hasPrefix("/") ? path : (repoRoot as NSString).appendingPathComponent(path)
        }
        guard let head = try? String(contentsOfFile: (gitDir as NSString).appendingPathComponent("HEAD"), encoding: .utf8)
        else { return nil }
        let trimmed = head.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("ref: refs/heads/") { return String(trimmed.dropFirst("ref: refs/heads/".count)) }
        return String(trimmed.prefix(7))
    }
}
