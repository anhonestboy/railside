import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

// PluginPanel (Mac: Modules/Plugins/PluginModule.swift): one generic section that renders any
// status plugin — the schedule permission, the status card, issues with their fix, the
// details, the actions (permission asked inline, never in a dialog), the last action error
// and the plugin folder.
ColumnLayout {
    id: root
    spacing: 6
    property string pluginID: ""
    readonly property var p: PluginStore.plugin(pluginID)
    readonly property var e: p ? p.evaluation : null
    // Action waiting for the user's permission.
    property var pending: null
    onPluginIDChanged: pending = null

    // ---------------------------------------------------------------------------------------
    component PermissionCard: Rectangle {
        id: card
        property var action: null
        property string title: ""
        property bool cancelable: true
        signal allow()
        signal cancel()
        readonly property bool isCommand: !!action && action.kind === "command"
        Layout.fillWidth: true
        implicitHeight: col.implicitHeight + 24
        radius: 15
        color: Theme.alpha(Theme.purple, 0.14)
        border.width: 1
        border.color: Theme.alpha(Theme.purple, 0.5)
        Column {
            id: col
            x: 12; y: 12
            width: parent.width - 24
            spacing: 9
            Label {
                width: parent.width
                text: card.title !== "" ? card.title
                    : (card.isCommand ? I18n.tr("Allow “%@” to run this command?", [card.action ? card.action.title : ""])
                                      : I18n.tr("Allow “%@” to open this?", [card.action ? card.action.title : ""]))
                size: 12.5
                bold: true
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            Rectangle {
                width: parent.width
                height: cmd.implicitHeight + 18
                radius: 8
                color: Qt.rgba(0, 0, 0, 0.5)
                TextEdit {
                    id: cmd
                    x: 9; y: 9
                    width: parent.width - 18
                    text: card.action ? card.action.displayCommand : ""
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    color: Theme.text
                    selectionColor: Theme.alpha(Theme.blue, 0.5)
                    font.family: Theme.mono
                    font.pixelSize: 11
                }
            }
            Label {
                width: parent.width
                text: I18n.tr("It runs as you, without a shell. If the plugin changes this command, Railside asks again.")
                size: 11
                color: Theme.muted
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                PillButton { visible: card.cancelable; text: I18n.tr("Cancel"); onClicked: card.cancel() }
                AccentPill {
                    text: card.isCommand ? I18n.tr("Allow and run") : I18n.tr("Allow and open")
                    fontSize: 11
                    onClicked: card.allow()
                }
            }
        }
    }

    component ActionButton: Rectangle {
        id: button
        property var action: null
        property bool busy: false
        property bool armed: false
        property string iconName: ""
        property string title: ""
        signal run()
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 32
        radius: 10
        opacity: busy ? 0.55 : 1
        color: armed ? Theme.alpha(Theme.orange, 0.18) : (mouse.containsMouse && !busy ? Theme.cardHover : Theme.card)
        Behavior on color { ColorAnimation { duration: Theme.hoverDuration } }
        Timer { id: disarm; interval: 3000; onTriggered: button.armed = false }
        Row {
            x: 10
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 20
            spacing: 7
            Icon {
                width: 16
                anchors.verticalCenter: parent.verticalCenter
                name: button.busy ? "hourglass_empty" : button.iconName
                size: 12.5
                color: button.armed ? Theme.orange : Theme.text
            }
            Label {
                width: parent.width - 23
                anchors.verticalCenter: parent.verticalCenter
                text: button.armed ? I18n.tr("Confirm?") : (button.busy ? I18n.tr("Running…") : button.title)
                size: 12
                bold: true
                color: button.armed ? Theme.orange : Theme.text
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            enabled: !button.busy
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (button.action && button.action.confirm && !button.armed) { button.armed = true; disarm.restart(); return; }
                button.armed = false;
                button.run();
            }
        }
    }

    // Plugin not found ------------------------------------------------------------------------
    EmptyState {
        visible: !root.p && PluginStore.loaded
        Layout.fillWidth: true
        icon: "extension"
        title: I18n.tr("Plugin not found")
        message: I18n.tr("Its folder was removed from %@.", [Theme.homePath(PluginStore.root)])
    }

    // Schedule permission -----------------------------------------------------------------------
    PermissionCard {
        visible: !!root.p && PluginStore.needsSchedulePermission(root.p)
        action: root.p && root.p.schedule ? root.p.schedule.action : null
        title: root.p && root.p.schedule
            ? I18n.tr("Allow “%@” to run this every %@?", [root.p.name, Theme.duration(root.p.schedule.intervalSeconds)]) : ""
        cancelable: false
        onAllow: PluginStore.allowSchedule(root.p)
    }

    // Status card -------------------------------------------------------------------------------
    Card {
        visible: !!root.p
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            Icon {
                Layout.preferredWidth: 30
                Layout.alignment: Qt.AlignTop
                name: root.e ? PluginStore.stateSymbol(root.e.state) : "help"
                filled: !!root.e && root.e.state !== "unknown" && root.e.state !== "running"
                size: 24
                color: root.e ? PluginStore.tint(root.e.state) : Theme.faint
            }
            Column {
                Layout.fillWidth: true
                spacing: 3
                Label { width: parent.width; text: root.e ? PluginStore.stateLabel(root.e.state) : ""; size: 15; bold: true }
                Label {
                    width: parent.width
                    visible: text !== ""
                    text: root.p && root.p.status && root.p.status.summary ? root.p.status.summary : ""
                    size: 12
                    color: Theme.muted
                    wrapMode: Text.Wrap
                    elide: Text.ElideNone
                }
                Label {
                    width: parent.width
                    visible: text !== ""
                    text: root.p ? PluginStore.lastRunLine(root.p) : ""
                    size: 11
                    color: Theme.faint
                }
            }
        }
        Bar {
            visible: !!root.e && root.e.state === "running" && root.p.status && typeof root.p.status.progress === "number"
            Layout.fillWidth: true
            implicitHeight: 4
            value: root.p && root.p.status && typeof root.p.status.progress === "number" ? root.p.status.progress : 0
            fill: Theme.blue
        }
        RowLayout {
            visible: !!root.e && !!root.e.reason
            Layout.fillWidth: true
            spacing: 6
            readonly property bool waiting: !!root.e && !!root.e.reason && root.e.reason.kind === "noStatus"
            Icon {
                visible: !parent.waiting
                Layout.alignment: Qt.AlignTop
                name: "schedule"
                size: 13
                color: root.e ? PluginStore.tint(root.e.state) : Theme.faint
            }
            Label {
                Layout.fillWidth: true
                text: root.e && root.e.reason ? PluginStore.reasonText(root.e.reason) : ""
                size: 11.5
                weight: parent.waiting ? Font.Normal : Font.Medium
                color: parent.waiting ? Theme.muted : (root.e ? PluginStore.tint(root.e.state) : Theme.muted)
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
        }
    }

    // Issues ------------------------------------------------------------------------------------
    readonly property var issues: p && p.status ? p.status.issues || [] : []
    SectionLabel { visible: root.issues.length > 0; text: I18n.tr("Issues") }
    Repeater {
        model: root.issues
        Card {
            required property var modelData
            padding: 11
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    Layout.topMargin: 5
                    width: 7; height: 7; radius: 3.5
                    color: modelData.severity === "error" ? Theme.red : modelData.severity === "warning" ? Theme.orange : Theme.blue
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 4
                    TextEdit {
                        width: parent.width
                        text: modelData.message
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.blue, 0.5)
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.weight: Font.DemiBold
                    }
                    TextEdit {
                        width: parent.width
                        visible: !!modelData.fix
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: TextEdit.RichText
                        selectionColor: Theme.alpha(Theme.blue, 0.5)
                        font.family: Theme.font
                        font.pixelSize: 11
                        color: Theme.muted
                        text: "<span style='color:" + Theme.faint + "'>" + Theme.escapeHtml(I18n.tr("How to fix: ")) + "</span>"
                              + Theme.escapeHtml(modelData.fix || "")
                    }
                }
            }
        }
    }

    // Details -----------------------------------------------------------------------------------
    readonly property var items: p && p.status ? p.status.items || [] : []
    SectionLabel { visible: root.items.length > 0; text: I18n.tr("Details") }
    Rectangle {
        visible: root.items.length > 0
        Layout.fillWidth: true
        implicitHeight: detailCol.implicitHeight + 6
        radius: 15
        color: Theme.card
        Column {
            id: detailCol
            x: 12; y: 3
            width: parent.width - 24
            Repeater {
                model: root.items
                Item {
                    required property var modelData
                    required property int index
                    width: detailCol.width
                    height: Math.max(itemLabel.implicitHeight, itemValue.implicitHeight) + 14
                    Label {
                        id: itemLabel
                        y: 7
                        width: Math.min(implicitWidth, parent.width * 0.5)
                        text: modelData.label
                        size: 12
                        color: Theme.muted
                    }
                    TextEdit {
                        id: itemValue
                        y: 7
                        x: itemLabel.width + 12
                        width: parent.width - x
                        horizontalAlignment: TextEdit.AlignRight
                        text: modelData.value
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        color: Theme.text
                        selectionColor: Theme.alpha(Theme.blue, 0.5)
                        font.family: Theme.font
                        font.pixelSize: 12
                        font.weight: Font.Medium
                    }
                    Rectangle {
                        visible: index < root.items.length - 1
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: 0.5
                        color: Theme.hairline
                    }
                }
            }
        }
    }

    // Actions -----------------------------------------------------------------------------------
    readonly property var actions: p ? p.actions : []
    readonly property bool hasSettings: !!p && p.settings.length > 0
    SectionLabel { visible: root.actions.length > 0 || root.hasSettings; text: I18n.tr("Actions") }
    PermissionCard {
        visible: root.pending !== null
        action: root.pending
        onCancel: root.pending = null
        onAllow: {
            // Grant only what the card showed: if the plugin changed meanwhile, ask again.
            const a = root.p.actions.find(x => x.id === root.pending.id);
            if (!a || a.permissionKey !== root.pending.permissionKey) {
                root.pending = a && a.requiresPermission ? a : null;
                return;
            }
            PluginStore.allow(a);
            PluginStore.perform(a, root.p);
            root.pending = null;
        }
    }
    GridLayout {
        visible: root.actions.length > 0 || root.hasSettings
        Layout.fillWidth: true
        columns: 2
        columnSpacing: 6
        rowSpacing: 6
        // Keyed: the report is re-read every minute; buttons (and their "Confirm?") survive it.
        Keyed { id: keyedActions; source: root.actions }
        Repeater {
            model: keyedActions.model
            ActionButton {
                required property string key
                readonly property var a: keyedActions.byKey[key] || null
                action: a
                title: a ? a.title : ""
                iconName: a ? Theme.symbol(a.symbol || a.defaultSymbol) : ""
                busy: !!a && a.kind === "command" && PluginStore.isRunning(root.p)
                onRun: {
                    if (!a) return;
                    if (PluginStore.isAllowed(a)) PluginStore.perform(a, root.p);
                    else root.pending = a;
                }
            }
        }
        ActionButton {
            visible: root.hasSettings
            title: I18n.tr("Settings")
            iconName: "tune"
            onRun: {
                PluginStore.editingSettings = root.pluginID;
                Ui.openSettings("plugins");
            }
        }
    }

    // Last action failure -------------------------------------------------------------------------
    readonly property var failure: p ? PluginStore.actionErrors[p.id] || null : null
    Card {
        visible: root.failure !== null
        padding: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Icon { name: "error"; filled: true; size: 15; color: Theme.red; Layout.alignment: Qt.AlignTop }
            Label {
                Layout.fillWidth: true
                text: root.failure ? root.failure.message : ""
                size: 11.5
                wrapMode: Text.Wrap
                elide: Text.ElideNone
            }
            PillButton {
                visible: !!root.failure && root.failure.log !== ""
                text: I18n.tr("Open log")
                onClicked: SystemActions.openInFileManager(root.failure.log)
            }
        }
    }

    // Folder ------------------------------------------------------------------------------------
    RowLayout {
        visible: !!root.p
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        Layout.topMargin: 8
        spacing: 6
        Label {
            Layout.fillWidth: true
            text: root.p ? Theme.homePath(root.p.directory) : ""
            size: 10.5
            mono: true
            color: Theme.faint
            elide: Text.ElideMiddle
        }
        IconButton {
            icon: "folder"
            help: I18n.tr("Show the plugin folder")
            onClicked: SystemActions.reveal(root.p.directory)
        }
    }
}
