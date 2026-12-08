pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Quick notes (Mac: NotesStore), saved as JSON in ~/.local/share/Railside/notes.json in the
// Mac's format: [{id: UUID, text, updated: seconds since 2001-01-01}]. Saves are debounced
// (600 ms) so typing doesn't hit the disk on every keystroke.
Singleton {
    id: store

    // [{id, text, updated (ms since 1970)}], newest first as created.
    property var notes: []
    property string selectedID: ""
    property bool loaded: false
    readonly property string path: Settings.dataDir + "/notes.json"
    readonly property real referenceDate: 978307200000   // 2001-01-01, Swift's Date encoding

    readonly property var selected: notes.find(n => n.id === selectedID) || null

    function title(note) {
        const line = (note.text || "").split("\n").find(l => l.trim() !== "") || "";
        const trimmed = line.trim().replace(/^[#\-* ]+|[#\-* ]+$/g, "");
        return trimmed === "" ? I18n.tr("New note") : trimmed.slice(0, 40);
    }
    function text(id) { const n = notes.find(n => n.id === id); return n ? n.text : ""; }

    function uuid() {
        const hex = "0123456789ABCDEF";
        let s = "";
        for (let i = 0; i < 36; i++) {
            if (i === 8 || i === 13 || i === 18 || i === 23) s += "-";
            else if (i === 14) s += "4";
            else if (i === 19) s += hex[8 + Math.floor(Math.random() * 4)];
            else s += hex[Math.floor(Math.random() * 16)];
        }
        return s;
    }

    function update(id, text) {
        const i = notes.findIndex(n => n.id === id);
        if (i < 0 || notes[i].text === text) return;
        const next = notes.slice();
        next[i] = { id: id, text: text, updated: Date.now() };
        notes = next;
        saveTimer.restart();
    }
    function create() {
        const note = { id: uuid(), text: "", updated: Date.now() };
        notes = [note].concat(notes);
        selectedID = note.id;
        saveTimer.restart();
        return note;
    }
    function remove(id) {
        notes = notes.filter(n => n.id !== id);
        if (selectedID === id) selectedID = notes.length > 0 ? notes[0].id : "";
        saveTimer.restart();
    }

    function serialize() {
        return JSON.stringify(notes.map(n => ({ id: n.id, text: n.text, updated: (n.updated - referenceDate) / 1000 })), null, 2);
    }

    Timer {
        id: saveTimer
        interval: 600
        onTriggered: if (store.loaded) file.setText(store.serialize())
    }
    Component.onDestruction: if (saveTimer.running && store.loaded) file.setText(store.serialize())

    FileView {
        id: file
        path: store.path
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const list = JSON.parse(text());
                store.notes = (Array.isArray(list) ? list : []).filter(n => n && n.id !== undefined).map(n => ({
                    id: String(n.id), text: String(n.text || ""),
                    updated: typeof n.updated === "number" ? store.referenceDate + n.updated * 1000 : Date.now()
                }));
            } catch (e) {
                console.warn("railside: notes.json is not valid JSON; leaving it untouched");
                store.notes = [];
                store.loaded = false;
                return;
            }
            if (store.selectedID === "" && store.notes.length > 0) store.selectedID = store.notes[0].id;
            store.loaded = true;
        }
        onLoadFailed: store.loaded = true   // no file yet
    }
}
