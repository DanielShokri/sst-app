import AppKit
import Foundation

/// Flags for one foreground run of the dictation loop. Never persisted.
public struct DaemonOptions {
    public var skipDoctor: Bool
    public var debugHotkey: Bool
    public var dumpWav: Bool
    public var noOverlay: Bool
    /// How transcripts are inserted. Paste unless `--inject-mode` says otherwise.
    public var injectMode: InjectMode
    /// How the microphone is run (#52). The standard mode unless `--capture` says otherwise.
    public var captureMode: CaptureMode
    /// The push-to-talk key for this run only (#42). Nil uses the saved setting.
    public var hotkey: Hotkey?

    public init(
        skipDoctor: Bool,
        debugHotkey: Bool,
        dumpWav: Bool,
        noOverlay: Bool,
        injectMode: InjectMode = .paste,
        captureMode: CaptureMode = .standard,
        hotkey: Hotkey? = nil
    ) {
        self.skipDoctor = skipDoctor
        self.debugHotkey = debugHotkey
        self.dumpWav = dumpWav
        self.noOverlay = noOverlay
        self.injectMode = injectMode
        self.captureMode = captureMode
        self.hotkey = hotkey
    }
}

/// The dictation daemon (`daber`, `daber run`): startup checks, then the
/// AppKit run loop with the model loading behind the menu-bar icon. Does not
/// return once running.
public enum Daemon {
    /// Throws `StartupFailure` if the daemon cannot start.
    public static func run(_ options: DaemonOptions) throws {
        // ArgumentParser calls run() on the main thread.
        let settings = MainActor.assumeIsolated { SettingsStore() }
        try Startup.check(hotkey: options.hotkey, skipDoctor: options.skipDoctor)

        // Startup has already exited on denied access. If the system has never
        // asked, ask now, without waiting, so the prompt is answered while the
        // model loads rather than on the first press. Daber.app asks from
        // the onboarding window's Allow instead, never unannounced (#51).
        if !AppLaunch.isApp {
            MicrophoneAccess.requestIfUndetermined()
        }

        try MainActor.assumeIsolated {
            try runLoop(settings: settings, options: options)
        }
    }

