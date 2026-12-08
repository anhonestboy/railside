import AppKit
import Carbon.HIToolbox
import RailsideUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = MonitorStore()
    private let state = NotchState()
    private var windowController: NotchWindowController?
    private var statusItem: StatusItemController?
    private var settingsWindow: SettingsWindowController?
    private var hotKey: HotKey?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = NotchWindowController(store: store, state: state)
        windowController = controller
        statusItem = StatusItemController(state: state, windowController: controller)
        let settings = SettingsWindowController(state: state)
        settingsWindow = settings
        state.onOpenSettings = { page in settings.show(page: page) }
        ClipboardStore.shared.start()
        PluginStore.shared.onOpenModule = { [weak self] module in
            self?.windowController?.show()
            self?.state.open(module)
        }
        PluginStore.shared.start()
        startUpdates()

        state.onExpansionChange = { [weak store] expanded in store?.isPanelOpen = expanded }
        hotKey = HotKey(keyCode: UInt32(kVK_ANSI_N), modifiers: UInt32(cmdKey | optionKey)) { [weak self] in
            guard let self else { return }
            self.windowController?.show()
            self.state.toggle()
        }

        store.start()
        controller.show()

        // Dev conveniences:
        //   RAILSIDE_OPEN=dev   open a tab at launch
        //   RAILSIDE_DEMO=1     open → switch tab → close → reopen, to check animations
        let environment = ProcessInfo.processInfo.environment
        if let page = environment["RAILSIDE_SETTINGS"] {
            // "plugins/<id>" opens a plugin's settings.
            let parts = page.split(separator: "/", maxSplits: 1).map(String.init)
            if parts.count == 2 { PluginCatalogStore.shared.editingSettings = parts[1] }
            settings.show(page: parts.first ?? page)
        }
        if let module = environment["RAILSIDE_OPEN"] {
            state.open(module)
        }
        if environment["RAILSIDE_DEMO"] != nil {
            Task { @MainActor [state] in
                try? await Task.sleep(for: .seconds(1))
                state.open("health")
                try? await Task.sleep(for: .seconds(1.4))
                state.selectedModuleID = "dev"
                try? await Task.sleep(for: .seconds(1.2))
                state.close()
                try? await Task.sleep(for: .seconds(1.2))
                state.open("sensors")
            }
        }
    }

    /// Sparkle for DMG/zip installs, `brew upgrade` for Homebrew installs, nothing in dev builds.
    private func startUpdates() {
        let center = UpdateCenter.shared
        switch center.channel {
        case .homebrew(let brew):
            center.driver = HomebrewUpdateDriver(brew: brew, center: center)
        case .direct:
            #if canImport(Sparkle)
            center.driver = SparkleUpdateDriver(center: center)
            #endif
        case .development:
            break
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.stop()
    }
}
