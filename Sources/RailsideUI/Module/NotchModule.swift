import RailsideCore
import SwiftUI

/// A second, concentric ring drawn inside the main one.
public struct GaugeRing {
    public let value: Double
    public let tint: Color
    /// Value shown next to the main label, in the ring's color (e.g. RAM next to CPU).
    public let label: String?

    public init(value: Double, tint: Color, label: String? = nil) {
        self.value = value
        self.tint = tint
        self.label = label
    }
}

/// A compact indicator shown in the rail. One ring can carry two metrics
/// (outer + inner ring), so the rail stays short as modules are added.
public struct RailGauge: Identifiable {
    public let id: String
    public let moduleID: String
    public let symbol: String
    /// 0...1 fill of the outer ring.
    public let value: Double
    public let label: String
    /// Short name, used for accessibility (VoiceOver) — not drawn.
    public let caption: String
    public let tint: Color
    public let badge: Int?
    public let inner: GaugeRing?
    /// Shown on hover (custom bubble). The rail has no text captions: details live here.
    public let tooltip: [TooltipItem]

    public init(id: String, moduleID: String, symbol: String, value: Double, label: String,
                caption: String, tint: Color, badge: Int? = nil, inner: GaugeRing? = nil,
                tooltip: [TooltipItem]? = nil) {
        self.tooltip = tooltip ?? [TooltipItem(caption, tint: tint)]
        self.id = id
        self.moduleID = moduleID
        self.symbol = symbol
        self.value = value
        self.label = label
        self.caption = caption
        self.tint = tint
        self.badge = badge
        self.inner = inner
    }
}

/// Everything a module needs to render: live data, navigation and shared actions.
@MainActor
public struct ModuleContext {
    public let store: MonitorStore
    public let state: NotchState
}

/// The extension point. Add a section to Railside by conforming to this protocol,
/// registering it in `ModuleRegistry.builtIn` and giving it a default slot in
/// `ModuleLayout.defaultItems` (users can then reorder, hide and join sections in Settings).
/// Sections that only show the result of an external script don't need code: see `PluginModule`.
@MainActor
public protocol NotchModule {
    /// Stable identifier, also used to persist enabled/disabled state.
    var id: String { get }
    var title: String { get }
    /// Short name (menus).
    var tabTitle: String { get }
    /// SF Symbol.
    var symbol: String { get }
    /// Rings on the rail. They are also the navigation: clicking one opens this module.
    func gauges(_ context: ModuleContext) -> [RailGauge]
    func content(_ context: ModuleContext) -> AnyView
}

public extension NotchModule {
    var tabTitle: String { title }
}

@MainActor
public enum ModuleRegistry {
    public static let builtIn: [any NotchModule] = [
        HealthModule(),
        DevServersModule(),
        ProcessesModule(),
        SensorsModule(),
        AppsModule(),
        FoldersModule(),
        ShelfModule(),
        ClipboardModule(),
        NotesModule(),
        ToolsModule(),
    ]

    /// Built-in sections plus the status plugins currently found on disk.
    public static var all: [any NotchModule] { builtIn + PluginStore.shared.modules }

    public static func module(id: String) -> (any NotchModule)? {
        all.first { $0.id == id }
    }
}
