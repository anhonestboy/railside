pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Localization, like RailsideCore/Util/Localization.swift: English strings are the keys,
// Italian comes from the app's own Resources/it.lproj/Localizable.strings (parsed at start).
// Every call reads `table`, so bindings re-evaluate when the language changes.
Singleton {
    id: i18n

    // "en" | "it" | "system" (Settings.language)
    readonly property string setting: Settings.language
    readonly property string code: setting === "it" ? "it"
        : setting === "system" ? (systemCode === "it" ? "it" : "en") : "en"
    readonly property string systemCode: {
        const lang = (Quickshell.env("LC_ALL") || Quickshell.env("LC_MESSAGES") || Quickshell.env("LANG") || Qt.locale().name || "en");
        return lang.slice(0, 2).toLowerCase();
    }
    readonly property bool italian: code === "it"
    property var italianTable: ({})
    // Strings that exist only on Linux (Files instead of Finder, System Monitor…).
    property var linuxTable: ({})
    readonly property var table: italian ? Object.assign({}, italianTable, linuxTable) : ({})

    readonly property string stringsPath: Quickshell.shellDir + "/../../Resources/it.lproj/Localizable.strings"

    FileView {
        path: i18n.stringsPath
        onLoaded: i18n.italianTable = i18n.parse(text())
        onLoadFailed: error => console.warn("railside: no Italian strings at", i18n.stringsPath, error)
    }

    FileView {
        path: Quickshell.shellDir + "/linux-it.json"
        onLoaded: {
            try { i18n.linuxTable = JSON.parse(text()); }
            catch (e) { console.warn("railside: linux-it.json:", e); }
        }
    }

    function unescapeString(s) {
        return s.replace(/\\(n|t|"|\\|U[0-9a-fA-F]{4})/g, (m, c) =>
            c === "n" ? "\n" : c === "t" ? "\t" : c[0] === "U" ? String.fromCharCode(parseInt(c.slice(1), 16)) : c);
    }

    function parse(source) {
        const table = {};
        const re = /"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)"\s*;/g;
        let m;
        while ((m = re.exec(source)) !== null) table[unescapeString(m[1])] = unescapeString(m[2]);
        return table;
    }

    // Decimal comma in Italian ("27,0 GB").
    function number(s) {
        s = String(s);
        return italian ? s.replace(/(\d)\.(\d)/g, "$1,$2") : s;
    }

    // printf-style arguments: %@ %ld %lld %d %i %u %lu %.1f %% and positional %1$@.
    function format(s, args) {
        let i = 0;
        return s.replace(/%(?:(\d+)\$)?(@|l{0,2}[diu]|%|\.?\d*f)/g, (m, pos, spec) => {
            if (spec === "%") return "%";
            const a = pos ? args[parseInt(pos) - 1] : args[i++];
            if (spec[spec.length - 1] === "f") {
                const p = /\.(\d+)/.exec(spec);
                return number(p ? Number(a).toFixed(parseInt(p[1])) : String(a));
            }
            return a === undefined || a === null ? "" : String(a);
        });
    }

    function tr(key, args) {
        const t = table[key];
        const s = t !== undefined ? t : key;
        return args && args.length ? format(s, args) : s.replace(/%%/g, "%");
    }

    // Singular/plural, like Lp("1 note", "%ld notes", n).
    function p(one, other, n) {
        return n === 1 ? tr(one) : tr(other, [n]);
    }
}
