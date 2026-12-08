import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// SettingsCard (SettingsView.swift): rows on a card, radius 14.
Rectangle {
    default property alias rows: column.data
    Layout.fillWidth: true
    implicitHeight: column.implicitHeight
    radius: 14
    color: Theme.card
    ColumnLayout {
        id: column
        width: parent.width
        spacing: 0
    }
}
