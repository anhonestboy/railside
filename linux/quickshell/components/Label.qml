import QtQuick
import ".."

// Text in the UI font. `weight` overrides `bold` (Mac .medium/.semibold/.bold/.heavy).
Text {
    property real size: 12
    property bool bold: false
    property int weight: bold ? Font.DemiBold : Font.Normal
    property bool numeric: false
    property bool mono: false
    color: Theme.text
    font.family: mono ? Theme.mono : Theme.font
    font.pixelSize: size
    font.weight: weight
    font.features: numeric ? { "tnum": 1 } : {}
    elide: Text.ElideRight
    textFormat: Text.PlainText
}
