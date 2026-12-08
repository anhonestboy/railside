import QtQuick
import Quickshell.Io
import ".."

// Runs `railside <args…>` whenever `args` changes (debounced) and parses its JSON output into
// `result`. A change while a run is in flight runs again once it ends, so the last input wins.
Item {
    id: call
    visible: false   // never takes room (or spacing) in a layout
    property var args: []
    property int debounce: 120
    property var result: null
    property bool busy: proc.running
    property bool dirty: false
    signal finished()

    onArgsChanged: timer.restart()
    function run() { timer.stop(); start(); }
    function start() {
        if (!args || args.length === 0) { result = null; return; }
        if (proc.running) { dirty = true; return; }
        proc.command = ["sh", "-c", Store.resolveBin + 'exec "$bin" "$@"', "railside"].concat(args.map(String));
        proc.running = true;
    }

    Timer { id: timer; interval: call.debounce; onTriggered: call.start() }
    Process {
        id: proc
        environment: Store.cliEnvironment
        stdout: StdioCollector {
            onStreamFinished: {
                try { call.result = JSON.parse(text); } catch (e) { call.result = null; }
                call.finished();
            }
        }
        onExited: if (call.dirty) { call.dirty = false; call.start(); }
    }
    Component.onCompleted: if (args && args.length > 0) start()
}
