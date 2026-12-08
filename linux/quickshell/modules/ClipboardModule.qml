import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// ClipboardView (Mac: Modules/Clipboard): search, pause/resume, clear (keeps pinned), then
// the history, pinned first. Click a row to copy it back; right-click: Copy, Pin, Remove.
Item {
    id: root
    readonly property bool fillsPanel: true
    property string query: ""
    property string copiedID: ""

    readonly property var filtered: {
        const items = ClipboardStore.items.filter(i => i.pinned).concat(ClipboardStore.items.filter(i => !i.pinned));
        const q = query.trim().toLowerCase();
        return q === "" ? items : items.filter(i => ClipboardStore.preview(i).toLowerCase().indexOf(q) >= 0);
    }
    Keyed { id: keyed; source: root.filtered }

    function copy(item) {
        ClipboardStore.copy(item);
        copiedID = item.id;
        copiedTimer.restart();
    }
    Timer { id: copiedTimer; interval: 1200; onTriggered: root.copiedID = "" }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            SearchField {
                placeholder: I18n.tr("Search clipboard")
                onTextChanged: root.query = text
            }
            IconButton {
                icon: ClipboardStore.paused ? "play_arrow" : "pause"
                help: ClipboardStore.paused ? I18n.tr("Resume recording") : I18n.tr("Pause recording")
                tint: ClipboardStore.paused ? Theme.orange : Qt.rgba(1, 1, 1, 0.85)
                onClicked: ClipboardStore.paused = !ClipboardStore.paused
            }
            IconButton {
                icon: "delete"
                help: I18n.tr("Clear (keeps pinned)")
                onClicked: ClipboardStore.clear()
            }
        }

        EmptyState {
            visible: ClipboardStore.items.length === 0
            Layout.fillWidth: true
            sf: "doc.on.clipboard"
            title: I18n.tr("Nothing copied yet")
            message: I18n.tr("Copy text or files and they show up here. Items from password managers are ignored, and history is never saved to disk.")
        }
        Item { visible: ClipboardStore.items.length === 0; Layout.fillHeight: true }

        Flickable {
            id: flick
            visible: ClipboardStore.items.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: list.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: list
                width: flick.width
                spacing: 2
                Repeater {
                    model: keyed.model
                    Rectangle {
                        id: row
                        required property string key
                        readonly property var item: keyed.byKey[key]
                        readonly property bool copied: root.copiedID === key
                        readonly property string preview: item ? ClipboardStore.preview(item) : ""
                        readonly property bool looksLikeCode: preview.indexOf("{") >= 0 || preview.indexOf("=>") >= 0
                            || preview.indexOf("();") >= 0 || preview.indexOf("$ ") === 0 || preview.indexOf("npm ") === 0
                        width: list.width
                        implicitHeight: Math.max(content.implicitHeight, 18) + 14
                        radius: 11
                        color: mouse.containsMouse ? Theme.card : "transparent"

                        Item {
                            x: 8; y: 8
                            width: 18; height: 18
                            AppIcon {
                                visible: !!row.item && row.item.app !== ""
                                anchors.fill: parent
                                name: row.item ? row.item.app : ""
                                size: 18
                            }
                            Icon {
                                visible: !row.item || row.item.app === ""
                                anchors.centerIn: parent
                                name: row.item && row.item.files.length > 0 ? "draft" : "description"
                                size: 16
                                color: Theme.muted
                            }
                        }
                        Column {
                            id: content
                            x: 36; y: 7
                            width: parent.width - 36 - (row.item && row.item.pinned ? 26 : 8)
                            spacing: 2
                            Label {
                                width: parent.width
                                text: row.preview
                                size: 12
                                mono: row.looksLikeCode
                                maximumLineCount: 2
                                wrapMode: Text.Wrap
                            }
                            Label {
                                text: row.copied ? I18n.tr("Copied") : (row.item ? Theme.relative(row.item.date) : "")
                                size: 10.5
                                color: row.copied ? Theme.green : Theme.faint
                            }
                        }
                        Icon {
                            visible: !!row.item && row.item.pinned
                            anchors.right: parent.right
                            anchors.rightMargin: 9
                            y: 9
                            name: "keep"
                            filled: true
                            size: 13
                            color: Theme.yellow
                        }
                        MouseArea {
                            id: mouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: m => {
                                const item = row.item;
                                if (!item) return;
                                if (m.button === Qt.RightButton) {
                                    Menus.open(row, m.x, m.y, [
                                        { label: I18n.tr("Copy"), icon: "content_copy", action: () => root.copy(item) },
                                        { label: item.pinned ? I18n.tr("Unpin") : I18n.tr("Pin"), icon: "keep", action: () => ClipboardStore.togglePin(item) },
                                        { separator: true },
                                        { label: I18n.tr("Remove"), icon: "delete", destructive: true, action: () => ClipboardStore.remove(item) }
                                    ]);
                                } else root.copy(item);
                            }
                        }
                    }
                }
            }
        }
        WheelHandler {
            target: null
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY - dy));
            }
        }
    }
}
