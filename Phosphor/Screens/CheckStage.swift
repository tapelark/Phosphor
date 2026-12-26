import SwiftUI

/// The letter on Check a site: always a p, smaller than on Home, because the field above
/// it is the point of the screen.
///
/// The firefly gives way to the words. It shrinks when the keyboard comes up or an answer
/// is long, and goes when there is no room for it. At accessibility text sizes everything
/// but the button scrolls.
struct CheckStage<Words: View, Actions: View, Note: View>: View {
    let pose: FireflyPose
    let light: RingsView.Light
    let ground: Color
    var isLookingAround = false
    @ViewBuilder let words: Words
    @ViewBuilder let actions: Actions
    /// A quiet line at the very end.
    @ViewBuilder let note: Note

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            scrolling
        } else {
            CheckStageLayout(isSideways: verticalSizeClass == .compact) {
                RingsView(light: light)
                PerchView()
                FireflyView(pose: pose, isLookingAround: isLookingAround)
                ScrollView { words.frame(maxWidth: .infinity, alignment: .leading) }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.automatic)
                VStack(spacing: 0) {
                    actions
                    note
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, verticalSizeClass == .compact ? Space.xs : Space.m)
                }
            }
        }
    }

    /// On its side an iPhone has room for the words or the firefly, not both, and none to
    /// keep the button in place.
    private var scrolling: some View {
        let isLow = verticalSizeClass == .compact
        return ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                if !isLow {
                    FireflyView(pose: pose, radius: 46, isLookingAround: isLookingAround)
                        .frame(width: 152, height: 152)
                        .background(halo, in: .circle)
                        .padding(.leading, -Space.s)
                }
                words
                if isLow { actions }
                note
            }
            .padding(.horizontal, Space.textEdge)
            .padding(.vertical, Space.m)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !isLow {
                VStack(spacing: 0) { actions }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Space.buttonEdge)
                    .padding(.vertical, Space.s)
                    .pinned(on: ground)
            }
        }
    }

    private var halo: Color {
        if case .halo(let color) = light { return color }
        return .ring1
    }
}

/// Places, in this order: the rings, the stem, the firefly, the words, the actions.
private struct CheckStageLayout: Layout {
    let isSideways: Bool

    private struct Stage {
        /// 0 when there is no room for the letter.
        var radius: CGFloat = 0
        var stem = CGRect.zero
        var centre = CGPoint.zero
        var words = CGRect.zero
        var actions = CGRect.zero
    }

    /// Smaller than this the firefly is a blot.
    private static let smallestRadius: CGFloat = 34
    private static let gap: CGFloat = 20
    /// How far below the firefly's centre the words begin, in R: just outside the innermost
    /// ring, which is too bright in dark mode for the yellow word.
    private static let wordsBelow: CGFloat = 1.7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 5 else { return }
        let stage = isSideways
            ? sideways(in: bounds.size, words: subviews[3], actions: subviews[4])
            : upright(in: bounds.size, words: subviews[3], actions: subviews[4])

