import PhosphorShared
import StoreKit
import SwiftUI

/// The plans, in a sheet.
///
/// Our own page rather than StoreKit's `SubscriptionStoreView`, which cannot preselect a
/// plan and puts policy links wherever it likes. App Review wants to see the length and
/// price of the plan, how it renews, Restore, and working links to the terms and the
/// privacy policy. All of them are here, next to the button or in the bars, which never
/// scroll away.
struct PaywallScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.purchase) private var purchase
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let motion = Motion()
    @State private var isRestoring = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            GeometryReader { geometry in
                if geometry.size.height < 500, geometry.size.width > 600, !dynamicTypeSize.isAccessibilitySize {
                    sideways(geometry.size.width)
                } else {
                    upright(
                        geometry.size.width, isTight: geometry.size.height < 640,
                        reachesEdge: geometry.safeAreaInsets.bottom == 0
                    )
                }
            }
            .background(.page)
            .navigationTitle("Plans")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                // The title is for VoiceOver; the price is the headline.
                ToolbarItem(placement: .principal) { Color.clear.accessibilityHidden(true) }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark", role: .close) { model.isPaywallPresented = false }
                        .keyboardShortcut(.cancelAction)
                        .tint(.text)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button(action: restore) {
                        if isRestoring {
                            ProgressView().accessibilityLabel("One moment")
                        } else {
                            Text("Restore").fontWeight(.semibold)
                        }
                    }
                    .tint(.text)
                    .disabled(isRestoring || model.paywallCase == .buying)
                }
            }
        }
        .purchaseAlerts($model.paywallCase, buyAgain: buy, restore: restore) { model.isPaywallPresented = false }
        .task { await model.loadOffers() }
        .onChange(of: hasNothingToSell) { _, hasNothingToSell in
            guard hasNothingToSell else { return }
            model.paywallCase = .plans
            model.isPaywallPresented = false
        }
        .presentationSizing(PaywallSizing())
    }

    // MARK: - Layout

    /// - Parameter reachesEdge: In a card on iPad, or on an iPhone with a Home button, nothing
    ///   keeps the button away from the bottom.
    private func upright(_ width: CGFloat, isTight: Bool, reachesEdge: Bool) -> some View {
        // Stretched to the height there is; scrolls when that is not enough.
        ViewThatFits(in: .vertical) {
            column(width, isTight: isTight)
            ScrollView { column(width, isTight: isTight) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                mainButton
                if !dynamicTypeSize.isAccessibilitySize {
                    smallPrint.padding(.horizontal, Space.textEdge - Space.buttonEdge)
                }
            }
            .padding(.horizontal, Space.buttonEdge)
            .padding(.top, Space.xs)
            // The links bring some space of their own.
            .padding(.bottom, !reachesEdge ? 0 : dynamicTypeSize.isAccessibilitySize ? Space.buttonEdge : Space.xs)
            .pinned(on: .page)
        }
    }

    private func column(_ width: CGFloat, isTight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if model.hasNoPrices {
                NoPrices()
                    .padding(.top, Space.l)
            } else {
                PriceHeadline(
                    offer: chosen, size: isTight ? 74 : 112, width: width - 2 * Space.textEdge,
                    spacing: isTight ? 7 : Space.s
                )
                Gap(isTight ? 8 : 16, upTo: 28)
                planRows(isTight: isTight)
                Gap(isTight ? 8 : 16, upTo: 28)
                details(isTight: isTight)
            }
            Spacer(minLength: isTight ? 0 : Space.xs)
            if dynamicTypeSize.isAccessibilitySize { smallPrint.padding(.vertical, Space.l) }
        }
        .padding(.horizontal, Space.textEdge)
        .padding(.top, isTight ? 0 : Space.xxs)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sideways(_ width: CGFloat) -> some View {
        HStack(alignment: .top, spacing: Space.xl) {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    if model.hasNoPrices {
                        NoPrices()
                    } else {
                        PriceHeadline(offer: chosen, size: 92, width: (width - Space.xl) / 2 - Space.m, spacing: 10)
                        details(isTight: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, Space.m)
            }
            .scrollBounceBehavior(.basedOnSize)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !model.hasNoPrices { planRows(isTight: true).padding(.bottom, Space.s) }
                    mainButton
                    smallPrint
                }
                .padding(.horizontal, 3)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, Space.m)
    }

    // MARK: - Parts

    /// The plan the button buys. If one is missing from the store, the other.
    private var chosen: PlanOffer? {
        model.offers.first { $0.period == model.chosenPeriod } ?? model.offers.first
    }

    private var isBusy: Bool { model.paywallCase == .buying || isRestoring }

    /// There is a plan after all: approved by a parent, bought on another device, or found
    /// late by StoreKit. Buying and restoring close the page themselves.
    private var hasNothingToSell: Bool {
        model.subscription.isSubscribed && !isBusy && model.paywallCase != .restored
    }

    private func planRows(isTight: Bool) -> some View {
        VStack(spacing: Space.xs) {
            if model.offers.isEmpty {
                PlanRow(offer: nil, isChosen: false, isTight: isTight) {}
                PlanRow(offer: nil, isChosen: false, isTight: isTight) {}
            } else {
                ForEach(model.offers) { offer in
                    PlanRow(offer: offer, isChosen: offer == chosen, isTight: isTight) {
                        withAnimation(motion.animation(.notch)) { model.chosenPeriod = offer.period }
                    }
                }
            }
        }
        .padding(.horizontal, Space.buttonEdge - Space.textEdge)
        .disabled(isBusy || model.offers.isEmpty)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Plans")
    }

    @ViewBuilder
    private func details(isTight: Bool) -> some View {
        if let chosen {
            if let days = chosen.freeDays {
                FreeDaysPerch(offer: chosen, days: FreeDays(length: days, from: model.now), now: model.now, isTight: isTight)
            } else {
                WhatYouGet(spacing: isTight ? Space.xs : Space.s)
            }
        } else {
            FreeDaysPerch(offer: nil, days: nil, now: model.now, isTight: isTight)
        }
    }

    @ViewBuilder
    private var mainButton: some View {
        if model.hasNoPrices {
            Button("Try again") { Task { await model.loadOffers() } }
                .buttonStyle(.phosphorMain)
        } else {
            Button(action: buy) {
                if model.paywallCase == .buying {
                    BusyLabel()
                } else if let chosen {
                    Text(chosen.freeDays.map { "Start \($0) free days" } ?? "Subscribe for \(chosen.priceWithPeriod)")
                        .contentTransition(.numericText())
                } else {
                    Text("Subscribe")
                }
            }
            .buttonStyle(.phosphorMain)
            .disabled(chosen == nil || isBusy)
        }
    }

    private var smallPrint: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(renewal)
                .font(.footnote)
                .foregroundStyle(.text2)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.s)
            // Side by side, or stacked when large text needs the width.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.l) { links }
                VStack(alignment: .leading, spacing: 0) { links }
            }
        }
    }

    @ViewBuilder
    private var links: some View {
        ForEach([(title: "Terms of Use", url: WebPage.terms), (title: "Privacy Policy", url: WebPage.privacy)], id: \.title) { link in
            Link(destination: link.url) {
                Text(link.title)
                    .font(.subheadline.weight(.semibold))
                    .underline()
                    .frame(minHeight: 44)
                    .contentShape(.rect)
            }
            .tint(.accent)
        }
    }

    /// How the plan renews and how to stop it.
    private var renewal: String {
        let path = "Cancel \(model.device.whereToCancel)"
        // `WhatYouGet` says it too, but is only there without free days.
        let limit = model.device == .mac ? " Works in Safari and some other apps, not in Chrome or Firefox." : ""
        guard let chosen else { return "Plans renew until you cancel. \(path) at least 24 hours before the plan renews. Blocking needs a plan.\(limit)" }
        if let days = chosen.freeDays {
            let end = FreeDays(length: days, from: model.now).end.dayText(from: model.now)
            return "Then \(chosen.priceWithPeriod) until you cancel. \(path) at least 24 hours before \(end) and you pay nothing. Blocking needs a plan.\(limit)"
        }
        let every = chosen.period == .yearly ? "year" : "month"
        return "You pay \(chosen.price) today, then every \(every) until you cancel. \(path) at least 24 hours before it renews. Blocking needs a plan."
    }

    // MARK: - What happens

    private func buy() {
        guard let chosen, !isBusy else { return }
        model.paywallCase = .buying
        Task {
            if let problem = await model.buy(chosen.period, with: purchase) {
                model.paywallCase = problem
            } else {
                model.paywallCase = .plans
                model.isPaywallPresented = false
            }
        }
    }

    private func restore() {
        guard !isBusy else { return }
        isRestoring = true
        Task {
            model.paywallCase = await model.restorePlan()
            isRestoring = false
        }
    }
}

