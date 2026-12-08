pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The Shelf (Mac: ShelfStore): references to files and folders dropped on the rail or the
// panel, newest first. Nothing is moved or copied. Saved in ~/.local/share/Railside/shelf.json
// as [{id, path, added (seconds since 2001)}], like the Mac's item list.
Singleton {
    id: store

    property var items: []            // [{id, path, added (ms)}]
    property var info: ({})           // path → {exists, size, dir, mime}
    property bool loaded: false
    readonly property real referenceDate: 978307200000

    function add(paths) {
        let list = items.slice();
        for (const p of paths) {
            const path = String(p);
            if (path === "" || list.some(i => i.path === path)) continue;
            list.unshift({ id: NotesStore.uuid(), path: path, added: Date.now() });
        }
        items = list;
        save();
    }
    function remove(id) { items = items.filter(i => i.id !== id); save(); }
    function clear() { items = []; save(); }

    // file:///a%20b → /a b (uri-list lines from a drop or the clipboard).
    function pathsFromUrls(urls) {
        return (urls || []).map(String).filter(u => u.indexOf("file://") === 0)
            .map(u => decodeURIComponent(u.slice(7).replace(/^localhost/, "")));
    }
    function uri(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/"); }

    function name(path) { return path.split("/").pop() || path; }
    function details(item) {
        const i = info[item.path];
        const folder = Theme.homePath(item.path.slice(0, item.path.lastIndexOf("/")) || "/");
        if (!i || !i.exists || i.dir) return folder;
        return Theme.bytes(i.size) + " · " + folder;
    }
    function exists(item) { const i = info[item.path]; return !i || i.exists; }
    // A themed icon from the MIME type: image/png → image-png, else image-x-generic, …
    function iconFor(item) {
        const i = info[item.path];
        if (!i || !i.exists) return "text-x-generic";
        if (i.dir) return FoldersStore.icon(item.path);
        const mime = i.mime || "";
        const exact = mime.replace("/", "-");
        if (Quickshell.iconPath(exact, true) !== "") return exact;
        const generic = { image: "image-x-generic", audio: "audio-x-generic", video: "video-x-generic",
                          text: "text-x-generic", font: "font-x-generic" }[mime.split("/")[0]];
        if (generic && Quickshell.iconPath(generic, true) !== "") return generic;
        if (mime.indexOf("zip") >= 0 || mime.indexOf("compressed") >= 0 || mime.indexOf("tar") >= 0) return "package-x-generic";
        return "text-x-generic";
    }

    function save() { if (loaded) saveTimer.restart(); refresh(); }
    function refresh() {
        if (items.length === 0) { info = {}; return; }
        stat.command = ["sh", "-c", 'for p in "$@"; do if [ -e "$p" ]; then '
            + 'if [ -d "$p" ]; then printf "%s\\t1\\t0\\tinode/directory\\n" "$p"; '
            + 'else printf "%s\\t1\\t%s\\t%s\\n" "$p" "$(stat -L -c %s -- "$p")" "$(file -b -L --mime-type -- "$p")"; fi; '
            + 'else printf "%s\\t0\\t0\\t\\n" "$p"; fi; done', "shelf"].concat(items.map(i => i.path));
        stat.running = true;
    }

    Timer {
        id: saveTimer
        interval: 300
        onTriggered: file.setText(JSON.stringify(store.items.map(i => ({ id: i.id, path: i.path,
            added: (i.added - store.referenceDate) / 1000 })), null, 2))
    }
    Process {
        id: stat
        stdout: StdioCollector {
            onStreamFinished: {
                const map = {};
                for (const line of text.split("\n")) {
                    const f = line.split("\t");
                    if (f.length < 4) continue;
                    map[f[0]] = { exists: f[1] === "1", dir: f[3] === "inode/directory", size: Number(f[2]), mime: f[3] };
                }
                store.info = map;
            }
        }
    }
    FileView {
        id: file
        path: Settings.dataDir + "/shelf.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const list = JSON.parse(text());
                store.items = (Array.isArray(list) ? list : []).filter(i => i && i.path).map(i => ({
                    id: String(i.id || NotesStore.uuid()), path: String(i.path),
                    added: typeof i.added === "number" ? store.referenceDate + i.added * 1000 : Date.now() }));
                store.loaded = true;
            } catch (e) {
                console.warn("railside: shelf.json is not valid JSON; leaving it untouched");
            }
            store.refresh();
        }
        onLoadFailed: store.loaded = true
    }
}
