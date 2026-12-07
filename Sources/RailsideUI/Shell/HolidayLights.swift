import SwiftUI

/// Seasonal easter egg: a string of big, old-fashioned colored bulbs around the notch,
/// from December 20 to January 7. Can be turned off in Settings → Side rail.
public enum HolidaySeason {
    public static func isActive(on date: Date = Date(), calendar: Calendar = .current) -> Bool {
        if ProcessInfo.processInfo.environment["RAILSIDE_HOLIDAY"] != nil { return true } // dev: force it
        let parts = calendar.dateComponents([.month, .day], from: date)
        guard let month = parts.month, let day = parts.day else { return false }
        return (month == 12 && day >= 20) || (month == 1 && day <= 7)
    }
}

/// Bulbs along the outline of a `RailShape` (not along the screen edge). Drawn in one `Canvas`
/// that redraws once per step: lights "chase" like real ones, with no continuous animation.
struct HolidayLights: View {
    var flare: CGFloat
    var corner: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let colors: [Color] = [
        Color(red: 1.0, green: 0.23, blue: 0.19),  // red
        Color(red: 0.2, green: 0.78, blue: 0.35),  // green
        Color(red: 0.04, green: 0.52, blue: 1.0),  // blue
        Color(red: 1.0, green: 0.84, blue: 0.04),  // yellow
        Color(red: 1.0, green: 0.58, blue: 0.0),   // orange
    ]
    static let spacing: CGFloat = 23
    static let step: TimeInterval = 1.2
    /// Bulbs hang outside the notch, and a Canvas clips to its bounds: draw in a larger canvas.
    static let overhang: CGFloat = 22

    var body: some View {
        TimelineView(.periodic(from: .now, by: Self.step)) { timeline in
            let tick = reduceMotion ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate / Self.step)
            Canvas { context, size in
                let inset = Self.overhang
                let outline = RailShape(flare: flare, corner: corner)
                    .openOutline(in: CGRect(x: inset, y: inset, width: size.width - inset * 2, height: size.height - inset * 2))
                // The wire.
                context.stroke(outline, with: .color(Color(red: 0.13, green: 0.2, blue: 0.13)), lineWidth: 1.6)
                for (index, spot) in Self.bulbSpots(along: outline).enumerated() {
                    let lit = reduceMotion || (index + tick) % 3 != 0 // one bulb in three rests
                    drawBulb(in: &context, at: spot.point, normal: spot.normal,
                             color: Self.colors[index % Self.colors.count], lit: lit)
                }
            }
        }
        .padding(-Self.overhang)
        .allowsHitTesting(false)
    }

    private func drawBulb(in context: inout GraphicsContext, at point: CGPoint, normal: CGVector, color: Color, lit: Bool) {
        let angle = Angle(radians: atan2(normal.dy, normal.dx) - .pi / 2)
        let center = CGPoint(x: point.x + normal.dx * 7.5, y: point.y + normal.dy * 7.5)

        if lit {
            let glow = Path(ellipseIn: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20))
            context.fill(glow, with: .radialGradient(Gradient(colors: [color.opacity(0.55), color.opacity(0)]),
                                                     center: center, startRadius: 1, endRadius: 10))
        }
        var bulb = context
        bulb.translateBy(x: center.x, y: center.y)
        bulb.rotate(by: angle)
        // Socket (towards the wire), then the glass.
        bulb.fill(Path(roundedRect: CGRect(x: -2.2, y: -7.5, width: 4.4, height: 3.6), cornerRadius: 1),
                  with: .color(Color(red: 0.16, green: 0.26, blue: 0.16)))
        bulb.fill(Path(ellipseIn: CGRect(x: -3.4, y: -4.4, width: 6.8, height: 9.6)),
                  with: .color(lit ? color : color.opacity(0.35)))
        if lit {
            bulb.fill(Path(ellipseIn: CGRect(x: -1.9, y: -2.6, width: 1.8, height: 2.8)), with: .color(.white.opacity(0.7)))
        }
    }

    struct Spot {
        let point: CGPoint
        /// Unit vector pointing away from the notch.
        let normal: CGVector
    }

    /// Equally spaced points along the outline, with the outward normal.
    static func bulbSpots(along path: Path) -> [Spot] {
        var polyline: [CGPoint] = []
        var current = CGPoint.zero
        path.forEach { element in
            switch element {
            case .move(let to):
                current = to
                polyline.append(to)
            case .line(let to):
                polyline.append(to)
                current = to
            case .quadCurve(let to, let control):
                for i in 1...12 {
                    let t = CGFloat(i) / 12
                    let x = (1 - t) * (1 - t) * current.x + 2 * (1 - t) * t * control.x + t * t * to.x
                    let y = (1 - t) * (1 - t) * current.y + 2 * (1 - t) * t * control.y + t * t * to.y
                    polyline.append(CGPoint(x: x, y: y))
                }
                current = to
            case .curve(let to, let c1, let c2):
                for i in 1...16 {
                    let t = CGFloat(i) / 16, u = 1 - t
                    let x = u * u * u * current.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * to.x
                    let y = u * u * u * current.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * to.y
                    polyline.append(CGPoint(x: x, y: y))
                }
                current = to
            case .closeSubpath:
                break
            }
        }
        guard polyline.count > 1 else { return [] }

        var spots: [Spot] = []
        var carried = spacing / 2 // first bulb half a step in, away from the screen edge
        for index in 1..<polyline.count {
            let a = polyline[index - 1], b = polyline[index]
            let length = hypot(b.x - a.x, b.y - a.y)
            guard length > 0 else { continue }
            let tangent = CGVector(dx: (b.x - a.x) / length, dy: (b.y - a.y) / length)
            var position = carried
            while position <= length {
                let t = position / length
                spots.append(Spot(point: CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t),
                                  normal: CGVector(dx: -tangent.dy, dy: tangent.dx)))
                position += spacing
            }
            carried = position - length
        }
        return spots
    }
}

extension RailShape {
    /// The visible outline only: everything except the segment along the screen edge.
    func openOutline(in rect: CGRect) -> Path {
        var open = Path()
        // `path(in:)` draws from (0, 0): move it to the rect's origin.
        path(in: CGRect(origin: .zero, size: rect.size)).offsetBy(dx: rect.minX, dy: rect.minY).forEach { element in
            switch element {
            case .move(let to): open.move(to: to)
            case .line(let to): open.addLine(to: to)
            case .quadCurve(let to, let control): open.addQuadCurve(to: to, control: control)
            case .curve(let to, let c1, let c2): open.addCurve(to: to, control1: c1, control2: c2)
            case .closeSubpath: break
            }
        }
        return open
    }
}
