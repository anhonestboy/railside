import AppKit
import Observation
import RailsideCore
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Model

/// A pinned app. Resolved by bundle identifier first (survives app updates and moves),
/// falling back to the path for apps without one.
struct LauncherEntry: Codable, Hashable, Identifiable {
    var bundleID: String?
    var path: String
    var id: String { bundleID ?? path }
}

/// An app currently running that is not pinned (offered for one-click pinning).
struct RunningAppInfo: Identifiable, Hashable {
    let bundleID: String?
    let url: URL
    let name: String
    var id: String { bundleID ?? url.path }
}

@MainActor
@Observable
final class AppLauncherStore {
    static let shared = AppLauncherStore()

    private enum Key {
        static let entries = "launcherApps"
        static let columns = "launcherColumns"
        static let showNames = "launcherShowNames"
    }

    static let columnOptions = [4, 5, 6]

    private(set) var entries: [LauncherEntry]
    private(set) var runningIDs: Set<String> = []
    private(set) var runningUnpinned: [RunningAppInfo] = []

    var columns: Int {
        didSet { UserDefaults.standard.set(columns, forKey: Key.columns) }
    }

    var showNames: Bool {
        didSet { UserDefaults.standard.set(showNames, forKey: Key.showNames) }
    }

    @ObservationIgnored private var iconCache: [String: NSImage] = [:]
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    private init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: Key.entries),
           let saved = try? JSONDecoder().decode([LauncherEntry].self, from: data) {
            entries = saved
        } else {
            entries = Self.defaultEntries()
        }
        let savedColumns = defaults.integer(forKey: Key.columns)
        columns = Self.columnOptions.contains(savedColumns) ? savedColumns : 5
        showNames = defaults.object(forKey: Key.showNames) as? Bool ?? true

        refreshRunning()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didLaunchApplicationNotification, NSWorkspace.didTerminateApplicationNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshRunning() }
            })
        }
    }

    /// First installed apps from a developer-friendly list.
    static func defaultEntries() -> [LauncherEntry] {
        let candidates = [
            "com.apple.finder", "com.apple.Safari", "com.google.Chrome", "company.thebrowser.Browser",
            "com.todesktop.230313mzl4w4u92", "com.microsoft.VSCode", "dev.zed.Zed",
            "com.mitchellh.ghostty", "com.googlecode.iterm2", "com.apple.Terminal",
            "com.figma.Desktop", "com.tinyspeck.slackmacgap", "com.apple.ActivityMonitor", "com.apple.systempreferences",
        ]
        return candidates.compactMap { id -> LauncherEntry? in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
            return LauncherEntry(bundleID: id, path: url.path)
        }
    }

    // MARK: Resolution

    func url(for entry: LauncherEntry) -> URL? {
        if let id = entry.bundleID, let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { return url }
        return FileManager.default.fileExists(atPath: entry.path) ? URL(fileURLWithPath: entry.path) : nil
    }

    func name(for entry: LauncherEntry) -> String {
        Self.displayName(of: url(for: entry) ?? URL(fileURLWithPath: entry.path))
    }

    static func displayName(of url: URL) -> String {
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    func icon(for entry: LauncherEntry) -> NSImage {
        let path = url(for: entry)?.path ?? entry.path
        return icon(atPath: path)
    }

    func icon(atPath path: String) -> NSImage {
        if let cached = iconCache[path] { return cached }
        let image = NSWorkspace.shared.icon(forFile: path)
        iconCache[path] = image
        return image
    }

    func isRunning(_ entry: LauncherEntry) -> Bool {
        runningIDs.contains(entry.id) || runningIDs.contains(entry.path)
    }

    var runningPinnedCount: Int { entries.filter(isRunning).count }

    // MARK: Actions

    func launch(_ entry: LauncherEntry) {
        guard let url = url(for: entry) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    func quit(_ entry: LauncherEntry) {
        NSWorkspace.shared.runningApplications
            .filter { ($0.bundleIdentifier != nil && $0.bundleIdentifier == entry.bundleID) || $0.bundleURL?.path == entry.path }
            .forEach { $0.terminate() }
    }

    func add(_ urls: [URL]) {
        for url in urls where url.pathExtension == "app" {
            let entry = LauncherEntry(bundleID: Bundle(url: url)?.bundleIdentifier, path: url.path)
            if !entries.contains(where: { $0.id == entry.id }) { entries.append(entry) }
        }
        save()
    }

    func pin(_ app: RunningAppInfo) {
        add([app.url])
        refreshRunning()
    }

    func remove(_ entry: LauncherEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
        refreshRunning()
    }

    /// Moves the dragged entry to the position of `targetID`.
    func move(_ draggedID: String, onto targetID: String) {
        guard draggedID != targetID,
              let from = entries.firstIndex(where: { $0.id == draggedID }),
              let to = entries.firstIndex(where: { $0.id == targetID }) else { return }
        let entry = entries.remove(at: from)
        entries.insert(entry, at: to)
        save()
    }

    func isPinned(_ url: URL) -> Bool {
        let id = Bundle(url: url)?.bundleIdentifier
        return entries.contains { ($0.bundleID != nil && $0.bundleID == id) || $0.path == url.path }
    }

    func togglePin(_ url: URL) {
        if isPinned(url) {
            let id = Bundle(url: url)?.bundleIdentifier
            entries.removeAll { ($0.bundleID != nil && $0.bundleID == id) || $0.path == url.path }
            save()
            refreshRunning()
        } else {
            add([url])
            refreshRunning()
        }
    }

    /// Every app in the standard folders (one level deep + Utilities), for the picker.
    func installedApps() -> [RunningAppInfo] {
        let home = NSHomeDirectory()
        let folders = ["/Applications", "/Applications/Utilities", "/System/Applications",
                       "/System/Applications/Utilities", "\(home)/Applications"]
        var seen = Set<String>()
        var result: [RunningAppInfo] = []
        for folder in folders {
            guard let items = try? FileManager.default.contentsOfDirectory(
                at: URL(fileURLWithPath: folder), includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else { continue }
            for url in items where url.pathExtension == "app" {
                let id = Bundle(url: url)?.bundleIdentifier
                guard seen.insert(id ?? url.path).inserted else { continue }
                result.append(RunningAppInfo(bundleID: id, url: url, name: Self.displayName(of: url)))
            }
        }
        return result.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func resetToDefaults() {
        entries = Self.defaultEntries()
        save()
        refreshRunning()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { UserDefaults.standard.set(data, forKey: Key.entries) }
    }

    private func refreshRunning() {
        let apps = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }
        var ids = Set<String>()
        for app in apps {
            if let id = app.bundleIdentifier { ids.insert(id) }
            if let path = app.bundleURL?.path { ids.insert(path) }
        }
        runningIDs = ids

        let pinned = Set(entries.map(\.id)).union(entries.map(\.path))
        let me = Bundle.main.bundleIdentifier
        runningUnpinned = apps.compactMap { app -> RunningAppInfo? in
            guard let url = app.bundleURL, app.bundleIdentifier != me else { return nil }
            let id = app.bundleIdentifier ?? url.path
            guard !pinned.contains(id), !pinned.contains(url.path) else { return nil }
            return RunningAppInfo(bundleID: app.bundleIdentifier, url: url, name: Self.displayName(of: url))
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

// MARK: - Module

struct AppsModule: NotchModule {
    let id = "apps"
    var title: String { L("App launcher") }
    var tabTitle: String { L("Apps") }
    let symbol = "square.grid.2x2"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        let store = AppLauncherStore.shared
        let pinned = store.entries.count
        let running = store.runningPinnedCount
        let names = store.entries.filter(store.isRunning).prefix(4).map(store.name(for:)).joined(separator: ", ")
        return [RailGauge(id: "apps", moduleID: id, symbol: symbol,
                          value: pinned > 0 ? Double(running) / Double(pinned) : 0,
                          label: "\(running)/\(pinned)", caption: L("apps"), tint: Theme.purple,
                          tooltip: [TooltipItem(L("%ld of %ld pinned apps running", running, pinned),
                                                detail: names.isEmpty ? nil : names, tint: Theme.purple)])]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(AppsView(context: context, store: AppLauncherStore.shared))
    }
}

// MARK: - Views

private struct DragState: Equatable {
    let id: String
    /// Where the tile was grabbed, relative to its top-left corner.
    let grab: CGSize
    let size: CGSize
    var location: CGPoint
}

private struct TileFramesKey: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

private struct AppsView: View {
    let context: ModuleContext
    @Bindable var store: AppLauncherStore
    @State private var editing = false
    @State private var picking = false
    @State private var dragging: DragState?
    @State private var tileFrames: [String: CGRect] = [:]
    @State private var dropTargeted = false

    /// ⌥ held = temporary edit mode; the Edit button makes it stick.
    private var isEditing: Bool { editing || context.state.optionKeyDown || dragging != nil }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 6), count: store.columns)
    }

    private var iconSize: CGFloat {
        switch store.columns {
        case 4: 52
        case 5: 44
        default: 38
        }
    }

    var body: some View {
        if picking {
            AppPicker(store: store) { picking = false }
        } else {
            launcher
        }
    }

    private var launcher: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: L("Pinned apps")) {
                    HStack(spacing: 10) {
                        Button(isEditing ? L("Done") : L("Edit")) { editing.toggle() }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isEditing ? Theme.purple : Theme.muted)
                        gridMenu
                    }
                }

                grid

                if !store.runningUnpinned.isEmpty && !isEditing {
                    SectionHeader(title: L("Running apps")) {
                        Text(L("click to pin")).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    }
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(store.runningUnpinned) { app in
                            RunningTile(store: store, app: app, iconSize: iconSize, showName: store.showNames)
                        }
                    }
                    .padding(4)
                }

                Text(isEditing
                     ? L("Drag to reorder · − to remove")
                     : L("Hold ⌥ or click Edit to reorder · drop apps from the Finder to add them"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(Theme.faint)
                    .padding(.horizontal, 4)
                    .padding(.top, 8)
            }
        }
        .scrollDisabled(dragging != nil)
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: 6) {
            ForEach(store.entries) { entry in
                AppTile(store: store, entry: entry, iconSize: iconSize, showName: store.showNames,
                        editing: isEditing, isPlaceholder: dragging?.id == entry.id) {
                    store.launch(entry)
                    context.state.close()
                }
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: TileFramesKey.self,
                                           value: [entry.id: proxy.frame(in: .named("launcherGrid"))])
                })
                .gesture(reorderGesture(for: entry), including: isEditing ? .all : .subviews)
            }
            if !isEditing {
                AddAppTile(iconSize: iconSize, showName: store.showNames) { picking = true }
            }
        }
        .padding(4)
        .coordinateSpace(name: "launcherGrid")
        .onPreferenceChange(TileFramesKey.self) { frames in
            MainActor.assumeIsolated { tileFrames = frames }
        }
        // Only the order animates: tiles slide into their new slots while you drag.
        .animation(.spring(response: 0.32, dampingFraction: 0.82), value: store.entries.map(\.id))
        .overlay(alignment: .topLeading) { floatingTile }
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(dropTargeted ? Theme.purple : isEditing ? Color.white.opacity(0.12) : .clear,
                              style: StrokeStyle(lineWidth: 1.2, dash: [5]))
        )
        .dropDestination(for: URL.self) { urls, _ in
            let apps = urls.filter { $0.pathExtension == "app" }
            store.add(apps)
            return !apps.isEmpty
        } isTargeted: { dropTargeted = $0 }
    }

    /// The tile following the cursor while reordering (its slot shows a placeholder).
    @ViewBuilder private var floatingTile: some View {
        if let dragging, let entry = store.entries.first(where: { $0.id == dragging.id }) {
            AppTileFace(store: store, entry: entry, iconSize: iconSize, showName: store.showNames, highlighted: true)
                .frame(width: dragging.size.width, height: dragging.size.height)
                .scaleEffect(1.06)
                .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
                .offset(x: dragging.location.x - dragging.grab.width, y: dragging.location.y - dragging.grab.height)
                .allowsHitTesting(false)
        }
    }

    private func reorderGesture(for entry: LauncherEntry) -> some Gesture {
        DragGesture(minimumDistance: 3, coordinateSpace: .named("launcherGrid"))
            .onChanged { value in
                if dragging == nil {
                    let frame = tileFrames[entry.id] ?? CGRect(origin: value.startLocation, size: .zero)
                    dragging = DragState(id: entry.id,
                                         grab: CGSize(width: value.startLocation.x - frame.minX,
                                                      height: value.startLocation.y - frame.minY),
                                         size: frame.size, location: value.location)
                } else {
                    dragging?.location = value.location
                }
                if let target = tileFrames.first(where: { $0.key != entry.id && $0.value.contains(value.location) })?.key {
                    store.move(entry.id, onto: target)
                }
            }
            .onEnded { _ in dragging = nil }
    }

    private var gridMenu: some View {
        Menu {
            Picker(L("Columns"), selection: $store.columns) {
                ForEach(AppLauncherStore.columnOptions, id: \.self) { count in
                    Text(L("%ld columns", count)).tag(count)
                }
            }
            .pickerStyle(.inline)
            Toggle(L("Show names"), isOn: $store.showNames)
            Divider()
            Button(L("Add apps…")) { picking = true }
            Button(L("Choose in Finder…")) { chooseInFinder() }
            Button(L("Reset to defaults")) { store.resetToDefaults() }
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Theme.muted)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .notchTooltip(L("Grid options"))
    }

    private func chooseInFinder() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.allowsMultipleSelection = true
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = L("Pin")
        if panel.runModal() == .OK { store.add(panel.urls) }
    }
}

