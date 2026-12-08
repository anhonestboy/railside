import QtQuick
import ".."

// CopyButton (Components.swift): copies `text` with wl-copy, shows a green check for 1.2 s.
IconButton {
    id: copy
    property string text: ""
    property bool copied: false
    icon: copied ? "check" : "content_copy"
    tint: copied ? Theme.green : Qt.rgba(1, 1, 1, 0.85)
    help: I18n.tr("Copy")
    iconSize: 14
    onClicked: {
        SystemActions.copyText(copy.text);
        copied = true;
        reset.restart();
    }
    Timer { id: reset; interval: 1200; onTriggered: copy.copied = false }
}
