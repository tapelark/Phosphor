import PhosphorShared
import SwiftUI

extension AnyTransition {
    /// Two giant words fading through each other are unreadable, so the old one is nearly
    /// gone before the new one shows.
    static var homeWords: AnyTransition {
        .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.1)),
            removal: .opacity.animation(.easeOut(duration: 0.12))
        )
    }
}

extension StatusSizes {
    /// A sentence at the top and a firefly half way down do not both fit. While it is being
    /// slid the sentence takes the place of the button.
    var isShort: Bool { !isScrolling && !isSideways && lead < 27 }
}

extension PauseLength {
    /// "Until 10:41. Slide back up to cancel."
    func slideSentence(from now: Date) -> String {
        "\(untilText(from: now).capitalizedFirst). Slide back up to cancel."
    }
}

/// "Protection is on." and what that means.
struct StateWords: View {
    let state: ProtectionState
    /// Said instead of the sentence and the time left.
    var instead: String?
    @Environment(AppModel.self) private var model

    init(state: ProtectionState, instead: String? = nil) {
        self.state = state
        self.instead = instead
    }

    var body: some View {
        StatusWords(
            lead: ProtectionState.lead,
            word: state.word,
            sentence: instead.map { AttributedString($0) } ?? state.sentence(device: model.deviceName, now: model.now),
            // While starting, the time is next to the spinner.
            quietLine: instead != nil || state.kind == .starting ? nil : state.quietLine(now: model.now),
            wordColor: state.wordColor
        )
    }
}

/// On the way down: what letting go would do.
struct SlidingWords: View {
    let length: PauseLength?
    let now: Date

    private let motion = Motion()
    @Environment(\.statusSizes) private var sizes

    init(length: PauseLength?, now: Date) {
        self.length = length
        self.now = now
    }

    var body: some View {
        Group {
            if let length {
                StatusWords(
                    lead: "Let go to pause for",
                    word: length.slideWord,
                    sentence: sizes.isShort ? "" : AttributedString(length.slideSentence(from: now)),
                    wordColor: .wordDim
                )
                .transition(.homeWords)
            } else {
                // The firefly has not left room for more.
                LeadLine("Keep sliding to pause")
                    .transition(.homeWords)
            }
        }
        // With Reduce Motion the word is simply another one.
        .animation(motion.isReduced ? nil : motion.animation(.notch), value: length)
    }
}

/// On the way up after a pause, where letting go ends it.
struct WakingWords: View {
    let isPending: Bool
    @Environment(\.statusSizes) private var sizes

    init(isPending: Bool) { self.isPending = isPending }

    var body: some View {
        StatusWords(
            lead: isPending ? "Let go to leave it" : "Let go to turn it",
            word: isPending ? "on." : "back on.",
            sentence: AttributedString(sentence),
            wordColor: .wordDim
        )
    }

    private var sentence: String {
        if isPending { return "Slide back down to pause." }
        // A second line would end up under the button.
        return sizes.isShort ? "Slide back down to cancel." : "Starting takes a few minutes. Slide back down to cancel."
    }
}

/// The line above the giant word, alone.
private struct LeadLine: View {
    private let text: String
    @Environment(\.statusSizes) private var sizes

    init(_ text: String) { self.text = text }

    var body: some View {
        GiantWord(text, size: sizes.lead, width: sizes.textWidth, endsAtBaseline: true)
            .foregroundStyle(.text)
    }
}
