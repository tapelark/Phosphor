import PhosphorShared
import SwiftUI

private let stageSpace = "StatusLayout"

/// What the letter looks like: the firefly, its light, its stem and the ground.
struct StatusFigure: Equatable {
    /// Position is state. At the top the letter is a p and the words go below the firefly;
    /// anywhere else they take the space it left at the top.
    enum Place { case top, middle, bottom }

    var place = Place.top
    var pose = FireflyPose.on
    var ground = Color.groundOn
    var light = RingsView.Light.rings(Set(FilterCategory.allCases))
    var marks = PerchView.Marks.none
    var isBreathing = false
    var blinks = false
    var isLookingAround = false
}

/// The slide: pulling the firefly down the stem to pause, or up to come back.
///
/// `progress` is 0 with the firefly at the top and 1 at the bottom. The screen keeps it
/// while `changed` reports it, clears it in `ended`, and decides there what it meant.
struct StatusSlide {
    var progress: CGFloat?
    let changed: (CGFloat) -> Void
    let ended: (CGFloat) -> Void

    /// Where each pause length sits, shortest first.
    static let notches: [CGFloat] = [0.52, 0.76, 1]

    /// The notch the firefly has passed, or nil above the first one, where letting go
    /// changes nothing. The last one catches early, so nobody has to reach the very end.
    static func length(at progress: CGFloat) -> PauseLength? {
        let passed = notches.lastIndex { progress >= $0 - 0.06 }
        return passed.map { PauseLength.allCases[$0] }
    }
}

/// What VoiceOver says about the firefly, which is otherwise hidden as decoration.
struct FireflyVoice {
    let label: String
    let value: String
    var hint = ""
    /// Extra actions, by name.
    var actions: [(name: String, perform: () -> Void)] = []
    /// Swiping up or down on it.
    let adjust: (AccessibilityAdjustmentDirection) -> Void
}

/// The giant letter with its words and buttons, on iPhone, on iPad and in between.
///
/// It fills its container, ground included, and keeps clear of the safe area. Give it
/// `StatusWords` and up to three buttons. At accessibility text sizes the stem goes, the
/// firefly shrinks and everything but the buttons scrolls.
///
///     StatusLayout(figure: state.figure(...)) {
///         StatusWords(lead: "Protection is", word: "on.", sentence: "...")
///     } actions: {
///         Button("Pause") { }.buttonStyle(.phosphorQuiet)
///     }
struct StatusLayout<Words: View, Actions: View>: View {
    let figure: StatusFigure
    var slide: StatusSlide?
    var voice: FireflyVoice?
    @ViewBuilder let words: Words
    @ViewBuilder let actions: Actions

