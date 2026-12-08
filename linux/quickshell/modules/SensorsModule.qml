import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import "../components"
import ".."

// SensorsView (Modules/Sensors/SensorsModule.swift): temperature dial + thermal/power/
// battery card, summary sensor bars, fans, temperature history, all raw sensors.
ColumnLayout {
    id: root
    spacing: 6

    readonly property var f: Store.frame
    readonly property var th: f ? f.thermal : null
    // Asahi exposes no CPU sensor: the dial shows the hottest sensor instead.
    readonly property var headline: Store.headlineTemp
    property bool showAll: false
    // Keyed by label: rows coming and going (hottest core, battery) don't rebuild the others.
    Keyed { id: summary; source: root.summaryRows; keyOf: r => r[0] }

    readonly property var summaryRows: {
        if (!th) return [];
        const rows = [];
        if (th.cpu != null) rows.push([I18n.tr("CPU (average)"), th.cpu]);
        if (th.cpuMax != null && th.cpuMax !== th.cpu) rows.push([I18n.tr("CPU (hottest core)"), th.cpuMax]);
        if (th.gpu != null) rows.push(["GPU", th.gpu]);
        if (th.storage != null) rows.push(["SSD", th.storage]);
        const b = th.battery != null ? th.battery : (Store.battery ? Store.battery.temperature : null);
        if (b != null) rows.push([I18n.tr("Battery"), b]);
        if (th.cpu == null && Store.hottest && rows.every(r => r[0] !== Store.hottest.name))
            rows.unshift([Store.hottest.name, Store.hottest.celsius]);
        return rows;
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            implicitHeight: 130 - 44 + 24
            radius: 15
            color: Theme.card

            Item {
                id: dial
                width: 130; height: 130
                anchors.horizontalCenter: parent.horizontalCenter
                y: 12
                readonly property var celsius: root.headline ? root.headline.celsius : null
                readonly property real fraction: Math.max(0, Math.min(1, ((celsius === null ? 30 : celsius) - 30) / 70))
                property real shown: 0
                Behavior on shown { NumberAnimation { duration: Theme.valueDuration; easing.type: Easing.OutCubic } }
                Component.onCompleted: shown = Qt.binding(() => dial.fraction)

                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Theme.track
                        strokeWidth: 10
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc { centerX: 65; centerY: 65; radiusX: 60; radiusY: 60; startAngle: 180; sweepAngle: 180 }
                    }
                }
                // The colored arc: green → yellow → orange → red along the half circle.
                Canvas {
                    id: arc
                    anchors.fill: parent
                    renderStrategy: Canvas.Cooperative
                    property real value: dial.shown
                    onValueChanged: requestPaint()
                    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1); }
                    function colorAt(t) {
                        const stops = [Theme.green, Theme.yellow, Theme.orange, Theme.red];
                        const x = Math.max(0, Math.min(0.9999, t)) * 3, i = Math.floor(x);
                        return mix(stops[i], stops[i + 1], x - i);
                    }
                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.reset();
                        if (value < 0.003) return;
                        const n = Math.max(2, Math.ceil(60 * value));
                        ctx.lineWidth = 10;
                        for (let i = 0; i < n; i++) {
                            const a0 = Math.PI + Math.PI * value * i / n;
                            const a1 = Math.PI + Math.PI * value * (i + 1) / n + 0.01;
                            ctx.strokeStyle = colorAt(value * (i + 0.5) / n);
                            ctx.lineCap = i === 0 || i === n - 1 ? "round" : "butt";
                            ctx.beginPath();
                            ctx.arc(65, 65, 60, a0, Math.min(a1, Math.PI + Math.PI * value), false);
                            ctx.stroke();
                        }
                    }
                }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 65 - 6 - height / 2
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: dial.celsius === null ? I18n.tr("n/a") : Theme.temp(dial.celsius)
                        size: 28
                        weight: Font.Bold
                        numeric: true
                    }
                    Label {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: !root.headline ? "CPU"
                            : root.headline.name === "CPU" ? (root.th.cpuMax != null ? "CPU · max " + Theme.temp(root.th.cpuMax) : "CPU")
                            : root.headline.name
                        size: 10.5
                        color: Theme.muted
                        width: Math.min(implicitWidth, 120)
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            implicitHeight: info.implicitHeight + 24
            radius: 15
            color: Theme.card
            Column {
                id: info
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 24
                spacing: 10
                InfoLine {
                    label: I18n.tr("Thermal state")
                    value: root.th ? root.th.levelLabel : "–"
                    valueColor: root.th && root.th.level !== "nominal" ? Theme.orange : Theme.green
                }
                InfoLine {
                    visible: root.f && root.f.power != null
                    label: I18n.tr("System power")
                    value: root.f && root.f.power != null ? I18n.number(root.f.power.toFixed(1)) + " W" : ""
                }
                InfoLine {
                    visible: !root.f || root.f.power == null
                    label: I18n.tr("Cores")
                    value: Store.machine ? Store.machine.performanceCores + "P + " + Store.machine.efficiencyCores + "E" : "–"
                }
                InfoLine {
                    readonly property var b: Store.battery
                    label: b ? I18n.tr("Battery") : "Uptime"
                    value: b ? b.chargePercent + "%" + (b.isCharging ? " ⚡︎" : "") + " · "
                               + I18n.tr("health %@", [b.healthPercent != null ? b.healthPercent + "%" : I18n.tr("n/a")])
                             : Theme.duration(root.f ? root.f.uptime : null)
                }
            }
        }
    }

    SectionLabel { text: I18n.tr("Sensors") }
    Card {
        padding: 10
        spacing: 2
        Repeater {
            model: summary.model
            SensorBar {
                required property string key
                readonly property var row: summary.byKey[key]
                label: row ? row[0] : ""
                celsius: row ? row[1] : 0
            }
        }
        Label {
            visible: root.summaryRows.length === 0
            text: I18n.tr("No temperature sensors available on this Mac.").replace("Mac", "computer")
            size: 11.5
            color: Theme.muted
        }
    }

    SectionLabel {
        visible: fans.keys.length > 0
        text: I18n.tr("Fans")
    }
    Keyed { id: fans; source: root.th && root.th.fans ? root.th.fans : []; keyOf: f => String(f.id) }
    Card {
        visible: fans.keys.length > 0
        padding: 10
        spacing: 2
        Repeater {
            model: fans.model
            RowLayout {
                id: fanRow
                required property string key
                readonly property var fan: fans.byKey[key]
                readonly property real fraction: fan && fan.maxRPM ? Math.max(0, (fan.rpm - (fan.minRPM || 0)) / Math.max(1, fan.maxRPM - (fan.minRPM || 0))) : 0
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                spacing: 8
                Icon { name: "mode_fan"; size: 15; color: Theme.muted; Layout.preferredWidth: 16 }
                Label {
                    text: fans.keys.length === 1 ? I18n.tr("Fan") : I18n.tr("Fan %ld", [fanRow.fan ? fanRow.fan.id + 1 : 1])
                    size: 12
                    color: Theme.muted
                    Layout.preferredWidth: 106
                }
                Bar { Layout.fillWidth: true; implicitHeight: 5; value: fanRow.fraction; fill: fanRow.fraction > 0.7 ? Theme.orange : Theme.teal }
                Label { text: fanRow.fan ? Math.round(fanRow.fan.rpm) + " rpm" : ""; size: 12; bold: true; numeric: true; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 70 }
            }
        }
    }

    SectionLabel {
        text: root.th && root.th.cpu != null ? I18n.tr("CPU history") : I18n.tr("Temperature history")
        trailing: I18n.p("1 sample", "%ld samples", Store.temperatureHistory.length)
        trailingColor: Theme.faint
    }
    Card {
        padding: 10
        Sparkline {
            Layout.fillWidth: true
            implicitHeight: 46
            values: Store.temperatureHistory
            tint: Theme.yellow
            range: [30, 100]
        }
    }

    // The MouseArea sits beside the Row, not inside it: a child sized to its Row makes the
    // Row's width depend on itself (an endless relayout that froze the panel).
    Item {
        visible: Store.sensors.length > 0
        Layout.leftMargin: 4
        Layout.topMargin: 6
        implicitWidth: toggleRow.implicitWidth
        implicitHeight: toggleRow.implicitHeight
        Row {
            id: toggleRow
            spacing: 4
            Label {
                text: root.showAll ? I18n.tr("Hide raw sensors") : I18n.tr("All sensors (%ld)", [Store.sensors.length])
                size: 11
                weight: Font.Medium
                color: Theme.link
            }
            Icon { name: root.showAll ? "keyboard_arrow_up" : "keyboard_arrow_down"; size: 14; color: Theme.link; anchors.verticalCenter: parent.verticalCenter }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.showAll = !root.showAll
        }
    }
    Keyed { id: raw; source: root.showAll ? Store.thermal.sensors : []; keyOf: s => s.name }
    Card {
        visible: root.showAll
        padding: 10
        spacing: 0
        Repeater {
            model: raw.model
            RowLayout {
                required property string key
                readonly property var s: raw.byKey[key]
                Layout.fillWidth: true
                Layout.preferredHeight: 19
                Label { text: parent.s ? parent.s.name : ""; size: 11; color: Theme.muted; Layout.fillWidth: true }
                Label { text: parent.s ? I18n.number(parent.s.celsius.toFixed(1)) + " °C" : ""; size: 11; numeric: true }
            }
        }
    }

    component InfoLine: Column {
        property string label: ""
        property string value: ""
        property color valueColor: Theme.text
        width: parent ? parent.width : 100
        spacing: 1
        Label { text: parent.label; size: 10.5; color: Theme.muted }
        Label { text: parent.value; size: 14; bold: true; color: parent.valueColor; width: parent.width; numeric: true }
    }

    component SensorBar: RowLayout {
        property string label: ""
        property real celsius: 0
        Layout.fillWidth: true
        Layout.topMargin: 4
        Layout.bottomMargin: 4
        spacing: 8
        Label { text: parent.label; size: 12; color: Theme.muted; Layout.preferredWidth: 130 }
        Bar { Layout.fillWidth: true; implicitHeight: 5; value: (parent.celsius - 20) / 80; fill: Theme.temperature(parent.celsius) }
        Label { text: Math.round(parent.celsius) + " °C"; size: 12; bold: true; numeric: true; horizontalAlignment: Text.AlignRight; Layout.preferredWidth: 46 }
    }
}
