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
        static let revealZone = "revealZone"
        static let showsHandle = "showsHandle"
        static let showsRingValues = "showsRingValues"
        static let showOtherPorts = "showOtherPorts"
        static let holidayLights = "holidayLights"
    }

    /// Choices offered in the menu, in seconds.
    public static let revealDelayOptions: [Double] = [0, 0.15, 0.3, 0.6, 1]
    public static let hideDelayOptions: [Double] = [0.5, 1, 2, 4, 8]
    /// Height of the strip of screen edge that brings the hidden rail back, in points; 0 = the whole edge.
    public static let revealZoneOptions: [Double] = [176, 360, 600, 0]

    public static func label(revealZone: Double) -> String {
        switch revealZone {
        case 0: L("Whole edge")
        case ..<200: L("Small")
        case ..<450: L("Medium")
        default: L("Large")
        }
    }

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

    /// Seasonal easter egg: colored lights around the rail (December 1 – January 7).
    public var holidayLights: Bool {
        didSet { UserDefaults.standard.set(holidayLights, forKey: Key.holidayLights) }
    }

    /// How long the cursor must be away from the rail before it slides out.
    public var hideDelay: Double {
        didSet { UserDefaults.standard.set(hideDelay, forKey: Key.hideDelay) }
    }

    /// Where the cursor brings the hidden rail back: a strip of the screen edge this tall, centered
    /// on the rail (0 = the whole edge).
    public var revealZone: Double {
        didSet { UserDefaults.standard.set(revealZone, forKey: Key.revealZone) }
    }

    /// The thin handle left on the edge while the rail is hidden. Off: nothing on screen, the
    /// reveal area still works.
    public var showsHandle: Bool {
        didSet { UserDefaults.standard.set(showsHandle, forKey: Key.showsHandle) }
    }

    /// The value under each ring (95, 34, 4/10…). Off: compact rings, values in the tooltips.
    public var showsRingValues: Bool {
        didSet { UserDefaults.standard.set(showsRingValues, forKey: Key.showsRingValues) }
    }

    private init() {
        let defaults = UserDefaults.standard
        language = Localization.language
        edge = NotchEdge(rawValue: defaults.string(forKey: Key.edge) ?? "") ?? .right
        screenID = (defaults.object(forKey: Key.screen) as? Int).map(UInt32.init)
        autoHide = defaults.bool(forKey: Key.autoHide)
        revealDelay = defaults.object(forKey: Key.revealDelay) as? Double ?? 0.15
        hideDelay = defaults.object(forKey: Key.hideDelay) as? Double ?? 1
        revealZone = defaults.object(forKey: Key.revealZone) as? Double ?? 176
        showsHandle = defaults.object(forKey: Key.showsHandle) == nil ? true : defaults.bool(forKey: Key.showsHandle)
        showsRingValues = defaults.object(forKey: Key.showsRingValues) == nil ? true : defaults.bool(forKey: Key.showsRingValues)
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
