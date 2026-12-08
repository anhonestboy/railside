import Foundation

/// One row of the "Sections" setting: a module, whether it's shown, and whether it shares
/// the ring of the module above it.
public struct ModuleSlotItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var visible: Bool
    /// Joined modules share one rail ring and appear as tabs in the panel.
    public var joinsPrevious: Bool

    public init(id: String, visible: Bool, joinsPrevious: Bool) {
        self.id = id
        self.visible = visible
        self.joinsPrevious = joinsPrevious
    }
}

public enum ModuleSlots {
    /// Brings a saved layout in line with the modules that exist now:
    /// - built-in ids this build doesn't know are dropped;
    /// - plugin ids are kept even when the plugin isn't there (its place survives until it's back);
    /// - missing built-ins get their default slot, new plugins go at the end. The first plugin gets
    ///   its own ring, the next ones join it, so plugins don't make the rail grow.
    public static func reconcile(_ items: [ModuleSlotItem], builtIn: [String], defaults: [ModuleSlotItem],
                                 plugins: [String]) -> [ModuleSlotItem] {
        var result = items.filter { builtIn.contains($0.id) || $0.id.hasPrefix(Plugin.moduleIDPrefix) }
        var seen = Set<String>()
        result = result.filter { seen.insert($0.id).inserted }
        for id in builtIn where !result.contains(where: { $0.id == id }) {
            result.append(defaults.first { $0.id == id } ?? ModuleSlotItem(id: id, visible: true, joinsPrevious: false))
        }
        for id in plugins where !result.contains(where: { $0.id == id }) {
            let joins = result.last?.id.hasPrefix(Plugin.moduleIDPrefix) ?? false
            result.append(ModuleSlotItem(id: id, visible: true, joinsPrevious: joins))
        }
        return result
    }

    /// Rail slots, in order: visible, available modules; a module joins the ring of the one right
    /// above it only if that one is shown too. (A hidden or missing leader doesn't push its tabs
    /// into an unrelated ring: a plugin never ends up as a tab of Processes.)
    public static func groups(_ items: [ModuleSlotItem], available: Set<String>) -> [[String]] {
        var result: [[String]] = []
        var previousShown = false
        for item in items {
            guard item.visible, available.contains(item.id) else {
                previousShown = false
                continue
            }
            if item.joinsPrevious, previousShown, !result.isEmpty {
                result[result.count - 1].append(item.id)
            } else {
                result.append([item.id])
            }
            previousShown = true
        }
        return result
    }
}
