import PhosphorShared
import SwiftUI

/// What Check a site shows: a word, a text and a face.
enum CheckPhase: Equatable {
    case empty
    case looking(String)
    case answered(SiteAnswer)

    /// Nil for the moment after a check has begun: most answers come at once, and what was
    /// there before stays until then.
    init?(_ check: SiteCheckState) {
        if let answer = check.answer {
            self = .answered(answer)
        } else if let site = check.site {
            guard check.isLooking else { return nil }
            self = .looking(site)
        } else {
            self = .empty
        }
    }

    var answer: SiteAnswer? {
        if case .answered(let answer) = self { return answer }
        return nil
    }

    var site: String? {
        if case .looking(let site) = self { return site }
        return answer?.site
    }

    var word: String {
        switch self {
        case .empty: "Which site?"
        case .looking: "Looking."
        case .answered(let answer): answer.word
        }
    }

    static let invitation = "Not working? Type its address and see if Phosphor is in the way."

    @MainActor var text: AttributedString {
        switch self {
        case .empty: AttributedString(Self.invitation)
        case .looking(let site): AttributedString(site)
        case .answered(let answer): answer.text(on: .current)
        }
    }

    var pose: FireflyPose {
        switch self {
        case .empty, .looking, .answered(.notAnAddress): .checking
        case .answered(.blocked(_, let kinds)): kinds.contains(.adultContent) ? .on : .blocked
        case .answered(.notBlocked(_, let kinds)): kinds.isEmpty ? .fine : .on
        case .answered(.justAllowed), .answered(.alwaysAllowed): .fine
        // Nothing to be pleased about: it is on a list, or nobody knows.
        case .answered(.kindSwitchedOff), .answered(.notNow), .answered(.noAnswer), .answered(.offline): .on
        }
    }
}

extension AppModel {
    /// An answer belongs to the address in the field. Call when that changes: an answer
    /// about another address goes, and so does "Hm." as soon as it is being corrected.
    func checkedAddressChanged() {
        guard check.answer != nil || check.site != nil,
              check.answer == .notAnAddress || DomainName.parse(check.address) != check.site
        else { return }
        checkTask?.cancel()
        let address = check.address
        check = SiteCheckState()
        check.address = address
    }

    /// Whether something was typed that has not been checked yet.
    var isCheckWaiting: Bool { !check.address.isEmpty && check.site == nil && check.answer == nil }
}

extension View {
    /// Keeps the answer true while it is on screen: to the address in the field, and to
    /// protection, which the button under it may just have switched on.
    func keepsCheckCurrent(_ model: AppModel) -> some View {
        onChange(of: model.check.address) { model.checkedAddressChanged() }
            .onChange(of: model.state.kind) {
                switch model.check.answer {
                // "Allowed." comes with an undo, and allowing a site restarts the filter.
                case nil, .justAllowed, .notAnAddress: break
                default: model.startCheck()
                }
            }
    }
}

// MARK: - Long addresses

extension String {
    /// Lets a long address go on in the next line after a dot. Text would otherwise break it
    /// anywhere and add a hyphen, which is a letter addresses can have.
    var breakingAtDots: String { replacingOccurrences(of: ".", with: ".\u{200B}") }
}

extension AttributedString {
    /// The same for the address inside a sentence. One that fits in a line of `length` letters
    /// stays in one piece and moves to the next line whole.
    func breakingAddress(_ site: String?, longerThan length: Int) -> AttributedString {
        guard let site, site.count > length, let range = range(of: site) else { return self }
        var result = self
        result.replaceSubrange(range, with: AttributedString(site.breakingAtDots, attributes: self[range].runs.first?.attributes ?? .init()))
        return result
    }
}
