import RailsideCore
import SwiftUI

/// The black notch glued to the right screen edge, with concave flares top and bottom
/// so it looks like it grows out of the bezel. The same shape is used collapsed (the rail)
/// and expanded (rail + panel): SwiftUI interpolates its frame and corner radius, which
/// gives the "Dynamic Island" morph. Mirror it with `scaleEffect(x: -1)` for the left edge.
struct RailShape: Shape {
    var flare: CGFloat
    var corner: CGFloat

    var animatableData: CGFloat {
        get { corner }
        set { corner = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        let flare = min(self.flare, h / 4)
        let corner = max(0, min(self.corner, w - flare, (h - flare * 2) / 2))
        let top = flare, bottom = h - flare
        let k: CGFloat = 0.5523 // cubic Bézier circle approximation
        var p = Path()
        p.move(to: CGPoint(x: w, y: 0))
        p.addCurve(to: CGPoint(x: w - flare, y: top),
                   control1: CGPoint(x: w, y: flare * k),
                   control2: CGPoint(x: w - flare * (1 - k), y: top))
        p.addLine(to: CGPoint(x: corner, y: top))
        p.addCurve(to: CGPoint(x: 0, y: top + corner),
                   control1: CGPoint(x: corner * (1 - k), y: top),
                   control2: CGPoint(x: 0, y: top + corner * (1 - k)))
        p.addLine(to: CGPoint(x: 0, y: bottom - corner))
        p.addCurve(to: CGPoint(x: corner, y: bottom),
                   control1: CGPoint(x: 0, y: bottom - corner * (1 - k)),
                   control2: CGPoint(x: corner * (1 - k), y: bottom))
        p.addLine(to: CGPoint(x: w - flare, y: bottom))
        p.addCurve(to: CGPoint(x: w, y: h),
                   control1: CGPoint(x: w - flare * (1 - k), y: bottom),
                   control2: CGPoint(x: w, y: h - flare * k))
        p.closeSubpath()
        return p
    }
}

/// The column of rings. It has no background: the notch shape behind it is drawn by the root view.
struct RailGaugesView: View {
    let gauges: [RailGauge]
    let selectedModuleID: String?
    let hoveredTooltipID: String?
    let onTap: (RailGauge) -> Void

    var body: some View {
        VStack(spacing: Metrics.gaugeSpacing) {
            ForEach(gauges) { gauge in
                GaugeButton(gauge: gauge, isSelected: gauge.moduleID == selectedModuleID,
                            isHovered: hoveredTooltipID == GaugeButton.tooltipID(gauge)) { onTap(gauge) }
            }
        }
        .padding(.vertical, Metrics.railVerticalPadding)
        .frame(width: Metrics.railWidth)
    }
}

private struct GaugeButton: View {
    let gauge: RailGauge
    let isSelected: Bool
    /// Driven by the AppKit mouse poller, reliable even when Railside isn't the active app.
    let isHovered: Bool
    let action: () -> Void

    static func tooltipID(_ gauge: RailGauge) -> String { "gauge-\(gauge.id)" }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 2) {
                ZStack {
                    RingGauge(value: gauge.value, tint: gauge.tint)
                    if let inner = gauge.inner {
                        RingGauge(value: inner.value, tint: inner.tint, lineWidth: 3, size: 25)
                    }
                    Image(systemName: gauge.symbol)
                        .font(.system(size: gauge.inner == nil ? 13 : 10, weight: .semibold))
                        .foregroundStyle(.white)
                }
                .overlay(alignment: .topTrailing) {
                    if let badge = gauge.badge, badge > 0 {
                        Text(verbatim: "\(badge)")
                            .font(.system(size: 9.5, weight: .heavy))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 16, minHeight: 16)
                            .background(Capsule().fill(Theme.orange))
                            .overlay(Capsule().stroke(Color.black, lineWidth: 2))
                            .offset(x: 6, y: -4)
                    }
                }
                if NotchSettings.shared.showsRingValues {
                Group {
                    if let second = gauge.inner?.label {
                        // Two values, each in its ring's color: outer · inner.
                        HStack(spacing: 2) {
                            Text(gauge.label).foregroundStyle(gauge.tint)
                            Text(verbatim: "·").foregroundStyle(Theme.faint)
                            Text(second).foregroundStyle(gauge.inner?.tint ?? .white)
                        }
                        .font(.system(size: 11, weight: .semibold))
                    } else {
                        Text(gauge.label)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white)
                    }
                }
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                }
            }
            .frame(width: Metrics.railWidth - 12, height: Metrics.gaugeHeight)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isSelected ? Theme.selected : isHovered ? Color.white.opacity(0.07) : .clear)
                    .animation(Motion.hover, value: isSelected)
                    .animation(Motion.hover, value: isHovered)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .notchTooltip(id: Self.tooltipID(gauge), TooltipContent(items: gauge.tooltip, placement: .side, delay: 0.2))
        .accessibilityLabel(gauge.caption)
        .accessibilityValue(gauge.tooltip.map(\.title).joined(separator: ", "))
    }
}
