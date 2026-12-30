import AppKit
import SwiftUI

// The controls the onboarding and Settings windows share, styled after the
// Ollama app: capsules with a light fill and no border.

/// A capsule with a light fill, with a chevron when it opens a menu.
struct PillLabel: View {
    let title: String
    var chevron = false

    var body: some View {
        HStack(spacing: 6) {
            Text(title).font(.system(size: 13, weight: .medium))
            if chevron {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.primary.opacity(0.08)))
        .contentShape(Capsule())
    }
}

/// A button drawn as a pill: `.buttonStyle(.pill)` with the light fill of a
/// `PillLabel`, or `.buttonStyle(.primaryPill)` filled in the text color, for
/// the one thing to do next.
struct PillButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var isEnabled
    /// `.large` for the window's main button, such as Get Started.
    @Environment(\.controlSize) private var controlSize

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: primary ? .semibold : .medium))
            .foregroundStyle(primary ? Color(nsColor: .windowBackgroundColor) : Color.primary)
            .padding(.horizontal, controlSize == .large ? 22 : 14)
            .padding(.vertical, controlSize == .large ? 9 : 6)
            .background(Capsule().fill(fill(pressed: configuration.isPressed)))
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.35)
    }

    private func fill(pressed: Bool) -> Color {
        primary
            ? Color.primary.opacity(pressed ? 0.8 : 1)
            : Color.primary.opacity(pressed ? 0.14 : 0.08)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var primaryPill: PillButtonStyle { PillButtonStyle(primary: true) }
}

/// A menu whose closed state is a `PillLabel` with a chevron.
struct PillMenu<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Menu(content: content) {
            PillLabel(title: title, chevron: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(isEnabled ? 1 : 0.4)
    }
}

/// A settings row with its control centered beside the label. Not
/// `LabeledContent`, which lines the pill's text up with the label's
/// baseline and so drops the pill below center.
struct PillRow<Control: View>: View {
    let label: String
    @ViewBuilder let control: () -> Control

    init(_ label: String, @ViewBuilder control: @escaping () -> Control) {
        self.label = label
        self.control = control
    }

    var body: some View {
        HStack(alignment: .center) {
            Text(label)
            Spacer()
            control()
        }
    }
}

/// The Parrot bird in the text color: white in dark mode, black in light.
struct BirdBadge: View {
    var size: CGFloat = 64

    private static let bird: NSImage? = {
        guard let image = NSImage(data: Data(MenuBarController.birdSVG.utf8)) else { return nil }
        image.isTemplate = true
        return image
    }()

    var body: some View {
        if let bird = Self.bird {
            Image(nsImage: bird)
                .renderingMode(.template)
                .resizable()
                .scaledToFit()
                .frame(width: size, height: size)
                .foregroundStyle(.primary)
        }
    }
}

/// The spoken language: Automatic, Hebrew or English. A saved code the model
/// doesn't know shows as Automatic, which is how it is treated.
struct LanguageMenu: View {
    /// Nil for Automatic.
    @Binding var code: String?

    var body: some View {
        PillMenu(title: name(SpokenLanguage.usable(code))) {
            choice(nil)
            Divider()
            ForEach(SpokenLanguage.supported, id: \.self) { choice($0) }
        }
    }

    private func name(_ code: String?) -> String {
        code.map { SpokenLanguage.displayName($0) } ?? "Automatic"
    }

    private func choice(_ value: String?) -> some View {
        Toggle(name(value), isOn: Binding(
            get: { SpokenLanguage.usable(code) == value },
            set: { if $0 { code = value } }
        ))
    }
}
