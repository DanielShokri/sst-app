import SwiftUI

/// The hotkey (#42), a row in the General section.
struct HotkeyRow: View {
    @ObservedObject var store: SettingsStore

    var body: some View {
        PillRow("Hotkey") {
            HotkeyPicker(
                hotkey: Binding(
                    get: { store.current.hotkey.key },
                    set: { key in store.update { $0.hotkey.key = key } }
                ),
                choices: HotkeyKey.allCases
            )
        }
    }
}

/// Whether the hotkey is tapped or held.
struct HotkeyModeRow: View {
    @ObservedObject var store: SettingsStore

    private static func name(_ mode: HotkeyMode) -> String {
        switch mode {
        case .tap: return "Tap to start, tap to stop"
        case .hold: return "Hold while speaking"
        }
    }

    var body: some View {
        PillRow("Recording") {
            PillMenu(title: Self.name(store.current.hotkey.mode)) {
                ForEach(HotkeyMode.allCases, id: \.self) { mode in
                    Toggle(Self.name(mode), isOn: Binding(
                        get: { store.current.hotkey.mode == mode },
                        set: { on in if on { store.update { $0.hotkey.mode = mode } } }
                    ))
                }
            }
        }
    }
}
