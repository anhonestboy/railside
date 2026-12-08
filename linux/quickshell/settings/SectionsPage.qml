import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// SectionsPage (SettingsView.swift): reorder by dragging, hide, link a section to the one
// above (shared ring → tabs), a live mini rail, and Reset. Writes Settings.layout, the
// same [{id, visible, joinsPrevious}] list as the Mac's ModuleLayout.
ColumnLayout {
    id: page
    spacing: 18

    readonly property var items: Modules.items
    readonly property real rowHeight: 40
    property int dragIndex: -1
    property int dropIndex: -1
    property real dragOffset: 0

    function commit(list) { Settings.layout = list.map(i => ({ id: i.id, visible: i.visible, joinsPrevious: i.joinsPrevious })); }
    function setVisible(id, visible) {
        // Keep at least one module on the rail.
        if (!visible && items.filter(i => i.visible).length <= 1) return;
        commit(items.map(i => i.id === id ? Object.assign({}, i, { visible: visible }) : i));
    }
    function setJoins(id, joins) { commit(items.map(i => i.id === id ? Object.assign({}, i, { joinsPrevious: joins }) : i)); }
    function move(from, to) {
        if (from < 0 || to < 0 || from === to) return;
        const list = items.slice();
        const [item] = list.splice(from, 1);
        list.splice(to > from ? to - 1 : to, 0, item);
        commit(list);
    }
    function moduleTitle(id) {
        if (Modules.isPlugin(id)) {
            const p = Modules.pluginTitle(id);
            return p !== "" ? p : I18n.tr("%@ (missing)", [id.slice(7)]);
        }
        return Modules.title(id);
    }

    Label {
        Layout.fillWidth: true
        text: I18n.tr("Drag to reorder. Hide what you don't use. Link a section to the one above to share a ring: they become tabs in the panel.")
        size: 12
        color: Theme.muted
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 18

        Rectangle {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            implicitHeight: list.height + 12
            radius: 14
            color: Theme.card

            Item {
                id: list
                x: 6; y: 6
                width: parent.width - 12
                height: page.items.length * page.rowHeight

                Repeater {
                    model: page.items
                    Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property bool first: index === 0
                        readonly property bool joined: modelData.joinsPrevious && !first
                        readonly property bool available: Modules.implemented.indexOf(modelData.id) >= 0 || Modules.pluginIDs.indexOf(modelData.id) >= 0
                        readonly property bool dragging: page.dragIndex === index
                        width: list.width
                        height: page.rowHeight
                        y: index * page.rowHeight + (dragging ? page.dragOffset : 0)
                        z: dragging ? 10 : 0

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 1
                            radius: 9
                            color: row.dragging ? Qt.rgba(1, 1, 1, 0.1) : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: row.joined ? 14 : 4
                            anchors.rightMargin: 4
                            spacing: 10
                            Icon { name: "drag_handle"; size: 15; color: Theme.faint }
                            Icon { visible: row.joined; name: "subdirectory_arrow_right"; size: 15; color: Theme.purple }
                            Icon {
                                name: Modules.isPlugin(row.modelData.id) ? Modules.pluginIcon(row.modelData.id) : Modules.icon(row.modelData.id)
                                size: 16
                                Layout.preferredWidth: 18
                                color: row.modelData.visible ? Theme.text : Theme.faint
                            }
                            Label {
                                text: page.moduleTitle(row.modelData.id)
                                size: 13
                                color: row.modelData.visible && row.available ? Theme.text : Theme.faint
                                Layout.fillWidth: true
                            }
                            Rectangle {
                                visible: Modules.isPlugin(row.modelData.id)
                                implicitWidth: chip.implicitWidth + 10
                                implicitHeight: 15
                                radius: 7.5
                                color: Theme.card
                                Label { id: chip; anchors.centerIn: parent; text: I18n.tr("plugin"); size: 9.5; bold: true; color: Theme.muted }
                            }
                            // Link / unlink to the section above.
                            Item {
                                implicitWidth: 26; implicitHeight: 24
                                opacity: row.first ? 0 : 1
                                Icon {
                                    anchors.centerIn: parent
                                    name: row.modelData.joinsPrevious ? "link" : "add_link"
                                    size: 16
                                    color: row.modelData.joinsPrevious ? Theme.purple : Theme.faint
                                }
                                MouseArea {
                                    id: linkMouse
                                    anchors.fill: parent
                                    enabled: !row.first
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.setJoins(row.modelData.id, !row.modelData.joinsPrevious)
                                }
                            }
                            Item {
                                implicitWidth: 26; implicitHeight: 24
                                Icon {
                                    anchors.centerIn: parent
                                    name: row.modelData.visible ? "visibility" : "visibility_off"
                                    size: 16
                                    color: row.modelData.visible ? Theme.text : Theme.faint
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: page.setVisible(row.modelData.id, !row.modelData.visible)
                                }
                            }
                        }

                        // Drag anywhere on the row except the two buttons.
                        MouseArea {
                            id: rowMouse
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.bottom: parent.bottom
                            width: parent.width - 66
                            hoverEnabled: true
                            cursorShape: page.dragIndex >= 0 ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            property real startY: 0
                            onPressed: m => {
                                startY = mapToItem(list, m.x, m.y).y;
                                page.dragIndex = row.index;
                                page.dropIndex = row.index;
                                page.dragOffset = 0;
                            }
                            onPositionChanged: m => {
                                if (page.dragIndex !== row.index) return;
                                const y = mapToItem(list, m.x, m.y).y;
                                page.dragOffset = y - startY;
                                page.dropIndex = Math.max(0, Math.min(page.items.length, Math.round((row.index * page.rowHeight + page.dragOffset) / page.rowHeight + (page.dragOffset > 0 ? 1 : 0))));
                            }
                            onReleased: {
                                const from = page.dragIndex, to = page.dropIndex;
                                page.dragIndex = -1;
                                page.dropIndex = -1;
                                page.dragOffset = 0;
                                if (to !== from && to !== from + 1) page.move(from, to);
                            }
                            onCanceled: { page.dragIndex = -1; page.dropIndex = -1; page.dragOffset = 0; }
                        }
                    }
                }

                // Where the dragged row will land.
                Rectangle {
                    visible: page.dragIndex >= 0 && page.dropIndex !== page.dragIndex && page.dropIndex !== page.dragIndex + 1
                    x: 8
                    width: list.width - 16
                    height: 2
                    radius: 1
                    color: Theme.purple
                    y: page.dropIndex * page.rowHeight - 1
                }
            }
        }

        // Live mini rail: one ring per slot, with the number of tabs it holds.
        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            spacing: 6
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.tr("Preview").toUpperCase()
                size: 9.5
                bold: true
                color: Theme.faint
                font.letterSpacing: 0.6
            }
            Item {
                implicitWidth: 66
                implicitHeight: rings.implicitHeight + 36 + 32
                RailShape {
                    anchors.fill: parent
                    flare: 16
                    corner: 26
                }
                Column {
                    id: rings
                    anchors.centerIn: parent
                    spacing: 10
                    Repeater {
                        model: Modules.allGroups
                        Item {
                            required property var modelData
                            width: 34; height: 34
                            Ring { anchors.fill: parent; thickness: 3; value: 0 }
                            Ring { visible: parent.modelData.length > 1; anchors.centerIn: parent; width: 23; height: 23; thickness: 2.5; value: 0 }
                            Icon {
                                anchors.centerIn: parent
                                name: Modules.isPlugin(parent.modelData[0]) ? Modules.pluginIcon(parent.modelData[0]) : Modules.icon(parent.modelData[0])
                                size: parent.modelData.length > 1 ? 10 : 13
                                weight: Font.DemiBold
                            }
                            Rectangle {
                                visible: parent.modelData.length > 1
                                x: 34 - width + 5
                                y: -4
                                width: Math.max(15, count.implicitWidth + 6)
                                height: 15
                                radius: 7.5
                                color: Theme.purple
                                Label { id: count; anchors.centerIn: parent; text: String(parent.parent.modelData.length); size: 9; weight: Font.Black; color: "#000000" }
                            }
                        }
                    }
                }
            }
        }
    }

    RowLayout {
        visible: Modules.allSlots > Modules.maxRings
        Layout.fillWidth: true
        spacing: 8
        Icon { name: "warning"; size: 15; color: Theme.orange; Layout.alignment: Qt.AlignTop }
        Label {
            Layout.fillWidth: true
            text: I18n.tr("This screen fits %ld rings: the last sections share the last ring, as tabs. Link or hide some to choose which.", [Modules.maxRings])
            size: 11.5
            color: Theme.orange
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        PillButton {
            text: I18n.tr("Reset to defaults")
            onClicked: Settings.layout = Settings.defaultLayout.slice()
        }
    }
}
