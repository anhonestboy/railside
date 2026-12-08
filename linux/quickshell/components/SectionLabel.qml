import QtQuick
import QtQuick.Layouts
import ".."

// SectionHeader (Components.swift): uppercase 10.5 semibold, tracking 0.7, faint;
// 4 px side padding, 10 px top padding; optional trailing text or item.
RowLayout {
    id: section
    property string text: ""
    property string trailing: ""
    property color trailingColor: Theme.muted
    default property alias trailingItems: trailingBox.data
    Layout.fillWidth: true
    Layout.topMargin: 10
    Layout.leftMargin: 4
    Layout.rightMargin: 4
    spacing: 8

    Label {
        text: section.text.toUpperCase()
        size: 10.5
        bold: true
        color: Theme.faint
        font.letterSpacing: 0.7
        Layout.fillWidth: true
    }
    Label {
        visible: section.trailing !== ""
        text: section.trailing
        size: 10.5
        weight: Font.Medium
        color: section.trailingColor
    }
    Row { id: trailingBox; spacing: 6 }
}
