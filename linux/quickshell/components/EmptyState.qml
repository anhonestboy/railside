import QtQuick
import QtQuick.Layouts
import ".."

// EmptyStateView (Components.swift): light 26 px symbol, 13 semibold title, 11.5 muted
// message, centered in a card (radius 14, 26×20 padding).
Rectangle {
    id: empty
    property string icon: ""
    property string sf: ""
    property string title: ""
    property string message: ""
    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 52
    radius: 14
    color: Theme.card

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 20
        anchors.rightMargin: 20
        spacing: 8
        Icon { Layout.alignment: Qt.AlignHCenter; name: empty.icon; sf: empty.sf; size: 30; weight: Font.Light; color: Theme.faint }
        Label { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; text: empty.title; size: 13; bold: true; wrapMode: Text.WordWrap }
        Label {
            visible: empty.message !== ""
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: empty.message
            size: 11.5
            color: Theme.muted
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }
}
