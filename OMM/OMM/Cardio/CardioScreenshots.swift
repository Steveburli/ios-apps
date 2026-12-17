import Foundation
import OMMKit

extension Screenshots {
    /// A few weeks of swims and runs, so goals and "Going up" have something to show.
    static func sampleCardioLog(now: Date = Date()) -> CardioLog {
        func daysAgo(_ days: Int) -> Date { now.addingTimeInterval(Double(-days) * 86_400) }
        var log = CardioLog()
        log.add(CardioEntry(activity: "Swimming", date: daysAgo(12), minutes: 30, amount: 18))
        log.add(CardioEntry(activity: "Swimming", date: daysAgo(8), minutes: 30, amount: 19, goal: 19))
        log.add(CardioEntry(activity: "Swimming", date: daysAgo(3), minutes: 30, amount: 21, goal: 20))
        log.add(CardioEntry(activity: "Outdoor Run", date: daysAgo(9), minutes: 15, amount: 1.4))
        log.add(CardioEntry(activity: "Outdoor Run", date: daysAgo(4), minutes: 16, amount: 1.5, goal: 1.5))
        log.add(CardioEntry(activity: "Treadmill Walk or Jog", date: daysAgo(6), minutes: 12, amount: 0.9))
        // This week, so the Cardio tab's goals have some progress.
        log.add(CardioEntry(activity: "Outdoor Bike Ride", date: now.addingTimeInterval(-3_600), minutes: 45, amount: 11))
        log.add(CardioEntry(activity: "Interval Timer", date: now.addingTimeInterval(-7_200), minutes: 32))
        return log
    }

    static func sampleLiftWins(now: Date = Date()) -> [ProgressWin] {
        [ProgressWin(date: now.addingTimeInterval(-86_400), text: "Romanian Deadlift +5 lb")]
    }
}
