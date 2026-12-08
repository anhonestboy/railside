pragma Singleton

import QtQuick
import Quickshell

// Where modules open their right-click menus: the panel registers its ContextMenu here.
Singleton {
    property var host: null
    function open(item, x, y, entries) {
        if (!host) return;
        host.show(item.mapToItem(host, x, y), entries);
    }
    function close() { if (host) host.close(); }
}
