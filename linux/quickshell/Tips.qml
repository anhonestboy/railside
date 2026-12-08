pragma Singleton

import QtQuick
import Quickshell

// Hover tooltips (Mac: Components/Tooltip.swift). TipArea items report hover here; the rail
// window draws a single bubble for `target`. Moving between anchors while a bubble is up
// switches at once; leaving hides it after a short grace period.
Singleton {
    id: tips
    property Item pending: null
    property Item target: null

    function enter(area) {
        pending = area;
        leaveTimer.stop();
        if (target) target = area;
        else { enterTimer.interval = area.delay; enterTimer.restart(); }
    }
    function leave(area) {
        if (pending === area) {
            pending = null;
            enterTimer.stop();
            leaveTimer.restart();
        }
    }
    function clear() { pending = null; target = null; enterTimer.stop(); }

    property Timer enterTimer: Timer { onTriggered: tips.target = tips.pending }
    property Timer leaveTimer: Timer { interval: 120; onTriggered: if (!tips.pending) tips.target = null }
}
