import SwiftUI

// Custom tooltips, drawn in the notch's own style.
//
// Views declare tooltips with `.notchTooltip(…)`; their frames travel up as a preference to
// `NotchState.tooltipAnchors`. The AppKit side polls the mouse (same timer as auto-hide),
// finds the anchor under the cursor and shows a `TooltipBubble` in its own small window,
// so bubbles are never clipped by the rail's narrow window and appear fast.

public struct TooltipItem: Equatable, Sendable {
    public var title: String
    public var detail: String?
    /// Colored dot, matching the ring the line describes.
    public var tint: Color?

    public init(_ title: String, detail: String? = nil, tint: Color? = nil) {
        self.title = title
        self.detail = detail
        self.tint = tint
    }
}

public struct TooltipContent: Equatable, Sendable {
    public enum Placement: Sendable { case side, above }

    public var items: [TooltipItem]
    public var placement: Placement
    /// Hover time before the bubble appears (skipped while another bubble was just visible).
    public var delay: TimeInterval

    public init(items: [TooltipItem], placement: Placement = .above, delay: TimeInterval = 0.45) {
        self.items = items
        self.placement = placement
        self.delay = delay
    }

    public static func text(_ text: String) -> TooltipContent {
        TooltipContent(items: [TooltipItem(text)])
    }
}

public struct TooltipAnchor: Equatable, Sendable {
    public let id: String
    /// Frame in the window's SwiftUI global space (origin top-left).
    public let frame: CGRect
    public let content: TooltipContent
}

struct TooltipAnchorsKey: PreferenceKey {
    static let defaultValue: [TooltipAnchor] = []
    static func reduce(value: inout [TooltipAnchor], nextValue: () -> [TooltipAnchor]) {
        value.append(contentsOf: nextValue())
    }
}

extension View {
    /// Notch-styled tooltip. `id` defaults to the text, which is unique enough for buttons.
    func notchTooltip(id: String? = nil, _ content: TooltipContent) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(
                    key: TooltipAnchorsKey.self,
                    value: [TooltipAnchor(id: id ?? content.items.map(\.title).joined(separator: "|"),
                                          frame: proxy.frame(in: .global), content: content)]
                )
            }
        )
    }

    func notchTooltip(_ text: String) -> some View {
        notchTooltip(.text(text))
    }
}

public enum TooltipArrow: Sendable { case none, leading, trailing }

/// The bubble. Includes a transparent margin for its shadow (`TooltipBubble.margin`).
public struct TooltipBubble: View {
    public static let margin: CGFloat = 10
    /// Widest bubble (window size, margins included). Longer text wraps.
    public static let maxWindowWidth: CGFloat = 330

    let content: TooltipContent
    let arrow: TooltipArrow

    public init(content: TooltipContent, arrow: TooltipArrow) {
        self.content = content
        self.arrow = arrow
    }

    private var isSimple: Bool {
        content.items.count == 1 && content.items[0].detail == nil && content.items[0].tint == nil
    }

    public var body: some View {
        HStack(spacing: 0) {
            if arrow == .leading { BubbleArrow(pointsRight: false) }
            VStack(alignment: .leading, spacing: 7) {
                ForEach(Array(content.items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .top, spacing: 7) {
                        if let tint = item.tint {
                            Circle().fill(tint).frame(width: 7, height: 7).padding(.top, 4)
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title)
                                .font(.system(size: isSimple ? 11.5 : 12, weight: isSimple ? .medium : .semibold))
                                .foregroundStyle(.white)
                            if let detail = item.detail {
                                Text(detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.white.opacity(0.6))
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, 11)
            .padding(.vertical, isSimple ? 6 : 9)
            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.tooltip))
            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5))
            if arrow == .trailing { BubbleArrow(pointsRight: true) }
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.35), radius: 7, y: 3)
        .padding(Self.margin)
        .environment(\.colorScheme, .dark)
    }
}

private struct BubbleArrow: View {
    let pointsRight: Bool

    var body: some View {
        Path { p in
            if pointsRight {
                p.move(to: CGPoint(x: 0, y: 0))
                p.addLine(to: CGPoint(x: 6, y: 6))
                p.addLine(to: CGPoint(x: 0, y: 12))
            } else {
                p.move(to: CGPoint(x: 6, y: 0))
                p.addLine(to: CGPoint(x: 0, y: 6))
                p.addLine(to: CGPoint(x: 6, y: 12))
            }
            p.closeSubpath()
        }
        .fill(Theme.tooltip)
        .frame(width: 6, height: 12)
        .padding(pointsRight ? .leading : .trailing, -0.5) // overlap the hairline
    }
}
