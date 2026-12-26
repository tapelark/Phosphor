import PhosphorShared
import SwiftUI

/// The app after setup: tabs in a narrow window, two panes in a wide one.
///
/// What is open lives in `AppModel`, so folding the window changes the layout only.
struct MainView: View {
    @Bindable var model: AppModel

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var width: CGFloat?
    @State private var top: CGFloat = 0

    /// From here on there is room for two panes. An iPhone on its side is wider, but too
    /// low for them.
    private static let wideWidth: CGFloat = 700

    var body: some View {
        ZStack {
            // Before the width is known, the colour of the launch screen.
            Color.groundOn.ignoresSafeArea()
            if let width {
                if width >= Self.wideWidth, verticalSizeClass == .regular {
                    TwoPanes(model: model, width: width, top: top)
                        .onAppear { model.foldChanged(isWide: true) }
                } else {
                    Tabs(model: model)
                        // An iPad shows its tabs at the top unless the window says compact.
                        .environment(\.horizontalSizeClass, .compact)
                        .onAppear { model.foldChanged(isWide: false) }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing
        } action: { width = $0 }
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.top) { top = $0 }
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .allowSite: AllowSiteScreen()
                case .settings: SettingsStack(model: model)
                }
            }
            .paywall(over: .sheet, model: model)
            .environment(model)
            .tint(.accent)
        }
        .fullScreenCover(isPresented: $model.isCheckPresented) {
            CheckSiteScreen()
                .paywall(over: .check, model: model)
                .environment(model)
                .tint(.accent)
        }
        .task { await model.openPaywallWithoutPlan() }
    }
}

// MARK: - Narrow

private struct Tabs: View {
    @Bindable var model: AppModel

    /// Drawn into a plain image. The tab bar fills symbols, now and then only some of the
    /// time, and a filled gear is a dark blot next to the other two.
    private static let gear: UIImage = {
        // A fixed size, as the system gives the others: the bar does not grow with the text.
        let configuration = UIImage.SymbolConfiguration(pointSize: 22, weight: .medium, scale: .medium)
        guard let symbol = UIImage(systemName: "gearshape", withConfiguration: configuration) else { return UIImage() }
        return UIGraphicsImageRenderer(size: symbol.size)
            .image { _ in symbol.draw(at: .zero) }
            .withRenderingMode(.alwaysTemplate)
    }()

    var body: some View {
        TabView(selection: $model.tab) {
            Tab("Home", systemImage: "house.fill", value: AppTab.home) {
                HomeScreen()
            }
            Tab("Blocking", systemImage: "nosign", value: AppTab.blocking) {
                NavigationStack(path: $model.blockingPath) {
                    BlockingScreen()
                        .navigationDestination(for: FilterCategory.self) { CategoryDetailScreen(kind: $0) }
                }
            }
            Tab(value: AppTab.settings) {
                SettingsStack(model: model)
            } label: {
                Label { Text("Settings") } icon: { Image(uiImage: Self.gear) }
            }
        }
        .tabViewBottomAccessory {
            CheckAccessory { model.openCheck() }
        }
    }
}

/// "Check a site", above the tab bar on every tab.
private struct CheckAccessory: View {
    let action: () -> Void
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.s) {
                Image(systemName: "magnifyingglass")
                    .fontWeight(.medium)
                Text("Check a site")
                    .fontWeight(.semibold)
                Spacer(minLength: Space.xs)
                if placement != .inline {
                    Text("Is it blocked?")
                        .font(.subheadline)
                        .foregroundStyle(.text2)
                }
            }
            .lineLimit(1)
            .foregroundStyle(.text)
            // The system gives this a fixed height, like the tab bar under it.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            .padding(.horizontal, Space.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Check a site")
        .accessibilityHint("Is it blocked?")
        .accessibilityShowsLargeContentViewer {
            Label("Check a site", systemImage: "magnifyingglass")
        }
    }
}

/// Settings with the pages inside it: a tab when narrow, a sheet when wide.
private struct SettingsStack: View {
    @Bindable var model: AppModel

    var body: some View {
        NavigationStack(path: $model.settingsPath) {
            SettingsScreen()
                .navigationDestination(for: SettingsRoute.self) { route in
                    switch route {
                    case .howItWorks: HowItWorksScreen()
                    case .credits: CreditsScreen()
                    case .licence(let licence): LicenceScreen(licence: licence)
                    }
                }
        }
    }
}

// MARK: - Wide

/// Keeps the back button out of the panel's round corner. Pages in the panel count it in
/// their margins.
enum PanelInset {
    static let width: CGFloat = 10
}

private struct TwoPanes: View {
    @Bindable var model: AppModel
    let width: CGFloat
    /// The height of the status bar. The panel begins below it, or its edge would run
    /// through the clock and the battery.
    let top: CGFloat

    @Environment(\.colorScheme) private var colorScheme

    /// How far the panel stays away from the window's edges.
    private static let margin: CGFloat = 16

    private var homeWidth: CGFloat { max((width * 0.372).rounded(), 340) }

    var body: some View {
        HStack(spacing: 0) {
            HomeScreen()
                .environment(\.statusIsPane, true)
                .environment(\.statusGroundBleed, width - homeWidth)
                .frame(width: homeWidth)
                .zIndex(0)
            panel
                .padding(.top, max(Self.margin, top + 2))
                .padding(.bottom, Self.margin)
                .padding(.trailing, Self.margin)
                .ignoresSafeArea(.container)
                .zIndex(1)
        }
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: width < 1100 ? 30 : Corner.panel, style: .continuous)
    }

    private var panel: some View {
        NavigationStack(path: $model.blockingPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: Space.m) {
                        CheckSitePanel()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Settings", systemImage: "gearshape") { model.showSettings() }
                            .labelStyle(.iconOnly)
                            .buttonStyle(RoundButtonStyle(background: .surface, size: 52))
                            .padding(.top, 3)
                    }
                    BlockingPanel()
                }
                .frame(maxWidth: 820)
                .padding(.horizontal, (width < 1100 ? Space.l : 36) - PanelInset.width)
                .padding(.top, 28 - PanelInset.width)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background(.panel)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: FilterCategory.self) { CategoryDetailScreen(kind: $0) }
        }
        .padding([.top, .horizontal], PanelInset.width)
        .background(.panel)
        .clipShape(shape)
        .overlay {
            // The dark grounds come close to the panel's colour, the paused one above all.
            if colorScheme == .dark { shape.strokeBorder(.line).allowsHitTesting(false) }
        }
    }
}
