import QtQuick
import ".."

// The Mac's `.toggleStyle(.switch).tint(Theme.purple)`.
Rectangle {
    id: sw
    property bool checked: false
    property bool enabled: true
    signal toggled(bool checked)
    implicitWidth: 38
    implicitHeight: 22
    radius: height / 2
    opacity: enabled ? 1 : 0.45
    color: checked ? Theme.purple : Qt.rgba(1, 1, 1, 0.16)
    Behavior on color { ColorAnimation { duration: 160 } }
    Rectangle {
        width: 18; height: 18; radius: 9
        y: 2
        x: sw.checked ? sw.width - width - 2 : 2
        color: "white"
        Behavior on x { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: sw.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (sw.enabled) sw.toggled(!sw.checked)
    }
}
