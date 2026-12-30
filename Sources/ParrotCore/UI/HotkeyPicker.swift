import AppKit
import SwiftUI

/// The hotkey pill of the Settings and onboarding windows: a menu of single
/// keys, and Record Shortcut… for any other key or combination.
struct HotkeyPicker: View {
    @Binding var hotkey: Hotkey
    let choices: [HotkeyKey]
    var alignment: HorizontalAlignment = .trailing
    @StateObject private var recorder = HotkeyRecorder()

    var body: some View {
        VStack(alignment: alignment, spacing: 4) {
            if recorder.isRecording {
                Button("Press a key or combination…") { recorder.stop() }
                    .buttonStyle(.pill)
                Text(recorder.problem ?? "Esc to cancel")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                PillMenu(title: hotkey.displayName) {
                    ForEach(choices, id: \.self) { key in
                        Toggle(key.displayName, isOn: Binding(
                            get: { hotkey == .modifier(key) },
                            set: { if $0 { hotkey = .modifier(key) } }
                        ))
                    }
                    Divider()
                    Button("Record Shortcut…") { recorder.start { hotkey = $0 } }
                }
            }
        }
        // Another window, or the window closing, ends the recording.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            recorder.stop()
        }
        .onDisappear { recorder.stop() }
    }
}

/// Listens for one key or combination while the user records a hotkey. Sees
/// only what is pressed in Parrot's own window, and only while recording.
@MainActor
final class HotkeyRecorder: ObservableObject {
    /// Set by the daemon: stops the current hotkey from dictating while it, or
    /// another, is being recorded.
    static var onPause: ((Bool) -> Void)?

    @Published private(set) var isRecording = false
    /// Why the last press can't be used.
    @Published private(set) var problem: String?

    private var capture = HotkeyCapture()
    private var monitor: Any?
    private var completion: ((Hotkey) -> Void)?

    func start(_ completion: @escaping (Hotkey) -> Void) {
        guard !isRecording else { return }
        capture = HotkeyCapture()
        problem = nil
        self.completion = completion
        isRecording = true
        Self.onPause?(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
            return nil
        }
    }

    func stop() {
        guard isRecording else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        completion = nil
        isRecording = false
        // The keys just recorded are still down; don't let their repeats
        // start a dictation.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            MainActor.assumeIsolated {
                if self?.isRecording != true { Self.onPause?(false) }
            }
        }
    }

    private func handle(_ event: NSEvent) {
        let keycode = Int64(event.keyCode)
        let flags = CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
        let outcome = event.type == .keyDown
            ? capture.keyDown(keycode: keycode, flags: flags)
            : capture.flagsChanged(keycode: keycode, flags: flags)
        switch outcome {
        case .waiting:
            break
        case .refused(let why):
            problem = why
        case .cancelled:
            stop()
        case .captured(let hotkey):
            let completion = self.completion
            stop()
            completion?(hotkey)
        }
    }
}
