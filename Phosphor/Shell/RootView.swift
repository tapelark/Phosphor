import PhosphorShared
import SwiftUI

/// The window: welcome, setup or the app itself, and what can open over all of them.
struct RootView: View {
    @Bindable var model: AppModel

    private let motion = Motion()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch model.stage {
            case .welcome: WelcomeScreen()
            case .setup: SetupScreen()
            case .main: MainView(model: model)
            }
        }
        .transition(.opacity)
        .animation(motion.animation(.pauses), value: model.stage)
        .paywall(over: .window, model: model)
        .environment(model)
        .tint(.accent)
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active: Task { await model.becameActive() }
            case .background: model.enteredBackground()
            default: break
            }
        }
        .task(id: scenePhase == .active) {
            if scenePhase == .active { await model.keepCurrent() }
        }
        .onChange(of: model.subscription.isSubscribed) {
            Task { await model.subscriptionChanged() }
        }
        .modifier(StateFeedback(model: model))
    }
}

/// Tells people about a change of state who are not looking at the firefly.
private struct StateFeedback: ViewModifier {
    let model: AppModel

    /// Nil until the first state is known: opening the app is not a change.
    private var kind: ProtectionState.Kind? {
        model.stage == .main && model.isReady ? model.state.kind : nil
    }

    func body(content: Content) -> some View {
        content
            .sensoryFeedback(trigger: kind) { old, new in
                guard old != nil else { return nil }
                switch new {
                case .on where old != .pausing: return .success
                case .stuck: return .warning
                default: return nil
                }
            }
            .onChange(of: kind) { old, new in
                guard old != nil, new != nil else { return }
                AccessibilityNotification.Announcement(model.state.headline).post()
            }
    }
}

extension View {
    /// Lets the paywall open from this layer whenever it is the topmost one.
    func paywall(over layer: AppModel.Layer, model: AppModel) -> some View {
        sheet(isPresented: Binding(
            get: { model.isPaywallPresented && model.topLayer == layer },
            // While another layer is on top this one reads false without having been closed.
            set: { if !$0, model.topLayer == layer { model.isPaywallPresented = false } }
        )) {
            Task { await model.paywallClosed() }
        } content: {
            PaywallScreen()
                .environment(model)
                .tint(.accent)
        }
    }
}

/// Menu bar and keyboard on iPad.
struct AppCommands: Commands {
    let model: AppModel

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button("Settings") { model.showSettings() }
                .keyboardShortcut(",")
                .disabled(!model.canOpenMore || model.isCheckPresented)
        }
        // Command-P belongs to Pause; there is nothing to print.
        CommandGroup(replacing: .printItem) {}
        CommandMenu("Protection") {
            Button("Check a Site") { model.openCheck() }
                .keyboardShortcut("f")
                .disabled(!model.canOpenMore)
            Divider()
            ForEach(PauseLength.allCases, id: \.self) { length in
                Button("Pause for \(length == .restOfToday ? "the Rest of Today" : length.title)") {
                    model.pause(for: length)
                }
                .keyboardShortcut(length == .fifteenMinutes ? KeyboardShortcut("p") : nil)
            }
            .disabled(model.stage != .main || !model.state.canPause)
            Button("Turn Back On") { model.perform(.turnBackOn) }
                .disabled(model.stage != .main || model.state.kind != .paused)
        }
    }
}