        func put(_ index: Int, _ rect: CGRect) {
            subviews[index].place(
                at: CGPoint(x: bounds.minX + rect.minX, y: bounds.minY + rect.minY),
                proposal: ProposedViewSize(rect.size)
            )
        }
        func box(_ scale: CGFloat) -> CGRect {
            let side = scale * stage.radius
            return CGRect(x: stage.centre.x - side / 2, y: stage.centre.y - side / 2, width: side, height: side)
        }
        put(0, box(RingsView.boxScale))
        put(1, stage.stem)
        put(2, box(FireflyView.boxScale))
        put(3, stage.words)
        put(4, stage.actions)
    }

    private func height(_ subview: LayoutSubview, width: CGFloat) -> CGFloat {
        subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }

    /// Thinner on a small firefly, as in the letter on Home.
    private func stemWidth(_ radius: CGFloat) -> CGFloat { min(0.73 * radius, 54) }

    /// Lengths in R are from the drawing: the body's centre is 1.13 R right of the stem's
    /// centre and 1.16 R below its top, and the antennae reach 1.6 R up.
    private func upright(in size: CGSize, words: LayoutSubview, actions: LayoutSubview) -> Stage {
        var stage = Stage()
        let actionsWidth = min(size.width - 2 * Space.buttonEdge, 480)
        let actionsHeight = height(actions, width: actionsWidth)
        stage.actions = CGRect(
            x: (size.width - actionsWidth) / 2, y: size.height - actionsHeight,
            width: actionsWidth, height: actionsHeight
        )
        let floor = stage.actions.minY - (actionsHeight > 0 ? Space.l : Space.xs)

        func wordsX(_ radius: CGFloat) -> CGFloat { Space.textEdge + stemWidth(radius) + Self.gap }
        func wordsWidth(from x: CGFloat) -> CGFloat { min(size.width - x - Self.gap, 480) }

        let largest = min(0.184 * size.width, 96)
        let wordsHeight = height(words, width: wordsWidth(from: wordsX(largest)))
        let radius = min(largest, (floor - Space.xxs - wordsHeight) / (1.6 + Self.wordsBelow))
        guard radius >= Self.smallestRadius else {
            let top = Space.m
            stage.words = CGRect(
                x: Space.textEdge, y: top,
                width: wordsWidth(from: Space.textEdge), height: max(floor - top, 0)
            )
            return stage
        }
        stage.radius = radius
        let centreY = Space.xxs + 1.6 * radius
        let stemTop = centreY - 1.16 * radius
        stage.stem = CGRect(x: Space.textEdge, y: stemTop, width: stemWidth(radius), height: floor - stemTop)
        stage.centre = CGPoint(x: stage.stem.midX + 1.13 * radius, y: centreY)
        let top = centreY + Self.wordsBelow * radius
        stage.words = CGRect(
            x: wordsX(radius), y: top, width: wordsWidth(from: wordsX(radius)), height: max(floor - top, 0)
        )
        return stage
    }

    /// The letter on the left, words and button on the right.
    private func sideways(in size: CGSize, words: LayoutSubview, actions: LayoutSubview) -> Stage {
        var stage = Stage()
        let floor = size.height - Space.xs
        let radius = min((floor - Space.xxs) / 2.9, 84)
        let hasLetter = radius >= Self.smallestRadius
        if hasLetter {
            stage.radius = radius
            stage.centre.y = Space.xxs + 1.6 * radius
            let stemTop = stage.centre.y - 1.16 * radius
            stage.stem = CGRect(x: Space.textEdge, y: stemTop, width: stemWidth(radius), height: floor - stemTop)
            stage.centre.x = stage.stem.midX + 1.13 * radius
        }

        let x = hasLetter ? max(stage.centre.x + 1.5 * radius, 0.38 * size.width) : Space.textEdge
        let width = size.width - x - Space.textEdge
        let actionsWidth = min(width, 340)
        let actionsHeight = height(actions, width: actionsWidth)
        let gap = actionsHeight > 0 ? Space.s : 0
        let room = max(floor - Space.xs - actionsHeight - gap, 0)
        let wordsHeight = min(height(words, width: width), room)
        let top = Space.xs + (room - wordsHeight) / 2
        stage.words = CGRect(x: x, y: top, width: width, height: wordsHeight)
        stage.actions = CGRect(x: x, y: top + wordsHeight + gap, width: actionsWidth, height: actionsHeight)
        return stage
    }
}

/// An answer in the big voice. It keeps to the width there is: "Not blocked." takes two
/// lines, the shorter ones shrink a little where they have to. On an iPhone on its side
/// height is what is missing, and every answer takes one smaller line.
struct AnswerWord: View {
    let word: String
    var color = Color.word

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    private var isLow: Bool { verticalSizeClass == .compact }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(lines, id: \.self) { GiantWord($0, size: isLow ? 46 : BigStyle.answer.size) }
        }
        // Larger, even one word would have to shrink again on a small iPhone.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .foregroundStyle(color)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: word))
        .accessibilityAddTraits(.isHeader)
    }

    private var lines: [String] {
        word.count > 11 && !isLow ? word.split(separator: " ").map(String.init) : [word]
    }
}
