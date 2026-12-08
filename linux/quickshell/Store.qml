pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The only data source: one long-running `railside watch` that prints one JSON
// snapshot per line. Everything on screen binds to `frame`.
Singleton {
    id: root

    // Latest parsed snapshot, or null before the first line arrives.
    property var frame: null
    // starting | live | stale | missing | error
    property string status: "starting"
    property string lastError: ""
    property real lastFrameAt: 0
    readonly property bool hasData: frame !== null

    // Finds the CLI: $RAILSIDE_BIN, then PATH, then ~/.local/bin (Hyprland's
    // exec does not always have ~/.local/bin on PATH).
    readonly property var cliEnvironment: ({
        RAILSIDE_LANGUAGE: Settings.language,
        RAILSIDE_LOCALIZATIONS: Quickshell.shellDir + "/../../Resources"
    })
    readonly property string resolveBin: 'bin="${RAILSIDE_BIN:-$(command -v railside 2>/dev/null || echo "$HOME/.local/bin/railside")}"; '
        + '[ -x "$bin" ] || { echo "railside CLI not found (looked for $bin)" >&2; exit 127; }; '

    // Convenience views on the frame -------------------------------------------
    readonly property var health: frame ? frame.health : null
    readonly property var cpu: frame ? frame.cpu : null
    readonly property var memory: frame ? frame.memory : null
    readonly property var thermal: frame ? frame.thermal : null
    readonly property var battery: frame ? frame.battery : null
    readonly property var disk: frame ? frame.disk : null
    readonly property var power: frame ? frame.power : null
    readonly property var machine: frame ? frame.machine : null
    readonly property var devServers: frame && frame.devServers ? frame.devServers : []
    readonly property var listeners: frame && frame.listeners ? frame.listeners : []
    readonly property var apps: frame && frame.apps ? frame.apps : []
    readonly property var idleServers: devServers.filter(s => s.isIdle)
    readonly property real devMemory: devServers.reduce((sum, s) => sum + (s.memory || 0), 0)

    // Sensors sorted hottest first; thermal.cpu is null on Asahi, so the rail
    // falls back to the hottest sensor and then to system power.
    readonly property var sensors: {
        const list = thermal && thermal.sensors ? thermal.sensors.slice() : [];
        list.sort((a, b) => b.celsius - a.celsius);
        return list;
    }
    readonly property var hottest: sensors.length > 0 ? sensors[0] : null
    readonly property var headlineTemp: {
        if (!thermal) return null;
        if (thermal.cpu !== null && thermal.cpu !== undefined) return { name: "CPU", celsius: thermal.cpu };
        return hottest;
    }
    readonly property var topCpuApp: {
        let best = null;
        for (const a of apps)
            if (!best || a.cpuPercent > best.cpuPercent) best = a;
        return best;
    }
    readonly property string machineLabel: machine
        ? machine.chip.replace(/^Apple /, "") + " · " + Math.round(machine.totalMemory / 1e9) + " GB" : ""

    // Histories for the sparklines (MonitorStore: 150 samples).
    property var memoryHistory: []
    property var temperatureHistory: []
    readonly property int historyCapacity: 150
    function pushHistory(list, value) {
        const next = list.concat([value]);
        return next.length > historyCapacity ? next.slice(next.length - historyCapacity) : next;
    }

    // Servers being stopped: id -> timestamp, so rows can show "Stopping…".
    property var stopping: ({})

    property int failures: 0
    function ingest(line) {
        if (!line || line[0] !== "{") return;
        try {
            const parsed = JSON.parse(line);
            frame = parsed;
            failures = 0;
            memoryHistory = pushHistory(memoryHistory, parsed.memory.usedFraction);
            const t = parsed.thermal.cpu !== null && parsed.thermal.cpu !== undefined ? parsed.thermal.cpu
                : (parsed.thermal.sensors && parsed.thermal.sensors.length ? Math.max(...parsed.thermal.sensors.map(x => x.celsius)) : null);
            if (t !== null) temperatureHistory = pushHistory(temperatureHistory, t);
            lastFrameAt = Date.now();
            status = "live";
            lastError = "";
            pruneStopping();
        } catch (e) {
            lastError = "bad JSON from railside watch: " + e;
        }
    }

    function pruneStopping() {
        const ids = devServers.map(s => s.id);
        const now = Date.now();
        let changed = false;
        const next = {};
        for (const id in stopping) {
            if (ids.indexOf(id) >= 0 && now - stopping[id] < 15000) next[id] = stopping[id];
            else changed = true;
        }
        if (changed) stopping = next;
    }

    // Started once Settings has loaded, so the first watch already speaks its language.
    function startWatch() { watchLanguage = Settings.language; watcher.running = true; }
    Component.onCompleted: if (Settings.loaded) startWatch()

    Process {
        id: watcher
        running: false
        command: ["sh", "-c", root.resolveBin + 'exec "$bin" watch --interval 2 --top 40']
        // The CLI writes headlines, grades and labels in the panel's language.
        environment: root.cliEnvironment
        stdout: SplitParser {
            onRead: data => root.ingest(data)
        }
        stderr: SplitParser {
            // The static build links the system libcurl, which warns about
            // symbol versions on every start; that is noise, not an error.
            onRead: data => {
                if (data.indexOf("no version information available") < 0 && data.trim() !== "")
                    root.lastError = data.trim();
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 127) {
                root.status = "missing";
                root.frame = null;
            } else {
                root.status = root.frame ? "stale" : "error";
            }
            // Back off while it keeps failing (2 s, 4 s … 60 s); a frame resets it.
            root.failures++;
            restartTimer.interval = exitCode === 127 ? 10000 : Math.min(60000, 2000 * Math.pow(2, Math.min(5, root.failures - 1)));
            restartTimer.start();
        }
    }

    property string watchLanguage: ""
    function followLanguage() {
        if (watcher.running && watchLanguage !== Settings.language) watcher.running = false;
    }
    // Restart the watch when the language changes, so its texts follow.
    Connections {
        target: Settings
        function onLanguageChanged() { root.followLanguage(); }
        function onLoadedChanged() { if (Settings.loaded && !watcher.running) root.startWatch(); }
    }

    Timer {
        id: restartTimer
        interval: 2000
        onTriggered: root.startWatch()
    }

    // A watch that is alive but silent (stopped, swapped out) shows as stale.
    Timer {
        interval: 3000
        running: true
        repeat: true
        onTriggered: {
            if (root.status === "live" && Date.now() - root.lastFrameAt > 9000)
                root.status = "stale";
        }
    }

    // Actions --------------------------------------------------------------------

    function openUrl(url) {
        Quickshell.execDetached(["xdg-open", url]);
    }

    function openFolder(path) {
        if (path) Quickshell.execDetached(["xdg-open", path]);
    }

    function stopServer(server) {
        if (!server || stopping[server.id]) return;
        const next = Object.assign({}, stopping);
        next[server.id] = Date.now();
        stopping = next;
        if (server.ports && server.ports.length > 0) {
            // `railside kill <port>` stops the whole process tree.
            Quickshell.execDetached(["sh", "-c", resolveBin + 'exec "$bin" kill "$1"', "railside-kill", String(server.ports[0])]);
        } else {
            Quickshell.execDetached(["kill", "-TERM", String(server.rootPID)]);
        }
    }

    // Mac: terminate(group:). The frame lists up to 12 processes per group.
    function stopGroup(group) {
        if (!group || !group.processes) return;
        Quickshell.execDetached(["kill", "-TERM"].concat(group.processes.map(p => String(p.pid))));
    }

    function openSystemMonitor() {
        Quickshell.execDetached(["sh", "-c",
            "for c in missioncenter resources gnome-system-monitor plasma-systemmonitor ksysguard; do "
            + "command -v $c >/dev/null && exec $c; done; "
            + "for t in kitty foot alacritty; do command -v $t >/dev/null && exec $t -e sh -c 'btop || htop || top'; done"]);
    }

    function stopIdle() {
        for (const s of idleServers) stopServer(s);
    }
}