/// Icon + name + running dot. Shared by the grid tile and the floating drag copy.
private struct AppTileFace: View {
    let store: AppLauncherStore
    let entry: LauncherEntry
    let iconSize: CGFloat
    let showName: Bool
    var highlighted = false

    var body: some View {
        let missing = store.url(for: entry) == nil
        VStack(spacing: 3) {
            Image(nsImage: store.icon(for: entry))
                .resizable()
                .interpolation(.high)
                .frame(width: iconSize, height: iconSize)
                .opacity(missing ? 0.35 : 1)
            if showName {
                Text(store.name(for: entry))
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Circle()
                .fill(store.isRunning(entry) ? Color.white.opacity(0.85) : .clear)
                .frame(width: 4, height: 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .padding(.bottom, 5)
        .padding(.horizontal, 4)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(highlighted ? Theme.cardHover : Theme.card)
        )
    }
}

private struct AppTile: View {
    let store: AppLauncherStore
    let entry: LauncherEntry
    let iconSize: CGFloat
    let showName: Bool
    let editing: Bool
    let isPlaceholder: Bool
    let launch: () -> Void
    @State private var hovering = false

    var body: some View {
        Group {
            if editing {
                AppTileFace(store: store, entry: entry, iconSize: iconSize, showName: showName)
                    .overlay(alignment: .topLeading) {
                        Button { store.remove(entry) } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 15))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color(white: 0.35))
                        }
                        .buttonStyle(.plain)
                        .offset(x: -3, y: -3)
                        .notchTooltip(L("Remove"))
                    }
                    .contentShape(Rectangle())
            } else {
                Button(action: launch) {
                    AppTileFace(store: store, entry: entry, iconSize: iconSize, showName: showName, highlighted: hovering)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { hovering = $0 }
                .notchTooltip(store.url(for: entry) == nil ? L("%@ (not found)", store.name(for: entry)) : store.name(for: entry))
            }
        }
        .opacity(isPlaceholder ? 0.25 : 1)
        .contextMenu {
            Button(L("Open"), action: launch)
            if let url = store.url(for: entry) {
                Button(L("Show in Finder")) { SystemActions.revealInFinder(url.path) }
            }
            if store.isRunning(entry) {
                Button(L("Quit %@", store.name(for: entry))) { store.quit(entry) }
            }
            Divider()
            Button(L("Remove"), role: .destructive) { store.remove(entry) }
        }
    }
}

