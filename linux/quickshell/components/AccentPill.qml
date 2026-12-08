import QtQuick
import ".."

// AccentPill (PluginsPage.swift / PermissionCard): white 11.5 semibold on a purple capsule,
// padding 12×5. Used for Install, Update, Allow and Save.
Rectangle {
    id: pill
    property string text: ""
    property bool enabled: true
    property real fontSize: 11.5
    signal clicked()

    implicitWidth: label.implicitWidth + 24
    implicitHeight: label.implicitHeight + 10
    radius: height / 2
    color: mouse.containsMouse && enabled ? Qt.lighter(Theme.purple, 1.12) : Theme.purple
    opacity: enabled ? 1 : 0.45
    Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }

    Label {
        id: label
        anchors.centerIn: parent
        text: pill.text
        size: pill.fontSize
        bold: true
        color: "#ffffff"
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: pill.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (pill.enabled) pill.clicked()
    }
}
