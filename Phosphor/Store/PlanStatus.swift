import Foundation
import StoreKit

/// What the user's plan is, in the terms Home and Settings use.
struct PlanStatus: Equatable, Sendable {
    enum Period: String, Sendable {
        case yearly = "Yearly"
        case monthly = "Monthly"
    }

    var period: Period
    /// In the free days before the first payment.
    var isFree: Bool
    var willRenew: Bool
    /// When it renews, or ends if it does not.
    var end: Date?

    @MainActor
    static func current() async -> PlanStatus? {
        guard let transaction = await SubscriptionManager.currentEntitlement() else { return nil }
        var willRenew = true
        if let status = await transaction.subscriptionStatus, case .verified(let renewal) = status.renewalInfo {
            willRenew = renewal.willAutoRenew
        }
        return PlanStatus(
            period: transaction.productID == SubscriptionManager.yearlyID ? .yearly : .monthly,
            isFree: transaction.offer?.type == .introductory && transaction.offer?.paymentMode == .freeTrial,
            willRenew: willRenew,
            end: transaction.expirationDate
        )
    }

    /// When the last plan ran out, or nil if there never was one.
    @MainActor
    static func lastEnd() async -> Date? {
        var last: Date?
        for id in [SubscriptionManager.yearlyID, SubscriptionManager.monthlyID] {
            guard case .verified(let transaction)? = await Transaction.latest(for: id),
                  let end = transaction.revocationDate ?? transaction.expirationDate, end <= .now
            else { continue }
            last = max(last ?? end, end)
        }
        return last
    }
}

/// A plan on offer. Screens use this instead of StoreKit's `Product`, which cannot be made
/// up for screenshots and previews.
struct PlanOffer: Identifiable, Equatable, Sendable {
    /// The StoreKit product id.
    let id: String
    let period: PlanStatus.Period
    /// StoreKit's `displayPrice`.
    let price: String
    /// The yearly price divided by twelve, in the same format. Nil for the monthly plan.
    let pricePerMonth: String?
    /// Nil unless StoreKit has confirmed that this Apple Account gets them.
    let freeDays: Int?

    /// "a year", "a month"
    var per: String { period == .yearly ? "a year" : "a month" }

    /// "$12.99 a year"
    var priceWithPeriod: String { "\(price) \(per)" }

    init(id: String, period: PlanStatus.Period, price: String, pricePerMonth: String?, freeDays: Int?) {
        self.id = id
        self.period = period
        self.price = price
        self.pricePerMonth = pricePerMonth
        self.freeDays = freeDays
    }

    @MainActor
    init(_ product: Product) async {
        let isYearly = product.id == SubscriptionManager.yearlyID
        var freeDays: Int?
        if let subscription = product.subscription, let offer = subscription.introductoryOffer,
           offer.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer {
            let days = switch offer.period.unit {
            case .day: 1
            case .week: 7
            case .month: 30
            case .year: 365
            @unknown default: 0
            }
            freeDays = days * offer.period.value
        }
        self.init(
            id: product.id,
            period: isYearly ? .yearly : .monthly,
            price: product.displayPrice,
            pricePerMonth: isYearly ? (product.price / 12).formatted(product.priceFormatStyle) : nil,
            freeDays: freeDays
        )
    }
}

extension [PlanOffer] {
    var yearly: PlanOffer? { first { $0.period == .yearly } }
    var monthly: PlanOffer? { first { $0.period == .monthly } }

    /// "7 days free, then $12.99 a year or $1.99 a month." Nil until there are prices.
    var summary: String? {
        guard !isEmpty else { return nil }
        let prices = [yearly, monthly].compactMap(\.?.priceWithPeriod).joined(separator: " or ")
        // Only if it holds for every plan shown.
        guard let days = first?.freeDays, allSatisfy({ $0.freeDays == days }) else { return "\(prices)." }
        return "\(days) days free, then \(prices)."
    }
}
