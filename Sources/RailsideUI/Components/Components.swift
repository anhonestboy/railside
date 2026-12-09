import AppKit
import RailsideCore
import SwiftUI

struct RingGauge: View {
    var value: Double
    var tint: Color
    var lineWidth: CGFloat = 3.5
    var size: CGFloat = 36

    var body: some View {
        ZStack {
            Circle().stroke(Theme.track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, value)))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(Motion.value, value: value)
        }
        .frame(width: size, height: size)
    }
}

struct StatTile: View {
    var label: String
    var value: String
    var unit: String? = nil
    var dot: Color? = nil
    var valueColor: Color = Theme.text

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                if let dot { Circle().fill(dot).frame(width: 6, height: 6) }
                Text(label).font(.system(size: 10.5)).foregroundStyle(Theme.muted).lineLimit(1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(.system(size: 17, weight: .semibold)).foregroundStyle(valueColor)
                if let unit { Text(unit).font(.system(size: 11)).foregroundStyle(Theme.muted).lineLimit(1) }
            }
            .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.card))
    }
}

struct SectionHeader<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .semibold))
                .tracking(0.7)
                .foregroundStyle(Theme.faint)
            Spacer()
            trailing()
        }
        .padding(.horizontal, 4)
        .padding(.top, 10)
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) {
        self.title = title
        self.trailing = { EmptyView() }
    }
}

struct UsageBar: View {
    var fraction: Double
    var tint: Color
    var height: CGFloat = 3

    var body: some View {
        let clamped = max(0, min(1, fraction))
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.track)
                Capsule()
                    .fill(tint)
                    .frame(width: proxy.size.width * clamped)
                    // Scoped to the value: layout changes (scrolling, resizing) never animate the bar.
                    .animation(Motion.value, value: clamped)
            }
        }
        .frame(height: height)
    }
}

struct Sparkline: View {
    var values: [Double]
    var tint: Color
    var range: ClosedRange<Double>? = nil

    var body: some View {
        GeometryReader { proxy in
            let points = normalized(in: proxy.size)
            ZStack {
                if points.count > 1 {
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: proxy.size.height))
                        points.forEach { path.addLine(to: $0) }
                        path.addLine(to: CGPoint(x: points.last!.x, y: proxy.size.height))
                        path.closeSubpath()
                    }
                    .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                    Path { path in
                        path.move(to: points[0])
                        points.dropFirst().forEach { path.addLine(to: $0) }
                    }
                    .stroke(tint, style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                } else {
                    Text(L("Collecting data…")).font(.system(size: 10.5)).foregroundStyle(Theme.faint)
                }
            }
        }
    }

    private func normalized(in size: CGSize) -> [CGPoint] {
        guard values.count > 1 else { return [] }
        let lower = range?.lowerBound ?? (values.min() ?? 0)
        let upper = range?.upperBound ?? (values.max() ?? 1)
        let span = max(upper - lower, 0.0001)
        let step = size.width / CGFloat(values.count - 1)
        return values.enumerated().map { index, value in
            let y = 1 - (min(max(value, lower), upper) - lower) / span
            return CGPoint(x: CGFloat(index) * step, y: 2 + CGFloat(y) * (size.height - 4))
        }
    }
}

struct IconButton: View {
    var symbol: String
    var help: String
    var tint: Color = Color.white.opacity(0.85)
    var action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.white.opacity(hovering ? 0.16 : 0.1)))
        }
        .buttonStyle(.plain)
        .notchTooltip(help)
        .onHover { hovering = $0 }
    }
}

/// A pill button that asks for a second click before running a destructive action.
struct ConfirmButton: View {
    var title: String
    var confirmTitle: String
    var destructive = true
    /// When set, the idle button is this icon (with `title` as its tooltip) and only the
    /// confirmation shows text: for rows that are short on room.
    var symbol: String? = nil
    var action: () -> Void
    @State private var armed = false

    var body: some View {
        Button {
            if armed {
                armed = false
                action()
            } else {
                armed = true
                Task {
                    try? await Task.sleep(for: .seconds(3))
                    armed = false
                }
            }
        } label: {
            Group {
                if let symbol, !armed {
                    Image(systemName: symbol)
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(fill))
                } else {
                    Text(armed ? confirmTitle : title)
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(fill))
                }
            }
            .foregroundStyle(destructive ? Theme.red : .white)
            .animation(Motion.hover, value: armed)
        }
        .buttonStyle(.plain)
        .help(symbol != nil && !armed ? title : "")
    }

    private var fill: Color {
        destructive ? Theme.red.opacity(armed ? 0.32 : 0.16) : Color.white.opacity(0.12)
    }
}

struct PillButton: View {
    var title: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(Color.white.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }
}

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 26, weight: .light)).foregroundStyle(Theme.faint)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(message).font(.system(size: 11.5)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 20)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
    }
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 12
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Theme.card))
    }
}

extension View {
    func card(padding: CGFloat = 12) -> some View { modifier(CardBackground(padding: padding)) }
}

/// Copy-to-clipboard button that confirms with a checkmark.
struct CopyButton: View {
    let text: String
    @State private var copied = false

    var body: some View {
        IconButton(symbol: copied ? "checkmark" : "doc.on.doc", help: copied ? L("Copied") : L("Copy"),
                   tint: copied ? Theme.green : Color.white.opacity(0.85)) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.2))
                copied = false
            }
        }
    }
}
