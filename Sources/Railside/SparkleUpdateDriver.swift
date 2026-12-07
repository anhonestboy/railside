#if canImport(Sparkle)
import AppKit
import RailsideUI
import Sparkle

/// DMG/zip installs: Sparkle 2, verified with an EdDSA signature (no Apple Developer ID needed).
/// The feed (`SUFeedURL`) is the `appcast.xml` attached to the latest GitHub release.
@MainActor
final class SparkleUpdateDriver: NSObject, UpdateDriver, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private var controller: SPUStandardUpdaterController!
    private let center: UpdateCenter

    init(center: UpdateCenter) {
        self.center = center
        super.init()
        controller = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: self, userDriverDelegate: self)
        // Fill the Settings status quietly at launch; Sparkle's own scheduler shows its UI when needed.
        if controller.updater.automaticallyChecksForUpdates {
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(20))
                self?.check()
            }
        }
    }

    var automaticallyChecks: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }

    /// Silent probe: results arrive through the delegate.
    func check() {
        controller.updater.checkForUpdateInformation()
    }

    /// Sparkle's standard window: release notes, download, verify, install, relaunch.
    func install() {
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    // MARK: SPUUpdaterDelegate

    nonisolated func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        let version = item.displayVersionString
        let notes = item.releaseNotesURL ?? item.fullReleaseNotesURL
        MainActor.assumeIsolated { center.report(.available(version: version, notesURL: notes)) }
    }

    nonisolated func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        MainActor.assumeIsolated { center.report(.upToDate) }
    }

    nonisolated func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        let nsError = error as NSError
        guard !(nsError.domain == SUSparkleErrorDomain && nsError.code == Int(SUError.noUpdateError.rawValue)) else { return }
        let message = nsError.localizedDescription
        MainActor.assumeIsolated { center.report(.failed(message)) }
    }

    // MARK: SPUStandardUserDriverDelegate

    /// Railside is a background (accessory) app: let Sparkle use gentle reminders.
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }
}
#endif
