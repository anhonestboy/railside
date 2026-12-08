pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Version: the VERSION file the installer writes next to the panel (../../VERSION), or, when the
// panel runs from a checkout, the repo's latest tag (`git describe`).
Singleton {
    id: about
    property string version: "dev"
    FileView {
        path: Quickshell.shellDir + "/../../VERSION"
        printErrors: false
        onLoaded: {
            const v = text().trim().replace(/^v/, "");
            if (v !== "") about.version = v; else git.running = true;
        }
        onLoadFailed: git.running = true
    }
    Process {
        id: git
        command: ["git", "-C", Quickshell.shellDir, "describe", "--tags", "--always"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") about.version = text.trim().replace(/^v/, "") }
    }
}
