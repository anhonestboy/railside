import QtQuick
import ".."

// IconButton (Components.swift): 26×26, radius 8, white 10 % (16 % on hover), symbol
// 11.5 semibold. `help` shows as a tooltip.
Rectangle {
    id: button
    property string icon: ""
    property string sf: ""
    property string help: ""
    property color tint: Qt.rgba(1, 1, 1, 0.85)
    property real iconSize: 15
    property bool enabled: true
    readonly property bool hovered: mouse.containsMouse
    signal clicked()

    implicitWidth: 26
    implicitHeight: 26
    radius: 8
    opacity: enabled ? 1 : 0.4
    color: Qt.rgba(1, 1, 1, hovered && enabled ? 0.16 : 0.1)
    Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }

    Icon {
        anchors.centerIn: parent
        name: button.icon
        sf: button.sf
        size: button.iconSize
        color: button.tint
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (button.enabled) button.clicked()
    }
    TipArea { anchors.fill: parent; text: button.help; hovered: mouse.containsMouse }
}