    private let motion = Motion()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.statusIsPane) private var isPane
    @Environment(\.statusGroundBleed) private var groundBleed

    @State private var track = CGRect.zero
    @State private var stem = CGRect.zero
    @State private var grip: Grip?
    @State private var holdTimer: Task<Void, Never>?
    @GestureState private var isTouching = false

    private struct Grip {
        let start: CGFloat
        /// How far the finger has moved.
        var translation: CGFloat = 0
        /// How far it had moved when the firefly came along. Nil until then.
        var anchor: CGFloat?
    }

    init(
        figure: StatusFigure,
        slide: StatusSlide? = nil,
        voice: FireflyVoice? = nil,
        @ViewBuilder words: () -> Words,
        @ViewBuilder actions: () -> Actions
    ) {
        self.figure = figure
        self.slide = slide
        self.voice = voice
        self.words = words()
        self.actions = actions()
    }

    var body: some View {
        GeometryReader { geometry in
            let insets = geometry.safeAreaInsets
            let size = CGSize(
                width: geometry.size.width + insets.leading + insets.trailing,
                height: geometry.size.height + insets.top + insets.bottom
            )
            let sizes = StatusSizes(size: size, insets: insets, isPane: isPane, textSize: dynamicTypeSize)
            ZStack {
                if sizes.isScrolling {
                    scrolling(isLow: size.height < 500)
                } else {
                    stage(sizes: sizes, insets: insets)
                        .frame(width: size.width, height: size.height)
                        .ignoresSafeArea()
                        // With Reduce Motion the old picture fades into the new one.
                        .id(motion.isReduced ? figure.place : .top)
                        .transition(.opacity)
                }
            }
            .environment(\.statusSizes, sizes)
        }
        .background {
            ground
                .padding(.trailing, -groundBleed)
                .ignoresSafeArea()
        }
        .animation(motion.animation(figure.place == .top ? .comesOn : .pauses), value: figure)
        .animation(motion.animation(.pauses), value: progress == nil)
        .onChange(of: isTouching) {
            if !isTouching { Task { await touchLost() } }
        }
        .sensoryFeedback(trigger: notch) { old, new in
            old == nil || new == nil ? nil : .selection
        }
    }

    // MARK: - The letter

    private var progress: CGFloat? { slide?.progress }

    /// Held after a pause, on its way up.
    private var isWaking: Bool { progress != nil && figure.place == .bottom }

    /// The part of the stem the firefly is on, for the tick between two of them. Waking,
    /// only the way out of the pause counts.
    private var notch: Int? {
        guard let progress else { return nil }
        guard let length = StatusSlide.length(at: progress) else { return 0 }
        return isWaking ? 1 : 1 + (PauseLength.allCases.firstIndex(of: length) ?? 0)
    }

    private var wordsAreBelow: Bool {
        guard let progress else { return figure.place == .top }
        return isWaking ? notch == 0 : progress < 0.25
    }

    /// The firefly pushes the words down the stem and they go out before they run into the
    /// button. Beside the stem they are not in its way.
    private func wordsOpacity(_ sizes: StatusSizes) -> CGFloat {
        guard let progress, !isWaking, !sizes.isSideways, progress < 0.25 else { return 1 }
        return 1 - min(max((progress - 0.09) / 0.14, 0), 1)
    }

    private var ground: Color {
        guard let progress else { return figure.ground }
        return .groundOn.mix(with: .groundPaused, by: progress, in: .device)
    }

    private var light: RingsView.Light {
        guard let progress, isWaking || progress > 0.15 else { return figure.light }
        return .halo(.ring1.mix(with: .haloPaused, by: min(progress / 0.52, 1), in: .device))
    }

    private var marks: PerchView.Marks {
        // Notches show where the firefly stops, whether or not it is being slid.
        guard case .notches = figure.marks, stem.height > 0 else { return figure.marks }
        let positions = StatusSlide.notches.map { (track.minY - stem.minY + $0 * track.height) / stem.height }
        guard let progress else { return .notches(positions, selected: nil) }
        let selected = StatusSlide.length(at: progress).flatMap(PauseLength.allCases.firstIndex)
        return .notches(positions, selected: selected)
    }

    private func stage(sizes: StatusSizes, insets: EdgeInsets) -> some View {
        StageLayout(place: figure.place, progress: progress, sizes: sizes, insets: insets) {
            RingsView(light: light, isBreathing: figure.isBreathing)
                .stageRole(.rings)
            PerchView(marks: marks)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(stageSpace)) } action: { stem = $0 }
                .stageRole(.stem)
            // Behind the firefly, which passes in front of them on its way.
            words
                .opacity(wordsOpacity(sizes))
                .id(wordsAreBelow)
                // During a slide nothing else animates it.
                .transition(.opacity.animation(.easeOut(duration: 0.2)))
                .stageRole(.words(below: wordsAreBelow))
            FireflyView(
                pose: figure.pose,
                drowsiness: progress,
                blinks: figure.blinks && progress == nil,
                isLookingAround: figure.isLookingAround
            )
            .contentShape(FireflyBody())
            .gesture(slideGesture, isEnabled: slide != nil)
            .modifier(Speaking(voice: voice))
            .stageRole(.firefly)
            VStack(spacing: Space.xs) { actions }
                .stageRole(.actions)
            Color.clear
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(stageSpace)) } action: { track = $0 }
                .allowsHitTesting(false)
                .stageRole(.track)
        }
        .coordinateSpace(.named(stageSpace))
    }

    // MARK: - Accessibility text sizes

    /// `isLow` is an iPhone on its side, which has no room to keep the buttons in view: they
    /// scroll with the words.
    private func scrolling(isLow: Bool) -> some View {
        let layout = isLow
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Space.l))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: Space.m))
        return ScrollView {
            layout {
                ZStack {
                    Circle().fill(innerLight).frame(width: 152, height: 152)
                    FireflyView(pose: figure.pose, radius: 46, blinks: figure.blinks, isLookingAround: figure.isLookingAround)
                        .modifier(Speaking(voice: voice))
                }
                .padding(.leading, -Space.s)
                VStack(alignment: .leading, spacing: Space.l) {
                    words
                    if isLow { VStack(spacing: Space.xs) { actions } }
                }
            }
            .padding(.horizontal, Space.textEdge)
            .padding(.top, isLow ? Space.m : 0)
            .padding(.bottom, Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isLow {
                VStack(spacing: Space.xs) { actions }
                    .padding(.horizontal, Space.buttonEdge)
                    .padding(.vertical, Space.s)
                    .pinned(on: ground)
            }
        }
    }

    private var innerLight: Color {
        if case .halo(let color) = figure.light { return color }
        return .ring1
    }

    // MARK: - The slide

    /// Starts after a short hold or a clear pull, so that a touch in passing does nothing.
    private var slideGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($isTouching) { _, isTouching, _ in isTouching = true }
            .onChanged { value in
                if grip == nil {
                    guard figure.place != .middle else { return }
                    grip = Grip(start: figure.place == .top ? 0 : 1)
                    holdTimer = Task {
                        try? await Task.sleep(for: .milliseconds(150))
                        if !Task.isCancelled { grab() }
                    }
                }
                grip?.translation = value.translation.height
                if abs(value.translation.height) >= 24 { grab() }
                if let position { slide?.changed(position) }
            }
            .onEnded { value in
                grip?.translation = value.translation.height
                if let position { slide?.ended(position) }
                letGo()
            }
    }

    /// The firefly comes along from here, without a jump to where the finger is by now.
    private func grab() {
        guard let grip, grip.anchor == nil else { return }
        self.grip?.anchor = grip.translation
        slide?.changed(grip.start)
    }

    /// Nil until the firefly has been grabbed.
    private var position: CGFloat? {
        guard let grip, let anchor = grip.anchor, track.height > 1 else { return nil }
        return min(max(grip.start + (grip.translation - anchor) / track.height, 0), 1)
    }

    /// The system can take a touch away, for a call or when the window is resized, and then
    /// the gesture never ends. The firefly goes back to where it was.
    private func touchLost() async {
        // After a normal end `onEnded` has cleared the grip by now.
        await Task.yield()
        guard !isTouching, let grip else { return }
        if grip.anchor != nil { slide?.ended(grip.start) }
        letGo()
    }

    private func letGo() {
        holdTimer?.cancel()
        holdTimer = nil
        grip = nil
    }
}

