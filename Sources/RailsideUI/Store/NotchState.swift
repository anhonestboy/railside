import AppKit
import Observation
import RailsideCore
import SwiftUI

/// UI state of the notch.
///
/// Two kinds of flags:
/// - *layout* flags (`windowExpanded`, `windowHandleOnly`) resize the AppKit window, without animation;
/// - *visual* flags (`isExpanded`, `isRailHidden`) drive scoped SwiftUI animations.
///
/// Growing: resize the window first, then flip the visual flag one frame later.
/// Shrinking: flip the visual flag, then resize the window once the animation has settled.
/// So the window frame never changes while something is animating, and nothing jumps.
@MainActor
@Observable
public final class NotchState {
    public var selectedModuleID: String {
        didSet { if let lead = groupLeadID(of: selectedModuleID) { lastSelectedInGroup[lead] = selectedModuleID } }
    }
    public private(set) var isExpanded = false
    public private(set) var windowExpanded = false
    public private(set) var isRailHidden = false
    public private(set) var windowHandleOnly = false
    public let layout = ModuleLayout.shared

    /// Rail slots, from the user's Sections setting (order, visibility, joined rings). When there
    /// are more than the screen can show, the last ones share the last ring (as tabs).
    public var groups: [[any NotchModule]] {
        let all = layout.groups(of: ModuleRegistry.all)
        let limit = Self.maxRings(on: settings.screen)
        guard all.count > limit else { return all }
        return Array(all.prefix(limit - 1)) + [all.suffix(from: limit - 1).flatMap { $0 }]
    }

    /// Rings that fit on the screen the rail is on.
    public static func maxRings(on screen: NSScreen?) -> Int {
        Metrics.maxRings(screenHeight: (screen ?? NSScreen.main)?.visibleFrame.height ?? 900)
    }
    /// Visible modules, in rail order.
    public var modules: [any NotchModule] { groups.flatMap { $0 } }
    /// Remembers the last tab used inside each group, keyed by the group's first module id.
    private var lastSelectedInGroup: [String: String] = [:]
    public let settings = NotchSettings.shared

    /// Tooltip anchors reported by the views (not observed: read by the AppKit poller).
    @ObservationIgnored public var tooltipAnchors: [TooltipAnchor] = []
    /// Anchor currently under the mouse, for hover highlights.
    public var hoveredTooltipID: String?
    /// ⌥ held: the Apps grid switches to edit mode while it's down.
    public var optionKeyDown = false

    @ObservationIgnored public var onLayoutChange: (() -> Void)?
    @ObservationIgnored public var onExpansionChange: ((Bool) -> Void)?
    @ObservationIgnored public var onOpenSettings: ((String?) -> Void)?

    private static let settleDelay: Duration = .milliseconds(480)
    private static let frameDelay: Duration = .milliseconds(24)

    public init() {
        selectedModuleID = ModuleLayout.shared.groups(of: ModuleRegistry.all).first?.first?.id ?? ""
        layout.onChange = { [weak self] in self?.layoutDidChange() }
    }

    private func layoutDidChange() {
        if !modules.contains(where: { $0.id == selectedModuleID }) { selectedModuleID = modules.first?.id ?? "" }
        onLayoutChange?()
    }

    /// `page`: "general", "rail", "sections", "updates", "about".
    public func openSettings(page: String? = nil) {
        close()
        onOpenSettings?(page)
    }

    // MARK: - Groups

    public func group(of moduleID: String) -> [any NotchModule]? {
        groups.first { group in group.contains { $0.id == moduleID } }
    }

    public func groupLeadID(of moduleID: String) -> String? {
        group(of: moduleID)?.first?.id
    }

    /// Modules sharing the panel with the selected one (shown as tabs when more than one).
    public var selectedGroup: [any NotchModule] {
        group(of: selectedModuleID) ?? []
    }

