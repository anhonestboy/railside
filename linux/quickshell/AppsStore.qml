pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Wayland

// The app launcher (Mac: AppLauncherStore). Pinned apps are desktop-entry ids saved in
// settings.json; "running" comes from the Wayland toplevels, matched to desktop entries
// with DesktopEntries.heuristicLookup (app id → entry).
Singleton {
    id: store

    readonly property var columnOptions: [4, 5, 6]
    readonly property var entries: Settings.pinnedApps

    // First installed app of each group, like the Mac's developer-friendly default list.
    readonly property var defaultGroups: [
        ["org.gnome.Nautilus", "org.kde.dolphin", "thunar", "nemo", "pcmanfm"],
        ["org.mozilla.firefox", "firefox"],
        ["google-chrome", "chromium-browser", "chromium", "brave-browser", "com.brave.Browser", "zen"],
        ["com.microsoft.VSCode", "code", "com.visualstudio.code", "codium"],
        ["dev.zed.Zed", "zed"],
        ["com.mitchellh.ghostty", "kitty", "foot", "Alacritty", "org.wezfurlong.wezterm", "org.gnome.Ptyxis", "org.gnome.Console"],
        ["com.figma.Desktop"],
        ["com.slack.Slack", "slack"],
        ["org.gnome.SystemMonitor", "org.kde.plasma-systemmonitor", "io.missioncenter.MissionCenter"],
        ["org.gnome.Settings", "systemsettings"]
    ]
    function defaultEntries() {
        const result = [];
        for (const group of defaultGroups) {
            const id = group.find(id => DesktopEntries.byId(id) !== null);
            if (id) result.push(id);
        }
        return result;
    }
    // Seed once, when the desktop entries are known.
    readonly property int entryCount: DesktopEntries.applications.values.length
    function seed() {
        if (Settings.loaded && !Settings.appsSeeded && entryCount > 0) {
            Settings.pinnedApps = defaultEntries();
            Settings.appsSeeded = true;
        }
    }
    onEntryCountChanged: seed()
    Connections { target: Settings; function onLoadedChanged() { store.seed(); } }
    Component.onCompleted: seed()

    function entry(id) { return DesktopEntries.byId(id); }
    function name(id) { const e = entry(id); return e ? e.name : id.replace(/\.desktop$/, "").split(".").pop(); }
    function icon(id) { const e = entry(id); return e ? e.icon : ""; }

    // Running ------------------------------------------------------------------------------
    readonly property var toplevels: ToplevelManager.toplevels.values
    function entryIdFor(appId) {
        if (!appId) return "";
        const e = DesktopEntries.heuristicLookup(appId);
        return e ? e.id : appId;
    }
    readonly property var running: {
        const ids = {};
        for (const t of toplevels) {
            const id = entryIdFor(t.appId);
            if (id && id !== "org.quickshell") ids[id] = true;
        }
        return ids;
    }
    function isRunning(id) { return !!running[id]; }
    readonly property int runningPinnedCount: entries.filter(id => running[id]).length
    readonly property var runningUnpinned: Object.keys(running)
        .filter(id => entries.indexOf(id) < 0 && entry(id) !== null && !entry(id).noDisplay)
        .sort((a, b) => name(a).localeCompare(name(b)))

    // Actions -------------------------------------------------------------------------------
    function launch(id) {
        const e = entry(id);
        if (!e) return;
        e.execute();
        Ui.close();
    }
    function quit(id) {
        for (const t of toplevels) if (entryIdFor(t.appId) === id) t.close();
    }
    function add(ids) {
        const list = entries.slice();
        for (const id of ids) if (id && list.indexOf(id) < 0) list.push(id);
        Settings.pinnedApps = list;
    }
    function remove(id) { Settings.pinnedApps = entries.filter(e => e !== id); }
    function isPinned(id) { return entries.indexOf(id) >= 0; }
    function togglePin(id) { if (isPinned(id)) remove(id); else add([id]); }
    // Moves the dragged entry to the position of `targetID` (Mac: move(_:onto:)).
    function move(draggedID, targetID) {
        const from = entries.indexOf(draggedID), to = entries.indexOf(targetID);
        if (from < 0 || to < 0 || from === to) return;
        const list = entries.slice();
        list.splice(from, 1);
        list.splice(to, 0, draggedID);
        Settings.pinnedApps = list;
    }
    function resetToDefaults() { Settings.pinnedApps = defaultEntries(); }

    // Every visible app, for the picker.
    function installedApps() {
        const seen = {};
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && !seen[e.id] && (seen[e.id] = true))
            .map(e => e.id)
            .sort((a, b) => name(a).localeCompare(name(b)));
    }
    // A dropped .desktop file → its entry id.
    function idFromPath(path) { return path.split("/").pop().replace(/\.desktop$/, ""); }
}
