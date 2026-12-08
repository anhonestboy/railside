import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// ShelfView (Mac: Modules/Shelf): files dropped on the rail or here stay as references
// (nothing is moved). Drag a row out to any app as a file (text/uri-list); hover for Open,
// Show in Files, Copy path and Remove.
Item {
    id: root
    readonly property bool fillsPanel: true

    Component.onCompleted: ShelfStore.refresh()

    component DropZone: Item {
        property bool large: false
        Layout.fillWidth: true
        Layout.fillHeight: large
        implicitHeight: large ? 200 : zone.implicitHeight + 20
        DashedRect {
            anchors.fill: parent
            radius: 16
            lineWidth: 1.4
            dash: 6
            strokeColor: drop.containsDrag ? Theme.mint : Qt.rgba(1, 1, 1, 0.14)
            fillColor: drop.containsDrag ? Theme.alpha(Theme.mint, 0.08) : "transparent"
        }
        Column {
            id: zone
            anchors.centerIn: parent
            width: parent.width - 60
            spacing: parent.large ? 10 : 4
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "move_to_inbox"
                weight: Font.Light
                size: parent.parent.large ? 32 : 16
                color: drop.containsDrag ? Theme.mint : Theme.faint
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: parent.parent.large ? I18n.tr("Drop files here — or on the rail") : I18n.tr("Drop more files here")
                size: parent.parent.large ? 13 : 11
                bold: true
                color: drop.containsDrag ? Theme.mint : Theme.faint
            }
            Label {
                visible: parent.parent.large
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: I18n.tr("They stay here as references (nothing is moved). Drag them out to any app, upload or file manager window.")
                size: 11.5
                color: Theme.muted
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        DropZone { visible: ShelfStore.items.length === 0; large: true }

        SectionLabel {
            visible: ShelfStore.items.length > 0
            Layout.topMargin: 0
            text: I18n.p("1 item", "%ld items", ShelfStore.items.length)
            PillButton {
                text: I18n.tr("Clear")
                confirmText: I18n.tr("Confirm?")
                destructive: true
                onClicked: ShelfStore.clear()
            }
        }

        Flickable {
            id: flick
            visible: ShelfStore.items.length > 0
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: list.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            interactive: false   // rows are drag sources; the wheel scrolls
            Column {
                id: list
                width: flick.width
                spacing: 2
                Keyed { id: keyed; source: ShelfStore.items }
                Repeater {
                    model: keyed.model
                    Rectangle {
                        id: row
                        required property string key
                        readonly property var item: keyed.byKey[key]
                        readonly property string path: item ? item.path : ""
                        readonly property bool exists: item ? ShelfStore.exists(item) : true
                        readonly property bool hovered: hover.hovered
                        width: list.width
                        implicitHeight: 42
                        radius: 11
                        color: hovered ? Theme.card : "transparent"

                        // Drag out as a file: text/uri-list, the Wayland way.
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction | Qt.LinkAction
                        Drag.mimeData: ({ "text/uri-list": ShelfStore.uri(row.path) + "\r\n", "text/plain": row.path })
                        Drag.active: dragHandler.active
                        DragHandler { id: dragHandler; target: null; enabled: row.exists }
                        HoverHandler { id: hover }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10
                            AppIcon {
                                size: 30
                                iconName: row.item ? ShelfStore.iconFor(row.item) : ""
                                opacity: row.exists ? 1 : 0.35
                            }
                            Column {
                                Layout.fillWidth: true
                                spacing: 1
                                Label { width: parent.width; text: ShelfStore.name(row.path); size: 12.5; weight: Font.Medium }
                                Label {
                                    width: parent.width
                                    text: row.exists ? (row.item ? ShelfStore.details(row.item) : "") : I18n.tr("Missing — moved or deleted")
                                    size: 10.5
                                    color: row.exists ? Theme.faint : Theme.orange
                                    elide: Text.ElideMiddle
                                }
                            }
                            Row {
                                spacing: 4
                                opacity: row.hovered ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: Theme.hoverDuration } }
                                IconButton { icon: "open_in_new"; help: I18n.tr("Open"); onClicked: SystemActions.openInFileManager(row.path) }
                                IconButton { icon: "folder"; help: I18n.tr("Show in Files"); onClicked: SystemActions.reveal(row.path) }
                                IconButton { icon: "content_copy"; help: I18n.tr("Copy path"); onClicked: SystemActions.copyText(row.path) }
                                IconButton { icon: "close"; help: I18n.tr("Remove"); tint: Theme.red; onClicked: ShelfStore.remove(row.key) }
                            }
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: (p, b) => {
                                const path = row.path, id = row.key;
                                Menus.open(row, p.position.x, p.position.y, [
                                    { label: I18n.tr("Open"), icon: "open_in_new", action: () => SystemActions.openInFileManager(path) },
                                    { label: I18n.tr("Show in Files"), icon: "folder", action: () => SystemActions.reveal(path) },
                                    { label: I18n.tr("Copy path"), icon: "content_copy", action: () => SystemActions.copyText(path) },
                                    { separator: true },
                                    { label: I18n.tr("Remove"), icon: "delete", destructive: true, action: () => ShelfStore.remove(id) }
                                ]);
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

        DropZone { visible: ShelfStore.items.length > 0 }
    }

    // The whole view takes drops (Mac: .dropDestination on the ShelfView).
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: d => {
            ShelfStore.add(ShelfStore.pathsFromUrls(d.urls));
            d.accept(Qt.CopyAction);
        }
    }
}