private struct Speaking: ViewModifier {
    let voice: FireflyVoice?

    // Without a branch: that would make another firefly of it when the voice comes or goes,
    // and it would fade over instead of moving.
    func body(content: Content) -> some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(voice?.label ?? "")
            .accessibilityValue(voice?.value ?? "")
            .accessibilityHint(voice?.hint ?? "")
            .accessibilityAdjustableAction { voice?.adjust($0) }
            .accessibilityActions {
                ForEach(voice?.actions ?? [], id: \.name) { Button($0.name, action: $0.perform) }
            }
            .accessibilityHidden(voice == nil)
    }
}

/// The part of `FireflyView`'s box that is the body, for touches.
private struct FireflyBody: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / FireflyView.boxScale
        return Path(ellipseIn: CGRect(x: rect.midX - radius, y: rect.midY - radius, width: 2 * radius, height: 2 * radius))
    }
}

// MARK: - Sizes

/// Type sizes that depend on the room there is rather than on the reader's text size.
struct StatusSizes: Equatable {
    /// The stem and firefly on the left, words and buttons on the right.
    var isSideways = false
    var isPane = false
    var isScrolling = false
    var word: CGFloat = 172
    var lead: CGFloat = 29
    /// The most a word may be high, where height is what there is too little of.
    var wordHeight: CGFloat?
    /// The room for a line of words.
    var textWidth: CGFloat = 262
    var isLarge = false

