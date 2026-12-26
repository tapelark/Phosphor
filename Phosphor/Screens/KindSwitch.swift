import PhosphorShared
import SwiftUI

/// The switch for one kind of thing. It only switches; dangerous and adult sites ask
/// before they are let through.
struct KindSwitch: View {
    let kind: FilterCategory
    /// Shows "Block trackers" beside the switch. VoiceOver reads it either way.
    var showsLabel = false

    @Environment(AppModel.self) private var model
    @State private var isAsking = false

    private var title: String { "Block \(kind.nameInSentence)" }

    /// Off while the question is open, as the user left it. The lamp beside it goes out
    /// only with the answer.
    private var isOn: Binding<Bool> {
        Binding {
            model.isBlocking(kind) && !isAsking
        } set: { isOn in
            if !isOn, kind.asksBeforeSwitchingOff {
                isAsking = true
            } else {
                model.setBlocking(isOn, for: kind)
            }
        }
    }

    var body: some View {
        Group {
            if showsLabel {
                Toggle(isOn: isOn) {
                    Text(title)
                        .fontWeight(.semibold)
                        .foregroundStyle(.text)
                }
                .tint(.switchOn)
            } else {
                Toggle(title, isOn: isOn)
                    .labelsHidden()
                    .phosphorSwitch(isOn: isOn.wrappedValue)
            }
        }
        .alert("Stop blocking \(kind.nameInSentence)?", isPresented: $isAsking) {
            Button("Stop blocking", role: .destructive) { model.setBlocking(false, for: kind) }
            Button("Keep blocking", role: .cancel) {}
        } message: {
            Text("They\u{2019}ll open like any other site.")
        }
    }
}
