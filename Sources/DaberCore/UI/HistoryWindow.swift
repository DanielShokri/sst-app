import AppKit
import SwiftUI

/// The dictation history, opened from the menu bar's History… One instance,
/// like `SettingsWindow`.
@MainActor
final class HistoryWindow {
    private let history: HistoryStore
    private let settings: SettingsStore
    private var window: NSWindow?

    init(history: HistoryStore, settings: SettingsStore) {
        self.history = history
        self.settings = settings
    }

    func show() {
        let window = self.window ?? make()
        self.window = window
        // An accessory app is never active on its own (see SettingsWindow).
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func make() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Daber History"
        window.contentView = NSHostingView(rootView: HistoryView(history: history, settings: settings))
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}

struct HistoryView: View {
    @ObservedObject var history: HistoryStore
    @ObservedObject var settings: SettingsStore
    @State private var copied: UUID?
    @State private var confirmsClear = false

    private var isOn: Bool { settings.current.history.enabled }

    var body: some View {
        VStack(spacing: 0) {
            if history.entries.isEmpty {
                Text(isOn ? "Your dictations will appear here." : "History is off. Turn it on in Settings.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(history.entries) { entry in
                            row(entry)
                            Divider()
                        }
                    }
                    .padding(.horizontal, 24)
                }
                Divider()
                HStack {
                    Text(isOn ? "The last \(HistoryStore.limit) dictations, only on this Mac" : "History is off; nothing new is added")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Clear All") { confirmsClear = true }
                        .buttonStyle(.pill)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
            }
        }
        .frame(minWidth: 380, minHeight: 320)
        .confirmationDialog("Delete all dictations from the history?", isPresented: $confirmsClear) {
            Button("Delete All", role: .destructive) { history.clear() }
        }
        // As in SettingsView: ⌘W and Escape close the window.
        .background {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w", modifiers: .command)
                .opacity(0)
                .accessibilityHidden(true)
        }
        .onExitCommand { NSApp.keyWindow?.performClose(nil) }
    }

    private func row(_ entry: HistoryStore.Entry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            // Hebrew reads from the right edge.
            Text(entry.text)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .environment(\.layoutDirection, SpokenLanguage.isRightToLeft(entry.text) ? .rightToLeft : .leftToRight)
            HStack {
                Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Delete") { history.delete(entry) }
                    .buttonStyle(.plain)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(copied == entry.id ? "Copied" : "Copy") { copy(entry) }
                    .buttonStyle(.pill)
            }
        }
        .padding(.vertical, 14)
    }

    private func copy(_ entry: HistoryStore.Entry) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(entry.text, forType: .string)
        copied = entry.id
        Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            if copied == entry.id { copied = nil }
        }
    }
}
