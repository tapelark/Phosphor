import PhosphorShared
import SwiftUI

/// "Am I protected?", in two words and a letter. A tab on iPhone, the left pane on iPad.
struct HomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase

    private let motion = Motion()
    /// Where the firefly is on the stem while a finger holds it.
    @State private var slide = HomeScreen.demoSlide
    /// The same for the small dip that goes with the tip.
    @State private var dip: CGFloat?
    /// The light goes on when the app opens.
    @State private var isLit = ScreenshotMode.isStill

    var body: some View {
        ZStack {
            if model.isReady {
                StatusLayout(figure: figure, slide: statusSlide, voice: voice) {
                    words
                } actions: {
                    actions
                }
                .transition(.opacity)
                .task {
                    // The first frame is drawn before the rings grow.
                    try? await Task.sleep(for: .milliseconds(60))
                    isLit = true
                }
            } else {
                Color.groundOn.ignoresSafeArea()
            }
        }
        .animation(motion.animation(.pauses), value: model.isReady)
        .onChange(of: scenePhase, initial: true) { _, phase in SlideTip.phaseChanged(to: phase) }
    }

    private var figure: StatusFigure {
        var figure = model.state.figure(shareLeft: model.pauseShareLeft)
        if !isLit, model.state.isOn { figure.light = .rings([]) }
        return figure
    }

    // MARK: - Words

    @ViewBuilder
    private var words: some View {
        let state = model.state
        if let slide, !keepsWords(at: slide) {
            if isAsleep {
                WakingWords(isPending: state.kind == .pausing)
                    .transition(.homeWords)
            } else {
                SlidingWords(length: StatusSlide.length(at: slide), now: model.now)
                    .transition(.homeWords)
            }
        } else {
            VStack(alignment: .leading, spacing: Space.m) {
                StateWords(state: state, instead: wakingHint)
                if state.canPause {
                    SlideTipView(dip: $dip)
                }
                if isStarting, dynamicTypeSize.isAccessibilitySize {
                    // Pinned under the words it would leave them no room.
                    StartingNote(soFar: state.quietLine(now: model.now))
                }
            }
            .transition(.homeWords)
        }
    }

    /// Early in a slide the words say what they said before, and so they stay the same view:
    /// another one would fade in over them. `StatusLayout` moves them along.
    private func keepsWords(at slide: CGFloat) -> Bool {
        isAsleep ? StatusSlide.length(at: slide) != nil : slide < 0.25
    }

    /// Under "paused.", while the firefly is held.
    private var wakingHint: String? {
        guard let slide, isAsleep else { return nil }
        // Further up its antennae are in the sentence.
        if slide < 0.68 { return "" }
        return model.state.kind == .pausing ? "Slide up to leave it on." : "Slide up to turn it back on."
    }

    private var isStarting: Bool { model.state.actions.isEmpty }

    /// At the bottom of the stem on its own accord, so a slide goes up and wakes it.
    private var isAsleep: Bool { model.state.kind == .paused || model.state.kind == .pausing }

    // MARK: - Buttons

    @ViewBuilder
    private var actions: some View {
        if let slide, !isAsleep {
            SlideHint(selected: StatusSlide.length(at: slide), now: model.now)
        } else if isStarting {
            if !dynamicTypeSize.isAccessibilitySize {
                StartingNote(soFar: model.state.quietLine(now: model.now))
            }
        } else {
            // Next to each other, or stacked when large text needs the width.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.xs) { buttons }
                VStack(spacing: Space.xs) { buttons }
            }
        }
    }

    private var buttons: some View {
        ForEach(model.state.actions, id: \.self) { button(for: $0) }
    }

    @ViewBuilder
    private func button(for action: ProtectionAction) -> some View {
        switch action {
        case .pause:
            PauseMenu(title: "Pause protection for") { Label(action.title, systemImage: "pause.fill") }
        case .longer:
            PauseMenu(title: "Pause for longer") { Text(action.title).padding(.horizontal, Space.s) }
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
        case .askAgain:
            // Without the extra width of "Longer", so that both fit in a row on the narrowest iPhone.
            Button(action.title) { model.perform(action) }
                .buttonStyle(.phosphorQuiet)
                .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
        case .undoPause:
            Button { model.perform(action) } label: { UndoLabel(title: action.title, pause: model.pendingPause) }
                .buttonStyle(.phosphorMain)
        default:
            Button(action.title) { model.perform(action) }
                .buttonStyle(.phosphorMain)
        }
    }

    // MARK: - The slide

    private var statusSlide: StatusSlide? {
        guard slide != nil || model.state.canPause || isAsleep else { return nil }
        return StatusSlide(progress: slide ?? dip) { position in
            if slide == nil {
                dip = nil
                SlideTip().invalidate(reason: .actionPerformed)
            }
            slide = position
        } ended: { position in
            slide = nil
            letGo(at: position)
        }
    }

    private func letGo(at position: CGFloat) {
        let length = StatusSlide.length(at: position)
        switch model.state.kind {
        case .on:
            if let length { model.pause(for: length) }
        case .pausing:
            if length == nil { model.undoPause() }
        case .paused:
            if length == nil { model.perform(.turnBackOn) }
        default:
            // The state changed under the finger.
            break
        }
    }

    /// `sliding` holds the firefly at 1 hour for a picture, `sliding-46` at 46 percent.
    private static var demoSlide: CGFloat? {
        guard let state = ScreenshotMode.state, state.hasPrefix("sliding") else { return nil }
        return Double(state.dropFirst("sliding-".count)).map { $0 / 100 } ?? StatusSlide.notches[1]
    }

    // MARK: - VoiceOver

    /// The slide without seeing it: each swipe down on the firefly pauses for longer, and
    /// swiping up again leads back to "on".
    private var voice: FireflyVoice? {
        guard model.state.canPause || isAsleep else { return nil }
        let isPaused = model.state.kind == .paused
        return FireflyVoice(
            label: "Protection",
            value: model.pendingPause.map { "Pausing, \($0.length.title)" } ?? String(model.state.word.dropLast()).capitalizedFirst,
            hint: isPaused ? "Swipe up to turn it back on" : "Swipe down to choose how long to pause",
            actions: voiceActions,
            adjust: adjust
        )
    }

    private var voiceActions: [(name: String, perform: () -> Void)] {
        var actions: [(name: String, perform: () -> Void)] = []
        for action in model.state.actions where !action.isQuiet {
            actions.append((action.title, { model.perform(action) }))
        }
        for length in PauseLength.allCases where model.state.offers(length, from: model.now) {
            actions.append((
                "Pause for \(length == .restOfToday ? "the rest of today" : length.title)",
                { model.pause(for: length) }
            ))
        }
        return actions
    }

    private func adjust(_ direction: AccessibilityAdjustmentDirection) {
        let lengths = PauseLength.allCases
        let current = model.pendingPause.flatMap { lengths.firstIndex(of: $0.length) } ?? -1
        switch direction {
        case .decrement:
            if model.state.kind != .paused, current + 1 < lengths.count { model.pause(for: lengths[current + 1]) }
        case .increment:
            if model.state.kind == .paused {
                model.perform(.turnBackOn)
            } else if current > 0 {
                model.pause(for: lengths[current - 1])
            } else if current == 0 {
                model.undoPause()
            }
        @unknown default: break
        }
    }
}

extension ProtectionState {
    /// Whether the pause menu offers a length. During a pause it is there to make the pause
    /// longer, and "15 minutes" from now can be over sooner than what is left.
    func offers(_ length: PauseLength, from now: Date) -> Bool {
        guard case .paused(let end) = self else { return true }
        return length.end(from: now) > end
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
