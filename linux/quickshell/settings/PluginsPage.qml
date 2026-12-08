import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import ".."

// Settings → Plugins (Mac: Settings/PluginsPage.swift): what's installed (with each plugin's
// settings form), the shared catalog (install in one click), adding a folder someone shared,
// and the commands plugins are allowed to run.
ColumnLayout {
    id: page
    spacing: 18
    Component.onCompleted: PluginCatalogStore.load(false)

    component Header: Label {
        Layout.topMargin: 4
        size: 10.5
        bold: true
        color: Theme.faint
        font.letterSpacing: 0.7
        font.capitalization: Font.AllUppercase
    }
    component Paragraph: Label {
        Layout.fillWidth: true
        size: 12
        color: Theme.muted
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }
    // TextField(.roundedBorder)
    component Field: Rectangle {
        id: fieldBox
        property alias text: input.text
        property string placeholder: ""
        property bool numeric: false
        signal edited(string text)
        implicitHeight: 24
        radius: 6
        color: Qt.rgba(1, 1, 1, 0.06)
        border.width: input.activeFocus ? 1.5 : 0.5
        border.color: input.activeFocus ? Theme.alpha(Theme.blue, 0.8) : Qt.rgba(1, 1, 1, 0.16)
        TextInput {
            id: input
            x: 7
            width: parent.width - 14
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: 12
            selectByMouse: true
            selectionColor: Theme.alpha(Theme.blue, 0.5)
            clip: true
            validator: fieldBox.numeric ? numberValidator : null
            onTextEdited: fieldBox.edited(text)
            Text {
                visible: input.text === ""
                text: fieldBox.placeholder
                color: Theme.faint
                font: input.font
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        RegularExpressionValidator { id: numberValidator; regularExpression: /-?[0-9]*([.,][0-9]*)?/ }
    }
    component Spinner: Icon {
        name: "progress_activity"
        size: 14
        color: Theme.muted
        RotationAnimation on rotation { from: 0; to: 360; duration: 900; loops: Animation.Infinite; running: visible }
    }

    Paragraph {
        text: I18n.tr("Plugins are small scripts that add a section: backups, disks, websites, CI… Install one from the catalog, or add a folder someone shared with you.")
    }

    // Installed ---------------------------------------------------------------------------------
    Header { text: I18n.tr("Installed") }
    Label {
        visible: PluginStore.plugins.length === 0
        text: I18n.tr("No plugins yet.")
        size: 12
        color: Theme.faint
    }
    SettingsCard {
        visible: PluginStore.plugins.length > 0
        Keyed { id: installed; source: PluginStore.plugins }
        Repeater {
            model: installed.model
            ColumnLayout {
                id: row
                required property string key
                required property int index
                readonly property var p: installed.byKey[key] || null
                readonly property bool hasSettings: !!p && p.settings.length > 0
                readonly property bool editing: hasSettings && PluginStore.editingSettings === key
                readonly property var message: PluginCatalogStore.messages[key] || null
                Layout.fillWidth: true
                spacing: 0
                RowLayout {
                    Layout.fillWidth: true
                    Layout.leftMargin: 14
                    Layout.rightMargin: 14
                    Layout.topMargin: 10
                    Layout.bottomMargin: 10
                    spacing: 12
                    Icon { Layout.preferredWidth: 22; name: row.p ? Theme.symbol(row.p.symbol) : "extension"; size: 16 }
                    Column {
                        Layout.fillWidth: true
                        spacing: 2
                        Label { width: parent.width; text: row.p ? row.p.name : ""; size: 13; weight: Font.Medium }
                        Row {
                            width: parent.width
                            spacing: 5
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 6; height: 6; radius: 3
                                color: row.p ? PluginStore.tint(row.p.evaluation.state) : Theme.faint
                            }
                            Label {
                                id: stateText
                                text: row.p ? PluginStore.stateLabel(row.p.evaluation.state) : ""
                                size: 11
                                color: Theme.muted
                            }
                            Label {
                                width: Math.max(0, parent.width - 11 - stateText.implicitWidth - 5)
                                visible: !!row.p && !!row.p.description
                                text: row.p && row.p.description ? "· " + row.p.description : ""
                                size: 11
                                color: Theme.faint
                            }
                        }
                        Label {
                            visible: !!row.message && row.message.isError
                            width: parent.width
                            text: row.message ? row.message.text : ""
                            size: 11
                            color: Theme.red
                            wrapMode: Text.Wrap
                            elide: Text.ElideNone
                        }
                    }
                    IconButton { icon: "folder"; help: I18n.tr("Show the plugin folder"); onClicked: SystemActions.reveal(row.p.directory) }
                    PillButton {
                        visible: row.hasSettings
                        text: row.editing ? I18n.tr("Close") : I18n.tr("Settings")
                        onClicked: PluginStore.editingSettings = row.editing ? "" : row.key
                    }
                    IconButton {
                        icon: "visibility"
                        help: I18n.tr("Show on the rail")
                        onClicked: Ui.openPanel(row.p.moduleID)
                    }
                    PillButton {
                        text: I18n.tr("Remove")
                        confirmText: I18n.tr("Move to Trash?")
                        destructive: true
                        onClicked: PluginCatalogStore.remove(row.p)
                    }
                }
                Loader {
                    active: row.editing
                    visible: active
                    Layout.fillWidth: true
                    Layout.leftMargin: 14 + 34
                    Layout.rightMargin: 14
                    Layout.bottomMargin: 14
                    sourceComponent: SettingsForm { plugin: row.p }
                }
                Rectangle {
                    visible: row.index < PluginStore.plugins.length - 1
                    Layout.fillWidth: true
                    Layout.leftMargin: 48
                    implicitHeight: 0.5
                    color: Theme.hairline
                }
            }
        }
    }

    // Catalog -----------------------------------------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        Header { text: I18n.tr("Catalog") }
        Item { Layout.fillWidth: true }
        IconButton {
            visible: PluginCatalogStore.phase === "loaded"
            icon: "refresh"
            help: I18n.tr("Reload")
            onClicked: PluginCatalogStore.load(true)
        }
    }
    RowLayout {
        visible: PluginCatalogStore.phase === "loading" || PluginCatalogStore.phase === "idle"
        spacing: 8
        Spinner {}
        Label { text: I18n.tr("Loading the catalog…"); size: 12; color: Theme.muted }
    }
    RowLayout {
        visible: PluginCatalogStore.phase === "failed"
        Layout.fillWidth: true
        spacing: 10
        Paragraph { text: I18n.tr("Couldn't load the catalog: %@", [PluginCatalogStore.error]) }
        PillButton { text: I18n.tr("Retry"); onClicked: PluginCatalogStore.load(true) }
    }
    // Linux: the catalog's scripts are zsh scripts.
    Rectangle {
        visible: PluginCatalogStore.phase === "loaded" && !PluginCatalogStore.hasZsh
        Layout.fillWidth: true
        implicitHeight: zshText.implicitHeight + 20
        radius: 12
        color: Theme.alpha(Theme.orange, 0.12)
        border.width: 1
        border.color: Theme.alpha(Theme.orange, 0.4)
        Label {
            id: zshText
            x: 12; y: 10
            width: parent.width - 24
            text: I18n.tr("Catalog plugins are zsh scripts and zsh isn't installed. Install it (sudo dnf install zsh), then click Check now in the plugin.")
            size: 11.5
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
    }
    ColumnLayout {
        visible: PluginCatalogStore.phase === "loaded"
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: PluginCatalogStore.phase === "loaded" ? PluginCatalogStore.entries : []
            CatalogRow { required property var modelData; entry: modelData }
        }
    }

    // More --------------------------------------------------------------------------------------
    Header { text: I18n.tr("More") }
    SettingsCard {
        SettingsRow {
            title: I18n.tr("Add from folder…")
            detail: PluginCatalogStore.folderError !== "" ? PluginCatalogStore.folderError
                : I18n.tr("A plugin someone shared with you: a folder with run.sh and manifest.json.")
            PillButton { text: I18n.tr("Choose…"); onClicked: PluginCatalogStore.chooseFolder() }
        }
        SettingsRow {
            title: I18n.tr("Write your own")
            detail: I18n.tr("A script that ends with railside status. Five minutes, with the tutorial.")
            Row {
                spacing: 6
                PillButton {
                    text: I18n.tr("How to")
                    onClicked: SystemActions.openURL("https://github.com/anhonestboy/railside/tree/main/examples/plugins#write-your-own-in-5-minutes")
                }
                PillButton {
                    text: I18n.tr("Open folder")
                    onClicked: Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && xdg-open "$1"', "railside", PluginStore.root])
                }
            }
        }
        SettingsRow {
            title: I18n.tr("Allowed commands")
            detail: PluginStore.permissions.length === 0
                ? I18n.tr("Plugins ask before running a command for the first time, and again when their code changes.")
                : I18n.p("1 command allowed. Revoke to be asked again.", "%ld commands allowed. Revoke to be asked again.", PluginStore.permissions.length)
            showsDivider: false
            PillButton {
                text: I18n.tr("Revoke all")
                enabled: PluginStore.permissions.length > 0
                onClicked: PluginStore.revokeAllPermissions()
            }
        }
    }

    Label {
        Layout.fillWidth: true
        text: I18n.tr("The catalog is loaded from GitHub only while this page is open. Plugins run as you: read the code of plugins you didn't write — every catalog plugin is reviewed, and its files are checked against the catalog when installed.")
        size: 11
        color: Theme.faint
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }

    // ---------------------------------------------------------------------------------------------
    component CatalogRow: Rectangle {
        id: crow
        property var entry: null
        property bool showsCode: false
        readonly property var message: entry ? PluginCatalogStore.messages[entry.id] || null : null
        readonly property bool busy: !!entry && !!PluginCatalogStore.installing[entry.id]
        Layout.fillWidth: true
        implicitHeight: ccol.implicitHeight + 24
        radius: 14
        color: Theme.card
        ColumnLayout {
            id: ccol
            x: 12; y: 12
            width: parent.width - 24
            spacing: 10
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 54; implicitHeight: 70
                    radius: 8
                    color: Qt.rgba(0, 0, 0, 0.35)
                    clip: true
                    Image {
                        anchors.fill: parent
                        source: crow.entry && crow.entry.screenshotURL ? crow.entry.screenshotURL : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 108
                        smooth: true
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 4
                    Row {
                        spacing: 6
                        Icon { anchors.verticalCenter: parent.verticalCenter; name: Theme.symbol(crow.entry && crow.entry.symbol || "puzzlepiece.extension"); size: 13 }
                        Label { text: crow.entry ? crow.entry.name : ""; size: 13.5; bold: true }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: crow.entry ? crow.entry.description : ""
                        size: 12
                        color: Theme.muted
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Label {
                            visible: !!crow.entry && !!crow.entry.author
                            text: crow.entry && crow.entry.author ? I18n.tr("by %@", [crow.entry.author]) : ""
                            size: 10.5
                            color: Theme.faint
                        }
                        Repeater {
                            model: crow.entry ? crow.entry.tags : []
                            Rectangle {
                                required property string modelData
                                width: tag.implicitWidth + 10
                                height: tag.implicitHeight + 3
                                radius: height / 2
                                color: Theme.card
                                Label { id: tag; anchors.centerIn: parent; text: parent.modelData; size: 9.5; bold: true; color: Theme.muted }
                            }
                        }
                    }
                    Row {
                        Layout.topMargin: 2
                        spacing: 4
                        Icon { anchors.verticalCenter: parent.verticalCenter; name: "code"; size: 12; color: Theme.link }
                        Label {
                            text: crow.showsCode ? I18n.tr("Hide code") : I18n.tr("View code")
                            size: 11
                            weight: Font.Medium
                            color: Theme.link
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -3
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    crow.showsCode = !crow.showsCode;
                                    if (crow.showsCode) PluginCatalogStore.loadCode(crow.entry);
                                }
                            }
                        }
                    }
                }
                // Install / Update / Installed / local
                Item {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: Math.max(70, actionBox.implicitWidth)
                    implicitHeight: actionBox.implicitHeight
                    Column {
                        id: actionBox
                        anchors.right: parent.right
                        spacing: 3
                        Spinner { visible: crow.busy; anchors.right: parent.right }
                        AccentPill {
                            visible: !crow.busy && !!crow.entry && (crow.entry.state === "notInstalled" || crow.entry.updateAvailable)
                            anchors.right: parent.right
                            text: crow.entry && crow.entry.updateAvailable ? I18n.tr("Update") : I18n.tr("Install")
                            onClicked: PluginCatalogStore.install(crow.entry)
                        }
                        Label {
                            visible: !crow.busy && !!crow.entry && crow.entry.updateAvailable && crow.entry.edited
                            anchors.right: parent.right
                            text: I18n.tr("Your edits are kept as .previous")
                            size: 9.5
                            color: Theme.faint
                        }
                        Row {
                            visible: !crow.busy && !!crow.entry && crow.entry.state === "installed" && !crow.entry.updateAvailable
                            anchors.right: parent.right
                            spacing: 4
                            Icon { name: "check"; size: 12; color: Theme.green; anchors.verticalCenter: parent.verticalCenter }
                            Label { text: I18n.tr("Installed"); size: 11; bold: true; color: Theme.green }
                        }
                        Label {
                            visible: !crow.busy && !!crow.entry && crow.entry.state === "local"
                            width: 110
                            horizontalAlignment: Text.AlignRight
                            text: I18n.tr("A local plugin has this name")
                            size: 10.5
                            color: Theme.faint
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                        }
                    }
                }
            }
            RowLayout {
                visible: crow.message !== null
                Layout.fillWidth: true
                spacing: 8
                Icon {
                    name: crow.message && crow.message.isError ? "error" : "check_circle"
                    filled: true
                    size: 15
                    color: crow.message && crow.message.isError ? Theme.red : Theme.green
                }
                Label {
                    Layout.fillWidth: true
                    text: crow.message ? crow.message.text : ""
                    size: 11.5
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                }
                PillButton {
                    visible: !!crow.message && !crow.message.isError
                    text: I18n.tr("Show")
                    onClicked: Ui.openPanel("plugin." + crow.entry.id)
                }
            }
            Rectangle {
                visible: crow.showsCode
                Layout.fillWidth: true
                implicitHeight: 220
                radius: 9
                color: Qt.rgba(0, 0, 0, 0.5)
                Flickable {
                    id: codeFlick
                    anchors.fill: parent
                    anchors.margins: 10
                    clip: true
                    contentHeight: codeText.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    TextEdit {
                        id: codeText
                        width: codeFlick.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.WrapAnywhere
                        text: crow.entry && PluginCatalogStore.code[crow.entry.id] !== undefined
                            ? PluginCatalogStore.code[crow.entry.id] : I18n.tr("Loading…")
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.blue, 0.5)
                        font.family: Theme.mono
                        font.pixelSize: 10
                    }
                }
            }
        }
    }

    // The form for a plugin's settings (PluginSettingsForm): saving writes settings.json and
    // runs the check again, so the result shows up right away.
    component SettingsForm: Rectangle {
        id: form
        property var plugin: null
        property var values: ({})
        property string note: ""
        readonly property var settings: plugin ? plugin.settings : []
        Component.onCompleted: {
            const v = {};
            for (const s of settings) v[s.key] = s.value;
            values = v;
        }
        function setValue(key, value) {
            const v = Object.assign({}, values);
            v[key] = value;
            values = v;
        }
        function strings(value) {
            if (Array.isArray(value)) return value.map(String);
            return value === "" || value === null || value === undefined ? [] : [String(value)];
        }
        function save() {
            const cleaned = {};
            for (const s of settings) {
                let v = values[s.key];
                if (v === undefined) v = s.value;
                switch (s.type) {
                case "list": case "folders": cleaned[s.key] = strings(v).map(x => x.trim()).filter(x => x !== ""); break;
                case "text": case "folder": cleaned[s.key] = (strings(v)[0] || "").trim(); break;
                case "number": { const n = Number(String(v).replace(",", ".")); cleaned[s.key] = isNaN(n) ? 0 : n; break; }
                case "toggle": cleaned[s.key] = v === true || v === 1 || v === "1" || v === "true"; break;
                default: cleaned[s.key] = v;
                }
            }
            const p = plugin;
            PluginCatalogStore.saveSettings(p, cleaned, error => {
                if (error !== "") { form.note = error; return; }
                if (p.schedule && PluginStore.needsSchedulePermission(p)) {
                    form.note = I18n.tr("Saved. Open its ring on the rail and allow it to run to see the result.");
                } else {
                    PluginStore.refreshSoon(p.id);
                    PluginStore.editingSettings = "";
                }
            });
        }
        implicitHeight: formCol.implicitHeight + 28
        radius: 12
        color: Qt.rgba(0, 0, 0, 0.35)
        ColumnLayout {
            id: formCol
            x: 14; y: 14
            width: parent.width - 28
            spacing: 14
            Repeater {
                model: form.settings
                ColumnLayout {
                    id: field
                    required property var modelData
                    readonly property var value: form.values[modelData.key] !== undefined ? form.values[modelData.key] : modelData.value
                    readonly property string type: modelData.type
                    Layout.fillWidth: true
                    spacing: 5
                    Label { text: field.modelData.title; size: 12; bold: true }
                    Label {
                        visible: !!field.modelData.help
                        Layout.fillWidth: true
                        text: field.modelData.help || ""
                        size: 11
                        color: Theme.muted
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                    }
                    Field {
                        visible: field.type === "text"
                        Layout.fillWidth: true
                        Layout.maximumWidth: 340
                        Component.onCompleted: if (field.type === "text") text = form.strings(field.value)[0] || ""
                        placeholder: field.modelData.placeholder || ""
                        onEdited: t => form.setValue(field.modelData.key, t)
                    }
                    Field {
                        visible: field.type === "number"
                        implicitWidth: 90
                        numeric: true
                        Component.onCompleted: if (field.type === "number") text = I18n.number(String(field.value))
                        placeholder: field.modelData.placeholder || ""
                        onEdited: t => form.setValue(field.modelData.key, t)
                    }
                    Switch {
                        visible: field.type === "toggle"
                        checked: field.value === true
                        onToggled: c => form.setValue(field.modelData.key, c)
                    }
                    FolderRow {
                        visible: field.type === "folder"
                        path: form.strings(field.value)[0] || ""
                        choosable: true
                        onRemove: form.setValue(field.modelData.key, "")
                        onChoose: PluginCatalogStore.pickFolders(false, paths => form.setValue(field.modelData.key, paths[0]))
                    }
                    // list: one field per item (the count only changes on Add / −, so typing keeps focus)
                    Repeater {
                        model: field.type === "list" ? form.strings(field.value).length : 0
                        RowLayout {
                            id: listRow
                            required property int index
                            Layout.fillWidth: true
                            Layout.maximumWidth: 380
                            spacing: 6
                            Field {
                                Layout.fillWidth: true
                                Component.onCompleted: text = form.strings(field.value)[listRow.index] || ""
                                placeholder: field.modelData.placeholder || ""
                                onEdited: t => {
                                    const items = form.strings(field.value).slice();
                                    items[listRow.index] = t;
                                    form.setValue(field.modelData.key, items);
                                }
                            }
                            IconButton {
                                icon: "remove"
                                help: I18n.tr("Remove")
                                onClicked: {
                                    const items = form.strings(field.value).slice();
                                    items.splice(listRow.index, 1);
                                    form.setValue(field.modelData.key, items);
                                }
                            }
                        }
                    }
                    PillButton {
                        visible: field.type === "list"
                        text: I18n.tr("Add")
                        onClicked: form.setValue(field.modelData.key, form.strings(field.value).concat([""]))
                    }
                    Repeater {
                        model: field.type === "folders" ? form.strings(field.value) : []
                        FolderRow {
                            required property string modelData
                            required property int index
                            path: modelData
                            onRemove: {
                                const items = form.strings(field.value).slice();
                                items.splice(index, 1);
                                form.setValue(field.modelData.key, items);
                            }
                        }
                    }
                    PillButton {
                        visible: field.type === "folders"
                        text: I18n.tr("Add folder…")
                        onClicked: PluginCatalogStore.pickFolders(true, paths => form.setValue(field.modelData.key, form.strings(field.value).concat(paths)))
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Label {
                    visible: form.note !== ""
                    Layout.fillWidth: true
                    text: form.note
                    size: 11
                    color: Theme.muted
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                }
                Item { visible: form.note === ""; Layout.fillWidth: true }
                PillButton { text: I18n.tr("Cancel"); onClicked: PluginStore.editingSettings = "" }
                AccentPill { text: I18n.tr("Save and check now"); onClicked: form.save() }
            }
        }
    }

    component FolderRow: RowLayout {
        id: frow
        property string path: ""
        property bool choosable: false
        signal remove()
        signal choose()
        Layout.fillWidth: true
        Layout.maximumWidth: 420
        spacing: 6
        Icon { name: "folder"; size: 14; color: Theme.muted }
        Label {
            Layout.fillWidth: true
            text: frow.path === "" ? I18n.tr("None") : Theme.homePath(frow.path)
            size: 11.5
            mono: true
            color: frow.path === "" ? Theme.faint : Theme.text
            elide: Text.ElideMiddle
        }
        PillButton { visible: frow.choosable; text: I18n.tr("Choose…"); onClicked: frow.choose() }
        IconButton { visible: frow.path !== ""; icon: "close"; help: I18n.tr("Remove"); onClicked: frow.remove() }
    }
}
