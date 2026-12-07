import AppKit

/// Side effects that leave the notch: browser, Finder, editor, terminal.
@MainActor
public enum SystemActions {
    /// Preferred editors, first installed wins.
    static let editorBundleIDs = [
        "com.todesktop.230313mzl4w4u92", // Cursor
        "com.microsoft.VSCode",
        "dev.zed.Zed",
        "com.exafunction.windsurf",
        "com.microsoft.VSCodeInsiders",
    ]

    static let terminalBundleIDs = [
        "com.mitchellh.ghostty",
        "com.googlecode.iterm2",
        "dev.warp.Warp-Stable",
        "com.apple.Terminal",
    ]

    public static func openLocalhost(port: UInt16) {
        guard let url = URL(string: "http://localhost:\(port)") else { return }
        NSWorkspace.shared.open(url)
    }

    public static func openInFinder(_ path: String) {
        NSWorkspace.shared.open(URL(fileURLWithPath: path, isDirectory: true))
    }

    public static func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    public static func openInEditor(_ path: String) {
        open(path, preferring: editorBundleIDs, fallbackToFinder: true)
    }

    public static func openInTerminal(_ path: String) {
        open(path, preferring: terminalBundleIDs, fallbackToFinder: false)
    }

    public static func copyPath(_ path: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
    }

    public static func openStorageSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") {
            NSWorkspace.shared.open(url)
        }
    }

    public static func openActivityMonitor() {
        if let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.ActivityMonitor") {
            NSWorkspace.shared.openApplication(at: app, configuration: NSWorkspace.OpenConfiguration())
        }
    }

    public static var editorName: String {
        appURL(for: editorBundleIDs).map { $0.deletingPathExtension().lastPathComponent } ?? "Editor"
    }

    private static func appURL(for bundleIDs: [String]) -> URL? {
        bundleIDs.lazy.compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.first
    }

    private static func open(_ path: String, preferring bundleIDs: [String], fallbackToFinder: Bool) {
        let url = URL(fileURLWithPath: path, isDirectory: true)
        guard let app = appURL(for: bundleIDs) else {
            if fallbackToFinder { openInFinder(path) }
            return
        }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
