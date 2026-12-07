import AppKit
import Observation
import RailsideCore
import SwiftUI
import UniformTypeIdentifiers

/// "Drop it here": temporary references to files and folders. Drop files on the rail (or the
/// panel), then drag them out to any app, upload dialog or Finder window. Files are never moved.
struct ShelfItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var path: String
    var added = Date()

    var url: URL { URL(fileURLWithPath: path) }
    var exists: Bool { FileManager.default.fileExists(atPath: path) }
}

@MainActor
@Observable
final class ShelfStore {
    static let shared = ShelfStore()
    private static let key = "shelfItems"

    private(set) var items: [ShelfItem]

    private init() {
        items = (UserDefaults.standard.data(forKey: Self.key))
            .flatMap { try? JSONDecoder().decode([ShelfItem].self, from: $0) } ?? []
    }

    func add(_ urls: [URL]) {
        for url in urls where url.isFileURL && !items.contains(where: { $0.path == url.path }) {
            items.insert(ShelfItem(path: url.path), at: 0)
        }
        save()
    }

    func remove(_ item: ShelfItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    func clear() {
        items.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

struct ShelfModule: NotchModule {
    let id = "shelf"
    var title: String { L("Shelf") }
    var tabTitle: String { L("Shelf") }
    let symbol = "tray"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        let count = ShelfStore.shared.items.count
        return [RailGauge(id: "shelf", moduleID: id, symbol: symbol, value: min(1, Double(count) / 10),
                          label: "\(count)", caption: L("shelf"), tint: Theme.mint,
                          tooltip: [TooltipItem(count == 0 ? L("Shelf is empty") : Lp("1 item on the shelf", "%ld items on the shelf", count),
                                                detail: L("Drop files on the rail to keep them handy"), tint: Theme.mint)])]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(ShelfView(store: ShelfStore.shared))
    }
}

private struct ShelfView: View {
    let store: ShelfStore
    @State private var targeted = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if store.items.isEmpty {
                dropZone(large: true)
            } else {
                SectionHeader(title: Lp("1 item", "%ld items", store.items.count)) {
                    ConfirmButton(title: L("Clear"), confirmTitle: L("Confirm?")) { store.clear() }
                }
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(store.items) { item in ShelfRow(store: store, item: item) }
                    }
                }
                dropZone(large: false)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            store.add(urls)
            return !urls.isEmpty
        } isTargeted: { targeted = $0 }
    }

    private func dropZone(large: Bool) -> some View {
        VStack(spacing: large ? 10 : 4) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: large ? 30 : 15, weight: .light))
            Text(large ? L("Drop files here — or on the rail") : L("Drop more files here"))
                .font(.system(size: large ? 13 : 11, weight: .semibold))
            if large {
                Text(L("They stay here as references (nothing is moved). Drag them out to any app, upload or Finder window."))
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }
        }
        .foregroundStyle(targeted ? Theme.mint : Theme.faint)
        .frame(maxWidth: .infinity, maxHeight: large ? .infinity : nil)
        .padding(.vertical, large ? 0 : 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(targeted ? Theme.mint : Color.white.opacity(0.14), style: StrokeStyle(lineWidth: 1.4, dash: [6]))
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(targeted ? Theme.mint.opacity(0.08) : .clear))
        )
        .animation(Motion.hover, value: targeted)
    }
}

private struct ShelfRow: View {
    let store: ShelfStore
    let item: ShelfItem
    @State private var hovering = false

    var body: some View {
        let exists = item.exists
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: item.path))
                .resizable()
                .frame(width: 30, height: 30)
                .opacity(exists ? 1 : 0.35)
            VStack(alignment: .leading, spacing: 1) {
                Text(item.url.lastPathComponent).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                Text(exists ? details : L("Missing — moved or deleted"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(exists ? Theme.faint : Theme.orange)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 6)
            HStack(spacing: 4) {
                IconButton(symbol: "arrow.up.forward.app", help: L("Open")) { NSWorkspace.shared.open(item.url) }
                IconButton(symbol: "folder", help: L("Show in Finder")) { SystemActions.revealInFinder(item.path) }
                IconButton(symbol: "doc.on.doc", help: L("Copy path")) { SystemActions.copyPath(item.path) }
                IconButton(symbol: "xmark", help: L("Remove"), tint: Theme.red) { store.remove(item) }
            }
            .opacity(hovering ? 1 : 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(hovering ? Theme.card : .clear))
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .animation(Motion.hover, value: hovering)
        // Drag out: a real file URL, accepted by Finder, browsers, Slack, upload dialogs…
        .onDrag { NSItemProvider(contentsOf: item.url) ?? NSItemProvider() }
        .contextMenu {
            Button(L("Open")) { NSWorkspace.shared.open(item.url) }
            Button(L("Show in Finder")) { SystemActions.revealInFinder(item.path) }
            Button(L("Copy path")) { SystemActions.copyPath(item.path) }
            Divider()
            Button(L("Remove"), role: .destructive) { store.remove(item) }
        }
    }

    private var details: String {
        let folder = Format.abbreviatingHome(item.url.deletingLastPathComponent().path)
        guard let size = (try? FileManager.default.attributesOfItem(atPath: item.path))?[.size] as? UInt64,
              !item.url.hasDirectoryPath else { return folder }
        return "\(Format.bytes(size)) · \(folder)"
    }
}
