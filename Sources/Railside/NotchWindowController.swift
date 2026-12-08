import AppKit
import RailsideUI
import SwiftUI

/// Borderless, non-activating panel that floats above normal windows on every Space,
/// including full-screen apps. Clicking it never steals focus from the app you're in.
final class NotchPanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        backgroundColor = .clear
        isOpaque = false
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        animationBehavior = .none
        collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
    }

    // Needed so the search field in the Processes tab can receive keystrokes.
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class NotchWindowController {
    let panel = NotchPanel()
    private let store: MonitorStore
    private let state: NotchState
    private let hosting: NSHostingView<NotchRootView>
    private var monitors: [Any] = []
    private var autoHideTimer: Timer?
    private let tooltips = TooltipController()
    private var awayTime: TimeInterval = 0
    private var edgeTime: TimeInterval = 0
    private var ticks = 0
    private var holidayLightsShown = false
    private(set) var isVisible = false

    private static let autoHideTick: TimeInterval = 0.05

    init(store: MonitorStore, state: NotchState) {
        self.store = store
        self.state = state
        hosting = NSHostingView(rootView: NotchRootView(store: store, state: state))
        hosting.sizingOptions = [] // the window frame is computed by NotchLayout
        panel.contentView = hosting

        state.onLayoutChange = { [weak self] in self?.layout() }

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.layout() }
        }

        // Click anywhere outside → collapse. Global monitors only see events of other apps.
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
            MainActor.assumeIsolated { self?.state.close() }
        }) { monitors.append(monitor) }

        // Esc closes the panel when it has focus.
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
            guard event.keyCode == 53 else { return event }
            MainActor.assumeIsolated { self?.state.close() }
            return nil
        }) { monitors.append(monitor) }

        let timer = Timer(timeInterval: Self.autoHideTick, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        autoHideTimer = timer
    }

    func show() {
        layout()
        panel.orderFrontRegardless()
        isVisible = true
    }

    func hide() {
        tooltips.hide()
        state.close()
        panel.orderOut(nil)
        isVisible = false
    }

    /// Glue the window to the chosen edge of the chosen display, vertically centered.
    /// Called only between animations (see `NotchState`), never during one.
    func layout() {
        guard let screen = state.settings.screen else { return }
        let size = NotchLayout.size(state: state, store: store)
        let frame = screen.frame
        let visible = screen.visibleFrame
        let x = state.settings.edge == .right ? frame.maxX - size.width : frame.minX
        let origin = CGPoint(x: x, y: (visible.midY - size.height / 2).rounded())
        panel.setFrame(CGRect(origin: origin, size: size), display: false)
        hosting.layoutSubtreeIfNeeded()
        panel.displayIfNeeded()
    }

    /// One 50 ms poll drives tooltips, hover highlights, the ⌥ edit mode and auto-hide.
    /// Polling is cheap and, unlike hover events, works even when Railside isn't the active app.
    private func tick() {
        let option = NSEvent.modifierFlags.contains(.option) || Self.debugOption
        if state.optionKeyDown != option { state.optionKeyDown = option }

        let hovered = tooltips.update(anchors: state.tooltipAnchors, in: panel, mouse: debugMouse() ?? NSEvent.mouseLocation,
                                      edge: state.settings.edge, includeSide: !state.isExpanded && !state.isRailHidden,
                                      tick: Self.autoHideTick)
        if state.hoveredTooltipID != hovered { state.hoveredTooltipID = hovered }

        // Once a minute: the holiday season may have started or ended (window needs room for bulbs).
        ticks += 1
        if ticks % 1200 == 1, state.showsHolidayLights != holidayLightsShown {
            holidayLightsShown = state.showsHolidayLights
            layout()
        }

        autoHideTick()
    }

    // Dev conveniences to check visuals without touching the real cursor/keyboard:
    //   RAILSIDE_HOVER=<tooltip anchor id, e.g. gauge-cpu-ram>   RAILSIDE_OPTION=1
    private static let debugHoverID = ProcessInfo.processInfo.environment["RAILSIDE_HOVER"]
    private static let debugOption = ProcessInfo.processInfo.environment["RAILSIDE_OPTION"] != nil

    private func debugMouse() -> NSPoint? {
        guard let id = Self.debugHoverID, let anchor = state.tooltipAnchors.first(where: { $0.id == id }) else { return nil }
        return NSPoint(x: panel.frame.minX + anchor.frame.midX, y: panel.frame.maxY - anchor.frame.midY)
    }

    /// Hides the rail when the mouse is away, reveals it when the cursor rests on the edge.
    private func autoHideTick() {
        guard isVisible else { return }
        let settings = state.settings
        guard settings.autoHide else {
            if state.isRailHidden { state.revealRail() }
            awayTime = 0
            edgeTime = 0
            return
        }

        let mouse = NSEvent.mouseLocation
        let frame = panel.frame
        if state.isRailHidden {
            // Reveal when the cursor rests on the screen edge, within the reveal area (Settings → Side rail).
            awayTime = 0
            let nearEdge = frame.insetBy(dx: -4, dy: 0).minX <= mouse.x && mouse.x <= frame.insetBy(dx: -4, dy: 0).maxX
            let screen = panel.screen?.frame ?? frame
            let inZone = settings.revealZone == 0
                ? (screen.minY...screen.maxY).contains(mouse.y)
                : abs(mouse.y - frame.midY) <= settings.revealZone / 2
            if nearEdge && inZone {
                edgeTime += Self.autoHideTick
                if edgeTime >= settings.revealDelay {
                    edgeTime = 0
                    state.revealRail()
                }
            } else {
                edgeTime = 0
            }
        } else if !state.isExpanded {
            edgeTime = 0
            if frame.insetBy(dx: -24, dy: -24).contains(mouse) {
                awayTime = 0
            } else {
                awayTime += Self.autoHideTick
                if awayTime >= settings.hideDelay {
                    awayTime = 0
                    state.hideRail()
                }
            }
        } else {
            awayTime = 0
            edgeTime = 0
        }
    }
}
