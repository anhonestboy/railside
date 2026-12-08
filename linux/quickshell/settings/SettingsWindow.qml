import QtQuick
import QtQuick.Layouts
import Quickshell
import "../components"
import ".."

// The Settings window (Settings/SettingsView.swift): a 720×620 dark window with a sidebar
// of pages. Opened by the gear in the panel footer, a right-click on the rail, or
// `qs ipc … call railside settings <page>`. Fixed size, so Hyprland floats it.
FloatingWindow {
    id: win
    title: I18n.tr("Railside Settings")
    visible: Ui.settingsOpen
    implicitWidth: 720
    implicitHeight: 620
    minimumSize: Qt.size(720, 620)
    maximumSize: Qt.size(720, 620)
    color: Theme.panel

    onVisibleChanged: if (!visible) Ui.settingsOpen = false

    readonly property var pages: [
        { id: "general", title: I18n.tr("General"), icon: "settings" },
        { id: "rail", title: I18n.tr("Side rail"), icon: "side_navigation" },
        { id: "sections", title: I18n.tr("Sections"), icon: "stacks" },
        { id: "plugins", title: I18n.tr("Plugins"), icon: "extension" },
        { id: "about", title: I18n.tr("About"), icon: "info" }
    ]
    readonly property string page: pages.some(p => p.id === Ui.settingsPage) ? Ui.settingsPage : "general"

    Shortcut { sequences: ["Escape", "Ctrl+W"]; onActivated: Ui.settingsOpen = false }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        // Sidebar ------------------------------------------------------------------------
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 200
            color: Qt.rgba(1, 1, 1, 0.03)

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 4

                RowLayout {
                    Layout.topMargin: 28
                    Layout.bottomMargin: 16
                    Layout.leftMargin: 8
                    spacing: 10
                    Image {
                        source: "file://" + Quickshell.shellDir + "/../../Resources/AppIcon-1024.png"
                        sourceSize: Qt.size(60, 60)
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        smooth: true
                    }
                    Label { text: "Railside"; size: 15; bold: true }
                }

                Repeater {
                    model: win.pages
                    Rectangle {
                        id: item
                        required property var modelData
                        readonly property bool selected: modelData.id === win.page
                        Layout.fillWidth: true
                        implicitHeight: 32
                        radius: 8
                        color: selected ? Theme.selected : (itemMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.05) : "transparent")
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 9
                            Icon { name: item.modelData.icon; size: 16; color: item.selected ? Theme.text : Theme.muted; Layout.preferredWidth: 18 }
                            Label { text: item.modelData.title; size: 13; weight: Font.Medium; color: item.selected ? Theme.text : Theme.muted; Layout.fillWidth: true }
                        }
                        MouseArea {
                            id: itemMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Ui.settingsPage = item.modelData.id
                        }
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
        Rectangle { Layout.fillHeight: true; Layout.preferredWidth: 0.5; color: Theme.hairline }

        // Page -------------------------------------------------------------------------------
        Flickable {
            id: flick
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: pageColumn.implicitHeight + 56
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height

            ColumnLayout {
                id: pageColumn
                x: 28
                y: 28
                width: flick.width - 56
                spacing: 18

                Label {
                    text: (win.pages.find(p => p.id === win.page) || {}).title || ""
                    size: 20
                    bold: true
                }
                Loader {
                    Layout.fillWidth: true
                    sourceComponent: ({ general: generalPage, rail: railPage, sections: sectionsPage, plugins: pluginsPage, about: aboutPage })[win.page]
                    onLoaded: flick.contentY = 0
                }
            }
        }
    }

    // General ----------------------------------------------------------------------------
    Component {
        id: generalPage
        ColumnLayout {
            spacing: 18
            SettingsCard {
                SettingsRow {
                    title: I18n.tr("Language")
                    Segmented {
                        implicitWidth: Math.max(300, naturalWidth)
                        options: [{ value: "en", label: "English" }, { value: "it", label: "Italiano" }, { value: "system", label: I18n.tr("System language") }]
                        current: Settings.language
                        onPicked: v => Settings.language = v
                    }
                }
                SettingsRow {
                    title: I18n.tr("Launch at login")
                    detail: Autostart.mode === "systemd"
                        ? I18n.tr("Start Railside automatically when you log in.") + " (systemd: ~/.config/systemd/user/railside.service)"
                        : Autostart.inHyprConfig ? I18n.tr("Already started by your Hyprland config.")
                        : I18n.tr("Hyprland starts it from its config. Add this line to %@:", [Autostart.luaConfig ? "~/.config/hypr/hyprland.lua" : "~/.config/hypr/hyprland.conf"])
                    Switch {
                        visible: Autostart.mode === "systemd"
                        checked: Autostart.unitEnabled
                        onToggled: c => Autostart.setUnit(c)
                    }
                    Icon { visible: Autostart.mode !== "systemd" && Autostart.inHyprConfig; name: "check_circle"; size: 20; color: Theme.green }
                }
                CopyLine {
                    visible: Autostart.mode !== "systemd" && !Autostart.inHyprConfig
                    text: Autostart.hyprLine
                }
                SettingsRow {
                    title: I18n.tr("Show other listening ports")
                    detail: I18n.tr("In the Dev section, also list ports that don't belong to a dev server (databases, Docker…).")
                    Switch { checked: Settings.showOtherPorts; onToggled: c => Settings.showOtherPorts = c }
                }
                SettingsRow {
                    title: I18n.tr("Open / close the panel")
                    detail: I18n.tr("Bind a key in your Hyprland config (Railside never edits it):")
                    showsDivider: false
                    Rectangle {
                        implicitWidth: keys.implicitWidth + 20
                        implicitHeight: 24
                        radius: 6
                        color: Qt.rgba(1, 1, 1, 0.1)
                        Label { id: keys; anchors.centerIn: parent; text: "Super Alt N"; size: 12; bold: true }
                    }
                }
                CopyLine {
                    text: Autostart.luaConfig
                        ? 'hl.bind("SUPER + ALT + N", hl.dsp.exec_cmd("qs ipc -p ' + Autostart.shellPath + ' call railside toggleModule health"))'
                        : "bind = SUPER ALT, N, exec, qs ipc -p " + Autostart.shellPath + " call railside toggleModule health"
                }
            }
        }
    }

    // Side rail ------------------------------------------------------------------------------
    Component {
        id: railPage
        ColumnLayout {
            spacing: 18
            SettingsCard {
                SettingsRow {
                    title: I18n.tr("Screen edge")
                    Segmented {
                        implicitWidth: Math.max(160, naturalWidth)
                        options: [{ value: "right", label: I18n.tr("Right") }, { value: "left", label: I18n.tr("Left") }]
                        current: Settings.edge
                        onPicked: v => Settings.edge = v
                    }
                }
                SettingsRow {
                    title: I18n.tr("Display")
                    showsDivider: false
                    Segmented {
                        implicitWidth: Math.max(Math.min(300, 110 * options.length), naturalWidth)
                        options: [{ value: "", label: I18n.tr("First screen") }].concat(Quickshell.screens.map(s => ({ value: s.name, label: s.name })))
                        current: Settings.screen
                        onPicked: v => Settings.screen = v
                    }
                }
            }
            SettingsCard {
                SettingsRow {
                    title: I18n.tr("Holiday lights")
                    detail: I18n.tr("Colored lights around the rail, from December 1 to January 7.")
                    showsDivider: false
                    Switch { checked: Settings.holidayLights; onToggled: c => Settings.holidayLights = c }
                }
            }
            SettingsCard {
                SettingsRow {
                    title: I18n.tr("Values under the rings")
                    detail: I18n.tr("95, 34, 4/10… Off: smaller rings and a shorter rail; the values stay in the tooltips.")
                    showsDivider: false
                    Switch { checked: Settings.showsRingValues; onToggled: c => Settings.showsRingValues = c }
                }
            }
            SettingsCard {
                SettingsRow {
                    title: I18n.tr("Auto-hide")
                    detail: I18n.tr("The rail slides away when you don't need it and comes back when the cursor rests on the screen edge.")
                    Switch { checked: Settings.autoHide; onToggled: c => Settings.autoHide = c }
                }
                SettingsRow {
                    title: I18n.tr("Show delay")
                    detail: I18n.tr("How long the cursor rests on the edge before the rail appears.")
                    enabled: Settings.autoHide
                    Segmented {
                        implicitWidth: Math.max(280, naturalWidth)
                        fontSize: 11
                        options: Settings.revealDelayOptions.map(s => ({ value: s, label: Settings.secondsLabel(s) }))
                        current: Settings.revealDelay
                        onPicked: v => Settings.revealDelay = v
                    }
                }
                SettingsRow {
                    title: I18n.tr("Hide delay")
                    detail: I18n.tr("How long the cursor is away before the rail hides.")
                    enabled: Settings.autoHide
                    Segmented {
                        implicitWidth: Math.max(240, naturalWidth)
                        fontSize: 11
                        options: Settings.hideDelayOptions.map(s => ({ value: s, label: Settings.secondsLabel(s) }))
                        current: Settings.hideDelay
                        onPicked: v => Settings.hideDelay = v
                    }
                }
                SettingsRow {
                    title: I18n.tr("Reveal area")
                    detail: I18n.tr("How much of the screen edge brings the rail back, centered on it.")
                    enabled: Settings.autoHide
                    Segmented {
                        implicitWidth: Math.max(260, naturalWidth)
                        fontSize: 11
                        options: Settings.revealZoneOptions.map(z => ({ value: z, label: Settings.zoneLabel(z) }))
                        current: Settings.revealZone
                        onPicked: v => Settings.revealZone = v
                    }
                }
                SettingsRow {
                    title: I18n.tr("Show handle")
                    detail: I18n.tr("A thin bar on the edge while the rail is hidden. Without it the edge stays clean; the reveal area still works.")
                    enabled: Settings.autoHide
                    showsDivider: false
                    Switch { checked: Settings.showsHandle; onToggled: c => Settings.showsHandle = c }
                }
            }
        }
    }

    // Sections ---------------------------------------------------------------------------
    Component {
        id: sectionsPage
        SectionsPage {}
    }

    // Plugins ----------------------------------------------------------------------------
    Component {
        id: pluginsPage
        PluginsPage {}
    }

    // About ------------------------------------------------------------------------------
    Component {
        id: aboutPage
        ColumnLayout {
            spacing: 18
            RowLayout {
                spacing: 16
                Image {
                    source: "file://" + Quickshell.shellDir + "/../../Resources/AppIcon-1024.png"
                    sourceSize: Qt.size(128, 128)
                    Layout.preferredWidth: 64
                    Layout.preferredHeight: 64
                }
                ColumnLayout {
                    spacing: 3
                    Label { text: "Railside"; size: 18; bold: true }
                    Label { text: I18n.tr("Version %@", [About.version]) + " · Linux (Quickshell)"; size: 12; color: Theme.muted }
                    Label { text: I18n.tr("Open source · MIT license"); size: 12; color: Theme.muted }
                }
            }
            SettingsCard {
                SettingsRow {
                    title: I18n.tr("Privacy")
                    detail: I18n.tr("Railside collects nothing. It goes online only to check for updates on GitHub (you can turn that off) and to load the plugin catalog while Settings → Plugins is open. Everything else is read locally; clipboard history stays in memory.")
                    showsDivider: true
                }
                SettingsRow {
                    title: I18n.tr("Files")
                    detail: "~/.config/railside/settings.json · ~/.local/share/Railside/notes.json · ~/.local/share/Railside/Plugins"
                    showsDivider: false
                }
            }
        }
    }

    // A command to copy into a config file, with a Copy button.
    component CopyLine: Item {
        id: line
        property string text: ""
        property bool copied: false
        Layout.fillWidth: true
        implicitHeight: box.implicitHeight + 12
        Rectangle {
            id: box
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            implicitHeight: lineText.implicitHeight + 16
            radius: 8
            color: Qt.rgba(1, 1, 1, 0.05)
            Label {
                id: lineText
                anchors.left: parent.left
                anchors.right: copy.left
                anchors.margins: 10
                anchors.verticalCenter: parent.verticalCenter
                text: line.text
                mono: true
                size: 11
                wrapMode: Text.WrapAnywhere
                elide: Text.ElideNone
            }
            IconButton {
                id: copy
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                icon: line.copied ? "check" : "content_copy"
                tint: line.copied ? Theme.green : Qt.rgba(1, 1, 1, 0.85)
                onClicked: {
                    SystemActions.copyText(line.text);
                    line.copied = true;
                    resetCopied.restart();
                }
                Timer { id: resetCopied; interval: 1200; onTriggered: line.copied = false }
            }
        }
    }
}
