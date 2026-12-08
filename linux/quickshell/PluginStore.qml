pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Status plugins (Mac: Store/PluginStore.swift). Everything about a plugin — evaluation,
// resolved action targets, permission keys, settings — comes from `railside plugins --json`
// (RailsideCore); this store polls, runs, remembers and notifies.
//
// - The Plugins folder is fingerprinted every 2 s (find + cksum); the report is re-read when it
//   changes, and at least every minute so staleness moves on.
// - Commands run only after the user allowed them, keyed by the CLI's permissionKey (plugin id,
//   the command and the plugin's codeHash: changing the code asks again). Opening web pages,
//   folders and documents needs no permission.
// - Schedules start when due (PluginModel.scheduleIsDue), once allowed. The last start of each
//   schedule is kept in ~/.config/railside/plugin-runs.json, granted permissions in
//   plugin-permissions.json, and the last notified alert of each plugin in plugin-alerts.json.
// - A plugin that turns red or goes stale sends one notification (notify-send); clicking it
//   opens the plugin's section. RAILSIDE_QUIET=1 turns notifications off.
Singleton {
    id: store

    readonly property string root: {
        const custom = Quickshell.env("RAILSIDE_PLUGINS_DIR");
        if (custom) return custom.replace(/^~(?=\/|$)/, Quickshell.env("HOME"));
        return Settings.dataDir + "/Plugins";
    }
    readonly property string permissionsPath: Settings.configDir + "/plugin-permissions.json"
    readonly property string runsPath: Settings.configDir + "/plugin-runs.json"
    readonly property string alertsPath: Settings.configDir + "/plugin-alerts.json"
    readonly property string logDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/railside/logs"
    readonly property bool quiet: Quickshell.env("RAILSIDE_QUIET") === "1"

    property var plugins: []          // the report's plugins
    property bool loaded: false
    property var permissions: []      // allowed permission keys
    property var lastRuns: ({})       // plugin id → ms when Railside last started its schedule
    property var alerted: ({})        // plugin id → alertKey already notified
    property var launched: ({})       // "pluginID/actionID" → true while its process runs
    property var actionErrors: ({})   // plugin id → {message, log}
    property real now: Date.now()
    property bool stateLoaded: false
    // Settings → Plugins opens this plugin's settings form (the panel's Settings button).
    property string editingSettings: ""

    readonly property var moduleIDs: plugins.map(p => p.moduleID)

    function plugin(id) { return plugins.find(p => p.id === id) || null; }
    function byModule(moduleID) { return plugins.find(p => p.moduleID === moduleID) || null; }

    // Permissions ---------------------------------------------------------------------------
    function isAllowed(action) {
        return !!action && (!action.requiresPermission || permissions.indexOf(action.permissionKey) >= 0);
    }
    function allow(action) {
        if (!action || permissions.indexOf(action.permissionKey) >= 0) return;
        permissions = permissions.concat([action.permissionKey]);
        permissionsFile.setText(JSON.stringify(permissions, null, 2) + "\n");
    }
    function revokeAllPermissions() {
        permissions = [];
        permissionsFile.setText("[]\n");
    }
    function needsSchedulePermission(p) { return !!p && !!p.schedule && !isAllowed(p.schedule.action); }

    // Schedules (PluginStore.runDueSchedules + Plugin.scheduleIsDue) --------------------------
    function isRunning(p) {
        if (!p) return false;
        if (p.status && p.status.state === "running") return true;
        return Object.keys(launched).some(k => k.indexOf(p.id + "/") === 0);
    }
    function scheduleIsDue(p, at) {
        const s = p.schedule;
        if (!s) return false;
        const interval = s.intervalSeconds * 1000;
        const st = p.status;
        if (st && st.state === "running" && st.startedAt && at - Date.parse(st.startedAt) < interval) return false;
        const last = lastRuns[p.id];
        if (last) return at - last >= interval;
        const ref = st ? (st.finishedAt || st.startedAt) : null;
        if (!ref) return true;
        return at - Date.parse(ref) >= interval;
    }
    function runDueSchedules() {
        if (!loaded || !stateLoaded) return;
        const at = Date.now();
        for (const p of plugins) {
            if (!scheduleIsDue(p, at) || needsSchedulePermission(p)) continue;
            if (Object.keys(launched).some(k => k.indexOf(p.id + "/") === 0)) continue;
            runSchedule(p);
        }
    }
    function runSchedule(p) {
        if (!p.schedule) return;
        const runs = Object.assign({}, lastRuns);
        runs[p.id] = Date.now();
        lastRuns = runs;
        const out = {};
        for (const id in runs) out[id] = new Date(runs[id]).toISOString().replace(/\.\d{3}Z$/, "Z");
        runsFile.setText(JSON.stringify(out, null, 2) + "\n");
        perform(p.schedule.action, p);
    }
    function allowSchedule(p) {
        if (!p || !p.schedule) return;
        allow(p.schedule.action);
        runSchedule(p);
    }
    // After its settings were saved: run the check once the report has the new values.
    property var refreshAfterReload: ({})
    function refreshSoon(id) {
        const r = Object.assign({}, refreshAfterReload);
        r[id] = true;
        refreshAfterReload = r;
        reload();
    }
    // After its settings changed: run the check again (if it has an allowed schedule).
    function refresh(p) {
        if (!p || !p.schedule || needsSchedulePermission(p)) return;
        if (Object.keys(launched).some(k => k.indexOf(p.id + "/") === 0)) return;
        runSchedule(p);
    }

    // Actions -------------------------------------------------------------------------------
    function setError(id, message, log) {
        const e = Object.assign({}, actionErrors);
        if (message) e[id] = { message: message, log: log || "" }; else delete e[id];
        actionErrors = e;
    }
    // The catalog's plugins are zsh scripts: without /bin/zsh, say how to get it.
    function invalidMessage(error) {
        if (!error) return I18n.tr("This action is invalid");
        if (/\/zsh$/.test(error)) return error + " — " + I18n.tr("zsh isn't installed. Install it (sudo dnf install zsh), then click Check now.");
        return error;
    }
    function perform(action, p) {
        if (!action || !p || !isAllowed(action)) return;
        setError(p.id, "");
        const t = action.target;
        switch (t.kind) {
        case "invalid":
            setError(p.id, invalidMessage(t.error));
            return;
        case "open": {
            const target = t.path || t.url;
            opener.createObject(store, { pluginID: p.id, target: target, reveal: false });
            return;
        }
        case "reveal":
            opener.createObject(store, { pluginID: p.id, target: t.path, reveal: true });
            return;
        case "command":
            launch(action, p);
            return;
        }
    }
    function launch(action, p) {
        const key = p.id + "/" + action.id;
        if (launched[key]) return;
        const log = logDir + "/plugin-" + p.id + "-" + action.id + ".log";
        const env = Object.assign({}, p.environment);
        const l = Object.assign({}, launched);
        l[key] = true;
        launched = l;
        runner.createObject(store, { key: key, pluginID: p.id, title: action.title, log: log,
                                     argv: action.target.argv, directory: p.directory, env: env });
    }
    function finished(key, pluginID, title, code, crashed, log) {
        const l = Object.assign({}, launched);
        delete l[key];
        launched = l;
        // sh reports a command killed by a signal as 128 + n (Mac: "was stopped (signal n)").
        if (crashed || code > 128) {
            setError(pluginID, I18n.tr("“%@” was stopped (signal %d).", [title, crashed ? 9 : code - 128]), log);
        } else if (code !== 0) {
            setError(pluginID, I18n.tr("“%@” exited with status %d.", [title, code]), log);
        }
        reload();
    }
    // Runs an action's command without a shell (sh only redirects its output to the log and
    // reports its exit status; the command itself keeps running if the panel restarts).
    property Component runner: Component {
        Process {
            id: proc
            property string key
            property string pluginID
            property string title
            property string log
            property var argv: []
            property string directory
            property var env: ({})
            workingDirectory: directory
            environment: Object.assign({}, env, {
                PATH: Quickshell.env("HOME") + "/.local/bin:" + (Quickshell.env("PATH") || "/usr/bin:/bin")
            })
            command: ["sh", "-c",
                'mkdir -p "$(dirname "$1")"; log=$1; shift; '
                + 'export RAILSIDE="${RAILSIDE:-${RAILSIDE_BIN:-$(command -v railside 2>/dev/null || echo "$HOME/.local/bin/railside")}}"; '
                + '"$@" >"$log" 2>&1 </dev/null', "railside-plugin", log].concat(argv)
            running: true
            onExited: (code, status) => {
                store.finished(key, pluginID, title, code, status !== 0, log);   // QProcess::CrashExit
                proc.destroy();
            }
        }
    }

    // Opens a URL / file (open) or shows a path in the file manager (reveal), after checking
    // that a local target exists (Mac: "Not found: …" / "Couldn't open …").
    property Component opener: Component {
        Process {
            id: op
            property string pluginID
            property string target
            property bool reveal: false
            command: ["sh", "-c", 'case "$1" in /*) [ -e "$1" ] || exit 44;; esac; '
                + (reveal ? 'exit 0' : 'xdg-open "$1" >/dev/null 2>&1 || exit 45'), "railside-open", target]
            running: true
            onExited: code => {
                if (code === 44) store.setError(pluginID, I18n.tr("Not found: %@", [Theme.homePath(target)]));
                else if (code === 45) store.setError(pluginID, I18n.tr("Couldn't open %@", [Theme.homePath(target)]));
                else if (reveal) SystemActions.reveal(target);
                op.destroy();
            }
        }
    }

    // Texts (Mac: PluginText; the CLI's English texts are rebuilt here so they localize) -----
    function stateLabel(state) {
        switch (state) {
        case "ok": return I18n.tr("OK");
        case "warning": return I18n.tr("Warning");
        case "error": return I18n.tr("Error");
        case "running": return I18n.tr("In progress");
        }
        return I18n.tr("No status yet");
    }
    function tint(state) {
        switch (state) {
        case "ok": return Theme.green;
        case "warning": return Theme.orange;
        case "error": return Theme.red;
        case "running": return Theme.blue;
        }
        return Theme.faint;
    }
    function stateSymbol(state) {
        switch (state) {
        case "ok": return "check_circle";
        case "warning": return "warning";
        case "error": return "dangerous";
        case "running": return "sync";
        }
        return "help";
    }
    function reasonText(r) {
        if (!r) return "";
        switch (r.kind) {
        case "manifestUnreadable": return I18n.tr("manifest.json is unreadable: %@", [r.detail || ""]);
        case "statusUnreadable": return I18n.tr("status.json is unreadable: %@", [r.detail || ""]);
        case "noStatus": return I18n.tr("Waiting for the first status.json.");
        case "stale": return I18n.tr("No run for %@.", [Theme.duration((r.hours || 0) * 3600)]);
        case "stuck": return I18n.tr("Running for %@: the script may have stopped.", [Theme.duration((r.hours || 0) * 3600)]);
        }
        return r.text || "";
    }
    function headline(p) {
        const e = p.evaluation;
        if (e.reason) return reasonText(e.reason);
        const issues = (p.status && p.status.issues) || [];
        const issue = issues.find(i => i.severity === "error") || issues[0];
        if (issue && (e.state === "error" || e.state === "warning")) return issue.message;
        return (p.status && p.status.summary) || stateLabel(e.state);
    }
    function lastRunLine(p) {
        const st = p.status;
        if (!st) return "";
        if (st.state === "running" && st.startedAt)
            return I18n.tr("Started %@ ago", [Theme.duration((now - Date.parse(st.startedAt)) / 1000)]);
        const last = p.evaluation.lastRun;
        if (!last) return "";
        let line = I18n.tr("Last run %@ ago", [Theme.duration((now - Date.parse(last)) / 1000)]);
        if (st.startedAt && st.finishedAt && Date.parse(st.finishedAt) >= Date.parse(st.startedAt))
            line += " · " + I18n.tr("took %@", [Theme.duration((Date.parse(st.finishedAt) - Date.parse(st.startedAt)) / 1000)]);
        return line;
    }
    function dateTime(iso) {
        return Qt.formatDateTime(new Date(Date.parse(iso)), I18n.italian ? "d MMM yyyy, HH:mm" : "MMM d, yyyy 'at' h:mm AP");
    }

    // The ring (PluginModule.gauges) ---------------------------------------------------------
    function gauge(moduleID) {
        const p = byModule(moduleID);
        if (!p) return { symbol: "extension", value: 0, label: "—", tint: Theme.faint, badge: 0, inner: null, tooltip: [] };
        const e = p.evaluation;
        const t = tint(e.state);
        const progress = p.status && typeof p.status.progress === "number" ? Math.max(0, Math.min(1, p.status.progress)) : null;
        let value, label;
        if (e.state === "running") {
            value = progress === null ? 1 : progress;
            label = progress === null ? "…" : Math.round(progress * 100) + "%";
        } else if (e.state === "unknown") {
            value = 0; label = "—";
        } else {
            value = 1;
            label = e.lastRun ? Theme.compactAge((now - Date.parse(e.lastRun)) / 1000) : "—";
        }
        const tooltip = [{ title: p.name + " · " + stateLabel(e.state),
                           detail: needsSchedulePermission(p) ? I18n.tr("Open to allow it to run.") : headline(p), tint: t }];
        if (e.lastRun) tooltip.push({ title: lastRunLine(p), detail: dateTime(e.lastRun) });
        return { symbol: Theme.symbol(p.symbol), value: value, label: label, tint: t,
                 badge: e.errorCount > 0 ? e.errorCount : 0, inner: null, tooltip: tooltip, state: e.state, errors: e.errorCount };
    }
    // A slot made only of plugins: the worst plugin's ring, all of them in the tooltip, all the errors.
    function combinedGauge(group) {
        const rank = { unknown: 0, ok: 1, running: 2, warning: 3, error: 4 };
        const rated = group.map(id => gauge(id));
        let worst = rated[0];
        for (const g of rated) if (rank[g.state] > rank[worst.state]) worst = g;
        const errors = rated.reduce((n, g) => n + (g.errors || 0), 0);
        return { symbol: worst.symbol, value: worst.value, label: worst.label, tint: worst.tint,
                 badge: errors, inner: null, tooltip: rated.map(g => g.tooltip[0]).filter(x => x) };
    }

    // Notifications (PluginStore.checkAlerts) -------------------------------------------------
    function checkAlerts() {
        if (!stateLoaded) return;
        let changed = false;
        const next = Object.assign({}, alerted);
        for (const p of plugins) {
            const key = p.evaluation.alertKey;
            if (!key) {
                if (next[p.id] !== undefined) { delete next[p.id]; changed = true; }
                continue;
            }
            if (next[p.id] === key) continue;
            next[p.id] = key;
            changed = true;
            notify(p);
        }
        const ids = plugins.map(p => p.id);
        for (const id in next) if (ids.indexOf(id) < 0) { delete next[id]; changed = true; }
        if (changed) {
            alerted = next;
            alertsFile.setText(JSON.stringify(next, null, 2) + "\n");
        }
    }
    // Sent over D-Bus with gdbus (glib2), so the click is heard: `gdbus call …Notify` prints the
    // id, then `gdbus monitor` reports ActionInvoked/NotificationClosed for it. notify-send is the
    // fallback without gdbus (on Fedora 45 its libnotify can be out of step and it doesn't start).
    function gv(s) { return "'" + String(s).replace(/\\/g, "\\\\").replace(/'/g, "\\'") + "'"; }
    function notify(p) {
        if (quiet) return;
        const e = p.evaluation;
        const error = e.state === "error";
        const title = p.name + " · " + stateLabel(e.state), body = headline(p);
        notifier.createObject(store, {
            moduleID: p.moduleID,
            command: ["sh", "-c", `
                if command -v gdbus >/dev/null; then
                    out=$(gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications \\
                        --method org.freedesktop.Notifications.Notify "'Railside'" 0 "$1" "$2" "$3" "['default', $4]" "{'urgency': <byte $5>}" "int32 -1") || exit 1
                    id=$(printf '%s' "$out" | sed -n 's/.*uint32 \\([0-9]*\\).*/\\1/p')
                    echo "id $id"
                    exec gdbus monitor --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications
                fi
                exec notify-send -a Railside -u "$6" -i "$7" -A "default=$8" "$9" "${10}"`,
                "railside-notify", gv(error ? "dialog-error" : "dialog-warning"), gv(title), gv(body),
                gv(I18n.tr("Open")), error ? "2" : "1", error ? "critical" : "normal",
                error ? "dialog-error" : "dialog-warning", I18n.tr("Open"), title, body]
        });
    }
    property Component notifier: Component {
        Process {
            id: n
            property string moduleID
            property string nid: ""
            running: true
            stdout: SplitParser {
                onRead: line => {
                    if (line.startsWith("id ")) { n.nid = line.slice(3); return; }
                    if (line.trim() === "default") { Ui.openPanel(n.moduleID); return; }   // notify-send
                    if (!n.nid || line.indexOf("(uint32 " + n.nid + ",") < 0) return;
                    if (line.indexOf(".ActionInvoked ") >= 0 && line.indexOf("'default'") >= 0) {
                        Ui.openPanel(n.moduleID);
                        n.running = false;
                    } else if (line.indexOf(".NotificationClosed ") >= 0) {
                        n.running = false;
                    }
                }
            }
            onExited: n.destroy()
        }
    }

    // Polling ---------------------------------------------------------------------------------
    property string fingerprint: ""
    property real lastReport: 0
    function reload() { lastReport = 0; tick(); }
    function tick() {
        now = Date.now();
        if (poll.running) return;
        poll.force = now - lastReport >= 60000;
        poll.running = true;
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: store.tick() }

    Process {
        id: poll
        property bool force: true
        // Prints the fingerprint, then the report only when it changed (or when forced).
        command: ["sh", "-c", Store.resolveBin
            + 'fp=$(find "$1" -mindepth 1 -maxdepth 3 ! -name "*.log" ! -name "*.previous" -printf "%P %s %T@\\n" 2>/dev/null | sort | cksum); '
            + 'echo "$fp"; if [ "$fp" != "$2" ] || [ "$3" = 1 ]; then exec "$bin" plugins --json; fi',
            "railside-plugins", store.root, store.fingerprint, force ? "1" : "0"]
        environment: Store.cliEnvironment
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                if (nl < 0) return;
                store.fingerprint = text.slice(0, nl);
                const body = text.slice(nl + 1).trim();
                if (body === "") return;
                try {
                    const report = JSON.parse(body);
                    store.lastReport = Date.now();
                    const before = JSON.stringify(store.plugins);
                    if (JSON.stringify(report.plugins) !== before) store.plugins = report.plugins;
                    store.loaded = true;
                    store.checkAlerts();
                    const pending = Object.keys(store.refreshAfterReload);
                    if (pending.length > 0) {
                        store.refreshAfterReload = {};
                        for (const id of pending) store.refresh(store.plugin(id));
                    }
                } catch (e) {
                    console.warn("railside: couldn't read `railside plugins --json`:", e);
                }
            }
        }
        onExited: store.runDueSchedules()
    }

    // Saved state ----------------------------------------------------------------------------
    function readJSON(view, fallback) {
        try { const v = JSON.parse(view.text()); return v === null ? fallback : v; } catch (e) { return fallback; }
    }
    property int pendingFiles: 3
    function fileDone() { if (--pendingFiles === 0) { stateLoaded = true; checkAlerts(); runDueSchedules(); } }
    FileView {
        id: permissionsFile
        path: store.permissionsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            const v = store.readJSON(permissionsFile, []);
            store.permissions = Array.isArray(v) ? v.map(String) : [];
            store.fileDone();
        }
        onLoadFailed: store.fileDone()
    }
    FileView {
        id: runsFile
        path: store.runsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            const v = store.readJSON(runsFile, {});
            const runs = {};
            for (const id in v) { const t = Date.parse(v[id]); if (!isNaN(t)) runs[id] = t; }
            store.lastRuns = runs;
            store.fileDone();
        }
        onLoadFailed: store.fileDone()
    }
    FileView {
        id: alertsFile
        path: store.alertsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            const v = store.readJSON(alertsFile, {});
            store.alerted = v && typeof v === "object" && !Array.isArray(v) ? v : {};
            store.fileDone();
        }
        onLoadFailed: store.fileDone()
    }
}
