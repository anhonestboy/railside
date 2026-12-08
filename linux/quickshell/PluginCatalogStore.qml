pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The shared plugin catalog (Mac: Store/PluginCatalogStore.swift), loaded from GitHub only
// while Settings → Plugins is open: `railside plugins catalog --json` (pinned to a commit, with
// each entry's local state), `install <id> --json`, `remove <id> --json` (moves to the Trash).
// Also: the script of an entry (to read before installing), "Add from folder…" and saving a
// plugin's settings.json.
Singleton {
    id: cat

    property string phase: "idle"     // idle | loading | loaded | failed
    property string error: ""
    property var entries: []
    property string source: ""
    property var installing: ({})     // id → true
    property var messages: ({})       // id → {text, isError}
    property var code: ({})           // id → run.sh text
    // /bin/zsh: every catalog plugin is a zsh script.
    property bool hasZsh: true

    function setMessage(id, text, isError) {
        const m = Object.assign({}, messages);
        if (text) m[id] = { text: text, isError: isError }; else delete m[id];
        messages = m;
    }
    function setFlag(name, id, on) {
        const m = Object.assign({}, cat[name]);
        if (on) m[id] = true; else delete m[id];
        cat[name] = m;
    }

    function load(force) {
        if (phase === "loading" || (phase === "loaded" && !force)) return;
        phase = "loading";
        loader.running = true;
    }
    // After an install or a removal: the entries' local state, without the loading state
    // (the list stays put, with its message).
    function refreshStates() {
        if (phase !== "loaded") return;
        if (loader.running) return;
        loader.running = true;
    }
    Process {
        id: loader
        command: ["sh", "-c", Store.resolveBin + '[ -x /bin/zsh ] && echo zsh || echo nozsh; exec "$bin" plugins catalog --json']
        environment: Store.cliEnvironment
        stdout: StdioCollector {
            onStreamFinished: {
                const nl = text.indexOf("\n");
                cat.hasZsh = text.slice(0, nl) === "zsh";
                try {
                    const r = JSON.parse(text.slice(nl + 1));
                    if (r.ok === false) throw new Error(r.error || "");
                    cat.entries = r.plugins || [];
                    cat.source = r.source || "";
                    cat.phase = "loaded";
                } catch (e) {
                    if (cat.phase === "loaded") return;   // a silent refresh keeps what it had
                    cat.error = String(e.message || e) || I18n.tr("no answer");
                    cat.phase = "failed";
                }
            }
        }
    }

    function entry(id) { return entries.find(e => e.id === id) || null; }

    function install(e) {
        if (installing[e.id]) return;
        setFlag("installing", e.id, true);
        setMessage(e.id, "");
        run(["plugins", "install", e.id, "--json"].concat(source ? ["--source", source] : []), r => {
            setFlag("installing", e.id, false);
            if (r && r.ok) {
                setMessage(e.id, I18n.tr("Installed. Open its ring on the rail and allow it to run."), false);
                PluginStore.reload();
                refreshStates();
            } else {
                setMessage(e.id, (r && r.error) || I18n.tr("Couldn't install it"), true);
            }
        });
    }
    function remove(p) {
        run(["plugins", "remove", p.id, "--json"], r => {
            if (r && r.ok) { setMessage(p.id, ""); PluginStore.reload(); refreshStates(); }
            else setMessage(p.id, (r && r.error) || I18n.tr("Couldn't remove it"), true);
        });
    }

    // The script, to read before installing.
    function loadCode(e) {
        if (code[e.id] !== undefined) return;
        const base = source.slice(0, source.lastIndexOf("/") + 1);
        fetcher.createObject(cat, { entryID: e.id, url: base + e.id + "/run.sh" });
    }
    property Component fetcher: Component {
        Process {
            id: f
            property string entryID
            property string url
            command: ["curl", "-fsSL", "--max-time", "20", url]
            running: true
            stdout: StdioCollector { id: out }
            stderr: StdioCollector { id: err }
            onExited: code => {
                const c = Object.assign({}, cat.code);
                c[entryID] = code === 0 ? out.text : (err.text.trim() || "curl exited with status " + code);
                cat.code = c;
                f.destroy();
            }
        }
    }

    // `railside <args>` → parsed JSON (or null), then done(result).
    function run(args, done) { runner.createObject(cat, { args: args, done: done }); }
    property Component runner: Component {
        Process {
            id: r
            property var args: []
            property var done: null
            command: ["sh", "-c", Store.resolveBin + 'exec "$bin" "$@"', "railside"].concat(args)
            environment: Store.cliEnvironment
            running: true
            stdout: StdioCollector { id: rout }
            onExited: {
                let result = null;
                try { result = JSON.parse(rout.text); } catch (e) {}
                if (r.done) r.done(result);
                r.destroy();
            }
        }
    }

    // "Add from folder…" (PluginCatalogStore.addFolder): a folder chosen with the desktop's folder
    // picker (kdialog or zenity) is copied into the Plugins folder; status.json is dropped.
    property string folderError: ""
    function chooseFolder() {
        folderError = "";
        addFolder.running = true;
    }
    Process {
        id: addFolder
        command: ["sh", "-c", `
            if command -v kdialog >/dev/null; then src=$(kdialog --title "$2" --getexistingdirectory "$HOME" 2>/dev/null)
            elif command -v zenity >/dev/null; then src=$(zenity --file-selection --directory --title="$2" 2>/dev/null)
            else echo "E nopicker"; exit 0; fi
            [ -n "$src" ] || { echo "E cancel"; exit 0; }
            [ -e "$src/manifest.json" ] || [ -e "$src/run.sh" ] || [ -e "$src/status.json" ] || { echo "E notplugin"; exit 0; }
            id=$(basename "$src" | tr 'A-Z ' 'a-z-' | tr -cd 'a-z0-9_-')
            [ -n "$id" ] && [ \${#id} -le 64 ] || { echo "E badname"; exit 0; }
            [ -e "$1/$id" ] && { echo "E exists $id"; exit 0; }
            mkdir -p "$1" && cp -R "$src" "$1/$id" && rm -f "$1/$id/status.json" && echo "OK $id" || echo "E copy"`,
            "railside-add-plugin", PluginStore.root, I18n.tr("Add from folder…")]
        stdout: StdioCollector {
            onStreamFinished: {
                const line = text.trim();
                const parts = line.split(" ");
                if (parts[0] === "OK") { PluginStore.reload(); return; }
                switch (parts[1]) {
                case "cancel": break;
                case "nopicker": cat.folderError = I18n.tr("No folder picker: install kdialog or zenity."); break;
                case "notplugin": cat.folderError = I18n.tr("That folder isn't a plugin: it has no manifest.json or run.sh."); break;
                case "badname": cat.folderError = I18n.tr("Rename the folder with letters, digits and dashes only."); break;
                case "exists": cat.folderError = I18n.tr("A plugin called “%@” is already installed.", [parts[2] || ""]); break;
                default: cat.folderError = I18n.tr("Couldn't copy the folder");
                }
            }
        }
    }

    // A folder for a plugin setting (folder / folders). done(paths) gets the chosen paths.
    function pickFolders(multiple, done) { picker.createObject(cat, { multiple: multiple, done: done }); }
    property Component picker: Component {
        Process {
            id: pk
            property bool multiple: false
            property var done: null
            command: ["sh", "-c", `
                if command -v kdialog >/dev/null; then kdialog --title "$1" --getexistingdirectory "$HOME" 2>/dev/null
                elif command -v zenity >/dev/null; then zenity --file-selection --directory --title="$1" 2>/dev/null; fi`,
                "railside-pick", I18n.tr("Choose")]
            running: true
            stdout: StdioCollector { id: pkout }
            onExited: {
                const paths = pkout.text.split("\n").filter(l => l.trim() !== "");
                if (paths.length > 0 && pk.done) pk.done(paths);
                pk.destroy();
            }
        }
    }

    // Writes <plugin>/settings.json (sorted keys, like PluginStorage.saveSettings), then done(error).
    function saveSettings(p, values, done) {
        const sorted = {};
        for (const k of Object.keys(values).sort()) sorted[k] = values[k];
        saver.createObject(cat, { file: p.directory + "/settings.json", text: JSON.stringify(sorted, null, 2) + "\n", done: done });
    }
    property Component saver: Component {
        Process {
            id: sv
            property string file
            property string text
            property var done: null
            command: ["sh", "-c", 'printf "%s" "$2" > "$1.tmp" && mv -f "$1.tmp" "$1"', "railside-save", file, text]
            running: true
            stderr: StdioCollector { id: sverr }
            onExited: code => {
                if (sv.done) sv.done(code === 0 ? "" : (sverr.text.trim() || I18n.tr("Couldn't save")));
                sv.destroy();
            }
        }
    }
}
