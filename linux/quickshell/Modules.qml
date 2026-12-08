pragma Singleton

import QtQuick
import Quickshell

// The module registry (Mac: Module/NotchModule.swift ModuleRegistry + ModuleSlots +
// NotchState.groups/railGauges). Each module has an id, titles, an icon, a QML file and a
// gauge (its ring on the rail). The rail shows one ring per *slot*: the user's Sections
// setting orders, hides and joins modules; joined modules share a ring and become tabs.
Singleton {
    id: reg

    // Built-in modules, in the Mac's registry order. `file` is relative to modules/.
    readonly property var builtIn: [
        { id: "health", file: "HealthModule.qml", sf: "waveform.path.ecg" },
        { id: "dev", file: "DevModule.qml", sf: "chevron.left.forwardslash.chevron.right" },
        { id: "processes", file: "ProcessesModule.qml", sf: "list.bullet.rectangle" },
        { id: "sensors", file: "SensorsModule.qml", sf: "thermometer.medium" },
        { id: "apps", file: "AppsModule.qml", sf: "square.grid.2x2" },
        { id: "folders", file: "FoldersModule.qml", sf: "folder" },
        { id: "shelf", file: "ShelfModule.qml", sf: "tray" },
        { id: "clipboard", file: "ClipboardModule.qml", sf: "doc.on.clipboard" },
        { id: "notes", file: "NotesModule.qml", sf: "note.text" },
        { id: "tools", file: "ToolsModule.qml", sf: "wand.and.stars" }
    ]
    readonly property var builtInIDs: builtIn.map(m => m.id)
    // Modules this build actually ships a view for (the rest keep their slot, hidden).
    readonly property var implemented: ["health", "dev", "processes", "sensors", "apps", "folders", "shelf", "clipboard", "notes", "tools"]
    // Plugin sections, "plugin.<id>" (PluginStore reads `railside plugins --json`).
    readonly property var pluginIDs: PluginStore.moduleIDs

    function isPlugin(id) { return String(id).indexOf("plugin.") === 0; }
    function pluginTitle(id) {
        const p = PluginStore.byModule(id);
        return p ? p.name : "";
    }
    function pluginIcon(id) { return icon(id); }

    function title(id) {
        switch (id) {
        case "health": return I18n.tr("System health");
        case "dev": return I18n.tr("Dev servers & ports");
        case "processes": return I18n.tr("Processes");
        case "sensors": return I18n.tr("Temperatures & sensors");
        case "apps": return I18n.tr("App launcher");
        case "folders": return I18n.tr("Quick folders");
        case "shelf": return I18n.tr("Shelf");
        case "clipboard": return I18n.tr("Clipboard history");
        case "notes": return I18n.tr("Quick notes");
        case "tools": return I18n.tr("Quick tools");
        }
        return isPlugin(id) ? (pluginTitle(id) || String(id).slice(7)) : id;
    }
    function tabTitle(id) {
        switch (id) {
        case "health": return I18n.tr("Health");
        case "dev": return "Dev";
        case "sensors": return I18n.tr("Sensors");
        case "apps": return I18n.tr("Apps");
        case "folders": return I18n.tr("Folders");
        case "clipboard": return I18n.tr("Clipboard");
        case "notes": return I18n.tr("Notes");
        case "tools": return I18n.tr("Tools");
        }
        return title(id);
    }
    function sfSymbol(id) {
        if (isPlugin(id)) { const p = PluginStore.byModule(id); return p ? p.symbol : "puzzlepiece.extension"; }
        const m = builtIn.find(m => m.id === id);
        return m ? m.sf : "puzzlepiece.extension";
    }
    function icon(id) { return Theme.symbol(sfSymbol(id)); }

    // ModuleSlots.reconcile: drop unknown built-ins, keep plugin slots, add missing ones.
    function reconcile(items) {
        const defaults = Settings.defaultLayout;
        let result = (items || []).filter(i => i && (builtInIDs.indexOf(i.id) >= 0 || isPlugin(i.id)));
        const seen = {};
        result = result.filter(i => seen[i.id] ? false : (seen[i.id] = true));
        for (const id of builtInIDs)
            if (!result.some(i => i.id === id))
                result.push(Object.assign({}, defaults.find(d => d.id === id) || { id: id, visible: true, joinsPrevious: false }));
        for (const id of pluginIDs)
            if (!result.some(i => i.id === id)) {
                const last = result[result.length - 1];
                result.push({ id: id, visible: true, joinsPrevious: !!last && isPlugin(last.id) });
            }
        return result;
    }
    readonly property var items: reconcile(Settings.layout)

    // ModuleSlots.groups + the screen limit (the last slots share the last ring).
    readonly property int maxRings: Theme.maxRings(screenHeight)
    property real screenHeight: 982
    // Every slot before the screen limit (Settings → Sections warns when it exceeds maxRings).
    readonly property var allGroups: {
        const available = implemented.concat(pluginIDs);
        const result = [];
        let previousShown = false;
        for (const item of items) {
            if (!item.visible || available.indexOf(item.id) < 0) { previousShown = false; continue; }
            if (item.joinsPrevious && previousShown && result.length > 0) result[result.length - 1].push(item.id);
            else result.push([item.id]);
            previousShown = true;
        }
        return result;
    }
    readonly property int allSlots: allGroups.length
    readonly property var computedGroups: {
        const result = allGroups;
        if (result.length > maxRings) {
            const head = result.slice(0, maxRings - 1);
            head.push([].concat(...result.slice(maxRings - 1)));
            return head;
        }
        return result;
    }
    // Only replaced when the structure changes, so the rail's delegates (and their ring
    // animations) survive data refreshes.
    property var groups: [["health"]]
    property string groupsKey: ""
    onComputedGroupsChanged: {
        const key = JSON.stringify(computedGroups);
        if (key !== groupsKey) { groupsKey = key; groups = computedGroups; }
    }
    readonly property var moduleIDs: [].concat(...groups)

    function group(id) { return groups.find(g => g.indexOf(id) >= 0) || null; }
    function groupLeadID(id) { const g = group(id); return g ? g[0] : ""; }

    // Gauges (each module's `gauges(context).first`) -------------------------------------
    // {symbol, value, label, tint, badge, inner: {value, tint, label}|null, tooltip: [{title, detail, tint}]}
    function gauge(id) {
        if (isPlugin(id)) return PluginStore.gauge(id);
        const f = Store.frame;
        switch (id) {
        case "health": {
            const score = f ? f.health.score : null;
            return { symbol: icon(id), value: (score || 0) / 100, label: score === null ? "–" : String(score),
                     tint: Theme.score(score === null ? 100 : score), badge: 0, inner: null,
                     tooltip: f ? [{ title: I18n.tr("Health") + " " + score + "/100 · " + f.health.gradeLabel,
                                     detail: f.health.headline, tint: Theme.score(score) }]
                                : [noData()] };
        }
        case "dev": {
            const servers = Store.devServers;
            const memory = Store.devMemory;
            const total = f ? f.memory.total : 1;
            let tip;
            if (servers.length === 0) tip = { title: I18n.tr("No dev servers running"), tint: Theme.teal };
            else {
                const idle = Store.idleServers.length;
                const ports = [].concat(...servers.map(s => s.ports)).slice(0, 4).map(p => ":" + p).join(" ");
                const detail = [ports || null, idle > 0 ? I18n.p("1 idle", "%ld idle", idle) : null].filter(x => x).join(" · ");
                tip = { title: servers.length === 1 ? I18n.tr("1 dev server · %@", [Theme.bytes(memory)])
                                                    : I18n.tr("%ld dev servers · %@", [servers.length, Theme.bytes(memory)]),
                        detail: detail, tint: Theme.teal };
            }
            return { symbol: icon(id), value: memory / Math.max(total, 1) * 2.5,
                     label: servers.length === 0 ? "0" : Theme.bytesCompact(memory),
                     tint: Theme.teal, badge: servers.length, inner: null, tooltip: f ? [tip] : [noData()] };
        }
        case "processes": {
            if (!f) return { symbol: "memory", value: 0, label: "–", tint: Theme.green, badge: 0,
                             inner: { value: 0, tint: Theme.green, label: "–" }, tooltip: [noData()] };
            const cpu = f.cpu.total, m = f.memory;
            const memTint = m.pressure === "critical" ? Theme.red : m.pressure === "warning" ? Theme.orange
                : Theme.level(m.usedFraction, 0.8, 0.95);
            const top = Store.topCpuApp;
            return { symbol: "memory", value: cpu, label: String(Math.round(cpu * 100)), tint: Theme.level(cpu, 0.6, 0.85),
                     badge: 0, inner: { value: m.usedFraction, tint: memTint, label: String(Math.round(m.usedFraction * 100)) },
                     tooltip: [
                         { title: "CPU " + Theme.percent(cpu),
                           detail: top ? I18n.tr("Top: %@ %@", [top.name, Theme.cpu(top.cpuPercent)]) : "",
                           tint: Theme.level(cpu, 0.6, 0.85) },
                         { title: "RAM " + Theme.percent(m.usedFraction),
                           detail: I18n.tr("%@ used of %@", [Theme.bytes(m.used), Theme.bytes(m.total)])
                                   + (m.swapUsed > 0 ? " · " + I18n.tr("Swap %@", [Theme.bytes(m.swapUsed)]) : ""),
                           tint: memTint }] };
        }
        case "sensors": {
            // Asahi has no CPU sensor: fall back to the hottest one, like the first prototype.
            const t = Store.headlineTemp;
            const c = t ? t.celsius : null;
            let tip = noData();
            if (f) {
                const details = [I18n.tr("Thermal state %@", [f.thermal.levelLabel.toLowerCase()])];
                const fan = f.thermal.fans && f.thermal.fans[0];
                if (fan && fan.rpm > 0) details.push(Math.round(fan.rpm) + " rpm");
                if (f.power !== null && f.power !== undefined) details.push(Math.round(f.power) + " W");
                tip = { title: t ? (t.name === "CPU" ? "CPU " + Theme.temp(c) + "C" : t.name + " " + Theme.temp(c) + "C")
                                 : I18n.tr("Temperatures & sensors"),
                        detail: details.join(" · "), tint: Theme.temperature(c) };
            }
            return { symbol: icon(id), value: ((c === null ? 30 : c) - 30) / 70, label: c === null ? "–" : Theme.temp(c),
                     tint: Theme.temperature(c), badge: 0, inner: null, tooltip: [tip] };
        }
        }
        return extraGauge(id);
    }

    // The modules that are not system metrics (Mac: each module's gauges()).
    function extraGauge(id) {
        switch (id) {
        case "apps": {
            const pinned = AppsStore.entries.length, running = AppsStore.runningPinnedCount;
            const names = AppsStore.entries.filter(e => AppsStore.isRunning(e)).slice(0, 4).map(e => AppsStore.name(e)).join(", ");
            return { symbol: icon(id), value: pinned > 0 ? running / pinned : 0, label: running + "/" + pinned,
                     tint: Theme.purple, badge: 0, inner: null,
                     tooltip: [{ title: I18n.tr("%ld of %ld pinned apps running", [running, pinned]), detail: names, tint: Theme.purple }] };
        }
        case "folders": {
            const n = FoldersStore.folders.length;
            return { symbol: icon(id), value: 0, label: String(n), tint: Theme.blue, badge: 0, inner: null,
                     tooltip: [{ title: I18n.p("1 pinned folder", "%ld pinned folders", n), tint: Theme.blue }] };
        }
        case "shelf": {
            const n = ShelfStore.items.length;
            return { symbol: icon(id), value: Math.min(1, n / 10), label: String(n), tint: Theme.mint, badge: 0, inner: null,
                     tooltip: [{ title: n === 0 ? I18n.tr("Shelf is empty") : I18n.p("1 item on the shelf", "%ld items on the shelf", n),
                                 detail: I18n.tr("Drop files on the rail to keep them handy"), tint: Theme.mint }] };
        }
        case "clipboard": {
            const items = ClipboardStore.items;
            return { symbol: icon(id), value: items.length / ClipboardStore.maxItems, label: String(items.length),
                     tint: Theme.yellow, badge: 0, inner: null,
                     tooltip: [{ title: I18n.p("1 copied item", "%ld copied items", items.length),
                                 detail: items.length > 0 ? ClipboardStore.preview(items[0]).slice(0, 60) : "", tint: Theme.yellow }] };
        }
        case "notes": {
            const notes = NotesStore.notes;
            return { symbol: icon(id), value: 0, label: String(notes.length), tint: Theme.orange, badge: 0, inner: null,
                     tooltip: [{ title: I18n.p("1 note", "%ld notes", notes.length),
                                 detail: notes.length > 0 ? NotesStore.title(notes[0]) : "", tint: Theme.orange }] };
        }
        case "tools":
            return { symbol: icon(id), value: 0, label: "fx", tint: Theme.pink, badge: 0, inner: null,
                     tooltip: [{ title: I18n.tr("Quick tools"), detail: I18n.tr("Calculator, lorem ipsum, UUID, timestamps, text"), tint: Theme.pink }] };
        }
        return { symbol: icon(id), value: 0, label: "–", tint: Theme.faint, badge: 0, inner: null,
                 tooltip: [{ title: title(id) }] };
    }

    function noData() {
        return Store.status === "missing"
            ? { title: I18n.tr("railside CLI not found"), detail: "~/.local/bin/railside · RAILSIDE_BIN", tint: Theme.red }
            : { title: I18n.tr("Waiting for data…"), detail: Store.lastError || "railside watch", tint: Theme.faint };
    }

    // One ring per slot (NotchState.railGauges): a group's ring is the first module's outer
    // ring + label with the second module's ring inside and its badge.
    function slotGauge(group) {
        // Only plugins: one ring for the worst of them (a failing backup must not hide behind a tab).
        if (group.length > 1 && group.every(isPlugin)) return PluginStore.combinedGauge(group);
        const outer = gauge(group[0]);
        if (group.length < 2) return outer;
        const inner = gauge(group[1]);
        return { symbol: outer.symbol, value: outer.value, label: outer.label, tint: outer.tint,
                 badge: inner.badge || outer.badge, inner: { value: inner.value, tint: inner.tint, label: "" },
                 tooltip: outer.tooltip.concat(inner.tooltip) };
    }
}
