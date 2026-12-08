pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// Version: the repo's latest tag (`git describe`), since Info.plist only holds a
// placeholder that the macOS build script fills in.
Singleton {
    id: about
    property string version: "dev"
    Process {
        running: true
        command: ["git", "-C", Quickshell.shellDir, "describe", "--tags", "--always"]
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") about.version = text.trim().replace(/^v/, "") }
    }
}
