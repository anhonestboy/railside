import RailsideCore
import SwiftUI

/// Visual tokens. The notch is always dark, like the hardware notch it extends.
public enum Theme {
    static let panel = Color(red: 0.02, green: 0.02, blue: 0.025)
    static let card = Color.white.opacity(0.06)
    static let cardHover = Color.white.opacity(0.09)
    static let selected = Color.white.opacity(0.12)
    static let hairline = Color.white.opacity(0.08)
    static let track = Color.white.opacity(0.12)
    static let tooltip = Color(white: 0.075)

    static let text = Color.white
    static let muted = Color.white.opacity(0.58)
    static let faint = Color.white.opacity(0.34)

    static let green = Color(red: 0.19, green: 0.82, blue: 0.35)
    static let yellow = Color(red: 1.0, green: 0.84, blue: 0.04)
    static let orange = Color(red: 1.0, green: 0.62, blue: 0.04)
    static let red = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let blue = Color(red: 0.04, green: 0.52, blue: 1.0)
    static let teal = Color(red: 0.39, green: 0.82, blue: 1.0)
    static let purple = Color(red: 0.75, green: 0.35, blue: 0.95)
    static let link = Color(red: 0.37, green: 0.69, blue: 1.0)
    static let mint = Color(red: 0.4, green: 0.86, blue: 0.7)
    static let pink = Color(red: 1.0, green: 0.42, blue: 0.62)

    /// Green → orange → red by thresholds on a 0...1 value.
    static func level(_ value: Double, warn: Double, bad: Double) -> Color {
        value >= bad ? red : value >= warn ? orange : green
    }

    static func temperature(_ celsius: Double) -> Color {
        celsius >= 90 ? red : celsius >= 75 ? orange : celsius >= 55 ? yellow : green
    }

    static func score(_ score: Int) -> Color {
        score >= 85 ? green : score >= 65 ? yellow : score >= 45 ? orange : red
    }

    static func severity(_ severity: HealthSeverity) -> Color {
        switch severity {
        case .info: blue
        case .warning: orange
        case .critical: red
        }
    }

    static func framework(_ framework: DevFramework) -> (badge: String, foreground: Color, background: AnyShapeStyle) {
        switch framework {
        case .next: ("N", .black, AnyShapeStyle(Color.white))
        case .vite: ("V", .white, AnyShapeStyle(LinearGradient(colors: [Color(red: 0.25, green: 0.82, blue: 1), Color(red: 0.74, green: 0.2, blue: 1)], startPoint: .topLeading, endPoint: .bottomTrailing)))
        case .nuxt: ("Nx", .black, AnyShapeStyle(Color(red: 0.0, green: 0.86, blue: 0.51)))
        case .astro: ("A", .white, AnyShapeStyle(Color(red: 0.53, green: 0.25, blue: 0.95)))
        case .remix: ("R", .white, AnyShapeStyle(Color(white: 0.2)))
        case .storybook: ("S", .white, AnyShapeStyle(Color(red: 1, green: 0.28, blue: 0.52)))
        case .expo: ("E", .black, AnyShapeStyle(Color.white))
        case .angular: ("Ng", .white, AnyShapeStyle(Color(red: 0.86, green: 0.1, blue: 0.2)))
        case .webpack: ("W", .white, AnyShapeStyle(Color(red: 0.11, green: 0.47, blue: 0.75)))
        case .node: ("⬢", Color(red: 0.5, green: 0.86, blue: 0.42), AnyShapeStyle(Color(red: 0.12, green: 0.23, blue: 0.12)))
        case .bun: ("B", .black, AnyShapeStyle(Color(red: 0.98, green: 0.94, blue: 0.86)))
        case .deno: ("D", .white, AnyShapeStyle(Color(white: 0.15)))
        }
    }
}

enum Metrics {
    static let railWidth: CGFloat = 70
    static let railFlare: CGFloat = 30
    static let railCorner: CGFloat = 34
    static let expandedCorner: CGFloat = 32
    static let railVerticalPadding: CGFloat = 12
    /// Ring + value label, or a compact ring when values are hidden (Settings → Side rail).
    @MainActor static var gaugeHeight: CGFloat { NotchSettings.shared.showsRingValues ? 62 : 48 }
    static let gaugeSpacing: CGFloat = 4

    /// Content column that appears next to the rail when the notch expands.
    static let panelWidth: CGFloat = 440
    static let panelContentHeight: CGFloat = 590
    /// Transparent margin around the expanded notch. Must exceed the shadow's reach
    /// (≈ 2 × radius + offset) or the window edge clips it into a hard line.
    static let shadowInset: CGFloat = 48
    static let expandedShadowRadius: CGFloat = 16
    /// Same for the collapsed rail.
    static let railShadowRoom: CGFloat = 16
    static let railShadowRadius: CGFloat = 5

    /// Extra room around the collapsed rail while the holiday lights are on.
    static let lightsRoom: CGFloat = 18

    static let handleWidth: CGFloat = 6
    static let handleHeight: CGFloat = 96

    static var expandedWidth: CGFloat { railWidth + panelWidth }
    static var expandedHeight: CGFloat { panelContentHeight + railFlare * 2 }

    /// Height of the collapsed rail including its concave flares.
    @MainActor static func railHeight(gauges: Int) -> CGFloat {
        let content = CGFloat(gauges) * gaugeHeight + CGFloat(max(0, gauges - 1)) * gaugeSpacing
        return content + railVerticalPadding * 2 + railFlare * 2
    }

    /// The open panel is as tall as the rail when the rail is taller (many rings), so the rings
    /// never stick out of its outline.
    @MainActor static func expandedHeight(railHeight: CGFloat) -> CGFloat { max(expandedHeight, railHeight) }

    /// How many rings fit on a screen this tall (visible frame, minus a small margin).
    @MainActor static func maxRings(screenHeight: CGFloat) -> Int {
        let available = screenHeight - 24 - railVerticalPadding * 2 - railFlare * 2 + gaugeSpacing
        return max(3, Int(available / (gaugeHeight + gaugeSpacing)))
    }
}

/// Every animation in the app lives here, so motion stays consistent.
/// Animations are always *scoped* (`.animation(_:value:)` on the view that moves),
/// never global `withAnimation`, so data refreshes and window resizes never animate.
enum Motion {
    /// The notch growing out of the rail: a soft spring with a hint of bounce, like the Dynamic Island.
    static let morph = Animation.spring(response: 0.44, dampingFraction: 0.8)
    static let contentIn = Animation.easeOut(duration: 0.22).delay(0.1)
    static let contentOut = Animation.easeIn(duration: 0.1)
    static let slide = Animation.spring(response: 0.36, dampingFraction: 0.9)
    static let tab = Animation.spring(response: 0.3, dampingFraction: 0.86)
    static let hover = Animation.easeOut(duration: 0.14)
    static let value = Animation.easeOut(duration: 0.5)
}
