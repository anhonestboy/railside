import QtQuick
import QtQuick.Layouts
import "../components"
import ".."

ColumnLayout {
    spacing: 10
    EmptyState {
        icon: Store.status === "missing" ? "error" : "hourglass_top"
        title: Store.status === "missing" ? I18n.tr("railside CLI not found") : I18n.tr("Waiting for data…")
        message: Store.status === "missing"
            ? "Build railside-cli and copy it to ~/.local/bin/railside, or start Quickshell with RAILSIDE_BIN=/path/to/railside. Retrying every 10 s."
            : (Store.lastError !== "" ? Store.lastError : "railside watch")
    }
}
