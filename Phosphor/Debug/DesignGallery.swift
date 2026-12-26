#if DEBUG
import PhosphorShared
import SwiftUI

/// Every part of the design on one page, to compare with the reference drawings.
/// `PHOSPHOR_SCREENSHOT=gallery`, with `PHOSPHOR_STATE` `poses`, `parts` or `type`.
struct DesignGallery: View {
    let page: String
    @State private var isOn = true
    @State private var drowsiness: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                switch page {
                case "parts": parts
                case "type": type
                default: poses
                }
            }
            .padding(Space.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.page)
    }

    // MARK: - Poses

    @ViewBuilder
    private var poses: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Space.s)], spacing: Space.m) {
            ForEach(FireflyPose.allCases, id: \.self) { pose in
                tile(pose.rawValue, halo: halo(for: pose)) { FireflyView(pose: pose, radius: 30) }
            }
        }
        Text("Falling asleep").font(.headline).foregroundStyle(.text)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: Space.s)], spacing: Space.m) {
            ForEach([0.0, 0.25, 0.46, 0.73, 0.9, 1], id: \.self) { amount in
                tile("\(Int(amount * 100))%", halo: .ring1) { FireflyView(pose: .on, radius: 30, drowsiness: amount) }
            }
        }
        Slider(value: $drowsiness)
        FireflyView(pose: isOn ? .on : .paused, radius: 60, drowsiness: drowsiness > 0 ? drowsiness : nil, blinks: true)
            .padding(60)
            .background(.ring1, in: .circle)
            .onTapGesture { withAnimation(.spring(response: 0.55, dampingFraction: 0.72)) { isOn.toggle() } }
    }

    private func halo(for pose: FireflyPose) -> Color {
        switch pose {
        case .paused: .haloPaused
        case .off: .haloOff
        case .starting: .haloStarting
        default: .ring1
        }
    }

    private func tile(_ name: String, halo: Color, @ViewBuilder firefly: () -> some View) -> some View {
        VStack(spacing: Space.xs) {
            ZStack {
                Circle().fill(halo).frame(width: 100, height: 100)
                firefly()
            }
            Text(name).font(.caption).foregroundStyle(.text2)
        }
    }

    // MARK: - Parts

    @ViewBuilder
    private var parts: some View {
        HStack(alignment: .top, spacing: Space.m) {
            ForEach(Array(perches.enumerated()), id: \.offset) { PerchView(marks: $1).frame(width: 46, height: 220) }
            VStack(spacing: Space.l) {
                HStack(spacing: Space.l) { LampView(.lit); LampView(.unlit) }
                HStack(spacing: Space.l) { LampView(.done, radius: 17); LampView(.number(2), radius: 17) }
            }
            .padding(Space.m)
            .background(.perch, in: .rect(cornerRadius: Corner.field))
        }
        PerchList {
            ForEach(FilterCategory.allCases, id: \.self) { kind in
                PerchRow(kind == .adultContent ? .unlit : .lit) {
                    Toggle(isOn: $isOn) {
                        BigText(verbatim: kind.name, .name).foregroundStyle(.text)
                        Text(kind.blockedLine).font(.subheadline).foregroundStyle(.text2)
                    }
                    .phosphorSwitch(isOn: isOn)
                    .padding(.vertical, Space.m)
                }
            }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), spacing: Space.m)], spacing: Space.m) {
            ForEach(Array(lights.enumerated()), id: \.offset) { _, light in
                ZStack {
                    RingsView(light: light, radius: 20)
                    FireflyView(pose: .on, radius: 20)
                }
                .frame(width: 164, height: 164)
                .background(.groundOn, in: .rect(cornerRadius: Corner.field))
                .clipShape(.rect(cornerRadius: Corner.field))
            }
        }
        VStack(spacing: Space.s) {
            Button("Turn on") {}.buttonStyle(.phosphorMain)
            Button("Pause", systemImage: "pause.fill") {}.buttonStyle(.phosphorQuiet)
            Button("Start 7 free days") {}.buttonStyle(.phosphorMain).disabled(true)
            Button("Get started") {}.buttonStyle(.phosphorMainOnRaspberry)
            HStack {
                Button("Not now") {}.buttonStyle(.phosphorLink)
                Button("Close", systemImage: "xmark") {}.labelStyle(.iconOnly).buttonStyle(.phosphorRound)
            }
        }
    }

    private var perches: [PerchView.Marks] {
        [.none, .notches(PerchView.restingNotches), .notches([0.4, 0.6, 0.8], selected: 1), .remaining(0.72)]
    }

    private var lights: [RingsView.Light] {
        [.rings(Set(FilterCategory.allCases)), .rings([.ads, .trackers, .malware]), .rings([.trackers]), .rings([]), .halo(.haloPaused)]
    }

    // MARK: - Type

    @ViewBuilder
    private var type: some View {
        ForEach(["on.", "off.", "paused.", "starting.", "stuck.", "1 hour."], id: \.self) { word in
            GiantWord(word).foregroundStyle(.word).border(.line)
        }
        GiantWord("$12.99", size: 112).foregroundStyle(.text).border(.line)
        BigText("Protection is", .lead).foregroundStyle(.text)
        BigText("Dangerous sites", .name).foregroundStyle(.text)
        BigText("What to block", .title).foregroundStyle(.text)
        BigText("Not blocked.", .answer).foregroundStyle(.text)
        // Bagel's subset has no Polish or Greek letters: the whole string changes font.
        BigText(verbatim: "Włączona", .title).foregroundStyle(.text)
        GiantWord("ανενεργή.").foregroundStyle(.word).border(.line)
    }
}
#endif
