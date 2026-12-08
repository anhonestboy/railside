import QtQuick
import ".."

// `.notchTooltip(…)`: reports hover to Tips, which draws the bubble in the rail window.
// Either a plain `text` or `items` ([{title, detail, tint}]). Pass `hovered` from the
// owner's MouseArea (this item takes no input itself).
Item {
    id: area
    property string text: ""
    property var items: null
    property bool hovered: false
    property string placement: "above"   // above | side
    property int delay: 450

    readonly property var content: items !== null ? items : (text !== "" ? [{ title: text }] : [])

    onHoveredChanged: {
        if (hovered && content.length > 0) Tips.enter(area);
        else Tips.leave(area);
    }
    Component.onDestruction: Tips.leave(area)
}
