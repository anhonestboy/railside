import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// DevServersView (Modules/Dev/DevServersModule.swift): three tiles, the servers with a
// two-step "Stop idle", an empty state, and the other listening ports in two columns.
ColumnLayout {
    id: root
    spacing: 6

    readonly property var servers: Store.devServers
    readonly property var serverPorts: [].concat(...servers.map(s => s.ports))
    readonly property var others: Store.listeners.filter(l => serverPorts.indexOf(l.port) < 0)

    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        Tile { caption: I18n.tr("Running"); value: String(root.servers.length) }
        Tile { caption: I18n.tr("Total RAM"); value: Theme.bytes(Store.devMemory) }
        Tile {
            caption: I18n.tr("Idle ≥ %ld min", [15])
            value: String(Store.idleServers.length)
            valueColor: Store.idleServers.length > 0 ? Theme.orange : Theme.text
        }
    }

    SectionLabel {
        text: I18n.tr("Dev servers")
        PillButton {
            visible: Store.idleServers.length > 0
            text: I18n.tr("Stop idle (%ld)", [Store.idleServers.length])
            confirmText: I18n.tr("Confirm?")
            destructive: true
            onClicked: Store.stopIdle()
        }
    }

    Keyed { id: serverList; source: root.servers }
    Repeater {
        model: serverList.model
        ServerRow {
            required property string key
            server: serverList.byKey[key]
        }
    }

    EmptyState {
        visible: root.servers.length === 0
        sf: "chevron.left.forwardslash.chevron.right"
        title: I18n.tr("No dev servers running")
        message: I18n.tr("Start next dev, vite, nuxt, astro… and it shows up here with its port, RAM and project.")
    }

    SectionLabel {
        visible: Settings.showOtherPorts && root.others.length > 0
        text: I18n.tr("Other listening ports")
    }
    Keyed { id: portList; source: Settings.showOtherPorts ? root.others : []; keyOf: l => l.port + ":" + l.pid }
    GridLayout {
        visible: portList.keys.length > 0
        Layout.fillWidth: true
        columns: 2
        rowSpacing: 6
        columnSpacing: 6
        Repeater {
            model: portList.model
            Rectangle {
                id: portRow
                required property string key
                readonly property var l: portList.byKey[key]
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: 32
                radius: 11
                color: portMouse.containsMouse ? Theme.cardHover : Theme.card
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    Label { text: portRow.l ? ":" + portRow.l.port : ""; size: 11.5; bold: true; mono: true; color: Theme.link }
                    Label { text: portRow.l ? portRow.l.processName : ""; size: 11.5; Layout.fillWidth: true }
                }
                MouseArea {
                    id: portMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: SystemActions.openLocalhost(portRow.l.port)
                }
                TipArea {
                    anchors.fill: parent
                    hovered: portMouse.containsMouse
                    text: portRow.l ? I18n.tr("Open http://localhost:%ld · pid %ld", [portRow.l.port, portRow.l.pid]) : ""
                }
            }
        }
    }
}
