import QtQuick
import QtQuick.Layouts
import ".."

// `.card()` (Components.swift CardBackground): 12 px padding, 15 px continuous corners,
// white at 6 %. Height follows its single content column.
Rectangle {
    id: card
    default property alias content: column.data
    property real padding: 12
    property alias spacing: column.spacing
    Layout.fillWidth: true
    implicitHeight: column.implicitHeight + 2 * padding
    radius: 15
    color: Theme.card

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: card.padding
        spacing: 8
    }
}