    init() {}

    init(size: CGSize, insets: EdgeInsets, isPane: Bool, textSize: DynamicTypeSize) {
        self.isPane = isPane
        let isLow = !isPane && size.width > size.height && size.height < 500
        isScrolling = textSize.isAccessibilitySize || (isLow && textSize > .xLarge)
        if isScrolling {
            // The word is scaled up again with the text size.
            (word, lead) = (100, 27)
            textWidth = max(size.width - insets.leading - insets.trailing - 2 * Space.textEdge - (isLow ? 140 + Space.l : 0), 100)
            return
        }
        isSideways = isLow
        if isSideways {
            (word, lead) = (140, 27)
            // What is left beside the longest sentence and a button.
            wordHeight = min(max(size.height - insets.top - insets.bottom - 200, 48), 84)
        } else if isPane, size.width >= 440, size.height >= 700 {
            (word, lead, isLarge) = (222, 37, true)
        } else if size.height < 700 {
            (word, lead) = (136, 25)
        }
        let geometry = StageGeometry(size: size, insets: insets, sizes: self, wordsHeight: 0, actionsHeight: 56, place: .top)
        textWidth = max(geometry.wordsWidth, 100)
    }
}

extension EnvironmentValues {
    @Entry var statusSizes = StatusSizes()
    /// Home beside the panel on iPad.
    @Entry var statusIsPane = false
    /// How far the ground goes on past the trailing edge, behind the panel on iPad.
    @Entry var statusGroundBleed: CGFloat = 0
}

/// Works out where everything goes. Lengths follow DESIGN.md 8.1 and 8.2, all in terms of
/// the firefly's radius, so that one set of rules draws every size of the letter.
struct StageGeometry {
    private(set) var radius: CGFloat = 0
    private(set) var stem = CGRect.zero
    private(set) var top = CGPoint.zero
    private(set) var bottom = CGPoint.zero
    private(set) var middle = CGPoint.zero
    private(set) var wordsAbove = CGPoint.zero
    private(set) var wordsBelow = CGPoint.zero
    private(set) var wordsWidth: CGFloat = 0
    private(set) var actions = CGRect.zero

    init(size: CGSize, insets: EdgeInsets, sizes: StatusSizes, wordsHeight: CGFloat, actionsHeight: CGFloat, place: StatusFigure.Place) {
        if sizes.isSideways {
            sideways(size: size, insets: insets, wordsHeight: wordsHeight, actionsHeight: actionsHeight)
        } else {
            upright(size: size, insets: insets, sizes: sizes, wordsHeight: wordsHeight, actionsHeight: actionsHeight, place: place)
        }
    }

