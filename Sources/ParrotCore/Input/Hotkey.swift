import CoreGraphics

/// What the user holds to dictate (ADR-003): one modifier key, several
/// modifiers together, or a key with or without modifiers.
///
/// Saved in `settings.json` and given to `--hotkey` as a name: `fn`,
/// `right-option`, `control+option`, `control+option+space`, `f5`.
public enum Hotkey: Equatable, Sendable {
    /// One modifier key, on its own side of the keyboard.
    case modifier(HotkeyKey)
    /// Two or more modifiers held together, on either side.
    case modifiers(HotkeyModifiers)
    /// A key, usually with modifiers.
    case shortcut(KeyShortcut)

    public init?(name: String) {
        if let key = HotkeyKey(rawValue: name) {
            self = .modifier(key)
            return
        }
        var modifiers: HotkeyModifiers = []
        var keyName: String?
        for part in name.lowercased().split(separator: "+", omittingEmptySubsequences: false).map(String.init) {
            if let modifier = HotkeyModifiers.named(part) {
                modifiers.insert(modifier)
            } else if keyName == nil {
                keyName = part
            } else {
                return nil
            }
        }
        if let keyName {
            guard let key = KeyName.all.first(where: { $0.name == keyName }) else { return nil }
            let shortcut = KeyShortcut(keycode: key.keycode, modifiers: modifiers)
            guard shortcut.problem == nil else { return nil }
            self = .shortcut(shortcut)
        } else {
            guard modifiers.parts.count > 1 else { return nil }
            self = .modifiers(modifiers)
        }
    }

    public var name: String {
        switch self {
        case .modifier(let key): return key.rawValue
        case .modifiers(let modifiers): return modifiers.names.joined(separator: "+")
        case .shortcut(let shortcut):
            return (shortcut.modifiers.names + [KeyName.of(shortcut.keycode)?.name ?? "\(shortcut.keycode)"])
                .joined(separator: "+")
        }
    }

    /// How the hotkey is named in the Settings window: "Right Option (⌥)", "⌃⌥Space".
    var displayName: String {
        if case .modifier(let key) = self { return key.displayName }
        return shortName
    }

    /// The short name in the menu bar and log lines: "hold ⌃⌥Space to dictate".
    var shortName: String {
        switch self {
        case .modifier(let key): return key.shortName
        case .modifiers(let modifiers): return modifiers.symbols
        case .shortcut(let shortcut):
            return shortcut.modifiers.symbols + (KeyName.of(shortcut.keycode)?.label ?? "key \(shortcut.keycode)")
        }
    }
}

extension Hotkey: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let name = try container.decode(String.self)
        guard let hotkey = Hotkey(name: name) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "unknown hotkey \"\(name)\"")
        }
        self = hotkey
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(name)
    }
}

/// Modifiers without a side.
public struct HotkeyModifiers: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let fn = HotkeyModifiers(rawValue: 1)
    public static let control = HotkeyModifiers(rawValue: 2)
    public static let option = HotkeyModifiers(rawValue: 4)
    public static let shift = HotkeyModifiers(rawValue: 8)
    public static let command = HotkeyModifiers(rawValue: 16)

    /// In the order macOS lists them.
    private static let table: [(modifier: HotkeyModifiers, name: String, symbol: String, flag: CGEventFlags)] = [
        (.fn, "fn", "fn ", .maskSecondaryFn),
        (.control, "control", "⌃", .maskControl),
        (.option, "option", "⌥", .maskAlternate),
        (.shift, "shift", "⇧", .maskShift),
        (.command, "command", "⌘", .maskCommand),
    ]

    init(_ flags: CGEventFlags) {
        self = []
        for row in Self.table where flags.contains(row.flag) { insert(row.modifier) }
    }

    static func named(_ name: String) -> HotkeyModifiers? {
        table.first { $0.name == name }?.modifier
    }

    var parts: [HotkeyModifiers] { Self.table.map(\.modifier).filter(contains) }
    var names: [String] { Self.table.filter { contains($0.modifier) }.map(\.name) }
    var symbols: String { Self.table.filter { contains($0.modifier) }.map(\.symbol).joined() }
    var flags: CGEventFlags {
        Self.table.reduce(into: CGEventFlags()) { if contains($1.modifier) { $0.insert($1.flag) } }
    }
}

/// A key, by position on the keyboard, and the modifiers held with it.
public struct KeyShortcut: Equatable, Sendable {
    public var keycode: Int64
    public var modifiers: HotkeyModifiers

    /// Why this can't be the hotkey, for the user, or nil when it can.
    ///
    /// macOS hands Parrot every press of a registered shortcut and no other
    /// app sees it, so a key that types something needs a modifier.
    var problem: String? {
        if modifiers.contains(.fn) { return "fn doesn't combine with other keys. Try ⌃, ⌥ or ⌘." }
        if self == KeyShortcut(keycode: 9, modifiers: .command) { return "Parrot pastes with ⌘V. Choose another." }
        if modifiers.isDisjoint(with: [.control, .option, .command]), KeyName.of(keycode)?.standsAlone != true {
            return "You couldn't type that key any more. Add ⌃, ⌥ or ⌘."
        }
        if KeyName.of(keycode) == nil { return "Parrot doesn't know that key. Choose another." }
        return nil
    }
}

/// The names of the keys, by virtual keycode (`kVK_…`). A keycode is a place
/// on the keyboard, so the letters are the US ones printed there, whatever
/// language is being typed.
struct KeyName {
    let keycode: Int64
    let name: String
    let label: String
    /// Usable with no modifier: the key types nothing.
    var standsAlone = false