    /// Wires the hotkey, capture and UI to a `DictationController` and runs
    /// the AppKit loop. Returns only if the app terminates.
    @MainActor
    private static func runLoop(settings: SettingsStore, options: DaemonOptions) throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)

        let monitor = HotkeyMonitor(key: options.hotkey ?? settings.current.hotkey.key, mode: settings.current.hotkey.mode, debug: options.debugHotkey)
        let capture = AudioCapture(mode: options.captureMode)
        let overlay: RecordingOverlay? = options.noOverlay ? nil : RecordingOverlay()
        if let overlay {
            capture.onLevel = { level in overlay.pushLevel(level) }
        }
        // Before the menu, which shows "Check for Updates…" only when running.
        if AppLaunch.isApp { Updater.start() }
        let menuBar = MenuBarController(modelID: TranscriptionModel.tinyASR.id)
        let history = HistoryStore()
        let historyWindow = HistoryWindow(history: history, settings: settings)
        menuBar.onOpenHistory = { historyWindow.show() }
        let settingsWindow = SettingsWindow(store: settings, showHistory: { historyWindow.show() })
        menuBar.onOpenSettings = { settingsWindow.show() }
        menuBar.setHotkey(monitor.key, mode: monitor.mode)
        // Daber.app sets up the hotkey, languages and permissions, and
        // explains each permission before macOS asks (#51).
        OnboardingWindow.startIfNeeded(store: settings, menuBar: menuBar)
        let transcriber = TinyASRTranscriber()

        // The dictionary (#33): converted once from dictionary.json, created
        // on first run, reloaded when it changes.
        let dictionary = DictionaryStore()
        switch DictionaryMigration.run() {
        case .converted(let examples):
            // The text file has no place for example sentences; they move to
            // settings.json, unless settings already has its own.
            if !examples.isEmpty {
                if settings.current.dictionary.examples.isEmpty {
                    settings.update { $0.dictionary.examples = examples }
                } else {
                    Log.info("dictionary: settings.json already has example sentences; kept those")
                }
            }
        case .nothingToDo:
            dictionary.createIfMissing()
        case .failed:
            // Leave the path empty so the next launch tries again.
            break
        }
        // Read at each release, so a Language change applies at the next press (#43).
        let dictionaryContext = {
            DictionaryContext(
                store: dictionary,
                language: SpokenLanguage.usable(settings.current.language.code),
                examples: settings.current.dictionary.examples
            ).context()
        }

        // Overlay first, then menu bar: the order the UI updated in before.
        var observers: [DictationObserver] = []
        if let overlay { observers.append(overlay) }
        observers.append(menuBar)
        observers.append(LatencyLog())
        let cleanup = CleanupProcessor(mode: { settings.current.cleanup.mode })
        observers.append(CleanupWarmUp(cleanup))
        let controller = DictationController(
            capture: capture,
            transcriber: transcriber,
            processors: [cleanup, DictionaryProcessor(store: dictionary)],
            observers: observers,
            dumpWav: options.dumpWav,
            delivery: TextDelivery(
                mode: options.injectMode,
                copies: { settings.current.delivery.copyToClipboard },
                onDelivered: { text in
                    if settings.current.history.enabled { history.add(text) }
                }
            ),
            context: dictionaryContext
        )

        Updater.isBusy = { controller.state != .idle }

        // Each setting applies itself here when it changes, from the window
        // or a hand edit of settings.json (#41). CLI flags only set the
        // starting values of a foreground run.
        settings.observe { old, new in
            if old.hotkey != new.hotkey {
                if let key = options.hotkey, old.hotkey.key != new.hotkey.key {
                    Log.info("hotkey: \(new.hotkey.key.name) saved; --hotkey \(key.name) stays in effect for this run")
                }
                monitor.set(key: options.hotkey ?? new.hotkey.key, mode: new.hotkey.mode)
                menuBar.setHotkey(monitor.key, mode: monitor.mode)
                Log.info("hotkey: \(monitor.key.name); \(monitor.mode.verb) \(monitor.key.shortName) to dictate")
            }
            if old.language != new.language {
                // Read per dictation by dictionaryContext.
                Log.info("language: \(new.language.code ?? "automatic"); applies at next press")
            }
        }
        settings.startWatching()

        // Recording a new hotkey must not dictate with the old one.
        HotkeyRecorder.onPause = { monitor.setPaused($0) }
        // HotkeyMonitor reports health on the main thread.
        monitor.onHealthChange = { health in
            MainActor.assumeIsolated { menuBar.setHotkeyHealth(health) }
        }
        // Load the model behind the menu-bar icon, so a first launch that
        // downloads it shows "loading model…" instead of nothing. The hotkey
        // starts only once the model is ready, so a press never reaches an
        // unloaded transcriber. A failed load (offline first run) retries
        // with backoff rather than exiting: the login item does not relaunch.
        menuBar.setHotkeyHealth(.modelLoading)
        Task { @MainActor in
            var retryDelay: UInt64 = 30
            while true {
                do {
                    try await transcriber.warmUp()
                    break
                } catch {
                    Log.error("\(StartupFailure.warmupFailed(error).message); retrying in \(retryDelay)s")
                    menuBar.setHotkeyHealth(.modelFailed)
                    try? await Task.sleep(nanoseconds: retryDelay * 1_000_000_000)
                    retryDelay = min(retryDelay * 2, 600)
                    menuBar.setHotkeyHealth(.modelLoading)
                }
            }
            do {
                try startHotkey(monitor, menuBar: menuBar) { event in
                    controller.handle(event)
                }
            } catch {
                Log.error((error as? StartupFailure)?.message ?? "\(error)")
                menuBar.setHotkeyHealth(.tapDisabled)
            }
        }

        let sigint = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        sigint.setEventHandler {
            Log.info("\nshutting down")
            monitor.stop()
            NSApp.terminate(nil)
        }
        sigint.resume()
        signal(SIGINT, SIG_IGN)

        Log.info("model: \(TranscriptionModel.tinyASR.id) · inject: \(options.injectMode.rawValue) · ^C to quit")
        app.run()
    }

    /// Starts the hotkey tap, or, without an Accessibility grant, asks for one
    /// and waits. The grant belongs to this binary, not the terminal that ran
    /// `daber setup`, so the launch-at-login daemon has to ask for itself.
    /// It asks once per launch and keeps running: exiting would make launchd
    /// relaunch it and re-fire the prompt. Polling picks up the grant, so no
    /// restart is needed.
    @MainActor
    private static func startHotkey(
        _ monitor: HotkeyMonitor,
        menuBar: MenuBarController,
        onEvent: @escaping @MainActor (HotkeyMonitor.Event) -> Void
    ) throws {
        func start() throws {
            do {
                // HotkeyMonitor delivers events on the main queue.
                try monitor.start { event in
                    MainActor.assumeIsolated { onEvent(event) }
                }
            } catch {
                throw StartupFailure.hotkeyUnavailable(error)
            }
            menuBar.setHotkeyHealth(monitor.health)
            Log.info("listening; \(monitor.mode.verb) \(monitor.key.shortName) to dictate")
        }

        if AXIsProcessTrusted() {
            try start()
            return
        }

        Log.info("accessibility not granted; waiting (System Settings → Privacy & Security → Accessibility → daber)")
        menuBar.setHotkeyHealth(.accessibilityMissing)
        // Daber.app leaves the prompt to the onboarding window's Allow (#51).
        if !AppLaunch.isApp {
            let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(options)
        }

        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { timer in
            MainActor.assumeIsolated {
                guard AXIsProcessTrusted() else { return }
                timer.invalidate()
                Log.info("accessibility granted")
                do {
                    try start()
                } catch {
                    Log.error(StartupFailure.hotkeyUnavailable(error).message)
                    menuBar.setHotkeyHealth(.tapDisabled)
                }
            }
        }
    }
}
