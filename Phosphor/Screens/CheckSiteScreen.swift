import PhosphorShared
import SwiftUI

/// "Is it blocked?" on iPhone: a full-screen cover over the tabs. The address and its
/// answer live in the model, so they stay when an iPad window is folded.
struct CheckSiteScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private let motion = Motion()
    @FocusState private var isFieldFocused: Bool
    @AccessibilityFocusState private var isAnswerFocused: Bool
    /// Stays on screen for the moment a check needs before there is anything to say.
    @State private var lastPhase = CheckPhase.empty

    var body: some View {
        let phase = CheckPhase(model.check) ?? lastPhase
        NavigationStack {
            VStack(spacing: 0) {
                field
                    .padding(.horizontal, Space.buttonEdge)
                    .padding(.top, Space.xxs)
                    // The rings reach up behind it.
                    .zIndex(1)
                CheckStage(
                    pose: pose(for: phase), light: light(for: phase), ground: ground(for: phase),
                    isLookingAround: phase.isLooking
                ) {
                    words(for: phase)
                } actions: {
                    if hasRoomBelow { button(for: phase) }
                } note: {
                    if hasRoomBelow {
                        Text(SiteAnswer.privacyLine)
                            .font(.subheadline)
                            .foregroundStyle(.text2)
                    }
                }
            }
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
            .background { ground(for: phase).ignoresSafeArea() }
            .navigationTitle("Check a site")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .close) { model.isCheckPresented = false }
                        .tint(.text)
                }
            }
            .animation(motion.animation(.answer), value: phase)
        }
        .keepsCheckCurrent(model)
        .onChange(of: phase, initial: true) { _, phase in
            lastPhase = phase
            guard let answer = phase.answer else { return }
            // "Hm." is put right in the field, so the keyboard stays.
            isFieldFocused = answer == .notAnAddress
            isAnswerFocused = answer != .notAnAddress
            if answer == .notAnAddress { AccessibilityNotification.Announcement(answer.text(on: model.device)).post() }
        }
        .onChange(of: model.checkFocusRequests) { isFieldFocused = true }
        .onAppear { if model.check.address.isEmpty { isFieldFocused = true } }
        // Whoever opens this next does not get to see what was checked before. Folding an
        // iPad window closes it too, and then the answer moves to the panel.
        .onDisappear { if !model.isWide { model.clearCheck() } }
    }

    /// Between the field and the keyboard of an iPhone on its side, the words are all that
    /// fits.
    private var hasRoomBelow: Bool { verticalSizeClass != .compact || !isFieldFocused }

    // MARK: - Field

    private var field: some View {
        @Bindable var model = model
        return AddressField($model.check.address, isFocused: $isFieldFocused, submit: model.startCheck) {
            if model.isCheckWaiting {
                CheckAddressButton(action: model.startCheck)
            } else {
                ClearAddressButton(action: model.clearCheck)
            }
        }
    }

    // MARK: - Letter

    /// Without protection the firefly here is the one from Home: asleep, or out.
    private func homeFigure(for phase: CheckPhase) -> StatusFigure? {
        if case .answered(.notNow) = phase { return model.state.figure() }
        return nil
    }

    private func pose(for phase: CheckPhase) -> FireflyPose { homeFigure(for: phase)?.pose ?? phase.pose }

    private func ground(for phase: CheckPhase) -> Color { homeFigure(for: phase)?.ground ?? .groundOn }

    /// All the light there is belongs to "Blocked."
    private func light(for phase: CheckPhase) -> RingsView.Light {
        if case .answered(.blocked) = phase { return .rings(model.blocking) }
        return homeFigure(for: phase)?.light ?? .halo(.ring1)
    }

    // MARK: - Words

    private func words(for phase: CheckPhase) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            AnswerWord(word: phase.word, color: homeFigure(for: phase) == nil ? .word : .wordDim)
                .accessibilityFocused($isAnswerFocused)
            Text(phase.text.breakingAddress(phase.site, longerThan: dynamicTypeSize <= .large ? 24 : 12))
                .accessibilityLabel(Text(phase.text))
                .font(.body.weight(.medium))
                .foregroundStyle(.text)
                .padding(.top, GiantWord.hasDescender(phase.word) ? 5 : Space.s)
            if let hint = hint(for: phase) {
                Text(hint)
                    .font(.callout)
                    .foregroundStyle(.text2)
                    .padding(.top, Space.s)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        // A new text is a new view, so that it fades instead of changing letter by letter.
        .id(phase.text)
        .transition(.opacity)
    }

    private func hint(for phase: CheckPhase) -> String? {
        // "Pause and try again" is no advice while nothing is being blocked.
        if phase.answer?.action == .checkAnother, model.state.kind != .on { return nil }
        return phase.answer?.hint
    }

    // MARK: - Button

    @ViewBuilder
    private func button(for phase: CheckPhase) -> some View {
        if let action = phase.answer?.action {
            Group {
                if action.isQuiet {
                    Button(action.title) { model.perform(action) }.buttonStyle(.phosphorQuiet)
                } else {
                    Button(action.title) { model.perform(action) }.buttonStyle(.phosphorMain)
                }
            }
            .transition(.opacity)
        }
    }
}

