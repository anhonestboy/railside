import AppKit
import Observation
import RailsideCore

public enum NotchEdge: String, Sendable, CaseIterable {
    case right, left

    public var label: String { self == .right ? L("Right") : L("Left") }
}

/// User preferences, persisted in UserDefaults.
@MainActor
@Observable
public final class NotchSettings {
    public static let shared = NotchSettings()

    private enum Key {
        static let edge = "edge"
        static let screen = "screenID"
        static let autoHide = "autoHide"
        static let revealDelay = "revealDelay"
        static let hideDelay = "hideDelay"
        static let showOtherPorts = "showOtherPorts"
        static let holidayLights = "holidayLights"
    }

    /// Choices offered in the menu, in seconds.
    public static let revealDelayOptions: [Double] = [0, 0.15, 0.3, 0.6, 1]
    public static let hideDelayOptions: [Double] = [0.5, 1, 2, 4, 8]

    /// UI language. English by default; Italian or the system language on request.
    public var language: Localization.Language {
        didSet { Localization.language = language }
    }

    public var edge: NotchEdge {
        didSet { UserDefaults.standard.set(edge.rawValue, forKey: Key.edge) }
    }

    /// `CGDirectDisplayID` of the chosen display; nil = the display with the menu bar.
    public var screenID: UInt32? {
        didSet {
            if let screenID { UserDefaults.standard.set(Int(screenID), forKey: Key.screen) }
            else { UserDefaults.standard.removeObject(forKey: Key.screen) }
        }
    }

    /// Slide the rail off-screen when the mouse is away; bring it back at the screen edge.
    public var autoHide: Bool {
        didSet { UserDefaults.standard.set(autoHide, forKey: Key.autoHide) }
    }

    /// How long the cursor must rest on the screen edge before the hidden rail comes back.
    /// A small delay avoids reveals when you just flick to a scrollbar at the edge.
    public var revealDelay: Double {
        didSet { UserDefaults.standard.set(revealDelay, forKey: Key.revealDelay) }
    }

    /// Dev tab: also list listening ports that don't belong to a dev server (databases, Docker…).
    public var showOtherPorts: Bool {
        didSet { UserDefaults.standard.set(showOtherPorts, forKey: Key.showOtherPorts) }
    }

    /// Seasonal easter egg: colored lights around the rail (December 20 – January 7).
    public var holidayLights: Bool {
        didSet { UserDefaults.standard.set(holidayLights, forKey: Key.holidayLights) }
    }

    /// How long the cursor must be away from the rail before it slides out.
    public var hideDelay: Double {
        didSet { UserDefaults.standard.set(hideDelay, forKey: Key.hideDelay) }
    }

    private init() {
        let defaults = UserDefaults.standard
        language = Localization.language
        edge = NotchEdge(rawValue: defaults.string(forKey: Key.edge) ?? "") ?? .right
        screenID = (defaults.object(forKey: Key.screen) as? Int).map(UInt32.init)
        autoHide = defaults.bool(forKey: Key.autoHide)
        revealDelay = defaults.object(forKey: Key.revealDelay) as? Double ?? 0.15
        hideDelay = defaults.object(forKey: Key.hideDelay) as? Double ?? 1
        // bool(forKey:) also parses "YES"/"NO" strings from launch arguments (-showOtherPorts NO).
        showOtherPorts = defaults.object(forKey: Key.showOtherPorts) == nil ? true : defaults.bool(forKey: Key.showOtherPorts)
        holidayLights = defaults.object(forKey: Key.holidayLights) == nil ? true : defaults.bool(forKey: Key.holidayLights)
    }

    public static func label(seconds: Double) -> String {
        seconds == 0 ? L("Immediately") : seconds.formatted(.number.precision(.fractionLength(0...2))) + " s"
    }

    public var screen: NSScreen? {
        if let screenID, let match = NSScreen.screens.first(where: { $0.displayID == screenID }) { return match }
        return NSScreen.screens.first
    }
}

public extension NSScreen {
    var displayID: UInt32? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}