/// Inline catalog of installed apps with search: click to pin/unpin, as many as you like.
private struct AppPicker: View {
    let store: AppLauncherStore
    let done: () -> Void
    @State private var query = ""
    @State private var apps: [RunningAppInfo] = []

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.faint)
                    TextField(L("Search apps"), text: $query).textFieldStyle(.plain)
                }
                .font(.system(size: 12))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.card))
                PillButton(title: L("Done"), action: done)
            }

            ScrollView(showsIndicators: false) {
                LazyVStack(spacing: 1) {
                    ForEach(filtered) { app in
                        PickerRow(store: store, app: app)
                    }
                    if filtered.isEmpty && !apps.isEmpty {
                        Text(L("No results")).font(.system(size: 12)).foregroundStyle(Theme.faint).padding(.top, 30)
                    }
                }
            }
        }
        .onAppear { apps = store.installedApps() }
    }

    private var filtered: [RunningAppInfo] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? apps : apps.filter { $0.name.localizedCaseInsensitiveContains(q) }
    }
}

private struct PickerRow: View {
    let store: AppLauncherStore
    let app: RunningAppInfo
    @State private var hovering = false

    var body: some View {
        let pinned = store.isPinned(app.url)
        Button { store.togglePin(app.url) } label: {
            HStack(spacing: 10) {
                Image(nsImage: store.icon(atPath: app.url.path)).resizable().frame(width: 24, height: 24)
                Text(app.name).font(.system(size: 12.5)).lineLimit(1)
                Spacer()
                Image(systemName: pinned ? "checkmark.circle.fill" : "plus.circle")
                    .font(.system(size: 15))
                    .foregroundStyle(pinned ? Theme.purple : Theme.faint)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(hovering ? Theme.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct RunningTile: View {
    let store: AppLauncherStore
    let app: RunningAppInfo
    let iconSize: CGFloat
    let showName: Bool
    @State private var hovering = false

    var body: some View {
        Button { store.pin(app) } label: {
            VStack(spacing: 3) {
                Image(nsImage: store.icon(atPath: app.url.path))
                    .resizable()
                    .frame(width: iconSize * 0.8, height: iconSize * 0.8)
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "pin.circle.fill")
                            .font(.system(size: 14))
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(.white, Theme.purple)
                            .opacity(hovering ? 1 : 0)
                            .animation(Motion.hover, value: hovering)
                    }
                if showName {
                    Text(app.name).font(.system(size: 10)).foregroundStyle(Theme.muted).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(hovering ? Theme.card : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .notchTooltip(L("Pin %@", app.name))
    }
}

private struct AddAppTile: View {
    let iconSize: CGFloat
    let showName: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: "plus")
                    .font(.system(size: iconSize * 0.36, weight: .medium))
                    .frame(width: iconSize, height: iconSize)
                if showName { Text(L("Add")).font(.system(size: 10.5, weight: .medium)) }
                Color.clear.frame(width: 4, height: 4)
            }
            .foregroundStyle(hovering ? Theme.text : Theme.faint)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .padding(.bottom, 5)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.2, dash: [4]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .notchTooltip(L("Add apps…"))
    }
}
