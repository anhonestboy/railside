import QtQuick
import ".."

// UsageBar (Components.swift): a capsule track with a tinted fill. The *fraction*
// animates (scoped to the value); the width follows layout instantly, so resizing or
// scrolling never replays the bar. Grows from 0 once on first appearance.
Item {
    id: bar
    property real value: 0
    property color fill: Theme.green
    property color trackColor: Theme.track
    implicitHeight: 3

    readonly property real clamped: Math.max(0, Math.min(1, isNaN(value) ? 0 : value))
    property real shown: 0
    Behavior on shown { NumberAnimation { duration: Theme.valueDuration; easing.type: Easing.OutCubic } }
    Component.onCompleted: {
        if (Theme.debug) console.warn("railside-debug: created bar");
        shown = Qt.binding(() => bar.clamped);
    }

    Rectangle { anchors.fill: parent; radius: height / 2; color: bar.trackColor }
    Rectangle {
        height: parent.height
        radius: height / 2
        color: bar.fill
        width: bar.width * bar.shown
        visible: bar.shown > 0.001
    }
}
