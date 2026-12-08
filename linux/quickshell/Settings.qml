pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// User preferences (Mac: Store/NotchSettings.swift + ModuleLayout + the per-module stores'
// UserDefaults), persisted as plain JSON in ~/.config/railside/settings.json: read on start,
// written (debounced) on every change.
Singleton {
    id: settings

    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/railside"
    readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || (Quickshell.env("HOME") + "/.local/share")) + "/Railside"
    readonly property string path: configDir + "/settings.json"

    // General
    property string language: "en"           // en | it | system
    property string edge: "right"            // right | left
    property string screen: ""               // output name; "" = first screen
    property bool autoHide: false
    property real revealDelay: 0.15
    property real hideDelay: 1
    property real revealZone: 176            // px of edge that reveals; 0 = whole edge
    property bool showsHandle: true
    property bool showsRingValues: true
    property bool showOtherPorts: true
    property bool holidayLights: true

    // Sections: [{id, visible, joinsPrevious}] (ModuleLayout / ModuleSlots)
    property var layout: defaultLayout

    // Apps: desktop entry ids, columns
    property var pinnedApps: []
    property bool appsSeeded: false
    property int appColumns: 5
    property bool showAppNames: true
    // Folders: absolute paths
    property var folders: []
    property bool foldersSeeded: false
    property bool showProjectFolders: true
    // Commands; "" = auto-detect
    property string editor: ""
    property string terminal: ""

    readonly property var defaultLayout: [
        ["health", false], ["dev", true], ["processes", false], ["sensors", false],
        ["apps", false], ["folders", true],
        ["shelf", false], ["clipboard", true], ["notes", true], ["tools", true]
    ].map(p => ({ id: p[0], visible: true, joinsPrevious: p[1] }))

    readonly property var keys: ["language", "edge", "screen", "autoHide", "revealDelay", "hideDelay",
        "revealZone", "showsHandle", "showsRingValues", "showOtherPorts", "holidayLights", "layout",
        "pinnedApps", "appsSeeded", "appColumns", "showAppNames", "folders", "foldersSeeded", "showProjectFolders", "editor", "terminal"]

    // Mac option lists (NotchSettings)
    readonly property var revealDelayOptions: [0, 0.15, 0.3, 0.6, 1]
    readonly property var hideDelayOptions: [0.5, 1, 2, 4, 8]
    readonly property var revealZoneOptions: [176, 360, 600, 0]

    property bool loaded: false
    property bool applying: false

    Component.onCompleted: {
        for (const k of keys) settings[k + "Changed"].connect(settings.changed);
        Quickshell.execDetached(["mkdir", "-p", configDir, dataDir]);
    }

    function changed() {
        if (loaded && !applying) saveTimer.restart();
    }

    function apply(obj) {
        applying = true;
        for (const k of keys)
            if (obj[k] !== undefined && obj[k] !== null) settings[k] = obj[k];
        applying = false;
    }

    function serialize() {
        const obj = {};
        for (const k of keys) obj[k] = settings[k];
        return JSON.stringify(obj, null, 2) + "\n";
    }

    FileView {
        id: file
        path: settings.path
        blockLoading: true
        printErrors: false
        onLoaded: {
            const raw = text();
            try { settings.apply(JSON.parse(raw)); }
            catch (e) {
                // Keep the user's file before the first save replaces it with defaults.
                console.warn("railside: settings.json unreadable, using defaults (copy kept in settings.json.broken):", e);
                backup.setText(raw);
            }
            settings.loaded = true;
        }
        onLoadFailed: settings.loaded = true   // first run: defaults, written on first change
    }

    FileView {
        id: backup
        path: settings.path + ".broken"
        printErrors: false
    }

    Timer {
        id: saveTimer
        interval: 300
        onTriggered: file.setText(settings.serialize())
    }
    // A reload or quit inside the debounce window would drop the last change.
    Component.onDestruction: if (saveTimer.running) file.setText(settings.serialize())

    function reset(key) {
        if (key === "layout") layout = defaultLayout.slice();
    }

    // Labels (NotchSettings.label…)
    function secondsLabel(s) { return s === 0 ? I18n.tr("Immediately") : I18n.number(String(s)) + " s"; }
    function zoneLabel(z) {
        return z === 0 ? I18n.tr("Whole edge") : z < 200 ? I18n.tr("Small") : z < 450 ? I18n.tr("Medium") : I18n.tr("Large");
    }
}
