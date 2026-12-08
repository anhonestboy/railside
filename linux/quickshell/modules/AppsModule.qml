import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// AppsView (Mac: Modules/Apps): pinned apps in a 4/5/6-column grid with a running dot,
// the running apps that aren't pinned (click to pin), and an inline picker of installed
// apps. Hold Alt or click Edit to reorder (drag) and remove (−). Drop .desktop files on the
// grid to pin them.
Item {
    id: root
    readonly property bool fillsPanel: picking
    implicitHeight: picking ? 0 : launcher.implicitHeight

    property bool editing: false
    property bool picking: false
    property string dragging: ""
    readonly property bool isEditing: editing || Ui.altDown || dragging !== ""

    readonly property int columns: Settings.appColumns
    readonly property real iconSize: columns === 4 ? 52 : columns === 5 ? 44 : 38
    readonly property bool showNames: Settings.showAppNames

    function gridMenu(item, x, y) {
        const entries = AppsStore.columnOptions.map(n => ({
            label: I18n.tr("%ld columns", [n]), icon: n === Settings.appColumns ? "check" : "",
            action: () => Settings.appColumns = n }));
        entries.push({ label: I18n.tr("Show names"), icon: Settings.showAppNames ? "check" : "",
                       action: () => Settings.showAppNames = !Settings.showAppNames });
        entries.push({ separator: true });
        entries.push({ label: I18n.tr("Add apps…"), icon: "add", action: () => root.picking = true });
        entries.push({ label: I18n.tr("Reset to defaults"), icon: "restart_alt", action: () => AppsStore.resetToDefaults() });
        Menus.open(item, x, y, entries);
    }

    // Launcher --------------------------------------------------------------------------------
    ColumnLayout {
        id: launcher
        visible: !root.picking
        width: parent.width
        spacing: 6

        SectionLabel {
            text: I18n.tr("Pinned apps")
            Layout.topMargin: 0
            Label {
                text: root.isEditing ? I18n.tr("Done") : I18n.tr("Edit")
                size: 11
                bold: true
                color: root.isEditing ? Theme.purple : Theme.muted
                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: root.editing = !root.isEditing }
            }
            Icon {
                name: "tune"
                size: 14
                color: Theme.muted
                MouseArea {
                    anchors.fill: parent
                    anchors.margins: -4
                    cursorShape: Qt.PointingHandCursor
                    onClicked: m => root.gridMenu(parent, m.x, m.y + 12)
                }
                TipArea { anchors.fill: parent; text: I18n.tr("Grid options") }
            }
        }

        // The grid: tiles are placed by index, so a reorder slides them to their new slots.
        Item {
            id: grid
            Layout.fillWidth: true
            readonly property real cell: (width - 8 - (root.columns - 1) * 6) / root.columns
            readonly property real tileH: 8 + root.iconSize + (root.showNames ? 3 + 14 : 0) + 3 + 4 + 5
            readonly property int count: AppsStore.entries.length + (root.isEditing ? 0 : 1)
            implicitHeight: Math.max(1, Math.ceil(count / root.columns)) * (tileH + 6) - 6 + 8

            function slotX(i) { return 4 + (i % root.columns) * (cell + 6); }
            function slotY(i) { return 4 + Math.floor(i / root.columns) * (tileH + 6); }
            function indexAt(x, y) {
                const col = Math.max(0, Math.min(root.columns - 1, Math.floor((x - 4) / (cell + 6))));
                const row = Math.max(0, Math.floor((y - 4) / (tileH + 6)));
                return Math.min(AppsStore.entries.length - 1, row * root.columns + col);
            }

            DashedRect {
                anchors.fill: parent
                radius: 16
                visible: root.isEditing || drop.containsDrag
                strokeColor: drop.containsDrag ? Theme.purple : Qt.rgba(1, 1, 1, 0.12)
                dash: 5
            }

            Keyed { id: keyed; source: AppsStore.entries; keyOf: id => id }
            Repeater {
                model: keyed.model
                Item {
                    id: tile
                    required property string key
                    readonly property int index: AppsStore.entries.indexOf(key)
                    readonly property bool missing: AppsStore.entry(key) === null
                    readonly property bool placeholder: root.dragging === key
                    x: grid.slotX(index)
                    y: grid.slotY(index)
                    width: grid.cell
                    height: grid.tileH
                    opacity: placeholder ? 0.25 : 1
                    // Only the order animates (Mac: spring 0.32 / 0.82).
                    Behavior on x { enabled: root.dragging !== ""; NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }
                    Behavior on y { enabled: root.dragging !== ""; NumberAnimation { duration: 320; easing.type: Easing.OutBack; easing.overshoot: 0.6 } }

                    AppTileFace {
                        anchors.fill: parent
                        appID: tile.key
                        highlighted: mouse.containsMouse && !root.isEditing
                    }
                    // − to remove (edit mode)
                    Rectangle {
                        visible: root.isEditing && !tile.placeholder
                        x: -3; y: -3
                        width: 17; height: 17; radius: 8.5
                        color: Qt.rgba(0.35, 0.35, 0.35, 1)
                        z: 2
                        Rectangle { anchors.centerIn: parent; width: 8; height: 1.6; radius: 0.8; color: "#ffffff" }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: AppsStore.remove(tile.key) }
                        TipArea { anchors.fill: parent; text: I18n.tr("Remove") }
                    }
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: root.isEditing ? (root.dragging !== "" ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.PointingHandCursor
                        property point start
                        property bool moved: false
                        onPressed: m => { start = Qt.point(m.x, m.y); moved = false; }
                        onPositionChanged: m => {
                            if (!pressed || !root.isEditing) return;
                            if (!moved && Math.hypot(m.x - start.x, m.y - start.y) < 3) return;
                            moved = true;
                            const p = mapToItem(grid, m.x, m.y);
                            if (root.dragging === "") {
                                root.dragging = tile.key;
                                floating.grab = start;
                            }
                            floating.x = p.x - floating.grab.x;
                            floating.y = p.y - floating.grab.y;
                            const target = AppsStore.entries[grid.indexAt(p.x, p.y)];
                            if (target && target !== tile.key) AppsStore.move(tile.key, target);
                        }
                        onReleased: root.dragging = ""
                        onCanceled: root.dragging = ""
                        onClicked: m => {
                            if (moved) return;
                            const id = tile.key;
                            if (m.button === Qt.RightButton) {
                                const entries = [{ label: I18n.tr("Open"), icon: "open_in_new", action: () => AppsStore.launch(id) }];
                                if (AppsStore.isRunning(id))
                                    entries.push({ label: I18n.tr("Quit %@", [AppsStore.name(id)]), icon: "close", action: () => AppsStore.quit(id) });
                                entries.push({ separator: true });
                                entries.push({ label: I18n.tr("Remove"), icon: "delete", destructive: true, action: () => AppsStore.remove(id) });
                                Menus.open(tile, m.x, m.y, entries);
                            } else if (!root.isEditing) AppsStore.launch(id);
                        }
                    }
                    TipArea {
                        anchors.fill: parent
                        hovered: mouse.containsMouse && !root.isEditing
                        text: tile.missing ? I18n.tr("%@ (not found)", [AppsStore.name(tile.key)]) : AppsStore.name(tile.key)
                    }
                }
            }

            // Add tile
            Item {
                visible: !root.isEditing
                x: grid.slotX(AppsStore.entries.length)
                y: grid.slotY(AppsStore.entries.length)
                width: grid.cell
                height: grid.tileH
                DashedRect { anchors.fill: parent; radius: 13 }
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 8
                    spacing: 3
                    Item {
                        width: root.iconSize; height: root.iconSize
                        anchors.horizontalCenter: parent.horizontalCenter
                        Icon { anchors.centerIn: parent; name: "add"; size: root.iconSize * 0.5; color: addMouse.containsMouse ? Theme.text : Theme.faint }
                    }
                    Label {
                        visible: root.showNames
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: I18n.tr("Add"); size: 10.5; weight: Font.Medium
                        color: addMouse.containsMouse ? Theme.text : Theme.faint
                    }
                }
                MouseArea { id: addMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.picking = true }
                TipArea { anchors.fill: parent; hovered: addMouse.containsMouse; text: I18n.tr("Add apps…") }
            }

            // The tile following the cursor while reordering.
            AppTileFace {
                id: floating
                property point grab
                visible: root.dragging !== ""
                appID: root.dragging
                highlighted: true
                width: grid.cell
                height: grid.tileH
                scale: 1.06
                z: 10
            }

            DropArea {
                id: drop
                anchors.fill: parent
                keys: ["text/uri-list"]
                onDropped: d => {
                    const ids = ShelfStore.pathsFromUrls(d.urls).filter(p => p.endsWith(".desktop")).map(AppsStore.idFromPath);
                    AppsStore.add(ids);
                    d.accept();
                }
            }
        }

        // Running apps that aren't pinned -----------------------------------------------------
        SectionLabel {
            visible: AppsStore.runningUnpinned.length > 0 && !root.isEditing
            text: I18n.tr("Running apps")
            trailing: I18n.tr("click to pin")
            trailingColor: Theme.faint
        }
        GridLayout {
            visible: AppsStore.runningUnpinned.length > 0 && !root.isEditing
            Layout.fillWidth: true
            Layout.margins: 4
            columns: root.columns
            columnSpacing: 6
            rowSpacing: 6
            Repeater {
                model: AppsStore.runningUnpinned
                Rectangle {
                    id: running
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 6 + root.iconSize * 0.8 + (root.showNames ? 3 + 13 : 0) + 6
                    radius: 12
                    color: runMouse.containsMouse ? Theme.card : "transparent"
                    Column {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6
                        spacing: 3
                        width: parent.width - 8
                        Item {
                            width: root.iconSize * 0.8; height: width
                            anchors.horizontalCenter: parent.horizontalCenter
                            AppIcon { anchors.fill: parent; size: parent.width; iconName: AppsStore.icon(running.modelData); name: running.modelData }
                            Rectangle {
                                visible: runMouse.containsMouse
                                anchors.right: parent.right; anchors.bottom: parent.bottom
                                anchors.margins: -3
                                width: 15; height: 15; radius: 7.5
                                color: Theme.purple
                                Icon { anchors.centerIn: parent; name: "keep"; filled: true; size: 10; color: "#ffffff" }
                            }
                        }
                        Label {
                            visible: root.showNames
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: AppsStore.name(running.modelData)
                            size: 10
                            color: Theme.muted
                        }
                    }
                    MouseArea { id: runMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: AppsStore.add([running.modelData]) }
                    TipArea { anchors.fill: parent; hovered: runMouse.containsMouse; text: I18n.tr("Pin %@", [AppsStore.name(running.modelData)]) }
                }
            }
        }

        Label {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            Layout.topMargin: 8
            text: root.isEditing ? I18n.tr("Drag to reorder · − to remove")
                                 : I18n.tr("Hold Alt or click Edit to reorder · drop .desktop files here to add them")
            size: 10.5
            color: Theme.faint
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }

    // Picker ------------------------------------------------------------------------------------
    Loader {
        anchors.fill: parent
        active: root.picking
        sourceComponent: ColumnLayout {
            id: picker
            spacing: 8
            property string query: ""
            readonly property var apps: AppsStore.installedApps()
            readonly property var filtered: {
                const q = query.trim().toLowerCase();
                return q === "" ? apps : apps.filter(id => AppsStore.name(id).toLowerCase().indexOf(q) >= 0);
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                SearchField {
                    id: search
                    placeholder: I18n.tr("Search apps")
                    onTextChanged: picker.query = text
                    Component.onCompleted: input.forceActiveFocus()
                }
                PillButton { text: I18n.tr("Done"); onClicked: root.picking = false }
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 1
                boundsBehavior: Flickable.StopAtBounds
                model: picker.filtered
                delegate: Rectangle {
                    id: pickRow
                    required property string modelData
                    readonly property bool pinned: AppsStore.isPinned(modelData)
                    width: list.width
                    height: 34
                    radius: 9
                    color: rowMouse.containsMouse ? Theme.card : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10
                        AppIcon { size: 24; iconName: AppsStore.icon(pickRow.modelData); name: pickRow.modelData }
                        Label { text: AppsStore.name(pickRow.modelData); size: 12.5; Layout.fillWidth: true }
                        Icon {
                            name: pickRow.pinned ? "check_circle" : "add_circle"
                            filled: pickRow.pinned
                            size: 17
                            color: pickRow.pinned ? Theme.purple : Theme.faint
                        }
                    }
                    MouseArea { id: rowMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: AppsStore.togglePin(pickRow.modelData) }
                }
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                        list.contentY = Math.max(0, Math.min(list.contentHeight - list.height, list.contentY - dy));
                    }
                }
            }
            Label {
                visible: picker.filtered.length === 0 && picker.apps.length > 0
                Layout.alignment: Qt.AlignHCenter
                text: I18n.tr("No results")
                size: 12
                color: Theme.faint
            }
        }
    }

    // Icon + name + running dot: the grid tile and its floating copy.
    component AppTileFace: Rectangle {
        property string appID: ""
        property bool highlighted: false
        radius: 13
        color: highlighted ? Theme.cardHover : Theme.card
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: parent.width - 8
            spacing: 3
            AppIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                size: root.iconSize
                iconName: AppsStore.icon(appID)
                name: appID
                opacity: AppsStore.entry(appID) === null ? 0.35 : 1
            }
            Label {
                visible: root.showNames
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: AppsStore.name(appID)
                size: 10.5
                weight: Font.Medium
            }
            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 4; height: 4; radius: 2
                color: AppsStore.isRunning(appID) ? Qt.rgba(1, 1, 1, 0.85) : "transparent"
            }
        }
    }
}
