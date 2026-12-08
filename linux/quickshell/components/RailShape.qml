import QtQuick
import QtQuick.Shapes
import ".."

// RailShape (Shell/RailView.swift): the black notch glued to the screen edge, with concave
// flares top and bottom so it grows out of the bezel. Drawn for the right edge; `mirrored`
// flips it for the left edge. The same path is used collapsed and expanded: the parent
// animates width, height and corner, which gives the morph.
Shape {
    id: shape
    property real flare: Theme.railFlare
    property real corner: Theme.railCorner
    property bool mirrored: false
    property color fill: Theme.black

    preferredRendererType: Shape.CurveRenderer
    transform: Scale { origin.x: shape.width / 2; xScale: shape.mirrored ? -1 : 1 }

    readonly property real w: width
    readonly property real h: height
    readonly property real f: Math.min(flare, h / 4)
    readonly property real c: Math.max(0, Math.min(corner, w - f, (h - f * 2) / 2))
    readonly property real topY: f
    readonly property real bottomY: h - f
    readonly property real k: 0.5523

    ShapePath {
        fillColor: shape.fill
        strokeColor: "transparent"
        strokeWidth: 0
        startX: shape.w; startY: 0
        PathCubic {
            x: shape.w - shape.f; y: shape.topY
            control1X: shape.w; control1Y: shape.f * shape.k
            control2X: shape.w - shape.f * (1 - shape.k); control2Y: shape.topY
        }
        PathLine { x: shape.c; y: shape.topY }
        PathCubic {
            x: 0; y: shape.topY + shape.c
            control1X: shape.c * (1 - shape.k); control1Y: shape.topY
            control2X: 0; control2Y: shape.topY + shape.c * (1 - shape.k)
        }
        PathLine { x: 0; y: shape.bottomY - shape.c }
        PathCubic {
            x: shape.c; y: shape.bottomY
            control1X: 0; control1Y: shape.bottomY - shape.c * (1 - shape.k)
            control2X: shape.c * (1 - shape.k); control2Y: shape.bottomY
        }
        PathLine { x: shape.w - shape.f; y: shape.bottomY }
        PathCubic {
            x: shape.w; y: shape.h
            control1X: shape.w - shape.f * (1 - shape.k); control1Y: shape.bottomY
            control2X: shape.w; control2Y: shape.h - shape.f * shape.k
        }
        PathLine { x: shape.w; y: 0 }
    }
}
