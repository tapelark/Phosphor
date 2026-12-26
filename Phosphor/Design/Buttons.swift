import SwiftUI

/// The main button: one per screen.
struct MainButtonStyle: ButtonStyle {
    /// Yellow in light and dark, for a raspberry ground.
    var isOnRaspberry = false

    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(
            configuration: configuration,
            foreground: isOnRaspberry ? .ink : .buttonText,
            background: isOnRaspberry ? .lamp : .button,
            line: nil
        )
    }
}

/// The quiet button: Pause, Longer, Check another site. Lets the ground through.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration, foreground: .text, background: .button2, line: .button2Line)
    }
}

/// A button that reads as a link: Not now, Allow a site.
struct LinkButtonStyle: ButtonStyle {
    var color: Color = .accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(color)
            .opacity(configuration.isPressed ? 0.6 : 1)
            // The text is small; what can be tapped is not.
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .hoverEffect(.highlight)
    }
}

extension ButtonStyle where Self == MainButtonStyle {
    static var phosphorMain: Self { Self() }
    static var phosphorMainOnRaspberry: Self { Self(isOnRaspberry: true) }
}

extension ButtonStyle where Self == QuietButtonStyle {
    static var phosphorQuiet: Self { Self() }
}

extension ButtonStyle where Self == LinkButtonStyle {
    static var phosphorLink: Self { Self() }
}

private struct ButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let foreground: Color
    let background: Color
    let line: Color?

    private let motion = Motion()
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.statusSizes) private var sizes

    init(configuration: ButtonStyleConfiguration, foreground: Color, background: Color, line: Color?) {
        self.configuration = configuration
        self.foreground = foreground
        self.background = background
        self.line = line
    }

    var body: some View {
        configuration.label
            .font(sizes.isLarge ? .title3.weight(.semibold) : .headline)
            // Buttons stay pinned while the text above them scrolls, and must leave it room.
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, Space.m)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: sizes.isLarge ? 62 : ControlHeight.button)
            .background(background, in: .capsule)
            .overlay {
                if let line {
                    Capsule().strokeBorder(line, lineWidth: contrast == .increased ? 2 : 1)
                }
            }
            .contentShape(.capsule)
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.45)
            .scaleEffect(configuration.isPressed && !motion.isReduced ? 0.98 : 1)
            .animation(motion.animation(.press), value: configuration.isPressed)
            .hoverEffect(.lift)
    }
}

/// The round glass-like button in a corner: close, back, settings.
struct RoundButtonStyle: ButtonStyle {
    var background: Color = .button2
    var size: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .foregroundStyle(.text)
            .frame(width: size, height: size)
            .background(background, in: .circle)
            .overlay { Circle().strokeBorder(.button2Line, lineWidth: 1) }
            .contentShape(.circle)
            .opacity(configuration.isPressed ? 0.7 : 1)
            .hoverEffect(.lift)
    }
}

extension ButtonStyle where Self == RoundButtonStyle {
    static var phosphorRound: Self { Self() }
}

// MARK: - Pinned buttons

extension View {
    /// For buttons that stay in place under something that scrolls.
    func pinned(on ground: Color) -> some View { modifier(Pinned(ground: ground)) }
}

private struct Pinned: ViewModifier {
    let ground: Color
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content
            // What scrolls behind a see-through button must not show in its label.
            .background(ground)
            .background(alignment: .top) {
                // Large text fades out above the button instead of being cut in half. Smaller
                // text fits, and the fade would lie over its last line.
                if dynamicTypeSize.isAccessibilitySize {
                    LinearGradient(colors: [ground.opacity(0), ground], startPoint: .top, endPoint: .bottom)
                        .frame(height: Space.l)
                        .offset(y: -Space.l)
                        .allowsHitTesting(false)
                }
            }
    }
}
