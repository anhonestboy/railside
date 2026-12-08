import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// DevServerRow (DevServersModule.swift): framework monogram, project + mode chip, path in
// mono; port chips that turn into action buttons on hover; status, branch, RAM · CPU and
// a usage bar (3 GB = full). Padding 11×10, radius 14.
Rectangle {
    id: row
    property var server: null
    readonly property bool stopping: !!server && !!Store.stopping[server.id]
    readonly property bool idle: !!server && server.isIdle
    readonly property var badge: Theme.framework(server ? server.framework : "")
    readonly property bool hovering: hover.hovered

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + 20
    radius: 14
    color: hovering ? Theme.cardHover : Theme.card
    opacity: stopping ? 0.4 : 1
    Behavior on opacity { NumberAnimation { duration: 200 } }
    Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }

    HoverHandler { id: hover }
    TipArea {
        anchors.fill: parent
        hovered: hover.hovered
        delay: 800
        items: row.server ? [{ title: row.server.command, detail: I18n.tr("%ld processes · pid %ld", [row.server.processCount, row.server.rootPID]) }] : []
    }

    ColumnLayout {
        id: layout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 11
        anchors.rightMargin: 11
        anchors.topMargin: 10
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                implicitWidth: 28; implicitHeight: 28
                radius: 8
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: row.badge[2] }
                    GradientStop { position: 1; color: row.badge[3] !== "" ? row.badge[3] : row.badge[2] }
                }
                Label { anchors.centerIn: parent; text: row.badge[0]; size: 12; weight: Font.Black; color: row.badge[1] }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                RowLayout {
                    spacing: 6
                    Layout.fillWidth: true
                    Label { text: row.server ? row.server.name : ""; size: 13; bold: true; Layout.maximumWidth: 200 }
                    Rectangle {
                        visible: !!row.server && row.server.mode !== "" && row.server.mode !== "unknown"
                        implicitWidth: modeLabel.implicitWidth + 10
                        implicitHeight: 15
                        radius: 7.5
                        color: Qt.rgba(1, 1, 1, 0.08)
                        Label { id: modeLabel; anchors.centerIn: parent; text: row.server ? row.server.mode : ""; size: 9.5; bold: true; color: Theme.muted }
                    }
                    Item { Layout.fillWidth: true }
                }
                Label {
                    Layout.fillWidth: true
                    text: row.server ? Theme.homePath(row.server.path) : ""
                    size: 10.5
                    mono: true
                    color: Theme.faint
                    elide: Text.ElideMiddle
                }
            }

            // Port chips, or the actions while hovered.
            Row {
                visible: !row.hovering
                spacing: 4
                Repeater {
                    // A count, not a fresh array: the chips survive the 2 s refreshes.
                    model: row.server ? Math.min(2, row.server.ports.length) : 0
                    Rectangle {
                        required property int index
                        readonly property var modelData: row.server ? row.server.ports[index] : 0
                        implicitWidth: portText.implicitWidth + 14
                        width: implicitWidth
                        height: 21
                        radius: 7
                        color: Theme.alpha(Theme.blue, 0.16)
                        Label { id: portText; anchors.centerIn: parent; text: ":" + modelData; size: 11.5; bold: true; mono: true; color: Theme.link }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: SystemActions.openLocalhost(modelData) }
                    }
                }
            }
            Row {
                visible: row.hovering
                spacing: 4
                IconButton {
                    visible: !!row.server && row.server.ports.length > 0
                    icon: "public"
                    help: row.server && row.server.ports.length ? I18n.tr("Open localhost:%ld", [row.server.ports[0]]) : ""
                    onClicked: SystemActions.openLocalhost(row.server.ports[0])
                }
                IconButton { icon: "folder"; help: I18n.tr("Open in Files"); onClicked: SystemActions.openInFileManager(row.server.path) }
                IconButton { icon: "data_object"; help: I18n.tr("Open in %@", [SystemActions.editorName]); onClicked: SystemActions.openInEditor(row.server.path) }
                IconButton { icon: "terminal"; help: I18n.tr("Open in Terminal"); onClicked: SystemActions.openInTerminal(row.server.path) }
                IconButton { icon: "close"; tint: Theme.red; help: I18n.tr("Stop (SIGTERM, then SIGKILL)"); onClicked: Store.stopServer(row.server) }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            Row {
                spacing: 5
                Rectangle { width: 6; height: 6; radius: 3; color: row.idle ? Theme.orange : Theme.green; anchors.verticalCenter: parent.verticalCenter }
                Label {
                    size: 11
                    color: Theme.muted
                    text: {
                        if (!row.server) return "";
                        if (row.stopping) return I18n.tr("stopping…");
                        if (row.idle) return I18n.tr("idle for %@", [Theme.duration(row.server.idleSeconds)]);
                        if (row.server.startDate && Store.frame)
                            return I18n.tr("active · started %@ ago", [Theme.duration((Date.parse(Store.frame.time) - Date.parse(row.server.startDate)) / 1000)]);
                        return I18n.tr("active");
                    }
                }
            }
            Row {
                visible: !!row.server && !!row.server.gitBranch
                spacing: 4
                Icon { name: "call_split"; size: 13; color: Theme.muted; anchors.verticalCenter: parent.verticalCenter }
                Label { text: row.server && row.server.gitBranch ? row.server.gitBranch : ""; size: 11; color: Theme.muted; width: Math.min(implicitWidth, 120) }
            }
            Item { Layout.fillWidth: true }
            Label {
                text: row.server ? Theme.bytes(row.server.memory) + " · " + Theme.cpu(row.server.cpuPercent) : ""
                size: 11
                bold: true
                numeric: true
            }
        }

        Bar {
            Layout.fillWidth: true
            Layout.bottomMargin: 2
            value: row.server ? row.server.memory / (3 * 1073741824) : 0
            fill: row.idle ? Theme.orange : Theme.teal
        }
    }
}
