import AppKit
import SwiftUI

/// The onboarding window (#51): one page with the hotkey, the language, and
/// both permissions, each with its own Allow button, so
/// macOS never asks before the window has said why. Parrot.app opens it at
/// launch until the user has been through it once (Get Started or closing
/// it), and afterwards while a grant is missing. "Grant Permissions…" in the
/// menu bar reopens it while one is. One instance, reused.
@MainActor
enum OnboardingWindow {
    /// How often the grants are re-read. Accessibility has no change
    /// notification, so this polls, like `Daemon.startHotkey`.
    private static let pollInterval: TimeInterval = 1

    private static var store: SettingsStore?
    private static var menuBar: MenuBarController?
    private static var window: NSWindow?
    private static var model: OnboardingModel?
    private static var poll: Timer?
    private static let delegate = Delegate()

    /// Opens the window if this is Parrot.app and `Onboarding.showsWindow`
    /// says so, and keeps "Grant Permissions…" shown while a grant is
    /// missing. Does nothing in a foreground CLI run.
    static func startIfNeeded(store: SettingsStore, menuBar: MenuBarController) {
        guard AppLaunch.isApp else { return }
        self.store = store
        self.menuBar = menuBar
        menuBar.onGrantPermissions = { show() }
        refresh()
        guard Onboarding.showsWindow(
            isApp: true,
            completed: store.current.onboarding.completed,
            state: PermissionState.current
        ) else { return }
        Log.info("showing the onboarding window")
        // Once the run loop is up, so activation brings the window forward.
        DispatchQueue.main.async { show() }
    }

    static func show() {
        guard let store else { return }
        let window = self.window ?? makeWindow(store: store)
        self.window = window
        startPolling()
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // An accessory app's activation can be refused (a login-item launch
        // while the user works elsewhere); the window still comes forward.
        window.orderFrontRegardless()
    }

    private static func makeWindow(store: SettingsStore) -> NSWindow {
        let model = OnboardingModel(settings: store.current)
        model.onGetStarted = { [weak store] in
            guard let store else { return }
            store.write(Onboarding.apply(
                hotkey: model.hotkey,
                language: model.language,
                to: store.current
            ))
            Log.info("onboarding done: hotkey \(model.hotkey.name); language \(model.language ?? "automatic")")
            self.window?.close()
        }
        self.model = model
        let hosting = NSHostingView(rootView: OnboardingView(model: model))
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered, defer: false
        )
        window.contentView = hosting
        window.title = "Welcome to Parrot"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = delegate
        window.center()
        return window
    }

    /// Polls while the window is open or a grant is missing, so the
    /// checkmarks and the menu item follow System Settings.
    private static func startPolling() {
        guard poll == nil else { return }
        poll = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { _ in
            MainActor.assumeIsolated { refresh() }
        }
    }

    private static func refresh() {
        let state = PermissionState.current
        model?.update(state)
        menuBar?.grantPermissionsItem.isHidden = state.allGranted
        if state.allGranted && window == nil {
            poll?.invalidate()
            poll = nil
        } else {
            startPolling()
        }
    }

    /// Closing the window by hand counts as done, like Get Started, without
    /// saving the hotkey and language shown. Quitting Parrot with the window
    /// open, or a relaunch after an update, does not.
    fileprivate static func closedByUser() {
        if let store, !store.current.onboarding.completed {
            store.update { $0.onboarding.completed = true }
        }
    }

    fileprivate static func closed() {
        window = nil
        model = nil
        refresh()
    }

    private final class Delegate: NSObject, NSWindowDelegate {
        /// Asked only for the close button and ⌘W, not for `close()` from
        /// Get Started or for quitting.
        func windowShouldClose(_ sender: NSWindow) -> Bool {
            MainActor.assumeIsolated { OnboardingWindow.closedByUser() }
            return true
        }

        func windowWillClose(_ notification: Notification) {
            MainActor.assumeIsolated { OnboardingWindow.closed() }
        }
    }
}

/// The choices on the page, the grants, and the Allow and Get Started actions.
@MainActor
final class OnboardingModel: ObservableObject {
    @Published private(set) var state = PermissionState.current
    @Published var hotkey: Hotkey
    let mode: HotkeyMode
    /// Nil for Automatic.
    @Published var language: String?

    var onGetStarted: (() -> Void)?

    init(settings: Settings) {
        hotkey = settings.hotkey.key
        mode = settings.hotkey.mode
        language = SpokenLanguage.usable(settings.language.code)
    }

    var canGetStarted: Bool { state.allGranted }

    func update(_ now: PermissionState) {
        if now != state { state = now }
    }

    /// Runs `kind`'s steps, waiting for the microphone prompt's answer before
    /// re-reading the grants.
    func allow(_ kind: Permissions.Kind) {
        let steps = Permissions.allowSteps(for: kind, in: state)
        if steps == [.requestMicrophone] {
            MicrophoneAccess.requestIfUndetermined { [weak self] in
                MainActor.assumeIsolated { self?.update(PermissionState.current) }
            }
            return
        }
        steps.forEach(Permissions.perform)
    }

    func getStarted() { onGetStarted?() }
}

/// The page: the bird in a circle, the name, the hotkey and language as
/// pills (`Pill.swift`), the two permissions, and Get Started.
struct OnboardingView: View {
    @ObservedObject var model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            BirdBadge()
            Text("Parrot")
                .font(.system(size: 24, weight: .semibold))
                .padding(.top, 16)
            Text(model.mode == .tap ? "Tap a key, speak, and tap it again." : "Hold a key, speak, and let go.")
                .foregroundStyle(.secondary)
                .padding(.top, 4)

            Grid(alignment: .leading, horizontalSpacing: 20, verticalSpacing: 12) {
                GridRow {
                    label("Hotkey")
                    HotkeyPicker(hotkey: $model.hotkey, choices: Onboarding.hotkeyChoices, alignment: .leading)
                }
                GridRow {
                    label("Language")
                    LanguageMenu(code: $model.language)
                }
                GridRow {
                    label("Microphone")
                    permission(.microphone, granted: model.state.microphone == .granted,
                               action: model.state.microphone == .denied ? "Open Settings" : "Allow")
                }
                .padding(.top, 8)
                GridRow {
                    label("Accessibility")
                    permission(.accessibility, granted: model.state.accessibility, action: "Allow")
                }
            }
            .fixedSize()
            .padding(.top, 32)

            Button("Get Started") { model.getStarted() }
                .buttonStyle(PillButtonStyle(primary: true))
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canGetStarted)
                .padding(.top, 32)

            Label("Audio and text never leave your Mac.", systemImage: "lock.fill")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.top, 14)
        }
        .padding(.horizontal, 40)
        .padding(.top, 44)
        .padding(.bottom, 28)
        .frame(width: 420)
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary)
    }

    @ViewBuilder
    private func permission(_ kind: Permissions.Kind, granted: Bool, action: String) -> some View {
        if granted {
            Label("Allowed", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.secondary)
                .symbolRenderingMode(.multicolor)
                .padding(.vertical, 6)
        } else {
            Button(action) { model.allow(kind) }
                // Filled, so the missing grants read as what to do next.
                .buttonStyle(.primaryPill)
        }
    }
}
