import AppKit
import RailsideCore
import RailsideUI
import SwiftUI

/// Menu bar icon: the entry point to Settings and Quit for an app with no Dock icon.
/// Everything configurable lives in the Settings window.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let state: NotchState
    private let windowController: NotchWindowController

    init(state: NotchState, windowController: NotchWindowController) {
        self.state = state
        self.windowController = windowController
        super.init()
        item.button?.image = NSImage(systemSymbolName: "rectangle.righthalf.inset.filled", accessibilityDescription: "Railside")
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        if let version = UpdateCenter.shared.availableVersion {
            let update = NSMenuItem(title: L("Update to %@…", version), action: #selector(openUpdates), keyEquivalent: "")
            update.target = self
            update.image = NSImage(systemSymbolName: "arrow.down.circle.fill", accessibilityDescription: nil)
            menu.addItem(update)
            menu.addItem(.separator())
        }

        let panel = NSMenuItem(title: L("Open panel"), action: #selector(togglePanel), keyEquivalent: "n")
        panel.keyEquivalentModifierMask = [.command, .option]
        panel.target = self
        menu.addItem(panel)

        let visibility = NSMenuItem(title: windowController.isVisible ? L("Hide side rail") : L("Show side rail"),
                                    action: #selector(toggleRail), keyEquivalent: "")
        visibility.target = self
        menu.addItem(visibility)

        menu.addItem(.separator())
        let settings = NSMenuItem(title: L("Settings…"), action: #selector(openSettings), keyEquivalent: ",")
        settings.target = self
        menu.addItem(settings)

        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("Quit Railside"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    }

    @objc private func togglePanel() {
        windowController.show()
        state.toggle()
    }

    @objc private func toggleRail() {
        windowController.isVisible ? windowController.hide() : windowController.show()
    }

    @objc private func openSettings() {
        state.openSettings()
    }

    @objc private func openUpdates() {
        state.openSettings(page: "updates")
    }
}

/// The Settings window: a regular (activating) window, dark, with a transparent title bar.
@MainActor
final class SettingsWindowController {
    private var window: NSWindow?
    private let state: NotchState

    init(state: NotchState) {
        self.state = state
    }

    func show(page: String? = nil) {
        if let window, let page {
            // Already open: jump to the requested page.
            window.contentView = NSHostingView(rootView: SettingsView(state: state, initialPage: page))
        }
        if window == nil {
            let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 720, height: 620),
                                  styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                  backing: .buffered, defer: false)
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.title = L("Railside Settings")
            window.isMovableByWindowBackground = true
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = .black
            window.isReleasedWhenClosed = false
            // Open on the current Space, even over a full-screen app, instead of jumping elsewhere.
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.contentView = NSHostingView(rootView: SettingsView(state: state, initialPage: page))
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        // Cooperative activation (macOS 14+) can defer the app switch: make sure it's visible anyway.
        window?.orderFrontRegardless()
    }
}
