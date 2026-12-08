import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "components"

// NotchRootView (Shell/NotchRootView.swift): one black RailShape glued to the screen edge
// grows from rail size to panel size; the rings stay pinned to the edge and the panel
// content fades in on top of the grown shape. The layer surface is transparent and only
// the body takes input (mask), so everything around it stays clickable.
PanelWindow {
    id: win

    readonly property bool left: Settings.edge === "left"
    readonly property real dir: left ? -1 : 1

    anchors {
        top: true
        bottom: true
        right: !win.left
        left: win.left
    }
    implicitWidth: Theme.expandedWidth + Theme.shadowInset
    exclusiveZone: 0
    color: "transparent"
    visible: Ui.railVisible

    WlrLayershell.namespace: "railside"
    WlrLayershell.layer: WlrLayer.Top
    // Keyboard while the panel is open (Esc, search fields, notes, calculator).
    WlrLayershell.keyboardFocus: Ui.expanded ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: Region { item: inputArea }

    // Clicking anywhere outside our surfaces clears the grab: close the panel.
    HyprlandFocusGrab {
        windows: [win]
        active: Ui.expanded && win.visible
        onCleared: Ui.close()
    }

    Shortcut {
        sequences: ["Escape"]
        enabled: Ui.expanded
        // Esc closes an open right-click menu first, then the panel.
        onActivated: (Menus.host && Menus.host.open) ? Menus.close() : Ui.close()
    }

    onHeightChanged: Modules.screenHeight = height

    // Geometry --------------------------------------------------------------------------
    readonly property real railH: Theme.railHeight(Modules.groups.length)
    readonly property real openH: Math.min(win.height - 8, Theme.expandedHeight(railH))
    readonly property real hideOffset: Ui.railHidden ? Theme.railWidth + 16 : 0

    // Morph: Motion.morph is a spring (response 0.44, damping 0.8); OutBack with a small
    // overshoot reads the same.
    component Morph: NumberAnimation { duration: Theme.morphDuration; easing.type: Easing.OutBack; easing.overshoot: 0.7 }

    Item {
        id: body
        width: Ui.expanded ? Theme.expandedWidth : Theme.railWidth
        height: Ui.expanded ? win.openH : win.railH
        Behavior on width { Morph {} }
        Behavior on height { Morph {} }
        x: win.left ? 0 : win.width - width
        y: Math.round((win.height - height) / 2)
        // Auto-hide slides the whole body off the edge (Motion.slide).
        property real slide: win.left ? -win.hideOffset : win.hideOffset
        Behavior on slide { NumberAnimation { duration: Theme.slideDuration; easing.type: Easing.OutCubic } }
        transform: Translate { x: body.slide }

        RailShape {
            id: shape
            anchors.fill: parent
            mirrored: win.left
            corner: Ui.expanded ? Theme.expandedCorner : Theme.railCorner
            Behavior on corner { Morph {} }

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, Ui.expanded ? 0.38 : 0.22)
                blurMax: 32
                shadowBlur: Ui.expanded ? 0.9 : 0.35
                shadowHorizontalOffset: -2
                shadowVerticalOffset: Ui.expanded ? 4 : 0
                Behavior on shadowBlur { NumberAnimation { duration: Theme.morphDuration } }
            }
        }

        HolidayLights {
            anchors.fill: parent
            visible: Settings.holidayLights && seasonActive
            readonly property bool seasonActive: {
                const d = new Date(Theme.now);   // ticks every 30 s, so the season follows the date
                return d.getMonth() === 11 || (d.getMonth() === 0 && d.getDate() <= 7);
            }
            flare: Theme.railFlare
            corner: shape.corner
            mirrored: win.left
        }

        HoverHandler { id: bodyHover }

        // Panel content, between the flares, beside the rail.
        Panel {
            id: panel
            width: Theme.panelWidth
            height: win.openH - Theme.railFlare * 2
            y: (body.height - height) / 2
            x: win.left ? Theme.railWidth : body.width - Theme.railWidth - width
            visible: opacity > 0.01
            opacity: Ui.expanded ? 1 : 0
            scale: Ui.expanded ? 1 : 0.94
            transformOrigin: win.left ? Item.Left : Item.Right
            Behavior on opacity {
                SequentialAnimation {
                    PauseAnimation { duration: Ui.expanded ? Theme.contentInDelay : 0 }
                    NumberAnimation { duration: Ui.expanded ? Theme.contentInDuration : Theme.contentOutDuration; easing.type: Ui.expanded ? Easing.OutCubic : Easing.InCubic }
                }
            }
            Behavior on scale {
                SequentialAnimation {
                    PauseAnimation { duration: Ui.expanded ? Theme.contentInDelay : 0 }
                    NumberAnimation { duration: Ui.expanded ? Theme.contentInDuration : Theme.contentOutDuration; easing.type: Easing.OutCubic }
                }
            }
            layer.enabled: opacity < 1
            layer.effect: MultiEffect { blurEnabled: true; blurMax: 20; blur: (1 - panel.opacity) * 0.5 }
        }

        Rail {
            id: rail
            x: win.left ? 0 : body.width - width
            anchors.verticalCenter: parent.verticalCenter
            onSettingsRequested: Ui.openSettings()
        }

        // "Drop it here": files dragged onto the rail open the Shelf and land there.
        DropArea {
            anchors.fill: rail
            keys: ["text/uri-list"]
            readonly property bool hasShelf: Modules.moduleIDs.indexOf("shelf") >= 0
            onEntered: d => {
                if (Theme.debug) console.warn("railside-debug: drag entered the rail: " + d.formats.join(","));
                if (hasShelf) { Ui.openModule("shelf"); d.accept(Qt.CopyAction); } else d.accepted = false; }
            onDropped: d => {
                if (Theme.debug) console.warn("railside-debug: dropped on the rail: " + d.urls.join(" "));
                if (!hasShelf) return;
                ShelfStore.add(ShelfStore.pathsFromUrls(d.urls));
                Ui.openModule("shelf");
                d.accept(Qt.CopyAction);
            }
        }
    }

    // Input region: the body without its flares; while hidden, a thin strip at the edge.
    Item {
        id: inputArea
        readonly property real zone: Settings.revealZone > 0 ? Math.min(win.height, Settings.revealZone) : win.height
        x: Ui.railHidden ? (win.left ? 0 : win.width - 3) : body.x
        y: Ui.railHidden ? (win.height - zone) / 2 : body.y + Theme.railFlare
        width: Ui.railHidden ? 3 : body.width
        height: Ui.railHidden ? zone : body.height - Theme.railFlare * 2
        HoverHandler { id: edgeHover; enabled: Ui.railHidden }
    }

    // Auto-hide (NotchState.hideRail/revealRail + Settings delays) ------------------------
    readonly property bool wantsHide: Settings.autoHide && !Ui.expanded && !bodyHover.hovered && !Ui.settingsOpen
    onWantsHideChanged: {
        if (wantsHide) hideTimer.restart();
        else hideTimer.stop();
    }
    Timer {
        id: hideTimer
        interval: Settings.hideDelay * 1000
        onTriggered: if (win.wantsHide) { Tips.clear(); Ui.railHidden = true; }
    }
    Connections {
        target: Settings
        function onAutoHideChanged() {
            if (!Settings.autoHide) Ui.railHidden = false;
            else if (win.wantsHide) hideTimer.restart();
        }
    }
    Connections {
        target: edgeHover
        function onHoveredChanged() {
            if (edgeHover.hovered) revealTimer.restart();
            else revealTimer.stop();
        }
    }
    Timer {
        id: revealTimer
        interval: Math.max(1, Settings.revealDelay * 1000)
        onTriggered: Ui.railHidden = false
    }

    // The thin handle left at the edge while the rail is hidden.
    Rectangle {
        width: 4
        height: Theme.handleHeight - 24
        radius: 2
        x: win.left ? 1 : win.width - width - 1
        anchors.verticalCenter: parent.verticalCenter
        color: Qt.rgba(0, 0, 0, 0.85)
        border.width: 0.5
        border.color: Qt.rgba(1, 1, 1, 0.28)
        opacity: Ui.railHidden && Settings.showsHandle ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.hoverDuration } }
    }

    // Tooltip -----------------------------------------------------------------------------
    Tooltip {
        id: tooltip
        readonly property Item target: Tips.target
        readonly property bool side: !!target && target.placement === "side"
        lines: target ? target.content : []
        // Only targets inside this window: the Settings window's tooltips report to Tips too.
        readonly property bool inRail: {
            for (let p = target; p; p = p.parent) if (p === win.contentItem) return true;
            return false;
        }
        shown: !!target && inRail && !Ui.railHidden && !(side && Ui.expanded)
        arrow: side ? (win.left ? "left" : "right") : "none"
        x: anchorX
        y: anchorY
        property real anchorX: 0
        property real anchorY: 0
        onTargetChanged: place()
        onWidthChanged: place()
        onHeightChanged: place()
        function place() {
            if (!target) return;
            const p = target.mapToItem(win.contentItem, 0, 0);
            if (side) {
                anchorX = win.left ? p.x + target.width + 4 : p.x - width - 4;
                anchorY = Math.round(p.y + target.height / 2 - height / 2);
            } else {
                anchorX = Math.max(4, Math.min(win.width - width - 4, Math.round(p.x + target.width / 2 - width / 2)));
                anchorY = p.y - height - 6 < 4 ? p.y + target.height + 6 : p.y - height - 6;
            }
        }
    }
}
