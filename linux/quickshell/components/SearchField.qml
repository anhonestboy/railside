import QtQuick
import QtQuick.Layouts
import ".."

// The Mac's search row: magnifier + plain text field, 12 px, padding 10×7, card, radius 10.
Rectangle {
    id: field
    property alias text: input.text
    property string placeholder: ""
    property string icon: "search"
    property alias input: input
    signal accepted()
    Layout.fillWidth: true
    implicitHeight: 30
    radius: 10
    color: Theme.card
    border.width: input.activeFocus ? 1 : 0
    border.color: Qt.rgba(1, 1, 1, 0.14)

    Icon {
        id: glyph
        visible: field.icon !== ""
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        name: field.icon
        size: 15
        color: Theme.faint
    }
    TextInput {
        id: input
        anchors.left: glyph.visible ? glyph.right : parent.left
        anchors.leftMargin: glyph.visible ? 6 : 10
        anchors.right: clear.visible ? clear.left : parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: 12
        selectionColor: Theme.alpha(Theme.blue, 0.5)
        selectByMouse: true
        clip: true
        onAccepted: field.accepted()
        // Esc clears the text first, then (next press) closes the panel: claim the key from the
        // window's Esc shortcut only while there is text.
        Keys.onShortcutOverride: event => event.accepted = (event.key === Qt.Key_Escape && text !== "")
        Keys.onEscapePressed: event => { if (text !== "") { text = ""; event.accepted = true; } else event.accepted = false; }
        Text {
            visible: input.text === ""
            anchors.verticalCenter: parent.verticalCenter
            text: field.placeholder
            color: Theme.faint
            font: input.font
            elide: Text.ElideRight
            width: parent.width
        }
    }
    Icon {
        id: clear
        visible: input.text !== ""
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        name: "cancel"
        filled: true
        size: 15
        color: Theme.faint
        MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: input.text = "" }
    }
    MouseArea {
        anchors.fill: parent
        z: -1
        cursorShape: Qt.IBeamCursor
        onClicked: input.forceActiveFocus()
    }
}