    /// One ring per slot. Single-module slots use the module's own gauges; multi-module slots
    /// combine the first two modules: outer ring + label from the first, inner ring + badge from the second.
    public func railGauges(_ context: ModuleContext) -> [RailGauge] {
        groups.flatMap { group -> [RailGauge] in
            guard let first = group.first else { return [] }
            // Only plugins: one ring for the worst of them (a failing backup must not hide behind a tab).
            let plugins = group.compactMap { $0 as? PluginModule }
            if group.count > 1, plugins.count == group.count, let combined = PluginModule.combinedGauge(plugins, context) {
                return [combined]
            }
            guard group.count > 1, let outer = first.gauges(context).first,
                  let inner = group[1].gauges(context).first else {
                return first.gauges(context)
            }
            return [RailGauge(
                id: "group-\(first.id)", moduleID: first.id, symbol: outer.symbol,
                value: outer.value, label: outer.label,
                caption: "\(outer.caption) · \(inner.caption)", tint: outer.tint,
                badge: inner.badge ?? outer.badge,
                inner: GaugeRing(value: inner.value, tint: inner.tint),
                tooltip: outer.tooltip + inner.tooltip
            )]
        }
    }

    /// Christmas lights around the notch: the user's setting and the season (Dec 1 – Jan 7).
    public var showsHolidayLights: Bool {
        settings.holidayLights && HolidaySeason.isActive()
    }

    public var selectedModule: (any NotchModule)? {
        modules.first { $0.id == selectedModuleID } ?? modules.first
    }

    // MARK: - Expansion

    public func open(_ moduleID: String? = nil) {
        if let moduleID, modules.contains(where: { $0.id == moduleID }) { selectedModuleID = moduleID }
        if isRailHidden { revealRail() }
        guard !isExpanded else { return }
        onExpansionChange?(true)

        if windowExpanded {
            isExpanded = true // reopened while still closing: the window is already big
        } else {
            windowExpanded = true
            onLayoutChange?()
            afterNextFrame { self.isExpanded = true }
        }
    }

    public func close() {
        guard isExpanded else { return }
        isExpanded = false
        onExpansionChange?(false)
        Task {
            try? await Task.sleep(for: Self.settleDelay)
            guard !isExpanded, windowExpanded else { return }
            windowExpanded = false
            onLayoutChange?()
        }
    }

    /// Rail tap: toggles the slot containing `moduleID`, reopening the tab last used in it.
    public func toggle(_ moduleID: String? = nil) {
        guard let moduleID else {
            isExpanded ? close() : open()
            return
        }
        let lead = groupLeadID(of: moduleID)
        if isExpanded && lead == groupLeadID(of: selectedModuleID) {
            close()
        } else {
            open(lead.flatMap { lastSelectedInGroup[$0] } ?? moduleID)
        }
    }

    // MARK: - Auto-hide

    public func hideRail() {
        guard !isRailHidden, !isExpanded, !windowExpanded else { return }
        isRailHidden = true
        Task {
            try? await Task.sleep(for: Self.settleDelay)
            guard isRailHidden, !windowHandleOnly else { return }
            windowHandleOnly = true
            onLayoutChange?()
        }
    }

    public func revealRail() {
        guard isRailHidden else { return }
        if windowHandleOnly {
            windowHandleOnly = false
            onLayoutChange?()
            afterNextFrame { self.isRailHidden = false }
        } else {
            isRailHidden = false
        }
    }

    // MARK: - Navigation & configuration

    public func navigate(to action: HealthAction) {
        switch action {
        case .devServers: selectedModuleID = "dev"
        case .processes: selectedModuleID = "processes"
        case .sensors: selectedModuleID = "sensors"
        case .storage: SystemActions.openStorageSettings()
        }
    }

    public func settingsChanged() {
        onLayoutChange?()
    }

    private func afterNextFrame(_ body: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: Self.frameDelay)
            body()
        }
    }
}
