import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// SettingsRow (SettingsView.swift): 13 medium title, 11.5 muted detail, control on the
// right; padding 14×11, hairline divider inset 14.
Item {
    id: row
    property string title: ""
    property string detail: ""
    property bool showsDivider: true
    property bool enabled: true
    default property alias control: controlBox.data
    Layout.fillWidth: true
    // A control too wide to leave the text 220 px goes under the text instead.
    readonly property bool stacked: width > 0 && controlBox.implicitWidth > width - 14 - 14 - 16 - 220
    implicitHeight: (stacked ? texts.implicitHeight + 10 + controlBox.implicitHeight
                             : Math.max(texts.implicitHeight, controlBox.implicitHeight)) + 22
    opacity: enabled ? 1 : 0.45

    Column {
        id: texts
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: row.stacked ? parent.right : controlBox.left
        anchors.rightMargin: row.stacked ? 14 : 16
        anchors.verticalCenter: row.stacked ? undefined : parent.verticalCenter
        anchors.top: row.stacked ? parent.top : undefined
        anchors.topMargin: 11
        spacing: 2
        Label { text: row.title; size: 13; weight: Font.Medium; width: texts.width; wrapMode: Text.WordWrap }
        Label {
            visible: row.detail !== ""
            text: row.detail
            size: 11.5
            color: Theme.muted
            width: texts.width
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }
    Item {
        id: controlBox
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: row.stacked ? undefined : parent.verticalCenter
        anchors.bottom: row.stacked ? parent.bottom : undefined
        anchors.bottomMargin: 11
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
        width: implicitWidth
        height: implicitHeight
        enabled: row.enabled
    }
    Rectangle {
        visible: row.showsDivider
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 0.5
        color: Theme.hairline
    }
}
