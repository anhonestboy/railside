import QtQuick
import QtQuick.Shapes
import ".."

// A rounded rectangle with a dashed stroke (the Mac's StrokeStyle(dash:)), for add tiles and
// drop zones.
Shape {
    id: dashed
    property real radius: 13
    property color strokeColor: Qt.rgba(1, 1, 1, 0.16)
    property color fillColor: "transparent"
    property real lineWidth: 1.2
    property real dash: 4
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: dashed.strokeColor
        strokeWidth: dashed.lineWidth
        fillColor: dashed.fillColor
        strokeStyle: ShapePath.DashLine
        dashPattern: [dashed.dash / dashed.lineWidth, dashed.dash / dashed.lineWidth]
        PathRectangle {
            x: dashed.lineWidth / 2
            y: dashed.lineWidth / 2
            width: dashed.width - dashed.lineWidth
            height: dashed.height - dashed.lineWidth
            radius: dashed.radius
        }
    }
}
