import QtQuick
import QtQuick.Layouts
import ".."

// A macOS segmented control (dark): rounded track, the selected segment lifted.
Rectangle {
    id: seg
    property var options: []        // [{value, label}] or strings
    property var current
    property real fontSize: 12
    signal picked(var value)
    implicitHeight: 24
    implicitWidth: Math.max(160, naturalWidth)
    // Equal segments wide enough for the longest label.
    readonly property real naturalWidth: 4 + Math.max(1, options.length) * (measure.implicitWidth + 18)
    radius: 7
    color: Qt.rgba(1, 1, 1, 0.07)
    border.width: 0.5
    border.color: Qt.rgba(1, 1, 1, 0.08)

    function valueOf(o) { return typeof o === "object" ? o.value : o; }
    function labelOf(o) { return typeof o === "object" ? o.label : String(o); }
    readonly property int index: Math.max(0, options.findIndex(o => valueOf(o) === current))
    readonly property real segWidth: (width - 4) / Math.max(1, options.length)

    Rectangle {
        y: 2
        x: 2 + seg.index * seg.segWidth
        width: seg.segWidth
        height: parent.height - 4
        radius: 5
        color: Qt.rgba(1, 1, 1, 0.2)
        Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    }
    Column {
        id: measure
        opacity: 0   // not `visible: false`: Column skips invisible children
        Repeater {
            model: seg.options
            Label { required property var modelData; text: seg.labelOf(modelData); size: seg.fontSize; weight: Font.Medium }
        }
    }
    Row {
        x: 2
        Repeater {
            model: seg.options
            Item {
                required property var modelData
                required property int index
                width: seg.segWidth
                height: seg.height
                Label {
                    anchors.centerIn: parent
                    text: seg.labelOf(parent.modelData)
                    size: seg.fontSize
                    weight: parent.index === seg.index ? Font.Medium : Font.Normal
                    color: parent.index === seg.index ? Theme.text : Theme.muted
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: seg.picked(seg.valueOf(parent.modelData)) }
            }
        }
    }
}