    private mutating func upright(
        size: CGSize, insets: EdgeInsets, sizes: StatusSizes,
        wordsHeight: CGFloat, actionsHeight: CGFloat, place: StatusFigure.Place
    ) {
        let bottomGap: CGFloat = sizes.isPane ? max(24, insets.bottom + 8) : insets.bottom + 12
        let ceiling = insets.top + 4.5
        let actionsGap: CGFloat = actionsHeight > 0 ? (sizes.isLarge ? 40 : 17) : 0
        let floor = size.height - bottomGap - actionsHeight - actionsGap
        let room = max(floor - ceiling, 60)

        var radius = size.width < 402 ? 0.2736 * size.width : 110 + 0.377 * (size.width - 402)
        radius = min(radius, 150, (room - 120) / 4.205)
        // Shrink the firefly rather than let the words run out of space.
        if wordsHeight > 0 {
            radius = min(radius, place == .top ? (room - wordsHeight - 4) / 2.745 : (room - wordsHeight - 4) / 2.42)
        }
        self.radius = max(radius, 30)
        radius = self.radius

        // The antennae reach above the stem.
        let headroom = 0.305 * radius
        var stemHeight = min(room - headroom, (sizes.isPane ? 4.9 : 5.8) * radius)
        let spare = room - headroom - stemHeight
        // A tall pane holds the letter and its button together in the middle.
        var stemTop = ceiling + headroom + spare * (sizes.isPane ? 0.5 : 0.35)
        // Higher if the words below the firefly would reach the button, and at least as long as
        // they are: in a pane the button hangs from the stem.
        if place == .top, wordsHeight > 0 {
            let needed = 2.47 * radius + wordsHeight
            stemTop = max(min(stemTop, floor - needed), ceiling + headroom)
            stemHeight = max(stemHeight, min(needed, floor - stemTop))
        }
        let width = stemWidth
        let edge: CGFloat = sizes.isLarge ? 44 : (size.width < 380 ? 20 : 24)
        stem = CGRect(x: insets.leading + edge, y: stemTop, width: width, height: stemHeight)

        let x = stem.midX + 1.13 * radius
        top = CGPoint(x: x, y: stemTop + 1.2 * radius)
        bottom = CGPoint(x: x, y: stem.maxY - 1.055 * radius)

        let wordsX = stem.maxX + (sizes.isLarge ? 30 : 20)
        wordsWidth = size.width - insets.trailing - wordsX - 20
        wordsAbove = CGPoint(x: wordsX, y: max(stemTop - 0.13 * radius, insets.top + 6))
        wordsBelow = CGPoint(x: wordsX, y: top.y + 1.27 * radius)

        // Starting sits at two thirds, lower when the words above need the space.
        let clear = wordsAbove.y + wordsHeight + 1.66 * radius + 10
        middle = CGPoint(x: x, y: min(max(stem.maxY - 1.873 * radius, clear), bottom.y))

        let actionsWidth = min(size.width - insets.leading - insets.trailing - 2 * (sizes.isLarge ? 44 : Space.buttonEdge), 480)
        let actionsY = sizes.isPane ? stem.maxY + actionsGap : size.height - bottomGap - actionsHeight
        let actionsX = sizes.isPane
            ? stem.minX - (sizes.isLarge ? 0 : 3)
            : insets.leading + (size.width - insets.leading - insets.trailing - actionsWidth) / 2
        actions = CGRect(x: actionsX, y: actionsY, width: actionsWidth, height: actionsHeight)
    }

    private mutating func sideways(size: CGSize, insets: EdgeInsets, wordsHeight: CGFloat, actionsHeight: CGFloat) {
        let ceiling = max(insets.top, 6)
        let floor = size.height - max(insets.bottom, 16) - 4
        let room = max(floor - ceiling, 60)
        radius = min(92, room / 3.6)
        let headroom = 0.305 * radius
        stem = CGRect(x: insets.leading + 16, y: ceiling + headroom, width: stemWidth, height: room - headroom)

        let x = stem.midX + 1.13 * radius
        top = CGPoint(x: x, y: stem.minY + 1.2 * radius)
        bottom = CGPoint(x: x, y: stem.maxY - 1.055 * radius)
        middle = CGPoint(x: x, y: top.y + (bottom.y - top.y) * 0.6)

        let wordsX = max(x + 1.45 * radius, size.width * 0.42)
        wordsWidth = size.width - insets.trailing - wordsX - Space.m
        let block = wordsHeight + (actionsHeight > 0 ? Space.m + actionsHeight : 0)
        let wordsY = ceiling + max((room - block) / 2, 0)
        wordsAbove = CGPoint(x: wordsX, y: wordsY)
        wordsBelow = wordsAbove
        actions = CGRect(
            x: wordsX, y: min(wordsY + wordsHeight + Space.m, floor - actionsHeight),
            width: min(wordsWidth, 340), height: actionsHeight
        )
    }

    /// 0.655 R, and never so thin on a small firefly that the notches get lost.
    private var stemWidth: CGFloat { max(0.655 * radius, min(52, 0.75 * radius)) }

    func centre(place: StatusFigure.Place, progress: CGFloat?) -> CGPoint {
        if let progress {
            return CGPoint(x: top.x, y: top.y + (bottom.y - top.y) * progress)
        }
        return switch place {
        case .top: top
        case .middle: middle
        case .bottom: bottom
        }
    }
}

// MARK: - Layout

private enum StageRole: Equatable {
    case rings, stem, firefly, words(below: Bool), actions, track
}

private struct StageRoleKey: LayoutValueKey {
    static let defaultValue = StageRole.actions
}

private extension View {
    func stageRole(_ role: StageRole) -> some View { layoutValue(key: StageRoleKey.self, value: role) }
}

