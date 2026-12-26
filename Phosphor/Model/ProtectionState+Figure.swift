import PhosphorShared
import SwiftUI

extension ProtectionState {
    /// How the letter shows this state. `shareLeft` is how much of a pause is left.
    func figure(shareLeft: CGFloat = 0) -> StatusFigure {
        switch self {
        case .on(let blocking):
            return StatusFigure(
                place: .top, pose: .on, ground: .groundOn, light: .rings(blocking),
                marks: canPause ? .notches(PerchView.restingNotches) : .none,
                blinks: true
            )
        case .starting:
            return StatusFigure(
                place: .middle, pose: .starting, ground: .groundStarting, light: .halo(.haloStarting),
                isBreathing: true
            )
        case .pausing:
            return StatusFigure(place: .bottom, pose: .paused, ground: .groundPaused, light: .halo(.haloPaused))
        case .paused(let end):
            // A bar for the rest of the day would hardly move, and says nothing the
            // sentence does not.
            let isTimed = quietLine(now: end) != nil
            return StatusFigure(
                place: .bottom, pose: .paused, ground: .groundPaused, light: .halo(.haloPaused),
                marks: isTimed ? .remaining(shareLeft) : .none
            )
        case .off, .offline, .stuck, .planEnded, .notSetUp:
            return StatusFigure(place: .bottom, pose: .off, ground: .groundOff, light: .halo(.haloOff))
        }
    }

    /// The giant word is only lit while protection is on.
    var wordColor: Color { isOn ? .word : .wordDim }
}
