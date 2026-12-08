import QtQuick
import ".."

// A Material Symbols Rounded glyph by ligature name (plain-text fallback without the font).
// `sf` takes an SF Symbol name and maps it (Theme.symbol). `weight` mirrors the Mac's
// .semibold symbols by default.
Text {
    id: icon
    property string name: ""
    property string sf: ""
    property string fallback: "•"
    property real size: 14
    property int weight: Font.DemiBold
    property bool filled: false

    text: Theme.hasSymbols ? (sf !== "" ? Theme.symbol(sf) : name) : fallback
    font.family: Theme.hasSymbols ? Theme.symbols : Theme.font
    font.pixelSize: size
    font.weight: weight
    font.variableAxes: Theme.hasSymbols ? { "FILL": filled ? 1 : 0, "wght": weight, "opsz": Math.max(20, Math.min(48, size)) } : {}
    color: Theme.text
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    // Filled glyphs have overlapping contours that the distance-field renderer shows as holes.
    renderType: filled ? Text.NativeRendering : Text.QtRendering
}
