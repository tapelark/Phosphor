import SwiftUI

/// The moments at which something moves. Everything that moves is the light or the firefly.
enum MotionMoment {
    case comesOn, pauses, notch, kindSwitched, answer, press

    fileprivate var animation: Animation {
        switch self {
        case .comesOn: .spring(response: 0.55, dampingFraction: 0.72)
        case .pauses: .smooth(duration: 0.42)
        case .notch: .smooth(duration: 0.16)
        case .kindSwitched: .easeOut(duration: 0.3)
        case .answer: .snappy(duration: 0.26)
        case .press: .smooth(duration: 0.16)
        }
    }
}

/// Reads Reduce Motion, Low Power Mode and the scene phase. Hold it in a view:
///
///     private let motion = Motion()
///     ...
///     .animation(motion.animation(.answer), value: answer)
@MainActor
struct Motion: @MainActor DynamicProperty {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var power = PowerMonitor.shared

    /// Positions must not move; cross-fade instead.
    var isReduced: Bool { reduceMotion }

    /// Whether anything may move without being touched: blinking, breathing, looking around.
    var allowsIdleMotion: Bool {
        !reduceMotion && !power.isLowPower && scenePhase == .active && !ScreenshotMode.isStill
    }

    /// The curve for a moment. A short cross-fade with Reduce Motion, nothing in Low
    /// Power Mode.
    func animation(_ moment: MotionMoment) -> Animation? {
        if power.isLowPower { return nil }
        return reduceMotion ? .easeInOut(duration: 0.2) : moment.animation
    }
}

@Observable
@MainActor
final class PowerMonitor {
    static let shared = PowerMonitor()

    private(set) var isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled

    private init() {
        Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSProcessInfoPowerStateDidChange).map({ _ in () }) {
                self?.isLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            }
        }
    }
}

/// A list of numbers SwiftUI can interpolate.
struct AnimatableNumbers: VectorArithmetic, Sendable {
    var values: [Double]

    init(_ values: [Double] = []) { self.values = values }

    static let zero = AnimatableNumbers()

    // `zero` has no elements, so the shorter side counts as zeros.
    private static func combine(_ a: Self, _ b: Self, _ op: (Double, Double) -> Double) -> Self {
        Self((0..<max(a.values.count, b.values.count)).map { index in
            op(index < a.values.count ? a.values[index] : 0, index < b.values.count ? b.values[index] : 0)
        })
    }

    static func + (a: Self, b: Self) -> Self { combine(a, b, +) }
    static func - (a: Self, b: Self) -> Self { combine(a, b, -) }
    mutating func scale(by factor: Double) { values = values.map { $0 * factor } }
    var magnitudeSquared: Double { values.reduce(0) { $0 + $1 * $1 } }
}