private extension CheckPhase {
    /// On iPad "Check another site" is what the field is for, and it is right there.
    var hasPanelButton: Bool { answer.map { $0.action != nil && $0.action != .checkAnother } ?? false }

    var isLooking: Bool {
        if case .looking = self { return true }
        return false
    }
}

// MARK: - iPad

/// The same on iPad, at the top of the panel: the field, and one line with the answer.
/// The shell puts the settings button beside it and gives it its margins.
struct CheckSitePanel: View {
    @Environment(AppModel.self) private var model
    private let motion = Motion()
    @FocusState private var isFieldFocused: Bool
    @AccessibilityFocusState private var isAnswerFocused: Bool
    @State private var lastPhase = CheckPhase.empty
    /// The narrowest panel leaves the address no room beside the glass and the clear button.
    @State private var isNarrow = false

    private static let settingsButtonWidth = 52 + Space.m

    var body: some View {
        let phase = CheckPhase(model.check) ?? lastPhase
        VStack(alignment: .leading, spacing: 0) {
            field
            line(for: phase)
                .padding(.leading, 20)
                .padding(.vertical, 10)
                // The rows below stay where they are when a short answer comes.
                .frame(maxWidth: .infinity, minHeight: 80, alignment: .leading)
                // On below the settings button that the shell puts beside the field.
                .padding(.trailing, -Self.settingsButtonWidth)
        }
        .animation(motion.animation(.answer), value: phase)
        .keepsCheckCurrent(model)
        .onChange(of: phase) { _, phase in
            lastPhase = phase
            guard let answer = phase.answer else { return }
            isFieldFocused = answer == .notAnAddress
            isAnswerFocused = answer != .notAnAddress
            if answer == .notAnAddress { AccessibilityNotification.Announcement(answer.text(on: model.device)).post() }
        }
        .onChange(of: model.checkFocusRequests) { isFieldFocused = true }
    }

    private var field: some View {
        @Bindable var model = model
        return AddressField(
            $model.check.address, isFocused: $isFieldFocused, symbol: isNarrow ? nil : "magnifyingglass", minHeight: 58,
            submit: model.startCheck
        ) {
            if !isNarrow { ClearAddressButton(action: model.clearCheck) }
            CheckAddressButton(action: model.startCheck)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width < 300 } action: { isNarrow = $0 }
    }

    /// On one line where there is room, over two or three where there is not.
    private func line(for phase: CheckPhase) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline, spacing: 14) {
                word(for: phase)
                text(for: phase).lineLimit(1).fixedSize()
                Spacer(minLength: Space.xs)
                button(for: phase)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 14) {
                    word(for: phase)
                    Spacer(minLength: Space.xs)
                    button(for: phase)
                }
                text(for: phase)
                    // May take several lines, so its full length does not count as its width.
                    .frame(idealWidth: 0, maxWidth: .infinity, alignment: .leading)
                    // The button brings more height than the word it stands beside.
                    .padding(.top, phase.hasPanelButton ? -6 : 3)
            }
            VStack(alignment: .leading, spacing: Space.xxs) {
                word(for: phase)
                text(for: phase)
                button(for: phase)
            }
        }
        .id(phase.text)
        .transition(.opacity)
    }

    @ViewBuilder
    private func word(for phase: CheckPhase) -> some View {
        if phase != .empty {
            BigText(verbatim: phase.word, .lead)
                .foregroundStyle(.text)
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($isAnswerFocused)
        }
    }

    private func text(for phase: CheckPhase) -> some View {
        Text(phase.answer?.shortText(on: model.device) ?? String(phase.text.characters))
            .foregroundStyle(.text2)
    }

    @ViewBuilder
    private func button(for phase: CheckPhase) -> some View {
        if phase.hasPanelButton, let action = phase.answer?.action {
            Button(action.title) { model.perform(action) }
                .buttonStyle(.phosphorLink)
                .fixedSize()
        }
    }
}
