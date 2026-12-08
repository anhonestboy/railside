import QtQuick
import QtQuick.Shapes
import ".."

// RingGauge (Components.swift): a track plus up to two stacked arcs, clockwise from
// 12 o'clock. Only the *values* animate (Motion.value, 0.5 s ease-out), never the size,
// so data refreshes ease from the old value and layout changes never replay the arc.
// The arc grows from 0 once, when the ring first appears.
Item {
    id: ring

    property real value: 0
    property color color: Theme.green
    property real value2: 0
    property color color2: Theme.orange
    property real thickness: 3.5
    property color trackColor: Theme.track
    property int duration: Theme.valueDuration

    readonly property real v1: Math.max(0, Math.min(1, isNaN(value) ? 0 : value))
    readonly property real v2: Math.max(0, Math.min(1 - v1, isNaN(value2) ? 0 : value2))
    property real shown1: 0
    property real shown2: 0
    Behavior on shown1 { NumberAnimation { duration: ring.duration; easing.type: Easing.OutCubic } }
    Behavior on shown2 { NumberAnimation { duration: ring.duration; easing.type: Easing.OutCubic } }
    Component.onCompleted: {
        if (Theme.debug) console.warn("railside-debug: created ring");
        shown1 = Qt.binding(() => ring.v1);
        shown2 = Qt.binding(() => ring.v2);
    }

    readonly property real cx: width / 2
    readonly property real cy: height / 2
    readonly property real r: (Math.min(width, height) - thickness) / 2

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeColor: ring.trackColor
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap
            PathAngleArc {
                centerX: ring.cx; centerY: ring.cy
                radiusX: ring.r; radiusY: ring.r
                startAngle: 0; sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: ring.shown2 > 0.002 ? ring.color2 : "transparent"
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.cx; centerY: ring.cy
                radiusX: ring.r; radiusY: ring.r
                startAngle: -90 + 360 * ring.shown1
                sweepAngle: 360 * Math.min(ring.shown2, 0.999)
            }
        }
        ShapePath {
            strokeColor: ring.shown1 > 0.002 ? ring.color : "transparent"
            strokeWidth: ring.thickness
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.cx; centerY: ring.cy
                radiusX: ring.r; radiusY: ring.r
                startAngle: -90
                sweepAngle: 360 * Math.min(ring.shown1, 0.999)
            }
        }
    }
}
