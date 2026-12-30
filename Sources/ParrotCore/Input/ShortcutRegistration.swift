import Carbon.HIToolbox
import Foundation

/// One system-wide keyboard shortcut, through the Carbon hot key API.
///
/// macOS matches the shortcut itself and tells Parrot only about its own
/// presses and releases, so Parrot still sees nothing else that is typed
/// (ADR-003), and the focused app never gets the key. Main thread only.
final class ShortcutRegistration {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let onEdge: (_ down: Bool) -> Void

    /// Nil when macOS refuses the shortcut.
    init?(_ shortcut: KeyShortcut, onEdge: @escaping (_ down: Bool) -> Void) {
        self.onEdge = onEdge

        var events = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]
        let installed = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, userData in
                guard let event, let userData else { return OSStatus(eventNotHandledErr) }
                let registration = Unmanaged<ShortcutRegistration>.fromOpaque(userData).takeUnretainedValue()
                registration.onEdge(GetEventKind(event) == UInt32(kEventHotKeyPressed))
                return noErr
            },
            events.count, &events, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
        // "PRRT"
        let id = EventHotKeyID(signature: 0x5052_5254, id: 1)
        guard installed == noErr, RegisterEventHotKey(
            UInt32(shortcut.keycode), Self.carbonModifiers(shortcut.modifiers), id,
            GetApplicationEventTarget(), 0, &hotKey
        ) == noErr else {
            // deinit removes the handler.
            return nil
        }
    }

    deinit {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
    }

    static func carbonModifiers(_ modifiers: HotkeyModifiers) -> UInt32 {
        var out = 0
        if modifiers.contains(.control) { out |= controlKey }
        if modifiers.contains(.option) { out |= optionKey }
        if modifiers.contains(.shift) { out |= shiftKey }
        if modifiers.contains(.command) { out |= cmdKey }
        return UInt32(out)
    }
}
