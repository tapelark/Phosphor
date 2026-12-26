import SwiftUI

/// Steps from top to bottom, on a stem. The firefly sits on the current one and flies to
/// the next.
struct PerchSteps: View {
    struct Step: Identifiable {
        let id: Int
        /// Ignored for the current step: the firefly is the mark there.
        var mark: LampView.Mark
        var title: String
        /// Nil while its price is still being loaded.
        var text: AttributedString?
        /// A note of its own below the step, clear of the firefly.
        var note: AttributedString?
    }

    let steps: [Step]
    let current: Int
    /// VoiceOver says "Now" at the current step.
    var saysNow = true
    var pose = FireflyPose.on
    var light = Color.ring1
    var size = Size.regular

    /// Everything that grows with the window.
    struct Size {
        var radius: CGFloat = 50
        var stem: CGFloat = 64
        var lamp: CGFloat = 17
        var rowHeight: CGFloat = 116
        var gap: CGFloat = Space.l
        /// How far the current step's text stays clear of the firefly.
        var indent: CGFloat = 84
        var isLarge = false

        static let regular = Size()
        /// For a phone that is 667 pt tall.
        static let small = Size(radius: 42, stem: 54, lamp: 15, rowHeight: 96, gap: 20, indent: 66)
        static let large = Size(radius: 72, stem: 90, lamp: 23, rowHeight: 164, gap: 34, indent: 122, isLarge: true)
    }

    private let motion = Motion()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(steps: [Step], current: Int, saysNow: Bool = true, pose: FireflyPose = .on, light: Color = .ring1, size: Size = .regular) {
        self.steps = steps
        self.current = current
        self.saysNow = saysNow
        self.pose = pose
        self.light = light
        self.size = size
    }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // No stem: the text needs the width.
            VStack(alignment: .leading, spacing: Space.xl) {
                ForEach(steps) { step in
                    VStack(alignment: .leading, spacing: Space.s) {
                        LampView(step.id == current ? .lit : step.mark, radius: 24)
                            .padding(Space.xxs)
                            .background(.perch, in: .circle.inset(by: -6))
                            .padding(6)
                        words(step)
                        note(step)
                    }
                }
            }
        } else {
            stem
        }
    }

    private var stem: some View {
        PerchList(width: size.stem) {
            ForEach(steps) { step in
                let isCurrent = step.id == current
                PerchRow(spacing: size.gap) {
                    LampView(step.mark, radius: size.lamp)
                        .opacity(isCurrent ? 0 : 1)
                        .anchorPreference(key: CurrentStepKey.self, value: .center) { isCurrent ? $0 : nil }
                } content: {
                    words(step)
                        .padding(.leading, isCurrent ? size.indent : 0)
                }
                .frame(minHeight: size.rowHeight)
                if step.note != nil {
                    PerchRow(spacing: size.gap) { Color.clear.frame(height: 1) } content: { note(step) }
                        // Clear of the light around the firefly.
                        .padding(.top, 1.6 * size.radius - size.rowHeight / 2 + Space.s)
                        .padding(.bottom, Space.xxs)
                }
                if step.id != steps.last?.id {
                    Spacer(minLength: 0).frame(maxHeight: step.note == nil ? size.rowHeight * 0.21 : Space.m)
                }
            }
        }
        .backgroundPreferenceValue(CurrentStepKey.self) { anchor in
            atFirefly(anchor) {
                Circle().fill(light).frame(width: 3.2 * size.radius, height: 3.2 * size.radius)
            }
        }
        .overlayPreferenceValue(CurrentStepKey.self) { anchor in
            atFirefly(anchor) { FireflyView(pose: pose, radius: size.radius) }
        }
        // The light reaches above the stem from the first step.
        .padding(.top, current == steps.first?.id ? 0.45 * size.radius : 0)
        .animation(motion.animation(.comesOn), value: current)
    }

    private func atFirefly(_ anchor: Anchor<CGPoint>?, @ViewBuilder content: @escaping () -> some View) -> some View {
        GeometryReader { geometry in
            if let anchor {
                let centre = geometry[anchor]
                content().position(x: centre.x + 0.6 * size.radius, y: centre.y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func words(_ step: Step) -> some View {
        VStack(alignment: .leading, spacing: size.isLarge ? 10 : 7) {
            BigText(verbatim: step.title, size.isLarge ? .lead : .name)
                .foregroundStyle(.text)
            Text(step.text ?? "7 days free, then $00.00 a year or $0.00 a month.")
                .font(size.isLarge ? .title3 : .callout)
                .foregroundStyle(step.id == current ? .text : .text2)
                .redacted(reason: step.text == nil ? .placeholder : [])
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityValue(value(of: step))
    }

    private func value(of step: Step) -> String {
        if step.id == current { return saysNow ? "Now" : "" }
        return step.mark == .done ? "Done" : ""
    }

    @ViewBuilder
    private func note(_ step: Step) -> some View {
        if let note = step.note {
            Text(note)
                .font(size.isLarge ? .title3 : .callout)
                .foregroundStyle(.text)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, Space.s)
                .overlay(alignment: .leading) { Rectangle().fill(.accent).frame(width: 3) }
        }
    }
}

private struct CurrentStepKey: PreferenceKey {
    static let defaultValue: Anchor<CGPoint>? = nil
    static func reduce(value: inout Anchor<CGPoint>?, nextValue: () -> Anchor<CGPoint>?) { value = value ?? nextValue() }
}
