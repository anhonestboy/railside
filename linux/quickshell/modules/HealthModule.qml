import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// HealthView (Modules/Health/HealthModule.swift): hero ring + headline, 3×2 stat tiles,
// memory breakdown with a sparkline, suggestions. Spacing 6.
ColumnLayout {
    id: root
    spacing: 6

    readonly property var f: Store.frame
    readonly property var h: f ? f.health : null
    readonly property var m: f ? f.memory : null

    // Hero -------------------------------------------------------------------------------
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Math.max(84, heroText.implicitHeight) + 24
        radius: 15
        color: Theme.card

        Item {
            id: hero
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 84; height: 84
            Ring {
                anchors.fill: parent
                thickness: 8
                value: root.h ? root.h.score / 100 : 0
                color: Theme.score(root.h ? root.h.score : 0)
            }
            Column {
                anchors.centerIn: parent
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.h ? String(root.h.score) : "–"; size: 26; weight: Font.Bold; numeric: true }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: "/ 100"; size: 10; color: Theme.muted }
            }
        }
        Column {
            id: heroText
            anchors.left: hero.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Label {
                width: parent.width
                text: root.h ? root.h.gradeLabel + " — " + root.h.headline.charAt(0).toLowerCase() + root.h.headline.slice(1) : ""
                size: 14.5
                bold: true
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
            Label {
                width: parent.width
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                size: 11.5
                color: Theme.muted
                text: {
                    if (!root.f) return "";
                    const parts = [];
                    if (root.m.swapUsed > 0) parts.push(I18n.tr("Swap %@", [Theme.bytes(root.m.swapUsed)]));
                    const servers = Store.devServers;
                    if (servers.length > 0)
                        parts.push(servers.length === 1 ? I18n.tr("1 dev server · %@", [Theme.bytes(Store.devMemory)])
                                                        : I18n.tr("%ld dev servers · %@", [servers.length, Theme.bytes(Store.devMemory)]));
                    parts.push(I18n.tr("Thermal state %@", [root.f.thermal.levelLabel.toLowerCase()]));
                    return parts.join(" · ");
                }
            }
        }
    }

    // Tiles ------------------------------------------------------------------------------
    GridLayout {
        Layout.fillWidth: true
        columns: 3
        rowSpacing: 6
        columnSpacing: 6

        Tile {
            caption: "CPU"
            value: Theme.percent(Store.cpu ? Store.cpu.total : null)
            dot: Theme.level(Store.cpu ? Store.cpu.total : 0, 0.6, 0.85)
        }
        Tile {
            caption: I18n.tr("Memory")
            value: root.m ? Theme.bytes(root.m.used).replace(" GB", "") : "–"
            unit: root.m ? "/ " + Theme.bytes(root.m.total, 0) : ""
            dot: Theme.level(root.m ? root.m.usedFraction : 0, 0.75, 0.9)
        }
        Tile {
            caption: "Swap"
            value: root.m ? Theme.bytes(root.m.swapUsed) : "–"
            dot: !root.m ? Theme.faint : root.m.swapUsed > 4 * 1073741824 ? Theme.red : root.m.swapUsed > 1073741824 ? Theme.orange : Theme.green
        }
        Tile {
            // Asahi exposes no CPU sensor: show the SSD instead of "n/a".
            readonly property var th: root.f ? root.f.thermal : null
            readonly property bool hasCpu: !!th && th.cpu !== null && th.cpu !== undefined
            readonly property var celsius: !th ? null : hasCpu ? th.cpu : th.storage
            caption: hasCpu || !th || th.storage === null || th.storage === undefined ? I18n.tr("CPU temp") : I18n.tr("SSD temp")
            value: celsius === null || celsius === undefined ? I18n.tr("n/a") : String(Math.round(celsius))
            unit: celsius === null || celsius === undefined ? "" : "°C"
            dot: celsius === null || celsius === undefined ? Theme.faint : Theme.temperature(celsius)
        }
        Tile {
            readonly property var d: Store.disk
            caption: I18n.tr("Disk")
            value: d ? Theme.diskBytes(d.available) : "–"
            unit: I18n.tr("free")
            dot: !d ? Theme.faint : d.available / d.total < 0.1 ? Theme.red : d.available / d.total < 0.2 ? Theme.orange : Theme.green
        }
        Tile {
            readonly property var b: Store.battery
            caption: b ? I18n.tr("Battery") : "Uptime"
            value: b ? (b.healthPercent !== null && b.healthPercent !== undefined ? b.healthPercent : b.chargePercent) + "%"
                     : Theme.duration(root.f ? root.f.uptime : null)
            unit: b && b.cycleCount !== null && b.cycleCount !== undefined ? I18n.tr("· %ld cycles", [b.cycleCount]) : ""
            dot: !b ? Theme.blue : (b.healthPercent !== null && b.healthPercent < 80 ? Theme.orange : Theme.green)
        }
    }

    // Memory -----------------------------------------------------------------------------
    SectionLabel {
        text: I18n.tr("Memory")
        trailing: root.m ? I18n.tr("pressure: %@", [root.m.pressureLabel]) : ""
        trailingColor: root.m && root.m.pressure !== "normal" ? Theme.orange : Theme.muted
    }
    Card {
        spacing: 8
        MemoryBar { memory: root.m }
        Sparkline {
            Layout.fillWidth: true
            implicitHeight: 40
            values: Store.memoryHistory
            tint: Theme.orange
            range: [0, 1]
        }
        RowLayout {
            Layout.fillWidth: true
            Label { text: I18n.tr("memory used · last %ld samples", [Store.memoryHistory.length]); size: 9.5; color: Theme.faint; Layout.fillWidth: true }
            Label { text: I18n.tr("now"); size: 9.5; color: Theme.faint }
        }
    }

    // Suggestions ------------------------------------------------------------------------
    SectionLabel {
        visible: issues.keys.length > 0
        text: I18n.tr("Suggestions")
    }
    Keyed { id: issues; source: root.h ? root.h.issues : []; keyOf: (i, n) => i.id || i.title }
    Repeater {
        model: issues.model
        IssueRow {
            required property string key
            issue: issues.byKey[key]
        }
    }
}
