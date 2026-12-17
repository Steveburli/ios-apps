import Foundation
import Observation
import OMMKit

/// One cardio session started from the Cardio tab: a steady countdown or an
/// interval timer. Cardio never touches the muscle grid or the estimate.
@Observable
@MainActor
final class CardioRun {
    /// Length of the steady countdown. Set before it starts.
    var minutes: Int
    /// What the Cardio tab suggested, picked when the screen opens.
    let suggested: CardioKind?
    let cardio = Countdown()
    let intervals = IntervalRunner()

    init(minutes: Int, suggested: CardioKind? = nil) {
        self.minutes = minutes
        self.suggested = suggested
    }

    func startSteady() {
        cardio.start(seconds: minutes * 60, title: "Cardio is done",
                     body: "Nice work. Log it in the Cardio tab.")
    }

    func stop() {
        cardio.cancel()
        intervals.stop()
    }

    /// Catches up after the app comes back from the background.
    func refresh(now: Date = Date()) {
        cardio.refresh(now: now)
        intervals.refresh(now: now)
    }
}
