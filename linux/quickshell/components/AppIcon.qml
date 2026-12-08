import QtQuick
import Quickshell
import Quickshell.Widgets
import ".."

// The app's icon from its desktop entry (looked up by name / executable), else the Mac's
// fallback: a terminal (or hexagon for node) glyph on a 26 px rounded square.
Item {
    id: root
    property string name: ""
    property string path: ""
    property string iconName: ""
    property real size: 26
    implicitWidth: size
    implicitHeight: size

    readonly property var entry: {
        DesktopEntries.applications.values; // re-run when the index updates
        if (iconName !== "") return null;
        const exe = path !== "" ? path.split("/").pop() : "";
        return DesktopEntries.heuristicLookup(name) || (exe !== "" ? DesktopEntries.heuristicLookup(exe) : null);
    }
    readonly property string source: {
        const n = iconName !== "" ? iconName : (entry && entry.icon ? entry.icon : "");
        return n !== "" ? Quickshell.iconPath(n, true) : "";
    }

    IconImage {
        anchors.fill: parent
        visible: root.source !== ""
        source: root.source
        asynchronous: true
    }
    Rectangle {
        visible: root.source === ""
        anchors.fill: parent
        radius: 7
        color: Qt.rgba(1, 1, 1, 0.08)
        Icon {
            anchors.centerIn: parent
            name: root.name.toLowerCase().indexOf("node") >= 0 ? "hexagon" : "terminal"
            size: root.size * 0.55
            color: Theme.muted
        }
    }
}
