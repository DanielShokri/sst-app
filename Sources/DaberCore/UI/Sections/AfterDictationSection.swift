import SwiftUI

/// What is kept of a dictation: the clipboard and the history.
struct AfterDictationSection: View {
    @ObservedObject var store: SettingsStore
    let showHistory: () -> Void

    var body: some View {
        SettingsGroup("After dictating") {
            SwitchRow(
                "Copy to clipboard",
                note: "The text stays on the clipboard after it is pasted",
                isOn: Binding(
                    get: { store.current.delivery.copyToClipboard },
                    set: { on in store.update { $0.delivery.copyToClipboard = on } }
                )
            )
            SwitchRow(
                "Keep history",
                note: "The last \(HistoryStore.limit) dictations, only on this Mac",
                isOn: Binding(
                    get: { store.current.history.enabled },
                    set: { on in store.update { $0.history.enabled = on } }
                )
            )
            PillRow("History") {
                Button("Show History", action: showHistory)
                    .buttonStyle(.pill)
            }
        }
    }
}

/// A switch, with what it does under its name.
private struct SwitchRow: View {
    let title: String
    let note: String
    @Binding var isOn: Bool

    init(_ title: String, note: String, isOn: Binding<Bool>) {
        self.title = title
        self.note = note
        self._isOn = isOn
    }

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
    }
}
