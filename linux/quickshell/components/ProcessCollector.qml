import QtQuick
import Quickshell.Io

// A one-shot command whose whole stdout arrives in done(text).
Process {
    id: proc
    signal done(string text)
    stdout: StdioCollector { onStreamFinished: proc.done(text) }
}