/// On iPad: as wide as a phone and tall enough to show everything without scrolling.
private struct PaywallSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(width: 480, height: 770)
    }
}

/// Space that takes up some of what is left over.
private struct Gap: View {
    let least: CGFloat
    let most: CGFloat

    init(_ least: CGFloat, upTo most: CGFloat) {
        self.least = least
        self.most = most
    }

    var body: some View { Spacer(minLength: least).frame(maxHeight: most) }
}

// MARK: - The price

/// "7 days free, then", "$12.99", "a year." The amount that will be charged is the biggest
/// thing on the screen.
private struct PriceHeadline: View {
    /// Nil while the prices are being loaded.
    let offer: PlanOffer?
    let size: CGFloat
    /// The room there is. Left to measure itself, the price would not get smaller again when
    /// a sheet does.
    let width: CGFloat
    let spacing: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(lead)
                .font(.title3.weight(.semibold))
            if let offer {
                GiantWord(offer.price, size: size, width: width)
                    .contentTransition(.numericText())
            } else {
                GiantWord("$00.00", size: size, width: width)
                    .hidden()
                    .overlay { RoundedRectangle(cornerRadius: Corner.planRow).fill(.line.opacity(0.6)) }
            }
            Text(verbatim: offer.map(under) ?? " ")
                .font(.body.weight(.medium))
        }
        .foregroundStyle(.text)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(offer.map { "\(lead) \($0.price) \(under($0))" } ?? lead)
        .accessibilityAddTraits(.isHeader)
    }

    private var lead: String {
        guard let offer else { return "Getting the prices." }
        if let days = offer.freeDays { return "\(days) days free, then" }
        return offer.period == .yearly ? "Yearly plan" : "Monthly plan"
    }

    private func under(_ offer: PlanOffer) -> String {
        let end = "\(offer.per)."
        return offer.pricePerMonth.map { "\(end) That\u{2019}s about \($0) a month." } ?? end
    }
}

