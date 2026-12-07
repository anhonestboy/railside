import AppKit
import Observation
import RailsideCore
import SwiftUI
import UniformTypeIdentifiers

/// Pinned folders, persisted in UserDefaults.
@MainActor
@Observable
final class FolderStore {
    static let shared = FolderStore()
    private static let key = "pinnedFolders"

    private(set) var folders: [String]

    private init() {
        if let saved = UserDefaults.standard.stringArray(forKey: Self.key) {
            folders = saved
        } else {
            let home = NSHomeDirectory()
            folders = ["Desktop", "Downloads", "Documents", "Dev", "Developer", "Projects"]
                .map { "\(home)/\($0)" }
                .filter { FileManager.default.fileExists(atPath: $0) }
        }
    }

    func add(_ paths: [String]) {
        for path in paths where !folders.contains(path) { folders.append(path) }
        save()
    }

    func remove(_ path: String) {
        folders.removeAll { $0 == path }
        save()
    }

    private func save() { UserDefaults.standard.set(folders, forKey: Self.key) }
}

struct FoldersModule: NotchModule {
    let id = "folders"
    var title: String { L("Quick folders") }
    var tabTitle: String { L("Folders") }
    let symbol = "folder"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        [RailGauge(id: "folders", moduleID: id, symbol: symbol, value: 0,
                   label: "\(FolderStore.shared.folders.count)", caption: L("folders"), tint: Theme.blue,
                   tooltip: [TooltipItem(Lp("1 pinned folder", "%ld pinned folders", FolderStore.shared.folders.count), tint: Theme.blue)])]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(FoldersView(context: context, store: FolderStore.shared))
    }
}

private struct FoldersView: View {
    let context: ModuleContext
    let store: FolderStore
    @State private var dropTargeted = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 4)

    var body: some View {
        let projects = Array(Set((context.store.snapshot?.devServers ?? []).map(\.project.path))).sorted()

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 6) {
                SectionHeader(title: L("Pinned")) {
                    Text(L("drop a folder here")).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                }
                LazyVGrid(columns: columns, spacing: 6) {
                    ForEach(store.folders, id: \.self) { path in
                        FolderTile(path: path, onRemove: { store.remove(path) })
                    }
                    AddTile { pickFolders() }
                }
                .padding(4)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(dropTargeted ? Theme.blue : .clear, style: StrokeStyle(lineWidth: 1.5, dash: [5]))
                )
                .dropDestination(for: URL.self) { urls, _ in
                    let directories = urls.filter { $0.hasDirectoryPath || isDirectory($0.path) }.map(\.path)
                    store.add(directories)
                    return !directories.isEmpty
                } isTargeted: { dropTargeted = $0 }

                if !projects.isEmpty {
                    SectionHeader(title: L("Dev server projects")) {
                        Text(L("automatic")).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                    }
                    LazyVGrid(columns: columns, spacing: 6) {
                        ForEach(projects, id: \.self) { path in
                            FolderTile(path: path, onRemove: nil, onPin: { store.add([path]) })
                        }
                    }
                    .padding(4)
                }

                SectionHeader(L("Shortcuts"))
                VStack(alignment: .leading, spacing: 6) {
                    shortcut(L("click"), L("open in Finder"))
                    shortcut(L("⌘ click"), L("open in Terminal"))
                    shortcut(L("⌥ click"), L("open in %@", SystemActions.editorName))
                    shortcut(L("⇧ click"), L("copy the path"))
                }
                .card()
            }
        }
    }

    private func shortcut(_ keys: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Text(keys)
                .font(.system(size: 10.5, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(0.08)))
                .frame(width: 70, alignment: .leading)
            Text(text).font(.system(size: 11.5)).foregroundStyle(Theme.muted)
        }
    }

    private func isDirectory(_ path: String) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: path, isDirectory: &isDir) && isDir.boolValue
    }

    private func pickFolders() {
        NSApp.activate()
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = L("Pin")
        if panel.runModal() == .OK { store.add(panel.urls.map(\.path)) }
    }
}

private struct FolderTile: View {
    let path: String
    let onRemove: (() -> Void)?
    var onPin: (() -> Void)? = nil
    @State private var hovering = false

    var body: some View {
        Button(action: open) {
            VStack(spacing: 4) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .frame(width: 34, height: 34)
                Text((path as NSString).lastPathComponent)
                    .font(.system(size: 11, weight: .semibold))
                    .lineLimit(1)
                Text(Format.abbreviatingHome((path as NSString).deletingLastPathComponent))
                    .font(.system(size: 9.5))
                    .foregroundStyle(Theme.faint)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(hovering ? Theme.cardHover : Theme.card))
            .offset(y: hovering ? -1 : 0)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .animation(Motion.hover, value: hovering)
        .notchTooltip(Format.abbreviatingHome(path))
        .contextMenu {
            Button(L("Open in Finder")) { SystemActions.openInFinder(path) }
            Button(L("Open in Terminal")) { SystemActions.openInTerminal(path) }
            Button(L("Open in %@", SystemActions.editorName)) { SystemActions.openInEditor(path) }
            Button(L("Copy path")) { SystemActions.copyPath(path) }
            if let onPin { Button(L("Pin"), action: onPin) }
            if let onRemove {
                Divider()
                Button(L("Remove"), role: .destructive, action: onRemove)
            }
        }
    }

    private func open() {
        let flags = NSEvent.modifierFlags
        if flags.contains(.command) {
            SystemActions.openInTerminal(path)
        } else if flags.contains(.option) {
            SystemActions.openInEditor(path)
        } else if flags.contains(.shift) {
            SystemActions.copyPath(path)
        } else {
            SystemActions.openInFinder(path)
        }
    }
}

private struct AddTile: View {
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: "plus").font(.system(size: 18, weight: .medium))
                Text(L("Add")).font(.system(size: 11, weight: .medium))
            }
            .foregroundStyle(hovering ? Theme.text : Theme.faint)
            .frame(maxWidth: .infinity, minHeight: 78)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), style: StrokeStyle(lineWidth: 1.2, dash: [4]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}
