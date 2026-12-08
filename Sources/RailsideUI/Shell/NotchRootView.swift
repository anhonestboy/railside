import RailsideCore
import SwiftUI

/// Root of the notch window.
///
/// One black `RailShape` grows from rail size to panel size (spring), the rail rings stay
/// pinned to the screen edge, and the panel content fades in on top of the grown shape.
/// Everything is anchored to the screen edge and vertically centered, so resizing the window
/// (done by AppKit between animations) never moves anything on screen.
public struct NotchRootView: View {
    let store: MonitorStore
    let state: NotchState

    public init(store: MonitorStore, state: NotchState) {
        self.store = store
        self.state = state
    }

    public var body: some View {
        let context = ModuleContext(store: store, state: state)
        let edge = state.settings.edge
        let alignment: Alignment = edge == .right ? .trailing : .leading
        let anchor: UnitPoint = edge == .right ? .trailing : .leading
        let direction: CGFloat = edge == .right ? 1 : -1
        let expanded = state.isExpanded
        let gauges = state.railGauges(context)
        let railHeight = Metrics.railHeight(gauges: max(gauges.count, 1))
        let openHeight = Metrics.expandedHeight(railHeight: railHeight)

        ZStack(alignment: alignment) {
            // In handle-only mode the window is a few points wide: don't lay out the rail at all,
            // otherwise its 70 pt width pushes the handle outside the window.
            if !state.windowHandleOnly {
            ZStack(alignment: alignment) {
                RailShape(flare: Metrics.railFlare, corner: expanded ? Metrics.expandedCorner : Metrics.railCorner)
                    .fill(Color.black)
                    .overlay {
                        if state.showsHolidayLights {
                            HolidayLights(flare: Metrics.railFlare, corner: expanded ? Metrics.expandedCorner : Metrics.railCorner)
                        }
                    }
                    .scaleEffect(x: direction, y: 1)
                    .shadow(color: .black.opacity(expanded ? 0.38 : 0.22),
                            radius: expanded ? Metrics.expandedShadowRadius : Metrics.railShadowRadius,
                            x: -2 * direction, y: expanded ? 4 : 0)
                    .frame(width: expanded ? Metrics.expandedWidth : Metrics.railWidth,
                           height: expanded ? openHeight : railHeight)
                    .animation(Motion.morph, value: expanded)

                HStack(spacing: 0) {
                    if edge == .left { rail(gauges) }
                    if state.windowExpanded {
                        PanelContent(context: context)
                            .frame(width: Metrics.panelWidth, height: openHeight - Metrics.railFlare * 2)
                            .opacity(expanded ? 1 : 0)
                            .blur(radius: expanded ? 0 : 10)
                            .scaleEffect(expanded ? 1 : 0.94, anchor: anchor)
                            .animation(expanded ? Motion.contentIn : Motion.contentOut, value: expanded)
                    }
                    if edge == .right { rail(gauges) }
                }
            }
            .offset(x: state.isRailHidden ? direction * (Metrics.railWidth + Metrics.railShadowRoom) : 0)
            .animation(Motion.slide, value: state.isRailHidden)
            }

            // Thin handle left at the edge while the rail is auto-hidden.
            Capsule()
                .fill(Color.black.opacity(0.85))
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5))
                .frame(width: 4, height: Metrics.handleHeight - 24)
                .padding(edge == .right ? .trailing : .leading, 1)
                .opacity(state.isRailHidden && state.settings.showsHandle ? 1 : 0)
                .animation(Motion.hover, value: state.isRailHidden)
        }
        // minWidth/minHeight 0: take exactly the window size and let content overflow toward the edge.
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: alignment)
        .id(state.settings.language) // rebuild every string when the language changes
        .onPreferenceChange(TooltipAnchorsKey.self) { [state] anchors in
            MainActor.assumeIsolated { state.tooltipAnchors = anchors }
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(Theme.text)
    }

    private func rail(_ gauges: [RailGauge]) -> some View {
        RailGaugesView(gauges: gauges,
                       selectedModuleID: state.isExpanded ? state.groupLeadID(of: state.selectedModuleID) : nil,
                       hoveredTooltipID: state.hoveredTooltipID) { gauge in
            state.toggle(gauge.moduleID)
        }
        // "Drop it here": files dragged onto the rail go to the Shelf.
        .dropDestination(for: URL.self) { urls, _ in
            let files = urls.filter(\.isFileURL)
            guard !files.isEmpty, state.modules.contains(where: { $0.id == "shelf" }) else { return false }
            ShelfStore.shared.add(files)
            state.open("shelf")
            return true
        } isTargeted: { targeted in
            if targeted, state.modules.contains(where: { $0.id == "shelf" }) { state.open("shelf") }
        }
    }
}

/// Window sizes for each state, shared with the AppKit controller.
@MainActor
public enum NotchLayout {
    public static func size(state: NotchState, store: MonitorStore) -> CGSize {
        if state.windowHandleOnly {
            return CGSize(width: Metrics.handleWidth, height: Metrics.handleHeight)
        }
        let context = ModuleContext(store: store, state: state)
        let gaugeCount = state.railGauges(context).count
        let railHeight = Metrics.railHeight(gauges: max(gaugeCount, 1))
        let lights = state.showsHolidayLights ? Metrics.lightsRoom : 0 // bulbs hang outside the notch
        if state.windowExpanded {
            return CGSize(width: Metrics.expandedWidth + Metrics.shadowInset,
                          height: max(railHeight, Metrics.expandedHeight) + Metrics.shadowInset * 2)
        }
        return CGSize(width: Metrics.railWidth + Metrics.railShadowRoom + lights / 4, height: railHeight + lights * 2)
    }
}
