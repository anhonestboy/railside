import QtQuick
import "components"

// RailGaugesView (Shell/RailView.swift): one ring per slot, spacing 4, 12 px vertical
// padding. The Repeater runs over the slot structure (Modules.groups), which only changes
// when sections change, so the rings stay alive and ease between values.
Column {
    id: rail
    signal settingsRequested()

    topPadding: Theme.railVerticalPadding
    bottomPadding: Theme.railVerticalPadding
    spacing: Theme.gaugeSpacing
    width: Theme.railWidth

    Repeater {
        model: Modules.groups
        RailItem {
            required property var modelData
            gauge: Modules.slotGauge(modelData)
            selected: Ui.expanded && modelData.indexOf(Ui.selectedModuleID) >= 0
            onClicked: Ui.toggle(modelData[0])
            onRightClicked: rail.settingsRequested()
        }
    }
}
