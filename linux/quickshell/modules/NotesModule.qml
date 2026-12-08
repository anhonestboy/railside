import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// NotesModule (Mac: Modules/Notes): a 138 px list with "New note" on the left, the editor
// on the right with a character count, Copy and Delete. Right-click a note: Copy, Delete.
Item {
    id: root
    readonly property bool fillsPanel: true

    Component.onCompleted: if (NotesStore.loaded && NotesStore.notes.length === 0) NotesStore.create()
    Connections {
        target: NotesStore
        function onLoadedChanged() { if (NotesStore.loaded && NotesStore.notes.length === 0) NotesStore.create(); }
    }

    Keyed { id: noteList; source: NotesStore.notes }

    RowLayout {
        anchors.fill: parent
        spacing: 8

        // List --------------------------------------------------------------------------------
        ColumnLayout {
            Layout.preferredWidth: 138
            Layout.maximumWidth: 138
            Layout.fillWidth: false
            Layout.fillHeight: true
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 30
                radius: 9
                color: newMouse.containsMouse ? Theme.cardHover : Theme.card
                Row {
                    x: 9
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    Icon { name: "edit_square"; size: 14; anchors.verticalCenter: parent.verticalCenter }
                    Label { text: I18n.tr("New note"); size: 11.5; bold: true; anchors.verticalCenter: parent.verticalCenter }
                }
                MouseArea {
                    id: newMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { NotesStore.create(); editor.forceActiveFocus(); }
                }
            }

            Flickable {
                id: listFlick
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentHeight: rows.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: rows
                    width: listFlick.width
                    spacing: 2
                    Repeater {
                        model: noteList.model
                        Rectangle {
                            id: row
                            required property string key
                            readonly property var note: noteList.byKey[key]
                            readonly property bool selected: key === NotesStore.selectedID
                            width: rows.width
                            implicitHeight: 38
                            radius: 9
                            color: selected ? Theme.selected : (rowMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.04) : "transparent")
                            Column {
                                x: 9
                                width: parent.width - 18
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 1
                                Label { width: parent.width; text: row.note ? NotesStore.title(row.note) : ""; size: 12; weight: Font.Medium }
                                Label { width: parent.width; text: row.note ? Theme.relative(row.note.updated) : ""; size: 10; color: Theme.faint }
                            }
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: m => {
                                    if (m.button === Qt.RightButton) {
                                        const note = row.note;
                                        Menus.open(row, m.x, m.y, [
                                            { label: I18n.tr("Copy"), icon: "content_copy", action: () => SystemActions.copyText(note.text) },
                                            { label: I18n.tr("Delete"), icon: "delete", destructive: true, action: () => NotesStore.remove(note.id) }
                                        ]);
                                    } else NotesStore.selectedID = row.key;
                                }
                            }
                        }
                    }
                }
            }
        }

        // Editor ------------------------------------------------------------------------------
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 6
            visible: NotesStore.selected !== null

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 12
                color: Theme.card

                Flickable {
                    id: editFlick
                    anchors.fill: parent
                    anchors.margins: 8
                    clip: true
                    contentWidth: width
                    contentHeight: editor.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    function ensureVisible(r) {
                        if (contentY >= r.y) contentY = r.y;
                        else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height;
                    }
                    TextEdit {
                        id: editor
                        width: editFlick.width
                        height: Math.max(implicitHeight, editFlick.height)
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: 13
                        wrapMode: TextEdit.Wrap
                        selectByMouse: true
                        persistentSelection: true
                        selectionColor: Theme.alpha(Theme.blue, 0.5)
                        textFormat: TextEdit.PlainText
                        onCursorRectangleChanged: editFlick.ensureVisible(cursorRectangle)
                        property bool loading: false
                        function load() { loading = true; text = NotesStore.text(NotesStore.selectedID); loading = false; }
                        onTextChanged: if (!loading && NotesStore.selectedID !== "") NotesStore.update(NotesStore.selectedID, text)
                        Component.onCompleted: load()
                        Connections {
                            target: NotesStore
                            function onSelectedIDChanged() { editor.load(); }
                        }
                        Label {
                            visible: editor.text === ""
                            text: I18n.tr("Jot down a command, a URL, a todo.")
                            size: 13
                            color: Theme.faint
                        }
                    }
                }
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        const dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                        editFlick.contentY = Math.max(0, Math.min(editFlick.contentHeight - editFlick.height, editFlick.contentY - dy));
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 4
                Label {
                    text: I18n.p("1 character", "%ld characters", editor.length)
                    size: 10.5
                    color: Theme.faint
                    numeric: true
                    Layout.fillWidth: true
                }
                CopyButton { text: editor.text }
                IconButton {
                    icon: "delete"
                    help: I18n.tr("Delete note")
                    tint: Theme.red
                    iconSize: 14
                    onClicked: NotesStore.remove(NotesStore.selectedID)
                }
            }
        }

        EmptyState {
            visible: NotesStore.selected === null
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            sf: "note.text"
            title: I18n.tr("No notes")
            message: I18n.tr("Jot down a command, a URL, a todo.")
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: NotesStore.create() }
        }
    }
}
