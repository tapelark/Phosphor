import PhosphorShared
import SwiftUI

/// The light around the firefly.
///
/// While protection is on it is made of what is blocked: four rings for four kinds of
/// thing, ads innermost. Switch one off and its ring goes out. It is a picture of the
/// switches, never of results.
struct RingsView: View {
    enum Light: Equatable {
        case rings(Set<FilterCategory>)
        /// One soft disc, for every state in which nothing is being blocked.
        case halo(Color)
    }

    /// Outer edges in R, the firefly's radius.
    static let reach: [CGFloat] = [1.66, 2.35, 3.15, 4.1]
    /// The side of the view, in R. The firefly's centre is its centre.
    nonisolated static let boxScale: CGFloat = 8.2

    let light: Light
    /// Nil takes the size from the space the view is given.
    var radius: CGFloat?
    var isBreathing = false

    private let motion = Motion()
    @State private var breath: CGFloat = 1
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme

    private static let colors: [Color] = [.ring1, .ring2, .ring3, .ring4]

    var body: some View {
        GeometryReader { geometry in
            let unit = geometry.size.width / Self.boxScale
            ZStack {
                ForEach([3, 2, 1], id: \.self) { index in
                    disc(index, unit: unit, color: Self.colors[index], isLit: isLit(index))
                }
                disc(0, unit: unit, color: innerColor, isLit: true)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: radius.map { $0 * Self.boxScale }, height: radius.map { $0 * Self.boxScale })
        .scaleEffect(breath)
        .task(id: isBreathing && motion.allowsIdleMotion) {
            if isBreathing, motion.allowsIdleMotion {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) { breath = 1.03 }
            } else {
                withAnimation(.easeOut(duration: 0.3)) { breath = 1 }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func disc(_ index: Int, unit: CGFloat, color: Color, isLit: Bool) -> some View {
        Circle()
            .fill(color)
            .frame(width: 2 * Self.reach[index] * unit, height: 2 * Self.reach[index] * unit)
            .scaleEffect(isLit ? 1 : 0.72)
            .opacity(isLit ? 1 : 0)
            // From the inside out, one after the other.
            .animation(motion.animation(.comesOn)?.delay(isLit ? 0.09 * Double(index) : 0), value: isLit)
    }

    private func isLit(_ index: Int) -> Bool {
        // Many rings behind text are what Increase Contrast asks to avoid.
        guard contrast != .increased, case .rings(let kinds) = light else { return false }
        return kinds.contains(FilterCategory.allCases[index])
    }

    private var innerColor: Color {
        switch light {
        case .halo(let color): return color
        case .rings(let kinds):
            if kinds.contains(.ads) { return .ring1 }
            // On a dark ground the firefly's dark head needs something to stand out from,
            // so the place of the innermost ring dims but never goes out.
            return colorScheme == .dark ? .haloPaused : .ring2.opacity(kinds.isEmpty ? 0.5 : 1)
        }
    }
}
