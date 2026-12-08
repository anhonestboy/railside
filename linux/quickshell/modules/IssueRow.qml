import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// IssueRow (Modules/Health/HealthModule.swift): symbol by action, title + detail, a pill
// to jump to the module; gradient tint by severity, hairline border, radius 14.
Rectangle {
    id: row
    property var issue: null
    readonly property color tint: Theme.severity(issue ? issue.severity : 0)
    readonly property string action: issue && issue.action ? issue.action : ""

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + 20
    radius: 14
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Theme.alpha(row.tint, 0.16) }
        GradientStop { position: 1; color: Theme.alpha(row.tint, 0.04) }
    }
    border.width: 0.5
    border.color: Theme.alpha(row.tint, 0.25)

    RowLayout {
        id: layout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        spacing: 10

        Icon {
            Layout.preferredWidth: 22
            sf: ({ devServers: "chevron.left.forwardslash.chevron.right", processes: "memorychip",
                   sensors: "thermometer.medium", storage: "internaldrive" })[row.action] || "battery.75percent"
            size: 17
            color: row.tint
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            Label { text: row.issue ? row.issue.title : ""; size: 12; bold: true; Layout.fillWidth: true; wrapMode: Text.WordWrap }
            Label {
                text: row.issue ? row.issue.detail : ""
                size: 11
                color: Theme.muted
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
        }
        PillButton {
            visible: row.action !== ""
            text: row.action === "devServers" ? I18n.tr("Review") : I18n.tr("Details")
            onClicked: Ui.navigate(row.action)
        }
    }
}
