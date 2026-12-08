import QtQuick
import QtQuick.Layouts
import ".."

// Memory breakdown (HealthModule.swift `memory`): five segments in a 10 px bar (2 px gaps,
// radius 2, clipped to 5) and a legend in 10 px muted text. The segment list is fixed, so
// the segments never get recreated; only their fractions animate.
ColumnLayout {
    id: mem
    property var memory: null
    spacing: 8
    Layout.fillWidth: true

    readonly property real total: memory ? Math.max(1, memory.total) : 1
    readonly property var names: ["App", "Wired", I18n.tr("Compressed"), "Cache", I18n.tr("Free")]
    readonly property var colors: [Theme.orange, Theme.red, Theme.purple, Theme.blue, Qt.rgba(1, 1, 1, 0.18)]
    function bytesAt(i) {
        if (!memory) return 0;
        switch (i) {
        case 0: return memory.app;
        case 1: return memory.wired;
        case 2: return memory.compressed;
        case 3: return memory.cached;
        }
        return memory.free !== undefined ? memory.free
            : Math.max(0, memory.total - memory.app - memory.wired - memory.compressed - memory.cached);
    }

    Item {
        id: track
        Layout.fillWidth: true
        implicitHeight: 10
        clip: true
        Row {
            spacing: 2
            Repeater {
                model: 5
                Rectangle {
                    id: seg
                    required property int index
                    readonly property real fraction: mem.bytesAt(index) / mem.total
                    property real shown: 0
                    Behavior on shown { NumberAnimation { duration: Theme.valueDuration; easing.type: Easing.OutCubic } }
                    Component.onCompleted: shown = Qt.binding(() => seg.fraction)
                    height: 10
                    radius: 2
                    color: mem.colors[index]
                    width: Math.max(0, track.width * shown - 2)
                }
            }
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: 5
            Row {
                required property int index
                spacing: 4
                Rectangle { width: 7; height: 7; radius: 2; color: mem.colors[index]; anchors.verticalCenter: parent.verticalCenter }
                Label {
                    text: mem.names[index] + " " + Theme.bytesCompact(mem.bytesAt(index))
                    size: 10
                    color: Theme.muted
                    numeric: true
                }
            }
        }
    }
}
