import AppKit
import Foundation
import Observation
import RailsideCore

/// How this copy of Railside was installed, which decides how it updates.
public enum InstallChannel: Equatable, Sendable {
    /// Installed with `brew install`: updates with `brew upgrade` (path to the brew executable).
    case homebrew(brew: String)
    /// Installed from the DMG/zip: updates in-app with Sparkle.
    case direct
    /// `swift run` / not an .app bundle: no updates.
    case development

    public static func detect() -> InstallChannel {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        guard path.hasSuffix(".app") else { return .development }
        if path.contains("/Cellar/railside/"),
           let brew = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"].first(where: FileManager.default.isExecutableFile(atPath:)) {
            return .homebrew(brew: brew)
        }
        return .direct
    }
}

public enum UpdateStatus: Equatable, Sendable {
    case idle
    case checking
    case upToDate
    case available(version: String, notesURL: URL?)
    case installing(String)
    case failed(String)
}

/// The channel-specific part: Sparkle for direct installs, Homebrew for brew installs.
@MainActor
public protocol UpdateDriver: AnyObject {
    var automaticallyChecks: Bool { get set }
    /// Background check; reports through `UpdateCenter.report(_:)`.
    func check()
    func install()
}

/// What the Settings page, the panel and the menu read. One instance, channel-agnostic.
@MainActor
@Observable
public final class UpdateCenter {
    public static let shared = UpdateCenter()

    public let channel = InstallChannel.detect()
    public let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    public private(set) var status: UpdateStatus = .idle
    public private(set) var lastChecked: Date?

    @ObservationIgnored public var driver: UpdateDriver? {
        didSet { automaticallyChecks = driver?.automaticallyChecks ?? false }
    }

    public var automaticallyChecks = false {
        didSet { driver?.automaticallyChecks = automaticallyChecks }
    }

    public var isAvailable: Bool { driver != nil }

    public var availableVersion: String? {
        if case .available(let version, _) = status { return version }
        return nil
    }

    private init() {}

    public func checkNow() {
        guard let driver else { return }
        status = .checking
        driver.check()
    }

    public func install() {
        driver?.install()
    }

    public func report(_ status: UpdateStatus) {
        self.status = status
        if case .upToDate = status { lastChecked = Date() }
        if case .available = status { lastChecked = Date() }
    }
}

/// Homebrew installs: checks the version in the tap's formula (what `brew` will actually
/// install, which can lag a GitHub release by a few minutes) and updates with `brew upgrade`.
@MainActor
public final class HomebrewUpdateDriver: UpdateDriver {
    private let brew: String
    private let center: UpdateCenter
    private var timer: Timer?

    nonisolated static let formula = "anhonestboy/tap/railside"
    static let formulaURL = URL(string: "https://raw.githubusercontent.com/anhonestboy/homebrew-tap/main/Formula/railside.rb")!
    private static let autoKey = "autoCheckUpdates"
    private static let lastCheckKey = "lastUpdateCheck"

    public init(brew: String, center: UpdateCenter) {
        self.brew = brew
        self.center = center
        let timer = Timer(timeInterval: 6 * 3600, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkIfDue() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(20)) // don't compete with launch
            self?.checkIfDue()
        }
    }

    public var automaticallyChecks: Bool {
        get { UserDefaults.standard.object(forKey: Self.autoKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.autoKey) }
    }

    private func checkIfDue() {
        guard automaticallyChecks else { return }
        let last = UserDefaults.standard.object(forKey: Self.lastCheckKey) as? Date ?? .distantPast
        if Date().timeIntervalSince(last) > 20 * 3600 { check() }
    }

    public func check() {
        let current = center.currentVersion
        Task {
            do {
                var request = URLRequest(url: Self.formulaURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
                request.setValue("Railside/\(current)", forHTTPHeaderField: "User-Agent")
                let (data, response) = try await URLSession.shared.data(for: request)
                guard (response as? HTTPURLResponse)?.statusCode == 200,
                      let text = String(data: data, encoding: .utf8),
                      let match = text.firstMatch(of: /tags\/v([0-9][0-9.]*)\.tar\.gz/) else {
                    center.report(.failed(L("Couldn't read the latest version.")))
                    return
                }
                UserDefaults.standard.set(Date(), forKey: Self.lastCheckKey)
                let latest = String(match.1)
                if VersionCompare.isNewer(latest, than: current) {
                    center.report(.available(version: latest,
                                             notesURL: URL(string: "https://github.com/anhonestboy/railside/releases/tag/v\(latest)")))
                } else {
                    center.report(.upToDate)
                }
            } catch {
                center.report(.failed(error.localizedDescription))
            }
        }
    }

    /// Runs `brew upgrade` in the background, then relaunches the new version.
    public func install() {
        center.report(.installing(L("Updating with Homebrew…")))
        let brew = self.brew
        Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: brew)
            process.arguments = ["upgrade", Self.formula]
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = "\((brew as NSString).deletingLastPathComponent):/usr/bin:/bin:/usr/sbin:/sbin"
            environment["HOMEBREW_NO_ENV_HINTS"] = "1"
            process.environment = environment
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
                let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                process.waitUntilExit()
                let status = process.terminationStatus
                await MainActor.run {
                    if status == 0 {
                        Self.relaunch(brew: brew)
                    } else {
                        let tail = output.split(separator: "\n").suffix(2).joined(separator: " ")
                        UpdateCenter.shared.report(.failed(tail.isEmpty ? L("Homebrew couldn't update Railside.") : tail))
                    }
                }
            } catch {
                await MainActor.run { UpdateCenter.shared.report(.failed(error.localizedDescription)) }
            }
        }
    }

    /// The `opt` symlink now points at the new version: start it, then quit this one.
    private static func relaunch(brew: String) {
        let prefix = URL(fileURLWithPath: brew).deletingLastPathComponent().deletingLastPathComponent()
        let app = prefix.appendingPathComponent("opt/railside/Railside.app")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        // @Sendable: the completion runs on a background queue; without it the closure inherits
        // @MainActor from this type and traps (same bug as PluginStore.post).
        NSWorkspace.shared.openApplication(at: app, configuration: configuration) { @Sendable _, _ in
            Task { @MainActor in NSApp.terminate(nil) }
        }
    }

    public static var manualCommand: String { "brew upgrade \(formula)" }
}
