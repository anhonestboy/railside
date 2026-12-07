import AppKit
import Foundation

// Agent app: no Dock icon, no main menu. UI lives in the edge panel, the status item and Settings.

/// One-time import of preferences saved under the app's former name ("SideNotch").
/// Must run before any store reads UserDefaults.
func migrateLegacyPreferences() {
    let defaults = UserDefaults.standard
    guard !defaults.bool(forKey: "migratedLegacyPreferences") else { return }
    defaults.set(true, forKey: "migratedLegacyPreferences")
    guard let legacy = UserDefaults(suiteName: "dev.sidenotch.SideNotch")?.persistentDomain(forName: "dev.sidenotch.SideNotch") else { return }
    let keys = ["language", "edge", "screenID", "autoHide", "revealDelay", "hideDelay", "disabledModules",
                "pinnedFolders", "launcherApps", "launcherColumns", "launcherShowNames"]
    for key in keys where defaults.object(forKey: key) == nil {
        if let value = legacy[key] { defaults.set(value, forKey: key) }
    }
}

migrateLegacyPreferences()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
