import PhosphorShared
import SwiftUI

/// The first screen: what this is, what it costs, and one button.
struct WelcomeScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// What came of "Restore purchase".
    @State private var notice = PaywallCase.plans
    @State private var isRestoring = false
    /// The status bar's height, without the navigation bar below it.
    @State private var top: CGFloat = 0

    private var ground: Color { colorScheme == .dark ? .page : .raspberry }

    var body: some View {
        // The bar itself is empty. It is here because only a bar can ask for white
        // status bar text, which the raspberry needs in light mode too.
        NavigationStack {
            GeometryReader { geometry in
                let isLarge = geometry.size.width >= 600 && geometry.size.height >= 600
                letter
                    .environment(\.statusIsPane, isLarge)
                    // The sentence ends about where the button does.
                    .frame(maxWidth: isLarge ? 556 : .infinity)
                    .frame(maxWidth: .infinity)
            }
            .safeAreaPadding(.top, top)
            .ignoresSafeArea(.container, edges: .top)
            .background(ground, ignoresSafeAreaEdges: .all)
            .toolbar { ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) } }
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { top = $0 }
        .purchaseAlerts($notice, restore: restore) { model.beginSetup() }
        // Not `task`: going on to setup must not cancel it half way.
        .onAppear { Task { await model.loadOffers() } }
    }

    private var letter: some View {
        StatusLayout(figure: StatusFigure(ground: ground, light: .halo(halo))) {
            WelcomeWords()
            if dynamicTypeSize.isAccessibilitySize {
                price
                restoreButton
            }
        } actions: {
            Button("Get started", action: start)
                .buttonStyle(.phosphorMainOnRaspberry)
                .keyboardShortcut(.defaultAction)
            if !dynamicTypeSize.isAccessibilitySize {
                VStack(spacing: 0) {
                    price
                        .multilineTextAlignment(.center)
                        .padding(.top, Space.xxs)
                    restoreButton
                }
            }
        }
    }

    private var halo: Color {
        colorScheme == .dark ? .raspberry : .raspberry.mix(with: .white, by: 0.15, in: .device)
    }

    private var price: some View {
        // Room for the two lines while the App Store is being asked, so that nothing jumps.
        Text(verbatim: summary)
            .font(.callout.weight(.medium))
            .foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var summary: String {
        guard let summary = model.offers.summary else { return " \n " }
        return dynamicTypeSize.isAccessibilitySize ? summary : summary.replacing(" or ", with: "\nor ")
    }

    private var restoreButton: some View {
        Button(action: restore) {
            if isRestoring {
                ProgressView().tint(.white).accessibilityLabel("One moment")
            } else {
                Text("Restore purchase")
            }
        }
        .buttonStyle(LinkButtonStyle(color: .white))
        .disabled(isRestoring)
    }

    private func start() {
        Task {
            // Whether there is a plan decides where setup begins.
            if !model.isDemo, !model.hasCheckedPlan { await model.updatePlan() }
            model.beginSetup()
        }
    }

    private func restore() {
        guard !isRestoring else { return }
        isRestoring = true
        Task {
            notice = await model.restorePlan()
            isRestoring = false
        }
    }
}

private struct WelcomeWords: View {
    @Environment(\.statusSizes) private var sizes
    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0
    @State private var width: CGFloat?

    private let title = String(localized: "Light on.\nAds off.")

    /// As large as fits. `minimumScaleFactor` would not do: the text renderer that keeps the
    /// letters whole draws them in the size they had before it.
    private var titleSize: CGFloat {
        let full = (sizes.isLarge ? 88 : sizes.isSideways ? 56 : 64) * scale
        guard let width else { return full }
        return min(full, full * width / BigFont.width(of: title, size: full))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: sizes.isLarge ? 30 : 20) {
            Text(verbatim: title)
                .font(BigFont.canDraw(title)
                    ? .custom(BigFont.name, fixedSize: titleSize)
                    : .system(size: titleSize, weight: .black, design: .rounded))
                .tracking(titleSize * BigFont.tracking)
                .tightLines(0.92, size: titleSize)
                .fixedSize()
                .accessibilityAddTraits(.isHeader)
            Text(Device.current == .mac
                ? "An ad blocker for Safari and some other apps, but not Chrome or Firefox. No VPN, no\u{00A0}account."
                : "An ad blocker for Safari and many of your apps. No VPN, no\u{00A0}account.")
                .font(sizes.isLarge ? .title2.weight(.medium) : .body.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
                // Two full lines on most phones, with nothing to spare. The smallest needs three.
                .padding(.trailing, sizes.isScrolling || sizes.textWidth < 260 ? 0 : -8)
        }
        .foregroundStyle(.white)
        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}