private struct PlanRow: View {
    /// Nil while the prices are being loaded.
    let offer: PlanOffer?
    let isChosen: Bool
    let isTight: Bool
    let choose: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var scale = 1.0
    private let shape = RoundedRectangle(cornerRadius: Corner.planRow, style: .continuous)

    var body: some View {
        Button(action: choose) {
            HStack(spacing: Space.s) {
                if let offer {
                    mark
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 2) { name(offer); price(offer) }
                        Spacer(minLength: 0)
                    } else {
                        name(offer)
                        Spacer(minLength: Space.xs)
                        price(offer)
                    }
                } else {
                    Capsule().fill(.line).frame(width: 92, height: 14)
                    Spacer()
                    Capsule().fill(.line).frame(width: 116, height: 14)
                }
            }
            .foregroundStyle(.text)
            .padding(.horizontal, 18)
            .padding(.vertical, Space.s)
            .frame(maxWidth: .infinity, minHeight: isTight ? 48 : 60)
            .background(.surface, in: shape)
            .overlay { shape.strokeBorder(isChosen ? .perch : .controlLine, lineWidth: isChosen ? 2.5 : 1.5) }
            .opacity(offer == nil ? 0.6 : 1)
            .contentShape(shape)
            .hoverEffect(.lift)
        }
        .buttonStyle(.plain)
        .accessibilityHidden(offer == nil)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func name(_ offer: PlanOffer) -> some View {
        Text(verbatim: offer.period.rawValue).fontWeight(.semibold)
    }

    private func price(_ offer: PlanOffer) -> some View {
        Text(verbatim: offer.priceWithPeriod).fontWeight(.semibold)
    }

    private var mark: some View {
        let size = 24 * min(scale, 1.7)
        return ZStack {
            Circle().strokeBorder(.controlLine, lineWidth: 2).opacity(isChosen ? 0 : 1)
            Circle().fill(.button).opacity(isChosen ? 1 : 0)
            Image(systemName: "checkmark")
                .font(.system(size: size * 0.46, weight: .heavy))
                .foregroundStyle(.buttonText)
                .opacity(isChosen ? 1 : 0)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The free week on a stem: today, the reminder, the first payment.
private struct FreeDaysPerch: View {
    /// Nil while the prices are being loaded.
    let offer: PlanOffer?
    let days: FreeDays?
    let now: Date
    let isTight: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        PerchList(width: 40) {
            row(.lit, "Today", "Protection starts. You pay nothing.")
            row(.unlit, days.map { $0.reminder.dayText(from: now) } ?? "December 00", "We remind you, if you allow notifications.")
            row(.unlit, days.map { $0.end.dayText(from: now) } ?? "January 0", "You pay \(offer?.price ?? "$00.00"), unless you cancelled.")
        }
        .opacity(offer == nil ? 0.35 : 1)
    }

    private func row(_ lamp: LampView.Mark, _ title: String, _ text: String) -> some View {
        PerchRow(offer == nil ? .unlit : lamp, radius: 11, spacing: isTight ? Space.s : Space.m) {
            if offer == nil {
                VStack(alignment: .leading, spacing: 9) {
                    Capsule().fill(.controlLine).frame(width: 84, height: 12)
                    Capsule().fill(.line).frame(width: 220, height: 11)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: title).fontWeight(.semibold).foregroundStyle(.text)
                    Text(verbatim: text).font(.subheadline).foregroundStyle(.text2)
                        .contentTransition(.numericText())
                        // One line on the narrowest phones too.
                        .lineLimit(dynamicTypeSize > .large ? nil : 1)
                        .minimumScaleFactor(0.9)
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, isTight ? 1 : Space.xxs)
            }
        }
        .frame(minHeight: isTight ? 42 : 56)
        .accessibilityElement(children: .combine)
        // On the rows, not the list: there, false would show the stem to VoiceOver.
        .accessibilityHidden(offer == nil)
    }
}

/// In place of the free week for people who have had it.
private struct WhatYouGet: View {
    let spacing: CGFloat

    private let lines: [LocalizedStringResource] = [
        "Blocks ads, trackers, dangerous sites and adult sites",
        Device.current == .mac
            ? "Works in Safari and some other apps, not in Chrome or Firefox"
            : "Works in Safari and many of your apps",
        "No VPN, no account, no analytics in the app",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            ForEach(lines, id: \.key) { line in
                HStack(alignment: .firstTextBaseline, spacing: Space.s) {
                    Image(systemName: "checkmark")
                        .fontWeight(.bold)
                        .foregroundStyle(.accent)
                        .accessibilityHidden(true)
                    Text(line)
                        .foregroundStyle(.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

private struct NoPrices: View {
    @ScaledMetric private var spacing = 18.0

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) {
            BigText("No prices.", .answer)
                .accessibilityAddTraits(.isHeader)
            Text("The App Store didn\u{2019}t answer. Check that you\u{2019}re online, then try again.")
                .font(.body.weight(.medium))
        }
        .foregroundStyle(.text)
        .fixedSize(horizontal: false, vertical: true)
    }
}