private struct StageLayout: Layout {
    let place: StatusFigure.Place
    let progress: CGFloat?
    let sizes: StatusSizes
    let insets: EdgeInsets

    /// The height of the words before the slide began. They change on the way, and the letter
    /// must not grow or shrink under the finger.
    struct Cache { var wordsHeight: CGFloat? }

    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) {}

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        func geometry(words: CGFloat, actions: CGFloat) -> StageGeometry {
            StageGeometry(size: bounds.size, insets: insets, sizes: sizes, wordsHeight: words, actionsHeight: actions, place: place)
        }
        func height(_ matches: (StageRole) -> Bool, width: CGFloat) -> CGFloat {
            subviews.filter { matches($0[StageRoleKey.self]) }
                .map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
                .max() ?? 0
        }
        // The words' width depends a little on the radius and their height sets it, so the
        // widths come from a first pass without words.
        let first = geometry(words: 0, actions: 56)
        let actionsHeight = height({ $0 == .actions }, width: first.actions.width)
        let isWords: (StageRole) -> Bool = { if case .words = $0 { true } else { false } }
        let wordsHeight = height(isWords, width: first.wordsWidth)
        if progress == nil { cache.wordsHeight = wordsHeight }
        let stage = geometry(words: cache.wordsHeight ?? wordsHeight, actions: actionsHeight)
        let centre = stage.centre(place: place, progress: progress)

        for subview in subviews {
            func put(_ rect: CGRect) {
                subview.place(
                    at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                    proposal: ProposedViewSize(rect.size)
                )
            }
            func box(_ scale: CGFloat) -> CGRect {
                let side = scale * stage.radius
                return CGRect(x: centre.x - side / 2, y: centre.y - side / 2, width: side, height: side)
            }
            switch subview[StageRoleKey.self] {
            case .rings: put(box(RingsView.boxScale))
            case .stem: put(stage.stem)
            case .firefly: put(box(FireflyView.boxScale))
            case .words(let below):
                var origin = below ? stage.wordsBelow : stage.wordsAbove
                if below, progress != nil, !sizes.isSideways { origin.y += centre.y - stage.top.y }
                put(CGRect(origin: origin, size: CGSize(width: stage.wordsWidth, height: wordsHeight)))
            case .actions: put(stage.actions)
            case .track:
                put(CGRect(
                    x: stage.top.x - stage.radius, y: stage.top.y,
                    width: 2 * stage.radius, height: stage.bottom.y - stage.top.y
                ))
            }
        }
    }
}

// MARK: - Words

/// "Protection is", "on." and a sentence. The first two read as one heading.
struct StatusWords: View {
    let lead: String
    let word: String
    let sentence: AttributedString
    /// A quieter line below: "17 minutes left".
    var quietLine: String?
    var wordColor = Color.word

    @Environment(\.statusSizes) private var sizes

    init(lead: String, word: String, sentence: AttributedString, quietLine: String? = nil, wordColor: Color = .word) {
        self.lead = lead
        self.word = word
        self.sentence = sentence
        self.quietLine = quietLine
        self.wordColor = wordColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: sizes.lead * (sizes.isScrolling ? 0.8 : 0.52)) {
                GiantWord(lead, size: sizes.lead, width: sizes.textWidth, endsAtBaseline: true)
                    .foregroundStyle(.text)
                GiantWord(word, size: sizes.word, width: sizes.textWidth, height: sizes.wordHeight)
                    .foregroundStyle(wordColor)
                    .contentTransition(.numericText())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(lead) \(word)"))
            .accessibilityAddTraits(.isHeader)

            Text(sentence)
                .font(sizes.isLarge ? .title3.weight(.medium) : .body.weight(.medium))
                .foregroundStyle(.text)
                .fixedSize(horizontal: false, vertical: true)
                // The line of text brings some space of its own.
                .padding(.top, GiantWord.hasDescender(word) ? 5 : 11)
            if let quietLine {
                Text(verbatim: quietLine)
                    .font(.callout)
                    .foregroundStyle(.text2)
                    .contentTransition(.numericText())
                    .padding(.top, 10)
            }
        }
    }
}
