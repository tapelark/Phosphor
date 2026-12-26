import SwiftUI
import TipKit

/// Says once that the firefly can be slid, the third time the app is opened.
struct SlideTip: Tip {
    static let appOpened = Event(id: "appOpened")

    var title: Text { Text("Slide the firefly down to pause.") }

    var rules: [Rule] {
        #Rule(Self.appOpened) { $0.donations.count >= 3 }
    }

    var options: [any TipOption] {
        MaxDisplayCount(1)
    }

    /// Runs once, when Home first asks for it. In screenshots the tip is there or not by
    /// state, whatever was counted before.
    @MainActor static let isSetUp: Bool = {
        if ScreenshotMode.isActive {
            guard ScreenshotMode.state == "tip" else { return false }
            Tips.showTipsForTesting([SlideTip.self])
        }
        do {
            try Tips.configure()
            return true
        } catch {
            AppModel.logger.error("Tips are not available: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }()

    @MainActor private static var isOpening = true

    /// Counts how often the app is opened, from the start or from the background. A glance at
    /// Control Center does not count.
    @MainActor static func phaseChanged(to phase: ScenePhase) {
        if phase == .background { isOpening = true }
        guard phase == .active, isOpening else { return }
        isOpening = false
        if isSetUp { Task { await appOpened.donate() } }
    }
}

/// The tip, next to the notches on the stem. The firefly dips a little to show what is meant.
struct SlideTipView: View {
    @Binding var dip: CGFloat?

    private let motion = Motion()
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.statusSizes) private var sizes

    init(dip: Binding<CGFloat?>) { _dip = dip }

    var body: some View {
        // VoiceOver has its own way to pause, and there is no stem at the largest text sizes.
        if SlideTip.isSetUp, !isVoiceOverOn, !sizes.isScrolling {
            TipView(SlideTip())
                .tipViewStyle(SlideTipStyle(appeared: showTheWay))
                .tipBackground(.clear)
        }
    }

    private func showTheWay() async {
        guard motion.allowsIdleMotion else { return }
        try? await Task.sleep(for: .seconds(0.9))
        guard !Task.isCancelled, dip == nil else { return }
        dip = 0
        withAnimation(.smooth(duration: 0.4)) { dip = 0.09 }
        try? await Task.sleep(for: .seconds(0.45))
        guard dip != nil else { return }
        withAnimation(motion.animation(.comesOn)) { dip = 0 }
        try? await Task.sleep(for: .seconds(0.8))
        if dip == 0 { dip = nil }
    }
}

private struct SlideTipStyle: TipViewStyle {
    let appeared: () async -> Void

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: Space.xs) {
            Image(systemName: "arrow.down")
                .fontWeight(.semibold)
                .accessibilityHidden(true)
            configuration.title?
                .fontWeight(.medium)
                .fixedSize(horizontal: false, vertical: true)
            Button("Close", systemImage: "xmark") { configuration.tip.invalidate(reason: .tipClosed) }
                .labelStyle(.iconOnly)
                .fontWeight(.semibold)
                .foregroundStyle(.text2)
                .buttonStyle(.plain)
                .frame(width: 32, height: 32)
                .contentShape(.rect.inset(by: -8))
        }
        .font(.subheadline)
        .foregroundStyle(.text)
        .padding(.leading, Space.s)
        .padding(.trailing, Space.xxs)
        .padding(.vertical, 6)
        .background(.button2, in: .rect(cornerRadius: 22))
        .overlay { RoundedRectangle(cornerRadius: 22).strokeBorder(.button2Line) }
        .task { await appeared() }
    }
}
