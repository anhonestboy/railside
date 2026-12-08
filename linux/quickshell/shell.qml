import QtQuick
import Quickshell
import Quickshell.Io
import "settings"

// Railside for Linux: the black rail on a screen edge with live metric rings; clicking a
// ring grows the rail into a panel. Data comes from `railside watch` (Store.qml).
// Run with: qs -p <this folder>
ShellRoot {
    id: shell

    // Settings → Display (output name), else $RAILSIDE_SCREEN, else the first screen.
    readonly property var targetScreen: {
        const wanted = Settings.screen !== "" ? Settings.screen : Quickshell.env("RAILSIDE_SCREEN");
        const screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++)
            if (wanted && screens[i].name === wanted) return screens[i];
        return screens.length > 0 ? screens[0] : null;
    }

    RailWindow {
        screen: shell.targetScreen
    }

    SettingsWindow {}

    // Clipboard history records from start-up (in memory), like the Mac app.
    readonly property bool clipboardRecording: ClipboardStore.active

    IpcHandler {
        target: "railside"

        // Show or hide the whole rail.
        function toggle(): void {
            Ui.railVisible = !Ui.railVisible;
            if (!Ui.railVisible) Ui.close();
        }
        function show(): void { Ui.railVisible = true; Ui.railHidden = false; }
        function hide(): void { Ui.close(); Ui.railVisible = false; }

        // Open a module by id or alias (health, dev, cpu, temps, apps, shelf, notes, tools,
        // plugin ids…) or "settings". Returns false for an unknown name.
        function open(module: string): bool { return Ui.openModule(module); }
        // Open the module, or close it if it is already the open one.
        function toggleModule(module: string): bool { return Ui.toggleModule(module); }
        function close(): void { Ui.close(); }
        // Open the Settings window on a page: general | sections | plugins | about.
        // The panel's focused item when it holds the keyboard, else "" (used by tests).
        function focus(): string { return Ui.keyboardFocus; }
        function settings(page: string): void { Ui.openSettings(page); }

        // "live", "stale", "starting", "missing" or "error", plus the open module.
        function status(): string {
            return Store.status + (Ui.expanded ? " · " + Ui.selectedModuleID : "")
                + (Store.lastError !== "" ? " · " + Store.lastError : "");
        }
    }
}
