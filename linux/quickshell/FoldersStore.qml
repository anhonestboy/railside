pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Pinned folders (Mac: FolderStore), saved in settings.json. The first run pins the XDG
// Desktop, Downloads and Documents folders (localized names, e.g. ~/Scaricati) plus ~/Dev,
// ~/Developer and ~/Projects when they exist.
Singleton {
    id: store

    readonly property var folders: Settings.folders
    // XDG folder → icon name, from xdg-user-dir.
    property var xdgIcons: ({})

    function add(paths) {
        const list = folders.slice();
        for (const p of paths) {
            const path = String(p).replace(/\/+$/, "");
            if (path !== "" && list.indexOf(path) < 0) list.push(path);
        }
        Settings.folders = list;
    }
    function remove(path) { Settings.folders = folders.filter(p => p !== path); }

    function name(path) { return path === Quickshell.env("HOME") ? "Home" : path.split("/").pop(); }
    function parent(path) { return Theme.homePath(path.slice(0, path.lastIndexOf("/")) || "/"); }
    function icon(path) {
        if (path === Quickshell.env("HOME")) return "user-home";
        return xdgIcons[path] || "folder";
    }

    function seed() {
        if (Settings.loaded && !Settings.foldersSeeded && !seeder.running) seeder.running = true;
    }
    Connections { target: Settings; function onLoadedChanged() { store.seed(); } }
    Component.onCompleted: { seed(); xdg.running = true; }

    Process {
        id: seeder
        command: ["sh", "-c", 'for k in DESKTOP DOWNLOAD DOCUMENTS; do d=$(xdg-user-dir $k 2>/dev/null); '
                  + '[ -n "$d" ] && [ "$d" != "$HOME" ] && [ -d "$d" ] && echo "$d"; done; '
                  + 'for n in Dev Developer Projects; do [ -d "$HOME/$n" ] && echo "$HOME/$n"; done; true']
        stdout: StdioCollector {
            onStreamFinished: {
                if (Settings.foldersSeeded) return;
                Settings.folders = text.split("\n").filter(l => l !== "");
                Settings.foldersSeeded = true;
            }
        }
    }
    Process {
        id: xdg
        command: ["sh", "-c", 'for k in DESKTOP DOWNLOAD DOCUMENTS MUSIC PICTURES VIDEOS PUBLICSHARE TEMPLATES; do '
                  + 'printf "%s\\t%s\\n" "$k" "$(xdg-user-dir $k 2>/dev/null)"; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const names = { DESKTOP: "user-desktop", DOWNLOAD: "folder-download", DOCUMENTS: "folder-documents",
                                MUSIC: "folder-music", PICTURES: "folder-pictures", VIDEOS: "folder-videos",
                                PUBLICSHARE: "folder-publicshare", TEMPLATES: "folder-templates" };
                const map = {};
                for (const line of text.split("\n")) {
                    const [k, path] = line.split("\t");
                    if (path && path !== Quickshell.env("HOME") && names[k]) map[path] = names[k];
                }
                store.xdgIcons = map;
            }
        }
    }
}
