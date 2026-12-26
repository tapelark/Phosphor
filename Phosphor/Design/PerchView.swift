import SwiftUI

/// The stem of the p. The firefly sits on it, and it doubles as the tool: it shows where
/// to stop a slide and how much of a pause is left. For a stem with lamps or steps beside
/// rows of text, see `PerchList`.
struct PerchView: View {
    enum Marks: Equatable {
        case none
        /// Dots at these heights, 0 at the top and 1 at the bottom. The selected one is lit.
        case notches([CGFloat], selected: Int? = nil)
        /// A bar that empties from the top; 1 is full.
        case remaining(CGFloat)
    }

    var marks = Marks.none

    /// Where the notches rest while nothing is being slid.
    nonisolated static let restingNotches: [CGFloat] = [0.585, 0.73, 0.875]

    var body: some View {
        PerchDrawing(
            positions: positions,
            notchOpacity: notches == nil ? 0 : 1,
            selected: selected,
            bar: remaining ?? 0,
            barOpacity: remaining == nil ? 0 : 1
        )
        .accessibilityHidden(true)
    }

    private var notches: [CGFloat]? {
        if case .notches(let positions, _) = marks { return positions }
        return nil
    }

    private var positions: [CGFloat] { notches ?? Self.restingNotches }

    private var selected: Int? {
        if case .notches(_, let selected) = marks { return selected }
        return nil
    }

    private var remaining: CGFloat? {
        if case .remaining(let share) = marks { return min(max(share, 0), 1) }
        return nil
    }
}

private struct PerchDrawing: View, Animatable {
    var positions: [CGFloat]
    var notchOpacity: CGFloat
    let selected: Int?
    var bar: CGFloat
    var barOpacity: CGFloat

    nonisolated var animatableData: AnimatableNumbers {
        get { AnimatableNumbers(([notchOpacity, bar, barOpacity] + positions).map(Double.init)) }
        set {
            let v = newValue.values.map { CGFloat($0) }
            guard v.count >= 3 else { return }
            (notchOpacity, bar, barOpacity) = (v[0], v[1], v[2])
            positions = Array(v.dropFirst(3))
        }
    }

    // Half circles, not the softer curve capsules have by default: the stem belongs to a
    // letter whose other half is a circle.
    private let shape = Capsule(style: .circular)

    var body: some View {
        Canvas { context, size in
            context.fill(shape.path(in: CGRect(origin: .zero, size: size)), with: .color(.perch))
            let middle = size.width / 2

            if notchOpacity > 0 {
                var context = context
                context.opacity = notchOpacity
                let radius = max(size.width * 0.0625, 4)
                for (index, position) in positions.enumerated() {
                    let isSelected = index == selected
                    let r = isSelected ? radius * 1.5 : radius
                    let dot = CGRect(x: middle - r, y: position * size.height - r, width: 2 * r, height: 2 * r)
                    context.fill(Path(ellipseIn: dot), with: .color(isSelected ? .perchFill : .perchMark))
                }
            }

            if barOpacity > 0 {
                var context = context
                context.opacity = barOpacity
                let width = size.width * 0.194
                let inset = size.width * 0.28
                let track = CGRect(x: middle - width / 2, y: inset, width: width, height: max(size.height - 2 * inset, width))
                context.fill(shape.path(in: track), with: .color(.perchMark.opacity(0.55)))
                let height = max(track.height * bar, width)
                let left = CGRect(x: track.minX, y: track.maxY - height, width: width, height: height)
                context.fill(shape.path(in: left), with: .color(.perchFill))
            }
        }
    }
}

// MARK: - Lamps

/// A light on the stem: a kind of thing that is on, a step, a day of the free week.
struct LampView: View {
    enum Mark: Equatable {
        case lit
        case unlit
        /// Lit, with a tick.
        case done
        /// Unlit, with the number of a step.
        case number(Int)
    }

    let mark: Mark
    var radius: CGFloat = 14

    private let motion = Motion()
    @Environment(\.colorScheme) private var colorScheme

    init(_ mark: Mark, radius: CGFloat = 14) {
        self.mark = mark
        self.radius = radius
    }

    /// A lamp for a switch.
    init(isLit: Bool, radius: CGFloat = 14) {
        self.init(isLit ? .lit : .unlit, radius: radius)
    }

    private var isLit: Bool { mark == .lit || mark == .done }

    var body: some View {
        ZStack {
            Circle()
                .strokeBorder(.perchRing, lineWidth: radius * 0.21)
                .frame(width: 2 * radius, height: 2 * radius)
                .opacity(isLit ? 0 : 1)
            Circle()
                .fill(colorScheme == .dark ? Color.raspberry : .ring1)
                .opacity(isLit ? 0.28 : 0)
                .frame(width: 2 * radius * 1.35, height: 2 * radius * 1.35)
            Circle()
                .fill(.glow)
                .frame(width: 2 * radius, height: 2 * radius)
                .opacity(isLit ? 1 : 0)
            if mark == .done {
                Image(systemName: "checkmark")
                    .font(.system(size: radius * 0.95, weight: .heavy))
                    .foregroundStyle(.ink)
            }
            if case .number(let number) = mark {
                Text(verbatim: "\(number)")
                    .font(.system(size: radius, weight: .bold))
                    .foregroundStyle(colorScheme == .dark ? Color.ink : .petal)
            }
        }
        .frame(width: 2 * radius, height: 2 * radius)
        .animation(motion.animation(.kindSwitched), value: mark)
        .accessibilityHidden(true)
    }
}

// MARK: - Rows beside a stem

/// Rows with a stem behind their left edge. The stem is as tall as the rows, whatever the
/// text size, and every lamp stays level with its row.
///
///     PerchList {
///         PerchRow(.lit) { Text("Ads") }
///         PerchRow(.unlit) { Text("Trackers") }
///     }
struct PerchList<Content: View>: View {
    var width: CGFloat = 46
    @ViewBuilder let content: Content

    init(width: CGFloat = 46, @ViewBuilder content: () -> Content) {
        self.width = width
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .environment(\.perchWidth, width)
            .background(alignment: .leading) { PerchView().frame(width: width) }
    }
}

struct PerchRow<Mark: View, Content: View>: View {
    private let mark: Mark
    private let content: Content
    private let spacing: CGFloat
    private let alignment: VerticalAlignment
    @Environment(\.perchWidth) private var perchWidth

    /// `mark` is anything that sits on the stem: a lamp, or the firefly itself.
    init(
        alignment: VerticalAlignment = .center,
        spacing: CGFloat = 17,
        @ViewBuilder mark: () -> Mark,
        @ViewBuilder content: () -> Content
    ) {
        self.alignment = alignment
        self.spacing = spacing
        self.mark = mark()
        self.content = content()
    }

    var body: some View {
        HStack(alignment: alignment, spacing: spacing) {
            mark.frame(width: perchWidth)
            content.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension PerchRow where Mark == LampView {
    init(_ lamp: LampView.Mark, radius: CGFloat = 14, spacing: CGFloat = 17, @ViewBuilder content: () -> Content) {
        self.init(spacing: spacing, mark: { LampView(lamp, radius: radius) }, content: content)
    }
}

extension EnvironmentValues {
    @Entry fileprivate var perchWidth: CGFloat = 46
}
