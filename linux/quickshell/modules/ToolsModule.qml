import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// ToolsView (Mac: Modules/Tools): the calculator card, then Lorem · Text · UUID · Time.
// Every result comes from `railside tools …` (RailsideCore QuickTools), so the math, the
// lorem text and the transforms are the Mac's own.
ColumnLayout {
    id: root
    spacing: 8
    property string tool: "lorem"

    component ToolCard: Rectangle {
        default property alias content: inner.data
        Layout.fillWidth: true
        implicitHeight: inner.implicitHeight + 24
        radius: 15
        color: Theme.card
        ColumnLayout {
            id: inner
            x: 12; y: 12
            width: parent.width - 24
            spacing: 8
        }
    }
    component Field: Rectangle {
        property alias text: input.text
        property alias input: input
        property string placeholder: ""
        property real fontSize: 12
        Layout.fillWidth: true
        implicitHeight: input.implicitHeight + 14
        radius: 9
        color: Qt.rgba(1, 1, 1, 0.05)
        TextInput {
            id: input
            x: 9
            width: parent.width - 18
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.mono
            font.pixelSize: parent.fontSize
            selectByMouse: true
            selectionColor: Theme.alpha(Theme.blue, 0.5)
            clip: true
            Text {
                visible: input.text === ""
                width: parent.width
                text: parent.parent.placeholder
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 12
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // Calculator ------------------------------------------------------------------------------
    ToolCard {
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Icon { name: "equal"; size: 17; color: Theme.pink }
            TextInput {
                id: calcInput
                Layout.fillWidth: true
                color: Theme.text
                font.family: Theme.mono
                font.pixelSize: 15
                selectByMouse: true
                selectionColor: Theme.alpha(Theme.blue, 0.5)
                clip: true
                Text {
                    visible: calcInput.text === ""
                    width: parent.width
                    text: I18n.tr("Calculate: 12 × (3 + 4), 15% × 80, sqrt(2)…")
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 13
                    elide: Text.ElideRight
                }
            }
        }
        CliJson {
            id: calc
            debounce: 60
            args: calcInput.text.trim() === "" ? [] : ["tools", "calc", "--input", calcInput.text, "--locale", I18n.italian ? "it_IT" : "en_US"]
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.minimumHeight: 30
            readonly property bool ok: calcInput.text.trim() !== "" && !!calc.result && calc.result.ok
            Label {
                Layout.fillWidth: true
                text: parent.ok ? "= " + calc.result.text
                    : (calcInput.text.trim() === "" ? I18n.tr("+ − × ÷ ^ % mod · sqrt sin cos log ln · pi e") : "…")
                size: parent.ok ? 22 : 11
                weight: Font.DemiBold
                color: parent.ok ? Theme.text : Theme.faint
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 11
            }
            // Copies the plain number (en_US_POSIX), like the Mac.
            CopyButton { visible: parent.ok; text: parent.ok ? String(calc.result.value) : "" }
        }
    }

    Segmented {
        Layout.fillWidth: true
        Layout.topMargin: 6
        options: [{ value: "lorem", label: "Lorem" }, { value: "text", label: I18n.tr("Text") },
                  { value: "uuid", label: "UUID" }, { value: "time", label: I18n.tr("Time") }]
        current: root.tool
        onPicked: v => root.tool = v
    }

    // Lorem ipsum ----------------------------------------------------------------------------
    ToolCard {
        id: loremCard
        visible: root.tool === "lorem"
        property int count: 2
        property string unit: "paragraphs"
        CliJson {
            id: lorem
            debounce: 0
            args: ["tools", "lorem", "--count", loremCard.count, "--unit", loremCard.unit, "--seed", loremCard.count * 31 + loremCard.unit.length]
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Row {
                spacing: 2
                IconButton { icon: "remove"; iconSize: 14; implicitWidth: 22; implicitHeight: 22; enabled: loremCard.count > 1; onClicked: loremCard.count-- }
                Label { width: 24; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter; text: String(loremCard.count); size: 13; bold: true; numeric: true }
                IconButton { icon: "add"; iconSize: 14; implicitWidth: 22; implicitHeight: 22; enabled: loremCard.count < 50; onClicked: loremCard.count++ }
            }
            Segmented {
                Layout.fillWidth: true
                options: [{ value: "words", label: I18n.tr("words") }, { value: "sentences", label: I18n.tr("sentences") },
                          { value: "paragraphs", label: I18n.tr("paragraphs") }]
                current: loremCard.unit
                onPicked: v => loremCard.unit = v
            }
            CopyButton { text: lorem.result && lorem.result.ok ? lorem.result.text : "" }
        }
        Label {
            Layout.fillWidth: true
            text: lorem.result && lorem.result.ok ? lorem.result.text : ""
            size: 11.5
            color: Theme.muted
            wrapMode: Text.Wrap
            maximumLineCount: 7
        }
    }

    // Text transforms ------------------------------------------------------------------------
    ToolCard {
        id: textCard
        visible: root.tool === "text"
        property string op: "camel"
        CliJson { id: transforms; args: ["tools", "transform", "--list"]; debounce: 0 }
        CliJson {
            id: transformed
            debounce: 80
            args: textInput.text === "" ? [] : ["tools", "transform", "--op", textCard.op, "--input", textInput.text]
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 58 + 12
            radius: 9
            color: Qt.rgba(1, 1, 1, 0.05)
            Flickable {
                id: textFlick
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                contentHeight: textInput.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: textInput
                    width: textFlick.width
                    height: Math.max(implicitHeight, textFlick.height)   // the whole box takes clicks
                    color: Theme.text
                    font.family: Theme.mono
                    font.pixelSize: 12
                    wrapMode: TextEdit.Wrap
                    selectByMouse: true
                    selectionColor: Theme.alpha(Theme.blue, 0.5)
                    textFormat: TextEdit.PlainText
                    Text {
                        visible: textInput.text === ""
                        text: I18n.tr("Paste or type text…")
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 12
                    }
                }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: Math.max(1, Math.floor((width + 4) / (92 + 4)))
            columnSpacing: 4
            rowSpacing: 4
            Repeater {
                model: transforms.result || []
                Rectangle {
                    required property var modelData
                    readonly property bool selected: modelData.id === textCard.op
                    Layout.fillWidth: true
                    implicitHeight: 24
                    radius: 7
                    color: selected ? Theme.pink : (tMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.11) : Qt.rgba(1, 1, 1, 0.07))
                    Label {
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 6)
                        text: parent.modelData.label
                        size: 10.5
                        weight: Font.Medium
                        mono: true
                        color: parent.selected ? "#000000" : Theme.text
                    }
                    MouseArea { id: tMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: textCard.op = parent.modelData.id }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: textInput.text !== ""
            readonly property bool ok: !!transformed.result && transformed.result.ok
            Label {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                text: parent.ok ? transformed.result.text : (transformed.result ? I18n.tr("Can't convert this input") : "")
                size: 12
                mono: true
                color: parent.ok ? Theme.text : Theme.orange
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 5
            }
            CopyButton { visible: parent.ok && transformed.result.text !== ""; text: parent.ok ? transformed.result.text : "" }
        }
    }

    // UUID ----------------------------------------------------------------------------------
    ToolCard {
        id: uuidCard
        visible: root.tool === "uuid"
        property bool lowercase: true
        CliJson { id: uuids; args: ["tools", "uuid", "--count", 4]; debounce: 0 }
        RowLayout {
            Layout.fillWidth: true
            Switch {
                checked: uuidCard.lowercase
                onToggled: v => uuidCard.lowercase = v
            }
            Label { text: I18n.tr("lowercase"); size: 11.5; color: Theme.muted; Layout.fillWidth: true }
            PillButton { text: I18n.tr("Regenerate"); onClicked: uuids.run() }
        }
        Repeater {
            model: uuids.result && uuids.result.ok ? uuids.result.values : []
            RowLayout {
                required property var modelData
                readonly property string value: uuidCard.lowercase ? modelData.toLowerCase() : modelData.toUpperCase()
                Layout.fillWidth: true
                Label { text: parent.value; size: 11.5; mono: true; Layout.fillWidth: true }
                CopyButton { text: parent.value }
            }
        }
    }

    // Timestamps ----------------------------------------------------------------------------
    ToolCard {
        visible: root.tool === "time"
        Field {
            id: timeInput
            placeholder: I18n.tr("Unix time, milliseconds or ISO 8601 (empty = now)")
        }
        CliJson {
            id: stamp
            args: ["tools", "timestamp", "--input", timeInput.text.trim() === "" ? "now" : timeInput.text.trim()]
        }
        Repeater {
            model: stamp.result && stamp.result.ok ? [
                [I18n.tr("Unix (s)"), String(stamp.result.unixSeconds)],
                [I18n.tr("Unix (ms)"), String(stamp.result.unixMilliseconds)],
                ["ISO 8601", stamp.result.iso8601],
                [I18n.tr("Local"), stamp.result.local],
                [I18n.tr("Relative"), stamp.result.relative]] : []
            RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Label { text: parent.modelData[0]; size: 11; color: Theme.muted; Layout.preferredWidth: 74 }
                Label { text: parent.modelData[1]; size: 11.5; mono: true; Layout.fillWidth: true }
                CopyButton { text: parent.modelData[1] }
            }
        }
        Label {
            visible: !!stamp.result && !stamp.result.ok
            text: I18n.tr("Not a date I understand")
            size: 11.5
            color: Theme.orange
        }
    }
}
