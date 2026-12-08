import QtQuick
import QtQuick.Layouts
import "components"
import "modules"

// PanelContent (Shell/PanelView.swift): header (symbol + title, machine on the right), tabs
// when the slot holds several modules, the module, and a footer with the sample stats, the
// shortcut hint and the Settings gear. Padding: 18 leading, 4 trailing, 14 vertical;
// spacing 10. It draws no background: it sits inside the black RailShape.
Item {
    id: panel
    // Alt held = the Apps edit mode (Mac: ⌥). Unhandled keys from text fields bubble up here.
    focus: true
    Keys.onPressed: e => { if (e.key === Qt.Key_Alt) Ui.altDown = true; }
    Keys.onReleased: e => { if (e.key === Qt.Key_Alt) Ui.altDown = false; }
    HoverHandler {
        // Alt pressed before the panel had the keyboard: read it from the pointer.
        onPointChanged: Ui.altDown = (point.modifiers & Qt.AltModifier) !== 0
    }

    readonly property string moduleID: Ui.selectedModuleID
    readonly property var group: Modules.group(moduleID) || [moduleID]

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 4
        anchors.topMargin: 14
        anchors.bottomMargin: 14
        spacing: 10

        // Header ---------------------------------------------------------------------
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            Layout.rightMargin: 4
            spacing: 8
            Icon {
                name: Modules.icon(panel.moduleID)
                size: 17
                color: Theme.muted
            }
            Label {
                text: Modules.title(panel.moduleID)
                size: 15
                bold: true
                Layout.fillWidth: true
            }
            Rectangle {
                visible: machineLabel.text !== ""
                width: 6; height: 6; radius: 3
                color: Store.status === "live" ? Theme.green : Store.status === "stale" ? Theme.orange : Theme.red
            }
            Label {
                id: machineLabel
                text: Store.machine ? Store.machine.chip.replace(/^Apple /, "") + " · " + Theme.bytes(Store.machine.totalMemory, 0) : ""
                size: 11
                color: Theme.muted
            }
        }

        // Tabs between the modules of the selected slot ------------------------------------
        Rectangle {
            id: tabBar
            visible: panel.group.length > 1
            Layout.fillWidth: true
            implicitHeight: 3 + 30 + 3
            radius: 12
            color: Theme.card

            readonly property int index: Math.max(0, panel.group.indexOf(panel.moduleID))
            readonly property real tabWidth: (width - 6 - 2 * (panel.group.length - 1)) / Math.max(1, panel.group.length)

            Rectangle {
                id: pill
                y: 3
                height: 30
                width: tabBar.tabWidth
                radius: 9
                color: Qt.rgba(1, 1, 1, 0.14)
                x: 3 + tabBar.index * (tabBar.tabWidth + 2)
                // Motion.tab: spring(response 0.3, damping 0.86). Only the pill slides.
                Behavior on x { NumberAnimation { duration: 300; easing.type: Easing.OutBack; easing.overshoot: 0.5 } }
            }

            Row {
                x: 3; y: 3
                spacing: 2
                Repeater {
                    model: panel.group
                    Item {
                        id: tab
                        required property var modelData
                        readonly property bool selected: modelData === panel.moduleID
                        readonly property int badge: Modules.gauge(modelData).badge || 0
                        width: tabBar.tabWidth
                        height: 30
                        Row {
                            anchors.centerIn: parent
                            spacing: 5
                            Icon {
                                name: Modules.icon(tab.modelData)
                                size: 14
                                color: tab.selected ? Theme.text : Theme.muted
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            Label {
                                text: Modules.tabTitle(tab.modelData)
                                size: 12
                                weight: Font.Medium
                                color: tab.selected ? Theme.text : Theme.muted
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, tabBar.tabWidth - 40)
                            }
                            Rectangle {
                                visible: tab.badge > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: badgeLabel.implicitWidth + 8
                                height: 15
                                radius: 5
                                color: Theme.orange
                                Label { id: badgeLabel; anchors.centerIn: parent; text: String(tab.badge); size: 9.5; weight: Font.Bold; color: "#000000"; numeric: true }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Ui.selectedModuleID = tab.modelData
                        }
                    }
                }
            }
        }

        // Module ---------------------------------------------------------------------------
        Item {
            id: area
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Flickable {
                id: flick
                anchors.fill: parent
                readonly property bool fills: !!content.item && !!content.item.fillsPanel
                contentWidth: width
                contentHeight: fills ? height : (content.item ? content.item.implicitHeight : 0)
                boundsBehavior: Flickable.StopAtBounds
                interactive: !fills && contentHeight > height
                flickDeceleration: 4000
                maximumFlickVelocity: 4000

                Loader {
                    id: content
                    width: flick.width
                    height: flick.fills ? flick.height : (item ? item.implicitHeight : 0)
                    // Recreated only when the selected module changes (Mac: `.id(module.id)`).
                    sourceComponent: !Store.hasData && panel.needsData(panel.moduleID) ? noData
                        : (panel.views[panel.moduleID] || (Modules.isPlugin(panel.moduleID) ? panel.views.plugin : null))
                    onLoaded: {
                        flick.contentY = 0;
                        fadeIn.restart();
                    }
                    NumberAnimation { id: fadeIn; target: content; property: "opacity"; from: 0; to: 1; duration: Theme.contentInDuration; easing.type: Easing.OutCubic }
                }
            }

            WheelHandler {
                enabled: flick.interactive
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const dy = event.pixelDelta.y !== 0 ? event.pixelDelta.y : event.angleDelta.y / 2;
                    flick.contentY = Math.max(0, Math.min(flick.contentHeight - flick.height, flick.contentY - dy));
                }
            }
        }

        // Footer -----------------------------------------------------------------------------
        Item {
            Layout.fillWidth: true
            implicitHeight: 6 + 26

            Rectangle { width: parent.width; height: 0.5; color: Theme.hairline }

            RowLayout {
                anchors.fill: parent
                anchors.topMargin: 6
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                spacing: 6
                Label {
                    Layout.fillWidth: true
                    size: 10.5
                    color: Store.status === "stale" ? Theme.orange : Theme.faint
                    numeric: true
                    text: !Store.hasData ? "railside watch · " + Store.status
                        : (Store.status === "stale" ? I18n.tr("stale data") + " · " : "")
                          + I18n.tr("%ld processes · sampled in %ld ms", [Store.frame.processCount, Math.round(Store.frame.sampleDuration * 1000)])
                }
                Rectangle {
                    implicitWidth: keyLabel.implicitWidth + 10
                    implicitHeight: 15
                    radius: 5
                    color: Qt.rgba(1, 1, 1, 0.08)
                    Label { id: keyLabel; anchors.centerIn: parent; text: "esc"; size: 10; mono: true; color: Theme.faint }
                }
                Label { text: I18n.tr("Close"); size: 10.5; color: Theme.faint }
                IconButton {
                    Layout.leftMargin: 4
                    icon: "settings"
                    help: I18n.tr("Settings…")
                    onClicked: Ui.openSettings()
                }
            }
        }
    }

    Component { id: health; HealthModule {} }
    Component { id: dev; DevModule {} }
    Component { id: processes; ProcessesModule {} }
    Component { id: sensors; SensorsModule {} }
    Component { id: apps; AppsModule {} }
    Component { id: folders; FoldersModule {} }
    Component { id: shelf; ShelfModule {} }
    Component { id: clipboard; ClipboardModule {} }
    Component { id: notes; NotesModule {} }
    Component { id: tools; ToolsModule {} }
    Component { id: noData; NoDataView {} }
    Component { id: plugin; PluginModule { pluginID: panel.moduleID.slice(7) } }
    readonly property var views: ({ health: health, dev: dev, processes: processes, sensors: sensors,
                                    apps: apps, folders: folders, shelf: shelf,
                                    clipboard: clipboard, notes: notes, tools: tools, plugin: plugin })

    Binding {
        target: Ui
        property: "keyboardFocus"
        value: panel.Window.active && panel.Window.activeFocusItem ? String(panel.Window.activeFocusItem) : ""
    }

    // Right-click menus of the modules (Menus.open).
    ContextMenu {
        id: menu
        anchors.fill: parent
        z: 100
        Component.onCompleted: Menus.host = menu
    }
    Connections {
        target: Ui
        function onExpandedChanged() { if (!Ui.expanded) { menu.close(); Ui.altDown = false; } }
        function onSelectedModuleIDChanged() { menu.close(); }
    }

    function needsData(id) {
        return ["health", "dev", "processes", "sensors"].indexOf(id) >= 0;
    }
}
