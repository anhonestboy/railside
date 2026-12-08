import AppKit
import Observation
import RailsideCore

/// The shared plugin catalog, loaded from GitHub only when the user opens Settings → Plugins.
@MainActor
@Observable
public final class PluginCatalogStore {
    public static let shared = PluginCatalogStore()

    public enum Phase: Equatable {
        case idle, loading, loaded
        case failed(String)
    }

    public private(set) var phase: Phase = .idle
    public private(set) var entries: [PluginCatalog.Entry] = []
    /// The index's URL, pinned to a commit: files are installed from the same version.
    private var source: URL = PluginCatalog.url
    public private(set) var installing: Set<String> = []
    /// Last install error, or the "installed" confirmation, per entry id.
    public private(set) var messages: [String: Message] = [:]
    public private(set) var screenshots: [String: NSImage] = [:]
    public private(set) var code: [String: String] = [:]
    /// The installed plugin whose settings are open in Settings → Plugins (the panel's gear sets it).
    public var editingSettings: String?

    public struct Message: Equatable {
        public var text: String
        public var isError: Bool
    }

    private init() {}

    public func load(force: Bool = false) async {
        if phase == .loading || (phase == .loaded && !force) { return }
        phase = .loading
        do {
            let catalog = try await PluginCatalog.fetch()
            entries = catalog.plugins
            source = catalog.source ?? PluginCatalog.url
            phase = .loaded
            for entry in entries { Task { await loadScreenshot(entry) } }
        } catch {
            phase = .failed(error.localizedDescription)
        }
    }

    /// `installed` / update available / edited, refreshed whenever the plugins on disk change.
    public func state(of entry: PluginCatalog.Entry) -> PluginCatalog.LocalState {
        _ = PluginStore.shared.plugins // re-evaluate when the folder changes
        return PluginCatalog.localState(of: entry)
    }

    public func install(_ entry: PluginCatalog.Entry) async {
        guard !installing.contains(entry.id) else { return }
        installing.insert(entry.id)
        messages[entry.id] = nil
        defer { installing.remove(entry.id) }
        do {
            try await PluginCatalog.install(entry, catalogURL: source)
            PluginStore.shared.reloadNow()
            messages[entry.id] = Message(text: L("Installed. Open its ring on the rail and allow it to run."), isError: false)
        } catch {
            messages[entry.id] = Message(text: error.localizedDescription, isError: true)
        }
    }

    /// The script, to read before installing.
    public func loadCode(_ entry: PluginCatalog.Entry) async {
        guard code[entry.id] == nil else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: PluginCatalog.fileURL("run.sh", of: entry, catalogURL: source))
            code[entry.id] = String(decoding: data, as: UTF8.self)
        } catch {
            code[entry.id] = error.localizedDescription
        }
    }

    private func loadScreenshot(_ entry: PluginCatalog.Entry) async {
        guard screenshots[entry.id] == nil, let url = PluginCatalog.screenshotURL(of: entry, catalogURL: source),
              let (data, _) = try? await URLSession.shared.data(from: url), let image = NSImage(data: data) else { return }
        screenshots[entry.id] = image
    }

    // MARK: - Local plugins

    public func remove(_ plugin: Plugin) {
        do {
            try PluginCatalog.remove(pluginID: plugin.id)
            PluginStore.shared.reloadNow()
        } catch {
            messages[plugin.id] = Message(text: error.localizedDescription, isError: true)
        }
    }

    /// "Add from folder…": copies a plugin someone shared with you (a folder with run.sh and/or
    /// manifest.json). Returns an error message, if any.
    public func addFolder(_ source: URL) -> String? {
        let fm = FileManager.default
        let hasPluginFiles = ["manifest.json", "run.sh", "status.json"].contains {
            fm.fileExists(atPath: source.appendingPathComponent($0).path)
        }
        guard hasPluginFiles else { return L("That folder isn't a plugin: it has no manifest.json or run.sh.") }
        let id = source.lastPathComponent.lowercased()
            .replacingOccurrences(of: " ", with: "-")
            .filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        guard PluginStorage.isValidID(id) else { return L("Rename the folder with letters, digits and dashes only.") }
        let destination = PluginStorage.root.appendingPathComponent(id)
        guard !fm.fileExists(atPath: destination.path) else { return L("A plugin called “%@” is already installed.", id) }
        do {
            try fm.createDirectory(at: PluginStorage.root, withIntermediateDirectories: true)
            try fm.copyItem(at: source, to: destination)
            try? fm.removeItem(at: destination.appendingPathComponent("status.json"))
            PluginStore.shared.reloadNow()
            return nil
        } catch {
            return error.localizedDescription
        }
    }
}
