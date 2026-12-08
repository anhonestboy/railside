import QtQuick
import QtQuick.Layouts
import ".."

// StatTile (Components.swift): dot + 10.5 caption, 17 semibold value with an 11 unit,
// padding 10×9, radius 13.
Rectangle {
    id: tile
    property string caption: ""
    property string value: "–"
    property string unit: ""
    property color dot: "transparent"
    property bool hasDot: dot.a > 0
    property color valueColor: Theme.text
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: 9 + 13 + 3 + 21 + 9
    radius: 13
    color: Theme.card

    Row {
        x: 10; y: 9
        spacing: 5
        width: tile.width - 20
        Rectangle { visible: tile.hasDot; width: 6; height: 6; radius: 3; color: tile.dot; anchors.verticalCenter: parent.verticalCenter }
        Label { text: tile.caption; size: 10.5; color: Theme.muted; width: parent.width - (tile.hasDot ? 11 : 0) }
    }
    Row {
        x: 10; y: 9 + 13 + 3
        spacing: 2
        width: tile.width - 20
        clip: true
        Label { id: valueLabel; text: tile.value; size: 17; bold: true; numeric: true; color: tile.valueColor; elide: Text.ElideNone }
        Label {
            visible: tile.unit !== ""
            text: tile.unit
            size: 11
            color: Theme.muted
            numeric: true
            anchors.baseline: valueLabel.baseline
            width: Math.min(implicitWidth, parent.width - valueLabel.width - 2)
        }
    }
}
