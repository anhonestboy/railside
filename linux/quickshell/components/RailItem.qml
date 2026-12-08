import QtQuick
import ".."

// GaugeButton (Shell/RailView.swift): a 36 px ring (3.5 stroke) with an optional 25 px inner
// ring, a 13 px symbol, a badge capsule on the top-right, and the value underneath
// (12 semibold, or "outer · inner" at 11 in each ring's color). 58×62, radius 14 highlight.
Item {
    id: item

    // {symbol, value, label, tint, badge, inner: {value, tint, label}|null, tooltip}
    property var gauge: null
    property bool selected: false
    readonly property bool hovered: mouse.containsMouse
    readonly property bool hasInner: !!gauge && !!gauge.inner
    signal clicked()
    signal rightClicked()

    width: Theme.railWidth
    height: Theme.gaugeHeight

    Rectangle {
        anchors.centerIn: parent
        width: Theme.railWidth - 12
        height: parent.height
        radius: 14
        color: item.selected ? Theme.selected : (item.hovered ? Qt.rgba(1, 1, 1, 0.07) : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }
    }

    Column {
        anchors.centerIn: parent
        spacing: 2

        Item {
            id: ringBox
            width: 36; height: 36
            anchors.horizontalCenter: parent.horizontalCenter

            Ring {
                anchors.fill: parent
                value: item.gauge ? item.gauge.value : 0
                color: item.gauge ? item.gauge.tint : Theme.faint
                thickness: 3.5
            }
            Ring {
                visible: item.hasInner
                anchors.centerIn: parent
                width: 25; height: 25
                value: item.hasInner ? item.gauge.inner.value : 0
                color: item.hasInner ? item.gauge.inner.tint : Theme.faint
                thickness: 3
            }
            Icon {
                anchors.centerIn: parent
                name: item.gauge ? item.gauge.symbol : ""
                size: item.hasInner ? 11 : 15
                color: "white"
            }

            // Badge: capsule, black stroke, offset (6, -4) from the top-right corner.
            Rectangle {
                visible: !!item.gauge && item.gauge.badge > 0
                readonly property real w: Math.max(16, badgeText.implicitWidth + 8)
                x: ringBox.width - w + 6 - 1
                y: -4 - 1
                width: w + 2
                height: 18
                radius: height / 2
                color: Theme.black
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: height / 2
                    color: Theme.orange
                }
                Label {
                    id: badgeText
                    anchors.centerIn: parent
                    text: item.gauge ? String(item.gauge.badge) : ""
                    size: 9.5
                    weight: Font.Black
                    color: "#000000"
                    numeric: true
                }
            }
        }

        Row {
            visible: Settings.showsRingValues
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 2
            readonly property bool two: item.hasInner && item.gauge.inner.label !== undefined && item.gauge.inner.label !== ""
            Label {
                text: item.gauge ? item.gauge.label : "–"
                size: parent.two ? 11 : 12
                bold: true
                numeric: true
                color: parent.two ? item.gauge.tint : "white"
                elide: Text.ElideNone
            }
            Label {
                visible: parent.two
                text: "·"
                size: 11
                bold: true
                color: Theme.faint
            }
            Label {
                visible: parent.two
                text: parent.two ? item.gauge.inner.label : ""
                size: 11
                bold: true
                numeric: true
                color: parent.two ? item.gauge.inner.tint : "white"
                elide: Text.ElideNone
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: m => m.button === Qt.RightButton ? item.rightClicked() : item.clicked()
    }
    TipArea {
        anchors.fill: parent
        hovered: mouse.containsMouse
        items: item.gauge ? item.gauge.tooltip : []
        placement: "side"
        delay: 200
    }
}
