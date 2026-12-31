import SwiftUI

/// How it works, pushed from Settings. The only place with the technical words, and those
/// stay closed until somebody asks.
struct HowItWorksScreen: View {
    @Environment(AppModel.self) private var model
    @State private var isCurious = false
    private let motion = Motion()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                BigText("How it works", .title)
                    .foregroundStyle(.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Space.textEdge)
                Wire()
                    .padding(.top, Space.l)
                    .padding(.bottom, Space.xl)
                VStack(alignment: .leading, spacing: 28) {
                    part("It knows addresses.", "Ads, trackers and harmful sites come from known addresses. Phosphor carries 159,000+ of them in five public lists.")
                    part("Your \(model.device.name) checks first.", "Almost every address is clearly not on a list. It loads, and nothing is sent anywhere.")
                    part("Sometimes it asks.", "If an address might be on a list, your \(model.device.name) sends our server a sealed question. The server works out the answer without being able to read the question or the answer.")
                    part("We don\u{2019}t see who asked.", "The question goes through an Apple relay that hides your internet address from us.")
                    part("What still gets through.", model.device == .mac
                        ? "Everything in Chrome, Firefox and other browsers that do their own networking. In Safari, ads from the same address as the page and most ads inside videos."
                        : "Ads from the same address as the page, most ads inside videos, and ads in apps that do their own networking.")
                    Hairline()
                    curious
                }
                .padding(.horizontal, Space.textEdge)
                .padding(.bottom, Space.xxl)
            }
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(.page)
        .navigationTitle("How it works")
        .toolbarTitleDisplayMode(.inline)
        // The title above scrolls; the bar's is for VoiceOver and the back button.
        .toolbar { ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) } }
    }

    private func part(_ title: LocalizedStringResource, _ text: LocalizedStringResource) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            BigText(title, .name)
                .accessibilityAddTraits(.isHeader)
            Text(text)
        }
        .foregroundStyle(.text)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var curious: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Button {
                withAnimation(motion.animation(.kindSwitched)) { isCurious.toggle() }
            } label: {
                HStack {
                    BigText("For the curious", .name)
                        .foregroundStyle(.text)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.body.weight(.bold))
                        .foregroundStyle(.text2)
                        .rotationEffect(.degrees(isCurious ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityValue(isCurious ? "Open" : "Closed")
            if isCurious {
                VStack(alignment: .leading, spacing: Space.xxs) {
                    Text("The first check is a Bloom filter. The sealed question is Private Information Retrieval with homomorphic encryption, sent over Oblivious HTTP. The blocking itself is done by \(model.device.system), through NEURLFilter. All our code is open for anyone to read.")
                        .foregroundStyle(.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Link(destination: WebPage.source) { UnderlinedLabel("Read the code") }
                }
                .transition(.opacity)
            }
        }
    }
}

/// The stem lies down and becomes the wire. The firefly sits on it and looks the other way:
/// it does not see which sites are opened.
private struct Wire: View {
    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0

    var body: some View {
        let radius = 50 * min(scale, 1.4)
        ZStack(alignment: .leading) {
            Circle()
                .fill(.ring1)
                // As far as the antennae reach, which disappear on a dark ground.
                .frame(width: 3.3 * radius, height: 3.3 * radius)
                .offset(x: Space.textEdge - 0.65 * radius)
            Rectangle()
                .fill(.perch)
                .frame(height: 0.54 * radius)
                // From edge to edge, however wide the window is.
                .padding(.horizontal, -1000)
                .offset(y: 0.72 * radius)
            FireflyView(pose: .away, radius: radius)
                .offset(x: Space.textEdge)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}
