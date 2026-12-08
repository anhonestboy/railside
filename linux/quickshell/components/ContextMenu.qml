import QtQuick
import ".."

// A small right-click menu drawn inside the panel (the Mac's .contextMenu). The panel hosts
// one; modules open it through Menus.open(item, x, y, entries). Any click outside, Esc or a
// pick closes it. entries: [{label, icon?, destructive?, action}] or {separator: true}.
Item {
    id: host
    property var entries: []
    property bool open: false
    // Rows keep an icon column when any row has an icon (checkmarks line up).
    readonly property bool hasIcons: entries.some(e => e.icon !== undefined)
    visible: open

    function show(pos, list) {
        entries = list;
        Tips.clear();
        const w = menu.width, h = menu.implicitHeight;
        menu.x = Math.max(4, Math.min(pos.x, host.width - w - 4));
        menu.y = Math.max(4, Math.min(pos.y, host.height - h - 4));
        open = true;
    }
    function close() { open = false; }

    // Closes on any click outside the menu (never stays as an invisible click-catcher).
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true   // takes the hover from what's below, so its tooltip goes away
        onPressed: host.close()
        onWheel: host.close()
    }

    // Sized to the widest label (hidden measure; opacity 0 keeps it in the Column's size).
    Column {
        id: measure
        opacity: 0
        enabled: false
        Repeater {
            model: host.entries
            Label { required property var modelData; text: modelData.label || ""; size: 12.5 }
        }
    }

    Rectangle {
        id: menu
        width: Math.min(host.width - 8, Math.max(160, measure.implicitWidth + 10 + 9 + 14 + (host.hasIcons ? 22 : 0)))
        implicitHeight: column.implicitHeight + 10
        height: implicitHeight
        radius: 10
        color: Theme.tooltip
        border.width: 0.5
        border.color: Qt.rgba(1, 1, 1, 0.12)
        scale: host.open ? 1 : 0.96
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Column {
            id: column
            x: 5; y: 5
            width: menu.width - 10
            Repeater {
                model: host.entries
                Item {
                    id: entry
                    required property var modelData
                    width: column.width
                    height: modelData.separator ? 9 : 26
                    Rectangle {
                        visible: !!entry.modelData.separator
                        anchors.centerIn: parent
                        width: parent.width - 12
                        height: 0.5
                        color: Theme.hairline
                    }
                    Rectangle {
                        visible: !entry.modelData.separator
                        anchors.fill: parent
                        radius: 6
                        color: hover.containsMouse ? (entry.modelData.destructive ? Theme.alpha(Theme.red, 0.85) : Theme.alpha(Theme.blue, 0.85)) : "transparent"
                    }
                    Row {
                        visible: !entry.modelData.separator
                        anchors.verticalCenter: parent.verticalCenter
                        x: 9
                        spacing: 8
                        Icon {
                            visible: host.hasIcons
                            opacity: entry.modelData.icon ? 1 : 0   // keeps the column
                            name: entry.modelData.icon || "check"
                            size: 14
                            anchors.verticalCenter: parent.verticalCenter
                            color: hover.containsMouse ? Theme.text : (entry.modelData.destructive ? Theme.red : Theme.muted)
                        }
                        Label {
                            text: entry.modelData.label || ""
                            size: 12.5
                            anchors.verticalCenter: parent.verticalCenter
                            color: hover.containsMouse ? Theme.text : (entry.modelData.destructive ? Theme.red : Theme.text)
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        enabled: !entry.modelData.separator
                        hoverEnabled: true
                        onClicked: {
                            host.close();
                            if (entry.modelData.action) entry.modelData.action();
                        }
                    }
                }
            }
        }
    }
}
