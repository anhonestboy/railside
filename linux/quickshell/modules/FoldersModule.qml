import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import ".."

// FoldersView (Mac: Modules/Folders): pinned folders (drop folders to pin them), the dev
// servers' projects, and the click shortcuts. Click opens in the file manager, Ctrl-click in
// the terminal, Alt-click in the editor, Shift-click copies the path.
ColumnLayout {
    id: root
    spacing: 6

    readonly property var projects: {
        const seen = {};
        return Store.devServers.map(s => s.path).filter(p => p && !seen[p] && (seen[p] = true)).sort();
    }
    Keyed { id: projectList; source: root.projects }

    function open(path, modifiers) {
        if (modifiers & Qt.ControlModifier) SystemActions.openInTerminal(path);
        else if (modifiers & Qt.AltModifier) SystemActions.openInEditor(path);
        else if (modifiers & Qt.ShiftModifier) SystemActions.copyText(path);
        else SystemActions.openInFileManager(path);
        if (!(modifiers & Qt.ShiftModifier)) Ui.close();
    }

    component FolderGrid: GridLayout {
        Layout.fillWidth: true
        Layout.margins: 4
        columns: 4
        columnSpacing: 6
        rowSpacing: 6
    }
    component FolderTile: Rectangle {
        id: tile
        property string path: ""
        property bool pinned: true
        // Four fixed columns like the Mac's grid, however few tiles there are.
        Layout.preferredWidth: (parent.width - 18) / 4
        implicitHeight: 10 + 34 + 4 + 14 + 4 + 12 + 10
        radius: 13
        color: mouse.containsMouse ? Theme.cardHover : Theme.card
        transform: Translate { y: mouse.containsMouse ? -1 : 0 }
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 10
            width: parent.width - 12
            spacing: 4
            AppIcon { anchors.horizontalCenter: parent.horizontalCenter; size: 34; iconName: FoldersStore.icon(tile.path) }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: FoldersStore.name(tile.path); size: 11; bold: true }
            Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: FoldersStore.parent(tile.path); size: 9.5; color: Theme.faint; elide: Text.ElideLeft }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: m => {
                const path = tile.path;
                if (m.button !== Qt.RightButton) { root.open(path, m.modifiers); return; }
                const entries = [
                    { label: I18n.tr("Open in Files"), icon: "folder_open", action: () => SystemActions.openInFileManager(path) },
                    { label: I18n.tr("Open in Terminal"), icon: "terminal", action: () => SystemActions.openInTerminal(path) },
                    { label: I18n.tr("Open in %@", [SystemActions.editorName]), icon: "code", action: () => SystemActions.openInEditor(path) },
                    { label: I18n.tr("Copy path"), icon: "content_copy", action: () => SystemActions.copyText(path) }];
                if (!tile.pinned) entries.push({ label: I18n.tr("Pin"), icon: "keep", action: () => FoldersStore.add([path]) });
                else {
                    entries.push({ separator: true });
                    entries.push({ label: I18n.tr("Remove"), icon: "delete", destructive: true, action: () => FoldersStore.remove(path) });
                }
                Menus.open(tile, m.x, m.y, entries);
            }
        }
        TipArea { anchors.fill: parent; hovered: mouse.containsMouse; text: Theme.homePath(tile.path) }
    }

    SectionLabel {
        text: I18n.tr("Pinned")
        Layout.topMargin: 0
        trailing: I18n.tr("drop a folder here")
        trailingColor: Theme.faint
    }
    Item {
        Layout.fillWidth: true
        implicitHeight: pinnedGrid.implicitHeight + 8
        DashedRect {
            anchors.fill: parent
            radius: 16
            visible: drop.containsDrag
            strokeColor: Theme.blue
            lineWidth: 1.5
            dash: 5
        }
        FolderGrid {
            id: pinnedGrid
            anchors.left: parent.left
            anchors.right: parent.right
            Repeater {
                model: FoldersStore.folders
                FolderTile { required property string modelData; path: modelData }
            }
            // Add: type or paste a path (there is no folder picker in the panel).
            Item {
                Layout.preferredWidth: (parent.width - 18) / 4
                implicitHeight: 10 + 34 + 4 + 14 + 4 + 12 + 10
                DashedRect { anchors.fill: parent }
                Column {
                    anchors.centerIn: parent
                    spacing: 4
                    visible: !addField.visible
                    Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "add"; size: 20; color: addMouse.containsMouse ? Theme.text : Theme.faint }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: I18n.tr("Add"); size: 11; weight: Font.Medium; color: addMouse.containsMouse ? Theme.text : Theme.faint }
                }
                MouseArea {
                    id: addMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    visible: !addField.visible
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { addField.visible = true; addInput.text = "~/"; addInput.forceActiveFocus(); }
                }
                Rectangle {
                    id: addField
                    visible: false
                    anchors.fill: parent
                    anchors.margins: 6
                    radius: 8
                    color: Theme.card
                    TextInput {
                        id: addInput
                        anchors.fill: parent
                        anchors.margins: 6
                        color: Theme.text
                        font.family: Theme.mono
                        font.pixelSize: 11
                        wrapMode: TextInput.WrapAnywhere
                        selectByMouse: true
                        onAccepted: {
                            const home = Quickshell.env("HOME");
                            const path = text.trim().replace(/^~(?=\/|$)/, home);
                            if (path.indexOf("/") === 0) FoldersStore.add([path]);
                            addField.visible = false;
                        }
                        onActiveFocusChanged: if (!activeFocus) addField.visible = false
                        Keys.onShortcutOverride: e => e.accepted = (e.key === Qt.Key_Escape)   // Esc cancels the field, not the panel
                        Keys.onEscapePressed: e => { addField.visible = false; e.accepted = true; }
                    }
                }
            }
        }
        DropArea {
            id: drop
            anchors.fill: parent
            keys: ["text/uri-list"]
            onDropped: d => {
                // Like the Mac, only folders are pinned.
                checkDirs.command = ["sh", "-c", 'for p in "$@"; do [ -d "$p" ] && echo "$p"; done; true', "dirs"]
                    .concat(ShelfStore.pathsFromUrls(d.urls));
                checkDirs.running = true;
                d.accept();
            }
        }
        ProcessCollector { id: checkDirs; onDone: text => FoldersStore.add(text.split("\n").filter(l => l !== "")) }
    }

    SectionLabel {
        visible: Settings.showProjectFolders && root.projects.length > 0
        text: I18n.tr("Dev server projects")
        trailing: I18n.tr("automatic")
        trailingColor: Theme.faint
    }
    FolderGrid {
        visible: Settings.showProjectFolders && root.projects.length > 0
        Repeater {
            model: projectList.model
            FolderTile { required property string key; path: key; pinned: false }
        }
    }

    SectionLabel { text: I18n.tr("Shortcuts") }
    Card {
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: [["click", I18n.tr("open in Files")], ["Ctrl click", I18n.tr("open in Terminal")],
                    ["Alt click", I18n.tr("open in %@", [SystemActions.editorName])], ["Shift click", I18n.tr("copy the path")]]
            Row {
                required property var modelData
                spacing: 8
                Item {
                    width: 86; height: keyLabel.implicitHeight + 4
                    Rectangle { width: keyLabel.implicitWidth + 12; height: parent.height; radius: 5; color: Qt.rgba(1, 1, 1, 0.08) }
                    Label { id: keyLabel; x: 6; y: 2; text: I18n.tr(parent.parent.modelData[0]); size: 10.5; mono: true }
                }
                Label { text: parent.modelData[1]; size: 11.5; color: Theme.muted; anchors.verticalCenter: parent.verticalCenter }
            }
        }
    }
}
