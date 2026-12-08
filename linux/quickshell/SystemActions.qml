pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Side effects that leave the panel (Mac: Store/SystemActions.swift): browser, file
// manager, editor, terminal, clipboard. The editor and terminal are detected once (first
// installed wins, like the Mac's bundle-id lists) unless set in Settings.
Singleton {
    id: actions

    readonly property var editorCandidates: ["cursor", "code", "zed", "zeditor", "windsurf", "codium", "code-insiders", "subl"]
    readonly property var terminalCandidates: ["kitty", "ghostty", "foot", "alacritty", "wezterm", "konsole", "gnome-terminal", "ptyxis", "xterm"]
    property var installed: []

    readonly property string editor: Settings.editor !== "" ? Settings.editor
        : (editorCandidates.find(c => installed.indexOf(c) >= 0) || "")
    readonly property string terminal: Settings.terminal !== "" ? Settings.terminal
        : (envTerminal !== "" ? envTerminal : (terminalCandidates.find(c => installed.indexOf(c) >= 0) || ""))
    readonly property string envTerminal: Quickshell.env("TERMINAL") || ""
    readonly property string editorName: {
        const names = { cursor: "Cursor", code: "VS Code", zed: "Zed", zeditor: "Zed", windsurf: "Windsurf", codium: "VSCodium", subl: "Sublime Text" };
        return names[editor] || (editor !== "" ? editor : I18n.tr("Editor"));
    }

    Process {
        running: true
        command: ["sh", "-c", 'for c in "$@"; do command -v "$c" >/dev/null 2>&1 && echo "$c"; done', "detect"]
            .concat(actions.editorCandidates).concat(actions.terminalCandidates)
        stdout: StdioCollector {
            onStreamFinished: actions.installed = text.split("\n").filter(x => x !== "")
        }
    }

    function openURL(url) { Quickshell.execDetached(["xdg-open", url]); }
    function openLocalhost(port) { openURL("http://localhost:" + port); }
    function openInFileManager(path) { if (path) Quickshell.execDetached(["xdg-open", path]); }

    // Shows the item selected in the file manager (FileManager1 over D-Bus), else opens its folder.
    function reveal(path) {
        Quickshell.execDetached(["sh", "-c",
            'gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 '
            + '--method org.freedesktop.FileManager1.ShowItems "[\'file://$1\']" "" >/dev/null 2>&1 || xdg-open "$(dirname "$1")"',
            "reveal", path]);
    }

    function openInEditor(path) {
        if (editor === "") { openInFileManager(path); return; }
        Quickshell.execDetached(["sh", "-c", editor + ' "$1"', "editor", path]);
    }

    // Each terminal has its own "start in this directory" flag.
    function openInTerminal(path) {
        const t = terminal;
        if (t === "") { openInFileManager(path); return; }
        const base = t.split(" ")[0].split("/").pop();
        let cmd;
        switch (base) {
        case "kitty": cmd = [t, "--directory", path]; break;
        case "ghostty": cmd = [t, "--working-directory=" + path]; break;
        case "foot": cmd = [t, "--working-directory", path]; break;
        case "alacritty": cmd = [t, "--working-directory", path]; break;
        case "wezterm": cmd = [t, "start", "--cwd", path]; break;
        case "konsole": cmd = [t, "--workdir", path]; break;
        case "gnome-terminal": case "ptyxis": cmd = [t, "--working-directory=" + path]; break;
        default: cmd = ["sh", "-c", 'cd "$1" && exec ' + t, "term", path];
        }
        Quickshell.execDetached(cmd);
    }

    function copyText(text) {
        Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "copy", String(text)]);
    }
    function copyPath(path) { copyText(path); }
}
