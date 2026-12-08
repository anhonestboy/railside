import QtQuick
import ".."

// PillButton / ConfirmButton (Components.swift): 11 semibold in a capsule, padding 9×5.
// `destructive` tints it red; `confirmText` asks for a second click within 3 s.
Rectangle {
    id: button
    property string text: ""
    property string icon: ""
    property color accent: destructive ? Theme.red : Theme.text
    property bool tinted: destructive
    property bool destructive: false
    property string confirmText: ""
    property bool enabled: true
    property bool armed: false
    signal clicked()

    implicitWidth: row.implicitWidth + 18
    implicitHeight: 22
    radius: height / 2
    opacity: enabled ? 1 : 0.45
    color: tinted
        ? Theme.alpha(accent, armed ? 0.32 : (mouse.containsMouse && enabled ? 0.24 : 0.16))
        : Qt.rgba(1, 1, 1, mouse.containsMouse && enabled ? 0.18 : 0.12)
    Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }

    Timer { id: disarm; interval: 3000; onTriggered: button.armed = false }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 4
        Icon {
            visible: button.icon !== ""
            name: button.icon
            size: 12
            color: button.accent
            anchors.verticalCenter: parent.verticalCenter
        }
        Label {
            text: button.armed ? button.confirmText : button.text
            size: 11
            bold: true
            color: button.accent
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: button.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (!button.enabled) return;
            if (button.confirmText !== "" && !button.armed) { button.armed = true; disarm.restart(); return; }
            button.armed = false;
            button.clicked();
        }
    }
}
