import CoreGraphics

/// Hotkey preferences (#42).
///
/// The `settings.json` field for this feature; see `Settings`. Give each new
/// field a default and decode it in `init(from:)` with
/// `decodeIfPresent(…) ?? default`, so older files and `{}` still load.
struct HotkeySettings: Codable, Equatable {
    /// What to press to dictate. An unknown name decodes to the default.
    var key = Hotkey.modifier(.fn)
    /// How it is pressed. An unknown name decodes to the default.
    var mode = HotkeyMode.tap

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let name = try c.decodeIfPresent(String.self, forKey: .key)
        key = name.flatMap(Hotkey.init(name:)) ?? .modifier(.fn)
        mode = try c.decodeIfPresent(String.self, forKey: .mode).flatMap(HotkeyMode.init(rawValue:)) ?? .tap
    }
}

/// How the hotkey starts and stops a recording (ADR-003).
enum HotkeyMode: String, Codable, CaseIterable, Sendable {
    /// Tap to start, tap again to stop.
    case tap
    /// Hold while speaking.
    case hold

    /// For the menu bar and log lines: "tap fn to dictate".
    var verb: String { rawValue }
}

/// The single modifiers Parrot can use as its hotkey (ADR-003). The
/// raw value is the name in `settings.json` and for `--hotkey`.
public enum HotkeyKey: String, Codable, CaseIterable, Sendable {
    case fn
    case leftOption = "left-option"
    case rightOption = "right-option"
    case leftCommand = "left-command"
    case rightCommand = "right-command"
    case leftControl = "left-control"
    case rightControl = "right-control"
    case leftShift = "left-shift"
    case rightShift = "right-shift"

    /// How the key is named in the menu and the Settings window.
    var displayName: String {
        switch self {
        case .fn: return "fn"
        case .leftOption: return "Left Option (⌥)"
        case .rightOption: return "Right Option (⌥)"
        case .leftCommand: return "Left Command (⌘)"
        case .rightCommand: return "Right Command (⌘)"
        case .leftControl: return "Left Control (⌃)"
        case .rightControl: return "Right Control (⌃)"
        case .leftShift: return "Left Shift (⇧)"
        case .rightShift: return "Right Shift (⇧)"
        }
    }

    /// The short name in the menu bar and log lines: "hold right ⌥ to dictate".
    var shortName: String {
        switch self {
        case .fn: return "fn"
        case .leftOption: return "left ⌥"
        case .rightOption: return "right ⌥"
        case .leftCommand: return "left ⌘"
        case .rightCommand: return "right ⌘"
        case .leftControl: return "left ⌃"
        case .rightControl: return "right ⌃"
        case .leftShift: return "left ⇧"
        case .rightShift: return "right ⇧"
        }
    }

    /// The virtual keycode a `flagsChanged` event carries for this key
    /// (`kVK_Function`, `kVK_Option`, `kVK_RightOption`, …).
    var keycode: Int64 {
        switch self {
        case .fn: return 63
        case .leftOption: return 58
        case .rightOption: return 61
        case .leftCommand: return 55
        case .rightCommand: return 54
        case .leftControl: return 59
        case .rightControl: return 62
        case .leftShift: return 56
        case .rightShift: return 60
        }
    }

    /// Which modifier this key is. Left and right share it.
    var modifier: HotkeyModifiers {
        switch self {
        case .fn: return .fn
        case .leftOption, .rightOption: return .option
        case .leftCommand, .rightCommand: return .command
        case .leftControl, .rightControl: return .control
        case .leftShift, .rightShift: return .shift
        }
    }

    /// The device-independent flag this key sets. Left and right share it.
    var flag: CGEventFlags { modifier.flags }
}
