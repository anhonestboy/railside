import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// ProcessesView (Modules/Processes/ProcessesModule.swift): search + Memory/CPU picker,
// app groups sorted by the picked value (max 40) with a relative bar; click a group to see
// its processes. Rows are keyed by group id and moved in place when the order changes.
Item {
    id: root
    readonly property bool fillsPanel: true
    property string sort: "memory"
    property string query: ""
    property string expanded: ""

    readonly property var groups: {
        const q = query.trim().toLowerCase();
        let list = Store.apps;
        if (q !== "")
            list = list.filter(g => g.name.toLowerCase().indexOf(q) >= 0
                || (g.processes || []).some(p => p.name.toLowerCase().indexOf(q) >= 0 || String(p.pid) === q));
        list = list.slice().sort((a, b) => value(b) - value(a));
        return list.slice(0, 40);
    }
    readonly property real maxValue: Math.max(0.0001, ...groups.map(g => value(g)))
    function value(g) { return sort === "memory" ? g.memory : g.cpuPercent; }

    Keyed { id: keyed; source: root.groups; keyOf: g => g.id || g.name }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            SearchField {
                placeholder: I18n.tr("Search app, process or PID")
                onTextChanged: root.query = text
            }
            Segmented {
                implicitWidth: 140
                implicitHeight: 26
                options: [{ value: "memory", label: I18n.tr("Memory") }, { value: "cpu", label: "CPU" }]
                current: root.sort
                onPicked: v => root.sort = v
            }
        }

        Flickable {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: column.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: e => {
                    const dy = e.pixelDelta.y !== 0 ? e.pixelDelta.y : e.angleDelta.y / 2;
                    list.contentY = Math.max(0, Math.min(list.contentHeight - list.height, list.contentY - dy));
                }
            }

            Column {
                id: column
                width: list.width
                spacing: 2

                Repeater {
                    model: keyed.model
                    GroupRow {
                        required property string key
                        width: column.width
                        group: keyed.byKey[key]
                        sort: root.sort
                        fraction: group ? root.value(group) / root.maxValue : 0
                        expanded: root.expanded === key
                        onToggle: root.expanded = root.expanded === key ? "" : key
                    }
                }
                Label {
                    visible: root.groups.length === 0
                    width: column.width
                    topPadding: 30
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("No results")
                    size: 12
                    color: Theme.faint
                }
                Item {
                    width: column.width
                    height: 34
                    Label {
                        anchors.centerIn: parent
                        text: I18n.tr("Open System Monitor")
                        size: 11
                        color: Theme.link
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { Ui.close(); Store.openSystemMonitor(); }
                        }
                    }
                }
            }
        }
    }

    component GroupRow: Column {
        id: row
        property var group: null
        property string sort: "memory"
        property real fraction: 0
        property bool expanded: false
        signal toggle()

        Rectangle {
            width: row.width
            height: 48
            radius: 11
            color: rowMouse.containsMouse ? Theme.card : "transparent"
            Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                spacing: 10
                AppIcon { name: row.group ? row.group.name : ""; path: row.group ? (row.group.path || "") : "" }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Row {
                        spacing: 4
                        Label { text: row.group ? row.group.name : ""; size: 12.5; weight: Font.Medium; width: Math.min(implicitWidth, 240) }
                        Icon {
                            visible: !!row.group && row.group.processCount > 1
                            name: row.expanded ? "keyboard_arrow_down" : "keyboard_arrow_right"
                            size: 13
                            color: Theme.faint
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                    Label {
                        text: row.group ? (row.group.processCount === 1 ? I18n.tr("1 process") : I18n.tr("%ld processes", [row.group.processCount])) : ""
                        size: 10.5
                        color: Theme.faint
                    }
                    Bar {
                        Layout.fillWidth: true
                        value: row.fraction
                        fill: row.sort === "memory" ? Theme.orange : Theme.green
                    }
                }
                ColumnLayout {
                    Layout.minimumWidth: 66
                    spacing: 1
                    Label {
                        Layout.alignment: Qt.AlignRight
                        text: row.group ? (row.sort === "memory" ? Theme.bytes(row.group.memory) : Theme.cpu(row.group.cpuPercent)) : ""
                        size: 12
                        bold: true
                        numeric: true
                    }
                    Label {
                        Layout.alignment: Qt.AlignRight
                        text: row.group ? (row.sort === "memory" ? Theme.cpu(row.group.cpuPercent) + " CPU" : Theme.bytes(row.group.memory)) : ""
                        size: 10.5
                        color: Theme.faint
                        numeric: true
                    }
                }
            }
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: m => {
                    if (m.button === Qt.RightButton) stopButton.visible = !stopButton.visible;
                    else row.toggle();
                }
            }
            PillButton {
                id: stopButton
                visible: false
                anchors.right: parent.right
                anchors.rightMargin: 84
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Stop processes")
                confirmText: I18n.tr("Confirm?")
                destructive: true
                onClicked: { visible = false; Store.stopGroup(row.group); }
            }
        }

        Column {
            visible: row.expanded
            x: 44
            width: row.width - 44 - 8
            bottomPadding: 6
            Repeater {
                model: row.expanded && row.group ? (row.group.processes || []).slice(0, 12) : []
                RowLayout {
                    required property var modelData
                    width: parent.width
                    height: 20
                    Label { text: modelData.name; size: 11; color: Theme.muted; Layout.maximumWidth: 180 }
                    Label { text: String(modelData.pid); size: 10; mono: true; color: Theme.faint }
                    Item { Layout.fillWidth: true }
                    Label { text: Theme.cpu(modelData.cpuPercent) + " · " + Theme.bytes(modelData.memory); size: 11; numeric: true }
                }
            }
            Label {
                visible: !!row.group && row.group.processCount > 12
                text: row.group ? I18n.tr("+ %ld more", [row.group.processCount - 12]) : ""
                size: 10.5
                color: Theme.faint
            }
        }
    }
}
