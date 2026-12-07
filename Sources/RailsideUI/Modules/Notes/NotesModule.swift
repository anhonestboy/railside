import AppKit
import Observation
import RailsideCore
import SwiftUI

struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var text = ""
    var updated = Date()

    var title: String {
        let line = text.split(separator: "\n", omittingEmptySubsequences: true).first.map(String.init) ?? ""
        let trimmed = line.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#-* "))
        return trimmed.isEmpty ? L("New note") : String(trimmed.prefix(40))
    }
}

/// Quick notes, saved as JSON in ~/Library/Application Support/Railside/notes.json.
@MainActor
@Observable
final class NotesStore {
    static let shared = NotesStore()

    private(set) var notes: [Note]
    var selectedID: UUID?
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Railside", isDirectory: true).appendingPathComponent("notes.json")
    }

    private init() {
        notes = (try? Data(contentsOf: Self.fileURL)).flatMap { try? JSONDecoder().decode([Note].self, from: $0) } ?? []
        selectedID = notes.first?.id
    }

    var selected: Note? { notes.first { $0.id == selectedID } }

    func text(for id: UUID) -> String { notes.first { $0.id == id }?.text ?? "" }

    func update(_ id: UUID, text: String) {
        guard let index = notes.firstIndex(where: { $0.id == id }), notes[index].text != text else { return }
        notes[index].text = text
        notes[index].updated = Date()
        scheduleSave()
    }

    @discardableResult
    func create() -> Note {
        let note = Note()
        notes.insert(note, at: 0)
        selectedID = note.id
        scheduleSave()
        return note
    }

    func delete(_ id: UUID) {
        notes.removeAll { $0.id == id }
        if selectedID == id { selectedID = notes.first?.id }
        scheduleSave()
    }

    /// Debounced: typing doesn't hit the disk on every keystroke.
    private func scheduleSave() {
        saveTask?.cancel()
        let snapshot = notes
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            let url = Self.fileURL
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: url, options: .atomic) }
        }
    }
}

struct NotesModule: NotchModule {
    let id = "notes"
    var title: String { L("Quick notes") }
    var tabTitle: String { L("Notes") }
    let symbol = "note.text"

    func gauges(_ context: ModuleContext) -> [RailGauge] {
        let store = NotesStore.shared
        return [RailGauge(id: "notes", moduleID: id, symbol: symbol, value: 0,
                          label: "\(store.notes.count)", caption: L("notes"), tint: Theme.orange,
                          tooltip: [TooltipItem(Lp("1 note", "%ld notes", store.notes.count),
                                                detail: store.notes.first?.title, tint: Theme.orange)])]
    }

    func content(_ context: ModuleContext) -> AnyView {
        AnyView(NotesView(store: NotesStore.shared))
    }
}

private struct NotesView: View {
    @Bindable var store: NotesStore

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Button { store.create() } label: {
                    Label(L("New note"), systemImage: "square.and.pencil")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.card))
                }
                .buttonStyle(.plain)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(store.notes) { note in
                            NoteRow(note: note, selected: note.id == store.selectedID) { store.selectedID = note.id }
                                .contextMenu {
                                    Button(L("Copy")) {
                                        NSPasteboard.general.clearContents()
                                        NSPasteboard.general.setString(note.text, forType: .string)
                                    }
                                    Button(L("Delete"), role: .destructive) { store.delete(note.id) }
                                }
                        }
                    }
                }
            }
            .frame(width: 138)

            if let id = store.selectedID {
                NoteEditor(store: store, id: id).id(id)
            } else {
                EmptyStateView(symbol: "note.text", title: L("No notes"), message: L("Jot down a command, a URL, a todo."))
                    .onTapGesture { store.create() }
            }
        }
        .onAppear { if store.notes.isEmpty { store.create() } }
    }
}

private struct NoteRow: View {
    let note: Note
    let selected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 1) {
                Text(note.title).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(note.updated.formatted(.relative(presentation: .named)))
                    .font(.system(size: 10)).foregroundStyle(Theme.faint).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(selected ? Theme.selected : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

private struct NoteEditor: View {
    let store: NotesStore
    let id: UUID
    @State private var text = ""

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            TextEditor(text: $text)
                .font(.system(size: 13))
                .scrollContentBackground(.hidden)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.card))
                .onChange(of: text) { _, newValue in store.update(id, text: newValue) }
            HStack(spacing: 4) {
                Text(Lp("1 character", "%ld characters", text.count)).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                Spacer()
                CopyButton(text: text)
                IconButton(symbol: "trash", help: L("Delete note"), tint: Theme.red) { store.delete(id) }
            }
        }
        .onAppear { text = store.text(for: id) }
    }
}
