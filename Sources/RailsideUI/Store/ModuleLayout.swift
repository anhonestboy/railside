import Foundation
import Observation

/// One row of the "Sections" setting: a module, whether it's shown, and whether it shares
/// the ring of the module above it.
public struct ModuleSlotItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var visible: Bool
    /// Joined modules share one rail ring and appear as tabs in the panel.
    public var joinsPrevious: Bool
}

/// User-configurable order, visibility and grouping of the modules. Persisted in UserDefaults.
@MainActor
@Observable
public final class ModuleLayout {
    public static let shared = ModuleLayout()

    public private(set) var items: [ModuleSlotItem]
    @ObservationIgnored public var onChange: (() -> Void)?

    private static let key = "moduleLayout"

    /// Default rail: 5 rings. Modules without live metrics share rings.
    public static let defaultItems: [ModuleSlotItem] = [
        ("health", false), ("dev", true),
        ("processes", false),
        ("sensors", false),
        ("apps", false), ("folders", true),
        ("shelf", false), ("clipboard", true), ("notes", true), ("tools", true),
    ].map { ModuleSlotItem(id: $0.0, visible: true, joinsPrevious: $0.1) }

    private init() {
        let defaults = UserDefaults.standard
        var loaded: [ModuleSlotItem]
        if let data = defaults.data(forKey: Self.key),
           let saved = try? JSONDecoder().decode([ModuleSlotItem].self, from: data) {
            loaded = saved
        } else {
            loaded = Self.defaultItems
            // Legacy setting from the first versions (module on/off only).
            let disabled = Set(defaults.stringArray(forKey: "disabledModules") ?? [])
            for index in loaded.indices where disabled.contains(loaded[index].id) { loaded[index].visible = false }
        }
        // Reconcile with the modules this build knows: drop unknown, append new ones.
        let known = ModuleRegistry.builtIn.map(\.id)
        loaded.removeAll { !known.contains($0.id) }
        for id in known where !loaded.contains(where: { $0.id == id }) {
            loaded.append(Self.defaultItems.first { $0.id == id } ?? ModuleSlotItem(id: id, visible: true, joinsPrevious: false))
        }
        items = loaded
    }

    // MARK: Editing

    public func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        items.move(fromOffsets: source, toOffset: destination)
        commit()
    }

    public func setVisible(_ id: String, _ visible: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        // Keep at least one module on the rail.
        if !visible && items.filter(\.visible).count <= 1 { return }
        items[index].visible = visible
        commit()
    }

    public func setJoinsPrevious(_ id: String, _ joins: Bool) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].joinsPrevious = joins
        commit()
    }

    public func reset() {
        items = Self.defaultItems.filter { item in ModuleRegistry.builtIn.contains { $0.id == item.id } }
        commit()
    }

    // MARK: Reading

    /// Visible modules grouped into rail slots, in user order.
    public func groups(of modules: [any NotchModule]) -> [[any NotchModule]] {
        var result: [[any NotchModule]] = []
        for item in items where item.visible {
            guard let module = modules.first(where: { $0.id == item.id }) else { continue }
            if item.joinsPrevious, !result.isEmpty {
                result[result.count - 1].append(module)
            } else {
                result.append([module])
            }
        }
        return result
    }

    private func commit() {
        if let data = try? JSONEncoder().encode(items) { UserDefaults.standard.set(data, forKey: Self.key) }
        onChange?()
    }
}
