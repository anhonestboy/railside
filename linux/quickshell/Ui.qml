pragma Singleton

import QtQuick
import Quickshell

// UI state, mirrored from Store/NotchState.swift: which module is selected, whether the
// panel is open, rail auto-hide, and the Settings window. Rail taps toggle the *slot*
// (group) and reopen the tab last used in it.
Singleton {
    id: ui

    property bool railVisible: true
    property string selectedModuleID: "health"
    property bool expanded: false
    readonly property bool open: expanded
    // "" when closed: the old API, still used by a few callers.
    readonly property string module: expanded ? selectedModuleID : ""
    property var lastSelectedInGroup: ({})

    // Auto-hide (NotchState.hideRail / revealRail)
    property bool railHidden: false

    // Settings window
    property bool settingsOpen: false
    property string settingsPage: "general"

    // Apps edit mode (Alt held or the Edit button)
    // The panel's focused item while it holds the keyboard, else "" (IPC `focus`, for tests).
    property string keyboardFocus: ""
    property bool altDown: false

    onSelectedModuleIDChanged: {
        const lead = Modules.groupLeadID(selectedModuleID);
        if (lead) {
            const next = Object.assign({}, lastSelectedInGroup);
            next[lead] = selectedModuleID;
            lastSelectedInGroup = next;
        }
    }

    // Keep the selection valid when sections change.
    Connections {
        target: Modules
        function onGroupsChanged() {
            if (Modules.moduleIDs.indexOf(ui.selectedModuleID) < 0 && Modules.moduleIDs.length > 0)
                ui.selectedModuleID = Modules.moduleIDs[0];
        }
    }

    // Accepts aliases so key binds read naturally; returns a module id or "".
    function normalize(name) {
        const n = String(name || "").toLowerCase().trim();
        const aliases = {
            score: "health", devservers: "dev", "dev-servers": "dev", servers: "dev", ports: "dev",
            process: "processes", cpu: "processes", ram: "processes", memory: "processes", top: "processes",
            sensor: "sensors", temps: "sensors", thermal: "sensors", battery: "sensors", power: "sensors",
            launcher: "apps", folder: "folders", files: "shelf", clip: "clipboard", note: "notes", tool: "tools",
            calc: "tools", calculator: "tools"
        };
        const id = aliases[n] || n;
        if (Modules.moduleIDs.indexOf(id) >= 0) return id;
        if (Modules.moduleIDs.indexOf("plugin." + id) >= 0) return "plugin." + id;
        return "";
    }

    function openModule(name) {
        if (name === undefined || name === null || name === "") { openPanel(); return true; }
        if (String(name).toLowerCase() === "settings") { openSettings(); return true; }
        const m = normalize(name);
        if (m === "") return false;
        openPanel(m);
        return true;
    }

    function openPanel(moduleID) {
        if (moduleID && Modules.moduleIDs.indexOf(moduleID) >= 0) selectedModuleID = moduleID;
        railVisible = true;
        railHidden = false;
        expanded = true;
    }

    function close() {
        expanded = false;
    }

    // Rail tap: toggles the slot containing moduleID, reopening the tab last used in it.
    function toggle(moduleID) {
        if (!moduleID) { expanded ? close() : openPanel(); return; }
        const lead = Modules.groupLeadID(moduleID);
        if (expanded && lead === Modules.groupLeadID(selectedModuleID)) close();
        else openPanel((lead && lastSelectedInGroup[lead]) || moduleID);
    }

    function toggleModule(name) {
        const m = normalize(name);
        if (m === "") return false;
        if (expanded && selectedModuleID === m) close();
        else openPanel(m);
        return true;
    }

    function openSettings(page) {
        close();
        if (page) settingsPage = page;
        settingsOpen = true;
    }

    // Health issue actions (NotchState.navigate)
    function navigate(action) {
        if (action === "devServers") selectedModuleID = "dev";
        else if (action === "processes") selectedModuleID = "processes";
        else if (action === "sensors") selectedModuleID = "sensors";
        else if (action === "storage") Quickshell.execDetached(["sh", "-c", "command -v baobab >/dev/null && exec baobab || exec xdg-open \"$HOME\""]);
    }
}
