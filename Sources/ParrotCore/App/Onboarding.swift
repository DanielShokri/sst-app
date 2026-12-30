import Foundation

/// Whether the onboarding window has been through (#51).
///
/// The `settings.json` field for this feature; see `Settings`. Give each new
/// field a default and decode it in `init(from:)` with
/// `decodeIfPresent(…) ?? default`, so older files and `{}` still load.
struct OnboardingSettings: Codable, Equatable {
    /// Set by Get Started or by closing the window. Missing in files from
    /// before v0.2.0, so upgraders see the window once too.
    var completed = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        completed = try c.decodeIfPresent(Bool.self, forKey: .completed) ?? false
    }
}

/// What the onboarding window offers and what Get Started saves. Pure, so it
/// is tested; `OnboardingWindow` is the view.
enum Onboarding {
    /// Whether Parrot.app opens the window at launch: until the user has been
    /// through it once, and after that only while a grant is missing. A
    /// foreground CLI run asks the old way and shows no window.
    static func showsWindow(isApp: Bool, completed: Bool, state: PermissionState) -> Bool {
        isApp && (!completed || !state.allGranted)
    }

    /// The keys offered for a first pick, beside recording any other. The
    /// left-hand keys and Shift are held for shortcuts and capitals, so they
    /// stay in Settings only.
    static let hotkeyChoices: [HotkeyKey] = [.fn, .rightOption, .rightCommand, .rightControl]

    /// `settings` after Get Started with `hotkey` and `language` chosen; a nil
    /// `language` is Automatic.
    static func apply(hotkey: Hotkey, language: String?, to settings: Settings) -> Settings {
        var next = settings
        next.hotkey.key = hotkey
        next.language.code = language
        next.onboarding.completed = true
        return next
    }
}
