import AppKit
import RailsideUI
import SwiftUI

/// Shows `TooltipBubble`s in a dedicated click-through window, driven by mouse polling.
/// Feels like macOS: a short delay for the first bubble, then instant while moving
/// between anchors ("warm" state).
@MainActor
final class TooltipController {
    private let window: NSPanel
    private let hosting: NSHostingController<TooltipBubble>
    private var currentID: String?
    private var currentContent: TooltipContent?
    private var candidateID: String?
    private var candidateTime: TimeInterval = 0
    private var lastHidden = Date.distantPast

    private static let warmWindow: TimeInterval = 0.6

    init() {
        window = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        window.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.ignoresMouseEvents = true
        window.hidesOnDeactivate = false
        window.animationBehavior = .none
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        hosting = NSHostingController(rootView: TooltipBubble(content: TooltipContent(items: []), arrow: .none))
        hosting.sizingOptions = [] // we size the window ourselves, see `measure()`
        window.contentView = hosting.view
    }

    /// Returns the id of the anchor under the mouse (for hover highlights), or nil.
    func update(anchors: [TooltipAnchor], in host: NSWindow, mouse: NSPoint, edge: NotchEdge,
                includeSide: Bool, tick: TimeInterval) -> String? {
        let frame = host.frame
        guard host.isVisible, frame.contains(mouse) else { hide(); return nil }
        let local = CGPoint(x: mouse.x - frame.minX, y: frame.maxY - mouse.y)
        let hit = anchors
            .filter { includeSide || $0.content.placement != .side }
            .filter { $0.frame.contains(local) && !$0.content.items.isEmpty }
            .min { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        guard let hit else { hide(); return nil }

        if hit.id == currentID {
            if hit.content != currentContent { present(hit, host: host, edge: edge) } // live values
            return hit.id
        }
        if candidateID != hit.id {
            candidateID = hit.id
            candidateTime = 0
        }
        candidateTime += tick
        let warm = currentID != nil || Date().timeIntervalSince(lastHidden) < Self.warmWindow
        if warm || candidateTime >= hit.content.delay {
            present(hit, host: host, edge: edge)
        }
        return hit.id
    }

    func hide() {
        candidateID = nil
        candidateTime = 0
        guard currentID != nil else { return }
        currentID = nil
        currentContent = nil
        lastHidden = Date()
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.08
            window.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                if self?.currentID == nil { self?.window.orderOut(nil) }
            }
        })
    }

    /// Natural width for short tooltips; long ones wrap at `maxWindowWidth` and grow in height.
    /// (`fittingSize` reports the single-line height of wrapping text, which clipped bubbles.)
    private func measure() -> CGSize {
        let unbounded = CGFloat.greatestFiniteMagnitude
        let natural = hosting.sizeThatFits(in: CGSize(width: unbounded, height: unbounded))
        guard natural.width > TooltipBubble.maxWindowWidth else { return natural.rounded }
        return hosting.sizeThatFits(in: CGSize(width: TooltipBubble.maxWindowWidth, height: unbounded)).rounded
    }

    private func present(_ anchor: TooltipAnchor, host: NSWindow, edge: NotchEdge) {
        let side = anchor.content.placement == .side
        let arrow: TooltipArrow = side ? (edge == .right ? .trailing : .leading) : .none
        hosting.rootView = TooltipBubble(content: anchor.content, arrow: arrow)
        let size = measure()
        let margin = TooltipBubble.margin
        let screen = host.screen ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .infinite

        // Anchor in screen coordinates (bottom-left origin).
        let a = CGRect(x: host.frame.minX + anchor.frame.minX,
                       y: host.frame.maxY - anchor.frame.maxY,
                       width: anchor.frame.width, height: anchor.frame.height)
        var origin: CGPoint
        if side {
            let gap: CGFloat = 10 // clears the black rail
            origin = CGPoint(x: edge == .right ? a.minX - gap - (size.width - margin) : a.maxX + gap - margin,
                             y: a.midY - size.height / 2)
        } else {
            origin = CGPoint(x: a.midX - size.width / 2, y: a.maxY + 4 - margin)
            if origin.y + size.height - margin > visible.maxY { origin.y = a.minY - 4 - size.height + margin }
            origin.x = min(max(origin.x, visible.minX - margin), visible.maxX - size.width + margin)
        }
        window.setFrame(CGRect(origin: origin, size: size), display: true)

        if currentID == nil {
            window.alphaValue = 0
            window.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.12
                window.animator().alphaValue = 1
            }
        }
        currentID = anchor.id
        currentContent = anchor.content
        candidateID = nil
    }
}

private extension CGSize {
    var rounded: CGSize { CGSize(width: width.rounded(.up), height: height.rounded(.up)) }
}
