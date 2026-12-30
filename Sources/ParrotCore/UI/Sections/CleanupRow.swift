import SwiftUI

/// How much each dictation is tidied, with what the choice does under it.
struct CleanupRow: View {
    @ObservedObject var store: SettingsStore

    private var mode: CleanupSettings.Mode { store.current.cleanup.mode }

    private static func name(_ mode: CleanupSettings.Mode) -> String {
        switch mode {
        case .off: return "Off"
        case .basic: return "Basic"
        case .full: return "Full"
        }
    }

    private var note: String {
        switch mode {
        case .off: return "Text is inserted as it was heard"
        case .basic: return "Removes um, uh and repeated words"
        case .full: return AppleRewriter.status.note
        }
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Cleanup")
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            PillMenu(title: Self.name(mode)) {
                ForEach(CleanupSettings.Mode.allCases, id: \.self) { choice in
                    Toggle(Self.name(choice), isOn: Binding(
                        get: { mode == choice },
                        set: { on in if on { store.update { $0.cleanup.mode = choice } } }
                    ))
                }
            }
        }
    }
}