    static func of(_ keycode: Int64) -> KeyName? { all.first { $0.keycode == keycode } }

    static let all: [KeyName] = {
        let characters: [(Int64, String)] = [
            (0, "a"), (11, "b"), (8, "c"), (2, "d"), (14, "e"), (3, "f"), (5, "g"), (4, "h"), (34, "i"),
            (38, "j"), (40, "k"), (37, "l"), (46, "m"), (45, "n"), (31, "o"), (35, "p"), (12, "q"), (15, "r"),
            (1, "s"), (17, "t"), (32, "u"), (9, "v"), (13, "w"), (7, "x"), (16, "y"), (6, "z"),
            (29, "0"), (18, "1"), (19, "2"), (20, "3"), (21, "4"), (23, "5"), (22, "6"), (26, "7"), (28, "8"), (25, "9"),
            (27, "-"), (24, "="), (33, "["), (30, "]"), (42, "\\"), (41, ";"), (39, "'"), (43, ","), (47, "."), (44, "/"), (50, "`"),
        ]
        let functions: [Int64] = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90]
        let digits: [Int64] = [82, 83, 84, 85, 86, 87, 88, 89, 91, 92]
        return characters.map { KeyName(keycode: $0.0, name: $0.1, label: $0.1.uppercased()) }
            + functions.enumerated().map {
                KeyName(keycode: $0.element, name: "f\($0.offset + 1)", label: "F\($0.offset + 1)", standsAlone: true)
            }
            + digits.enumerated().map {
                KeyName(keycode: $0.element, name: "keypad-\($0.offset)", label: "Keypad \($0.offset)")
            }
            + [
                KeyName(keycode: 65, name: "keypad-decimal", label: "Keypad ."),
                KeyName(keycode: 67, name: "keypad-multiply", label: "Keypad *"),
                KeyName(keycode: 69, name: "keypad-plus", label: "Keypad +"),
                KeyName(keycode: 71, name: "keypad-clear", label: "Clear"),
                KeyName(keycode: 75, name: "keypad-divide", label: "Keypad /"),
                KeyName(keycode: 76, name: "keypad-enter", label: "Keypad Enter"),
                KeyName(keycode: 78, name: "keypad-minus", label: "Keypad -"),
                KeyName(keycode: 81, name: "keypad-equals", label: "Keypad ="),
                KeyName(keycode: 10, name: "section", label: "§"),
                KeyName(keycode: 49, name: "space", label: "Space"),
                KeyName(keycode: 36, name: "return", label: "Return"),
                KeyName(keycode: 48, name: "tab", label: "Tab"),
                KeyName(keycode: 51, name: "delete", label: "Delete"),
                KeyName(keycode: 53, name: "escape", label: "Esc"),
                KeyName(keycode: 117, name: "forward-delete", label: "Forward Delete"),
                KeyName(keycode: 123, name: "left", label: "←"),
                KeyName(keycode: 124, name: "right", label: "→"),
                KeyName(keycode: 125, name: "down", label: "↓"),
                KeyName(keycode: 126, name: "up", label: "↑"),
                KeyName(keycode: 114, name: "help", label: "Help", standsAlone: true),
                KeyName(keycode: 115, name: "home", label: "Home", standsAlone: true),
                KeyName(keycode: 119, name: "end", label: "End", standsAlone: true),
                KeyName(keycode: 116, name: "page-up", label: "Page Up", standsAlone: true),
                KeyName(keycode: 121, name: "page-down", label: "Page Down", standsAlone: true),
            ]
    }()

    /// Keys whose events carry the fn flag whether or not fn is held.
    static let impliesFn: Set<Int64> = Set(all.filter(\.standsAlone).map(\.keycode) + [117, 123, 124, 125, 126])
}

/// Turns the key events of someone recording a hotkey into a `Hotkey`. Pure;
/// `HotkeyRecorder` feeds it.
///
/// A key press decides at once, with the modifiers held. Modifiers alone
/// decide when the last one is let go, so ⌃ on the way to ⌃⌥Space is not
/// taken for the hotkey.
struct HotkeyCapture {
    enum Outcome: Equatable {
        case waiting
        case captured(Hotkey)
        /// Can't be used; keep recording and show why.
        case refused(String)
        case cancelled
    }

    /// Modifier keys pressed since the last time none was down.
    private var pressed: [HotkeyKey] = []
    /// A refused press: ignore its modifiers until they are let go.
    private var ignoring = false

    mutating func flagsChanged(keycode: Int64, flags: CGEventFlags) -> Outcome {
        let down = HotkeyModifiers(flags)
        if let key = HotkeyKey.allCases.first(where: { $0.keycode == keycode }),
           down.contains(key.modifier), !pressed.contains(key) {
            pressed.append(key)
        }
        guard down.isEmpty else { return .waiting }
        defer {
            pressed = []
            ignoring = false
        }
        guard !ignoring, let first = pressed.first else { return .waiting }
        let modifiers = pressed.reduce(into: HotkeyModifiers()) { $0.insert($1.modifier) }
        return .captured(modifiers.parts.count > 1 ? .modifiers(modifiers) : .modifier(first))
    }

    mutating func keyDown(keycode: Int64, flags: CGEventFlags) -> Outcome {
        var modifiers = HotkeyModifiers(flags)
        if KeyName.impliesFn.contains(keycode) { modifiers.remove(.fn) }
        if keycode == 53, modifiers.isEmpty { return .cancelled }
        ignoring = !pressed.isEmpty
        let shortcut = KeyShortcut(keycode: keycode, modifiers: modifiers)
        if let problem = shortcut.problem { return .refused(problem) }
        return .captured(.shortcut(shortcut))
    }
}
