pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Clipboard history (Mac: ClipboardStore). In memory only, never written to disk. One
// `wl-paste --watch` reports each new selection; anything a password manager marks as
// sensitive (x-kde-passwordManagerHint → CLIPBOARD_STATE=sensitive) is skipped, as are
// images and other non-text data. What was on the clipboard before Railside started is
// not recorded, like on the Mac. Recording only runs while the Clipboard section is on the rail.
Singleton {
    id: store

    readonly property int maxItems: 60
    // [{id, text, files: [uri], date (ms), app, pinned}]
    property var items: []
    property bool paused: false
    readonly property bool active: Modules.moduleIDs.indexOf("clipboard") >= 0
    property bool primed: false
    property string ownCopy: ""
    property int serial: 0

    function preview(item) {
        if (item.files.length > 0) return item.files.map(u => decodeURIComponent(u.replace(/^file:\/\//, "")).split("/").pop()).join(", ");
        return (item.text || "").trim();
    }
    function key(item) { return item.files.length > 0 ? "F" + item.files.join("\n") : "T" + item.text; }

    function insert(item) {
        let list = items.slice();
        const k = key(item);
        const existing = list.findIndex(i => key(i) === k);
        if (existing >= 0) {
            item.pinned = list[existing].pinned;
            item.id = list[existing].id;
            list.splice(existing, 1);
        }
        list.unshift(item);
        while (list.length > maxItems) {
            let last = -1;
            for (let i = list.length - 1; i >= 0; i--) if (!list[i].pinned) { last = i; break; }
            if (last < 0) break;
            list.splice(last, 1);
        }
        items = list;
    }

    function record(kind, payload) {
        if (!primed) { primed = true; return; }        // the selection that was there at start
        if (kind !== "T" && kind !== "F") return;       // sensitive, empty, images…
        const files = kind === "F" ? payload.split(/\r?\n/).filter(l => l !== "" && l[0] !== "#") : [];
        if (kind === "T" && payload.trim() === "") return;
        if (kind === "F" && files.length === 0) return;
        const item = { id: "c" + (++serial), text: kind === "T" ? payload : "", files: files, date: Date.now(),
                       app: ToplevelManager.activeToplevel ? ToplevelManager.activeToplevel.appId : "", pinned: false };
        if (ownCopy !== "" && key(item) === ownCopy) { ownCopy = ""; return; }   // our own wl-copy
        if (paused) return;
        insert(item);
    }

    function copy(item) {
        ownCopy = key(item);
        if (item.files.length > 0)
            Quickshell.execDetached(["sh", "-c", 'printf "%s\\r\\n" "$@" | wl-copy -t text/uri-list', "copy"].concat(item.files));
        else
            SystemActions.copyText(item.text);
        const list = items.filter(i => i.id !== item.id);
        list.unshift(item);
        items = list;
    }
    function togglePin(item) { items = items.map(i => i.id === item.id ? Object.assign({}, i, { pinned: !i.pinned }) : i); }
    function remove(item) { items = items.filter(i => i.id !== item.id); }
    function clear() { items = items.filter(i => i.pinned); }   // keeps pinned

    // Each record: kind \x1f payload \x1e. Kinds: T text, F uri-list, S sensitive, N empty, O other.
    readonly property string script: `
t=$(wl-paste --list-types 2>/dev/null)
if [ "$CLIPBOARD_STATE" = sensitive ] || printf "%s\\n" "$t" | grep -qx "x-kde-passwordManagerHint"; then
  cat >/dev/null; printf "S\\037\\036"; exit 0
fi
if [ "$CLIPBOARD_STATE" = nil ] || [ "$CLIPBOARD_STATE" = clear ]; then printf "N\\037\\036"; exit 0; fi
if printf "%s\\n" "$t" | grep -qx "text/uri-list"; then
  cat >/dev/null; printf "F\\037"; wl-paste -n -t text/uri-list 2>/dev/null
elif printf "%s\\n" "$t" | grep -qiE "^(text/plain(;charset=utf-8)?|UTF8_STRING|STRING|TEXT)$"; then
  printf "T\\037"; cat
else
  cat >/dev/null; printf "O\\037"
fi
printf "\\036"`

    Process {
        id: watcher
        running: store.active
        // The wrapper takes wl-paste down with it, also when qs itself is killed (wl-paste
        // would otherwise outlive it: it only writes when the clipboard changes).
        command: ["sh", "-c", 'wl-paste --watch sh -c "$1" & w=$!; trap "kill $w 2>/dev/null" EXIT HUP INT TERM; '
                  + 'while kill -0 "$PPID" 2>/dev/null && kill -0 "$w" 2>/dev/null; do sleep 2; done', "railside-clipboard", store.script]
        stdout: SplitParser {
            splitMarker: "\u001e"
            onRead: data => {
                const i = data.indexOf("\u001f");
                if (i >= 0) store.record(data.slice(0, i).replace(/^\s+/, ""), data.slice(i + 1));
            }
        }
        onRunningChanged: if (!running) store.primed = false
        onExited: if (store.active) restart.start()
    }
    Timer { id: restart; interval: 3000; onTriggered: if (store.active) watcher.running = true }
}
