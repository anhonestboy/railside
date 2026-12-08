pragma Singleton

import QtQuick
import Quickshell

// Railside's look, mirrored from Sources/RailsideUI/Components/Theme.swift: pure black
// surfaces, translucent white cards, Apple system colors. The macOS 14" display and this
// Hyprland setup (3024×1964 @2) share the same logical size, so the Mac's points are our px.
Singleton {
    id: theme

    // Metrics (Theme.swift `Metrics`) -------------------------------------------------------
    readonly property int railWidth: 70
    readonly property int railFlare: 30          // concave "ears" into the screen edge
    readonly property int railCorner: 34
    readonly property int expandedCorner: 32
    readonly property int railVerticalPadding: 12
    readonly property int gaugeHeight: Settings.showsRingValues ? 62 : 48
    readonly property int gaugeSpacing: 4
    readonly property int panelWidth: 440
    readonly property int panelContentHeight: 590
    readonly property int shadowInset: 48
    readonly property int expandedWidth: railWidth + panelWidth
    readonly property int handleHeight: 96

    function railHeight(gauges) {
        const n = Math.max(1, gauges);
        return n * gaugeHeight + Math.max(0, n - 1) * gaugeSpacing + railVerticalPadding * 2 + railFlare * 2;
    }
    function expandedHeight(railH) {
        return Math.max(panelContentHeight + railFlare * 2, railH);
    }
    function maxRings(screenHeight) {
        const available = screenHeight - 24 - railVerticalPadding * 2 - railFlare * 2 + gaugeSpacing;
        return Math.max(3, Math.floor(available / (gaugeHeight + gaugeSpacing)));
    }

    // Fonts ---------------------------------------------------------------------------------
    readonly property var families: Qt.fontFamilies()
    readonly property string font: families.indexOf("Inter") >= 0 ? "Inter" : Qt.application.font.family
    readonly property string mono: families.indexOf("JetBrains Mono") >= 0 ? "JetBrains Mono"
        : (families.indexOf("Adwaita Mono") >= 0 ? "Adwaita Mono" : "monospace")
    readonly property string symbols: "Material Symbols Rounded"
    readonly property bool hasSymbols: families.indexOf(symbols) >= 0

    // Surfaces (white at the Mac's opacities, over black) ----------------------------------
    readonly property color black: "#000000"
    readonly property color panel: Qt.rgba(0.02, 0.02, 0.025, 1)
    readonly property color card: Qt.rgba(1, 1, 1, 0.06)
    readonly property color cardHover: Qt.rgba(1, 1, 1, 0.09)
    readonly property color selected: Qt.rgba(1, 1, 1, 0.12)
    readonly property color hairline: Qt.rgba(1, 1, 1, 0.08)
    readonly property color track: Qt.rgba(1, 1, 1, 0.12)
    readonly property color tooltip: Qt.rgba(0.075, 0.075, 0.075, 1)
    readonly property color field: Qt.rgba(1, 1, 1, 0.06)

    // Text
    readonly property color text: "#ffffff"
    readonly property color muted: Qt.rgba(1, 1, 1, 0.58)
    readonly property color faint: Qt.rgba(1, 1, 1, 0.34)
    // Old names, kept for modules written against the first prototype.
    readonly property color textSecondary: muted
    readonly property color textTertiary: faint
    readonly property color raised: Qt.rgba(1, 1, 1, 0.12)
    readonly property color raisedHover: Qt.rgba(1, 1, 1, 0.16)
    readonly property color separator: hairline

    // System colors (Theme.swift)
    readonly property color green: Qt.rgba(0.19, 0.82, 0.35, 1)
    readonly property color yellow: Qt.rgba(1.0, 0.84, 0.04, 1)
    readonly property color orange: Qt.rgba(1.0, 0.62, 0.04, 1)
    readonly property color red: Qt.rgba(1.0, 0.27, 0.23, 1)
    readonly property color blue: Qt.rgba(0.04, 0.52, 1.0, 1)
    readonly property color teal: Qt.rgba(0.39, 0.82, 1.0, 1)
    readonly property color purple: Qt.rgba(0.75, 0.35, 0.95, 1)
    readonly property color link: Qt.rgba(0.37, 0.69, 1.0, 1)
    readonly property color mint: Qt.rgba(0.4, 0.86, 0.7, 1)
    readonly property color pink: Qt.rgba(1.0, 0.42, 0.62, 1)
    readonly property color gray: Qt.rgba(1, 1, 1, 0.34)

    // RAILSIDE_DEBUG=1 logs ring/bar creation (to check that data refreshes reuse them).
    readonly property bool debug: Quickshell.env("RAILSIDE_DEBUG") === "1"

    function alpha(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // Motion (Theme.swift `Motion`) ---------------------------------------------------------
    // morph = spring(response 0.44, damping 0.8): an ease-out with a hint of overshoot.
    readonly property int morphDuration: 440
    readonly property int contentInDuration: 220
    readonly property int contentInDelay: 100
    readonly property int contentOutDuration: 100
    readonly property int hoverDuration: 140
    readonly property int valueDuration: 500
    readonly property int slideDuration: 360
    // Kept for older callers.
    readonly property int expandDuration: morphDuration
    readonly property var expandCurve: [0.32, 0.72, 0.0, 1.0, 1.0, 1.0]

    // Colors by value (Theme.swift) ---------------------------------------------------------
    function level(value, warn, bad) { return value >= bad ? red : value >= warn ? orange : green; }
    function temperature(c) {
        if (c === null || c === undefined) return faint;
        return c >= 90 ? red : c >= 75 ? orange : c >= 55 ? yellow : green;
    }
    function score(s) { return s >= 85 ? green : s >= 65 ? yellow : s >= 45 ? orange : red; }
    function severity(s) { return s >= 2 ? red : s === 1 ? orange : blue; }

    // Old helpers
    function gradeColor(grade) {
        switch (grade) {
        case "excellent": return green;
        case "good": return mint;
        case "fair": return yellow;
        case "poor": return red;
        }
        return gray;
    }
    function severityColor(s) { return severity(s); }
    function tempColor(c) { return temperature(c); }
    function loadColor(f) { return level(f, 0.6, 0.85); }
    function pressureColor(p) { return p === "critical" ? red : p === "warning" || p === "elevated" ? orange : green; }
    function batteryColor(b) {
        if (!b) return gray;
        if (b.isCharging) return green;
        return b.chargePercent <= 10 ? red : b.chargePercent <= 20 ? orange : green;
    }

    // Framework monogram (Theme.swift `framework`): [badge, foreground, background, background2]
    function framework(fw) {
        switch (fw) {
        case "next": return ["N", "#000000", "#ffffff", ""];
        case "vite": return ["V", "#ffffff", Qt.rgba(0.25, 0.82, 1, 1), Qt.rgba(0.74, 0.2, 1, 1)];
        case "nuxt": return ["Nx", "#000000", Qt.rgba(0, 0.86, 0.51, 1), ""];
        case "astro": return ["A", "#ffffff", Qt.rgba(0.53, 0.25, 0.95, 1), ""];
        case "remix": return ["R", "#ffffff", Qt.rgba(0.2, 0.2, 0.2, 1), ""];
        case "storybook": return ["S", "#ffffff", Qt.rgba(1, 0.28, 0.52, 1), ""];
        case "expo": return ["E", "#000000", "#ffffff", ""];
        case "angular": return ["Ng", "#ffffff", Qt.rgba(0.86, 0.1, 0.2, 1), ""];
        case "webpack": return ["W", "#ffffff", Qt.rgba(0.11, 0.47, 0.75, 1), ""];
        case "bun": return ["B", "#000000", Qt.rgba(0.98, 0.94, 0.86, 1), ""];
        case "deno": return ["D", "#ffffff", Qt.rgba(0.15, 0.15, 0.15, 1), ""];
        }
        return ["⬢", Qt.rgba(0.5, 0.86, 0.42, 1), Qt.rgba(0.12, 0.23, 0.12, 1), ""];
    }

    // SF Symbol → Material Symbols ligature (plugins name SF Symbols in their manifests).
    function symbol(sf) {
        const map = {
            "waveform.path.ecg": "vital_signs", "cpu": "memory", "memorychip": "memory_alt",
            "thermometer.medium": "device_thermostat", "chevron.left.forwardslash.chevron.right": "code",
            "list.bullet.rectangle": "list_alt", "square.grid.2x2": "grid_view", "folder": "folder",
            "tray": "inbox", "doc.on.clipboard": "content_paste", "note.text": "sticky_note_2",
            "wand.and.stars": "auto_fix_high", "puzzlepiece.extension": "extension", "gearshape": "settings",
            "internaldrive": "hard_drive", "externaldrive": "hard_drive", "battery.75percent": "battery_5_bar",
            "clock.arrow.circlepath": "history", "arrow.clockwise": "refresh", "play.fill": "play_arrow",
            "camera": "photo_camera", "camera.aperture": "camera", "photo": "photo", "photo.on.rectangle": "photo_library",
            "shippingbox": "package_2", "mug": "coffee", "cloud": "cloud", "icloud": "cloud", "lock": "lock",
            "terminal": "terminal", "safari": "public", "globe": "public", "trash": "delete", "xmark": "close",
            "checkmark": "check", "doc.on.doc": "content_copy", "magnifyingglass": "search", "plus": "add",
            "network": "lan", "server.rack": "dns", "bolt": "bolt", "fan": "mode_fan", "star": "star",
            "bell": "notifications", "calendar": "calendar_month", "envelope": "mail", "music.note": "music_note",
            "externaldrive.badge.timemachine": "history", "timer": "timer", "heart": "favorite",
            "exclamationmark.triangle": "warning", "info.circle": "info", "hammer": "construction",
            // Plugins (state symbols, default action symbols, catalog symbols)
            "checkmark.seal": "verified", "checkmark.circle": "check_circle", "xmark.octagon": "dangerous",
            "arrow.triangle.2.circlepath": "sync", "questionmark.circle": "help", "clock.badge.exclamationmark": "schedule",
            "exclamationmark.circle": "error", "hourglass": "hourglass_empty", "slider.horizontal.3": "tune",
            "arrow.up.forward.square": "open_in_new", "arrow.up.circle": "upgrade", "eye": "visibility", "minus": "remove",
            "arrow.down.circle": "download", "square.and.arrow.up": "ios_share", "link": "link", "house": "home",
            "chart.bar": "bar_chart", "gauge": "speed", "wifi": "wifi", "printer": "print", "key": "key", "shield": "shield"
        };
        if (map[sf]) return map[sf];
        // "xxx.fill" draws like "xxx" (Icon has its own `filled`).
        if (sf && sf.endsWith(".fill") && map[sf.slice(0, -5)]) return map[sf.slice(0, -5)];
        return sf && sf.indexOf(".") < 0 ? sf : "extension";
    }

    // Formatting (RailsideCore Format.swift) ------------------------------------------------

    // Memory in binary units with a decimal comma in Italian, like the Mac's ByteCountFormatter.
    function bytes(b, digits) {
        if (b === null || b === undefined) return "–";
        const gb = b / 1073741824;
        let s;
        if (gb >= 1) s = (digits === 0 || gb >= 100 ? gb.toFixed(0) : gb.toFixed(1)) + " GB";
        else {
            const mb = b / 1048576;
            // Format.bytes: MB from 1 MiB, KB from 1024 bytes, else plain bytes.
            s = mb >= 1 ? Math.round(mb) + " MB" : (b >= 1024 ? Math.round(b / 1024) + " KB" : Math.max(0, Math.round(b)) + " B");
        }
        return I18n.number(s);
    }
    // "7,4G", "838M": the memory legend.
    function bytesCompact(b) {
        if (b === null || b === undefined) return "–";
        const gb = b / 1073741824;
        if (gb >= 10) return Math.round(gb) + "G";
        if (gb >= 1) return I18n.number(gb.toFixed(1)) + "G";
        return Math.round(b / 1048576) + "M";
    }
    function diskBytes(b) {
        if (b === null || b === undefined) return "–";
        const gb = b / 1e9;
        if (gb >= 1000) return I18n.number((gb / 1000).toFixed(1)) + " TB";
        return Math.round(gb) + " GB";
    }
    function percent(f) {
        if (f === null || f === undefined || isNaN(f)) return "–";
        return Math.round(f * 100) + "%";
    }
    function cpu(p) {
        if (p === null || p === undefined) return "–";
        return (p < 10 && p > 0 ? I18n.number(p.toFixed(1)) : Math.round(p)) + "%";
    }
    function temp(c) { return c === null || c === undefined ? "–" : Math.round(c) + "°"; }
    function watts(w) { return w === null || w === undefined ? "–" : I18n.number(w >= 10 ? w.toFixed(0) : w.toFixed(1)) + " W"; }
    function duration(seconds) {
        if (seconds === null || seconds === undefined) return "–";
        const s = Math.max(0, Math.round(seconds));
        if (s < 60) return s + " s";
        const m = Math.floor(s / 60);
        if (m < 60) return m + " min";
        const h = Math.floor(m / 60);
        if (h < 24) return m % 60 === 0 ? h + " h" : h + " h " + (m % 60) + " min";
        const d = Math.floor(h / 24), day = I18n.tr("d");   // Format.duration ("g" in Italian)
        return h % 24 === 0 ? d + " " + day : d + " " + day + " " + (h % 24) + " h";
    }
    // Date.formatted(.relative(presentation: .named)): "now", "5 min ago", "yesterday"…
    // Read inside relative(), so bindings that show a relative date refresh every 30 s.
    property real now: Date.now()
    property Timer clock: Timer { interval: 30000; running: true; repeat: true; onTriggered: theme.now = Date.now() }
    function relative(ms) {
        const s = Math.max(0, Math.round((theme.now - ms) / 1000));
        if (s < 45) return I18n.tr("now");
        const m = Math.round(s / 60);
        if (m < 60) return I18n.tr("%ld min ago", [m]);
        const h = Math.round(m / 60);
        if (h < 24) return I18n.tr("%ld h ago", [h]);
        const d = Math.round(h / 24);
        if (d === 1) return I18n.tr("yesterday");
        return I18n.tr("%ld days ago", [d]);
    }
    // Format.compactAge: "now", "12m", "5h", "3d" (rail labels).
    function compactAge(seconds) {
        const m = Math.floor(Math.max(0, seconds) / 60);
        if (m < 1) return I18n.tr("now");
        if (m < 60) return m + "m";
        const h = Math.floor(m / 60);
        if (h < 48) return h + "h";
        return Math.floor(h / 24) + I18n.tr("d");
    }
    function escapeHtml(t) { return String(t).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"); }
    function homePath(path) {
        const home = Quickshell.env("HOME");
        return home && path && path.indexOf(home) === 0 ? "~" + path.slice(home.length) : (path || "");
    }
}
