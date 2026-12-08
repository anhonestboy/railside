pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// "Launch at login" on Hyprland (Mac: SMAppService). Two ways, detected at start:
// - a user systemd unit, when the session starts graphical-session.target (uwsm, …);
// - otherwise an exec line for the Hyprland config. Railside never edits the compositor
//   config: Settings shows the line to copy, and says when it is already there.
Singleton {
    id: auto

    readonly property string home: Quickshell.env("HOME")
    readonly property string shellDir: Quickshell.shellDir
    readonly property string shellPath: shellDir.indexOf(home) === 0 ? "~" + shellDir.slice(home.length) : shellDir
    readonly property string command: "qs -p " + shellPath + " -d -n"
    readonly property string unitPath: home + "/.config/systemd/user/railside.service"

    property bool checked: false
    property bool systemdSession: false     // graphical-session.target is active
    property bool unitEnabled: false
    property bool luaConfig: false          // ~/.config/hypr/hyprland.lua
    property bool inHyprConfig: false       // a line mentioning railside/linux/quickshell already there
    readonly property string mode: systemdSession ? "systemd" : "hyprland"
    readonly property string hyprLine: luaConfig
        ? 'hl.on("hyprland.start", function() hl.exec_cmd("' + command + '") end)'
        : "exec-once = " + command

    function refresh() { probe.running = true; }
    Component.onCompleted: refresh()

    Process {
        id: probe
        command: ["sh", "-c",
            'systemctl --user is-active -q graphical-session.target && echo session; '
            + 'systemctl --user is-enabled -q railside.service 2>/dev/null && echo unit; '
            + '[ -f "$HOME/.config/hypr/hyprland.lua" ] && echo lua; '
            + 'grep -qs "linux/quickshell" "$HOME/.config/hypr/hyprland.lua" "$HOME/.config/hypr/hyprland.conf" && echo inconfig; true']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                auto.systemdSession = lines.indexOf("session") >= 0;
                auto.unitEnabled = lines.indexOf("unit") >= 0;
                auto.luaConfig = lines.indexOf("lua") >= 0;
                auto.inHyprConfig = lines.indexOf("inconfig") >= 0;
                auto.checked = true;
            }
        }
    }

    function setUnit(enabled) {
        const unit = "[Unit]\nDescription=Railside rail (Quickshell)\nPartOf=graphical-session.target\nAfter=graphical-session.target\n\n"
            + "[Service]\nExecStart=/usr/bin/env qs -p " + shellDir + " -n\nRestart=on-failure\n\n"
            + "[Install]\nWantedBy=graphical-session.target\n";
        const script = enabled
            ? 'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1" && systemctl --user daemon-reload && systemctl --user enable railside.service'
            : 'systemctl --user disable railside.service; rm -f "$1"; systemctl --user daemon-reload';
        setter.command = ["sh", "-c", script, "autostart", unitPath, unit];
        setter.running = true;
    }
    Process {
        id: setter
        onExited: auto.refresh()
    }
}
