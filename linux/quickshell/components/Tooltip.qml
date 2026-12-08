import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import ".."

// TooltipBubble (Components/Tooltip.swift): radius 11, hairline border, soft shadow;
// rows of [dot] title (12 semibold) + detail (11, 60 % white). A single plain line is
// 11.5 medium with tighter padding. `arrow`: "right" (points at the rail), "left", "none".
Item {
    id: tip
    property var lines: []
    property bool shown: false
    property string arrow: "right"
    readonly property bool simple: lines.length === 1 && !lines[0].detail && !lines[0].tint
    readonly property int arrowSize: arrow === "none" ? 0 : 6
    readonly property real maxTextWidth: 290

    implicitWidth: column.implicitWidth + 22 + arrowSize
    implicitHeight: column.implicitHeight + (simple ? 12 : 18)

    opacity: shown ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: Theme.hoverDuration } }

    RectangularShadow {
        anchors.fill: bubble
        radius: bubble.radius
        blur: 14
        offset.y: 3
        color: Qt.rgba(0, 0, 0, 0.35)
    }

    Rectangle {
        id: bubble
        x: tip.arrow === "left" ? tip.arrowSize : 0
        width: parent.width - tip.arrowSize
        height: parent.height
        radius: 11
        color: Theme.tooltip
        border.width: 0.5
        border.color: Qt.rgba(1, 1, 1, 0.12)
    }

    Shape {
        visible: tip.arrow !== "none"
        x: tip.arrow === "right" ? bubble.width - 0.5 : 0.5
        y: parent.height / 2 - tip.arrowSize
        width: tip.arrowSize
        height: tip.arrowSize * 2
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { origin.x: tip.arrowSize / 2; xScale: tip.arrow === "left" ? -1 : 1 }
        ShapePath {
            fillColor: Theme.tooltip
            strokeColor: "transparent"
            startX: 0; startY: 0
            PathLine { x: tip.arrowSize; y: tip.arrowSize }
            PathLine { x: 0; y: tip.arrowSize * 2 }
        }
    }

    Column {
        id: column
        x: bubble.x + 11
        anchors.verticalCenter: parent.verticalCenter
        spacing: 7
        Repeater {
            model: tip.lines
            Row {
                id: line
                required property var modelData
                spacing: 7
                Rectangle {
                    visible: !!line.modelData.tint
                    y: 4
                    width: 7; height: 7; radius: 3.5
                    color: line.modelData.tint || "transparent"
                }
                Column {
                    spacing: 1
                    Label {
                        text: line.modelData.title || ""
                        size: tip.simple ? 11.5 : 12
                        weight: tip.simple ? Font.Medium : Font.DemiBold
                        numeric: true
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        width: Math.min(implicitWidth, tip.maxTextWidth)
                    }
                    Label {
                        visible: !!line.modelData.detail
                        text: line.modelData.detail || ""
                        size: 11
                        color: Qt.rgba(1, 1, 1, 0.6)
                        numeric: true
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        width: Math.min(implicitWidth, tip.maxTextWidth)
                    }
                }
            }
        }
    }
}
