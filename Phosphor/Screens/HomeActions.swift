import PhosphorShared
import SwiftUI

/// The three lengths with the time each one ends.
struct PauseMenu<MenuLabel: View>: View {
    let title: String
    @ViewBuilder let label: MenuLabel
    @Environment(AppModel.self) private var model

    var body: some View {
        Menu {
            Section(title) {
                ForEach(PauseLength.allCases.filter { model.state.offers($0, from: model.now) }) { length in
                    Button {
                        model.pause(for: length)
                    } label: {
                        // As one text: the system draws a second one too faint to read on
                        // glass over these grounds.
                        Text(verbatim: "\(length.title), \(length.untilText(from: model.now))")
                    }
                }
            }
        } label: {
            label
        }
        .menuOrder(.fixed)
        .buttonStyle(.phosphorQuiet)
    }
}

/// "Undo", with a ring that runs out with the time there is for it.
struct UndoLabel: View {
    let title: String
    let pause: PendingPause?

    private let motion = Motion()
    @State private var left: CGFloat = 0.7
    @ScaledMetric(relativeTo: .headline) private var side = 17.0

    init(title: String, pause: PendingPause?) {
        self.title = title
        self.pause = pause
    }

    var body: some View {
        HStack(spacing: Space.s) {
            ZStack {
                Circle().stroke(.buttonText.opacity(0.28), lineWidth: 3)
                Circle()
                    .trim(from: 0, to: left)
                    .stroke(.buttonText, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: side, height: side)
            .accessibilityHidden(true)
            Text(title)
        }
        .task(id: pause) { await runOut() }
    }

    private func runOut() async {
        guard pause != nil, !ScreenshotMode.isStill else { return }
        left = 1
        let whole = PendingPause.undoTime
        if motion.allowsIdleMotion {
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(.linear(duration: whole / .seconds(1))) { left = 0 }
        } else {
            // It has to show the time, but it need not glide.
            for step in 1...4 {
                try? await Task.sleep(for: whole / 4)
                guard !Task.isCancelled else { return }
                left = 1 - CGFloat(step) / 4
            }
        }
    }
}

/// In place of the button while a finger holds the firefly.
struct SlideHint: View {
    let selected: PauseLength?
    let now: Date

    @Environment(\.statusSizes) private var sizes

    init(selected: PauseLength?, now: Date) {
        self.selected = selected
        self.now = now
    }

    var body: some View {
        Group {
            if sizes.isShort, let selected {
                Text(verbatim: selected.slideSentence(from: now))
                    .fontWeight(.medium)
                    .foregroundStyle(.text)
            } else {
                lengths
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, minHeight: ControlHeight.button)
        .accessibilityHidden(true)
    }

    private var lengths: some View {
        HStack(spacing: Space.xs) {
            ForEach(PauseLength.allCases) { length in
                if length != .fifteenMinutes { Text(verbatim: "\u{00B7}") }
                Text(length.title)
                    .fontWeight(.bold)
                    .hidden()
                    // Bold is wider: the row must not shift when the choice moves on.
                    .overlay {
                        Text(length.title)
                            .fontWeight(length == selected ? .bold : .medium)
                            .fixedSize()
                    }
                    .foregroundStyle(length == selected ? .text : .text2)
            }
        }
    }
}

/// In place of the button while starting: there is nothing to press.
struct StartingNote: View {
    let soFar: String?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s))
            : AnyLayout(HStackLayout(spacing: Space.s))
        layout {
            ProgressView()
                .tint(.text2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Sites load as usual until it\u{2019}s ready.")
                    .foregroundStyle(.text)
                if let soFar {
                    Text(verbatim: soFar)
                        .foregroundStyle(.text2)
                        .contentTransition(.numericText())
                        .animation(.default, value: soFar)
                }
            }
            .font(.subheadline)
        }
        .padding(.leading, dynamicTypeSize.isAccessibilitySize ? 0 : Space.xs)
        .frame(maxWidth: .infinity, minHeight: ControlHeight.button, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
