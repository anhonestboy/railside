import Foundation
import Observation
import RailsideCore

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
        // Reconcile with the modules this build knows. Plugin slots are kept even before the
        // plugins are loaded, so their place survives a restart or a missing folder.
        loaded = ModuleSlots.reconcile(loaded, builtIn: ModuleRegistry.builtIn.map(\.id), defaults: Self.defaultItems,
                                       plugins: PluginStore.shared.plugins.map(\.moduleID))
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
        let builtIn = ModuleRegistry.builtIn.map(\.id)
        items = ModuleSlots.reconcile(Self.defaultItems.filter { builtIn.contains($0.id) }, builtIn: builtIn,
                                      defaults: Self.defaultItems, plugins: PluginStore.shared.plugins.map(\.moduleID))
        commit()
    }

    /// Plugins appeared, disappeared or changed: add slots for new ones and refresh the rail
    /// (a missing plugin keeps its slot but no longer has a ring).
    public func pluginsChanged() {
        let reconciled = ModuleSlots.reconcile(items, builtIn: ModuleRegistry.builtIn.map(\.id), defaults: Self.defaultItems,
                                               plugins: PluginStore.shared.plugins.map(\.moduleID))
        if reconciled != items {
            items = reconciled
            commit()
        } else {
            onChange?()
        }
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
