import Foundation
import Observation
import OutboxKit

/// Settings, kept in UserDefaults: quiet hours, the Schedule sheet's quick-pick times, and AI on or off.
@Observable
final class AppSettings {
    private let defaults: UserDefaults
    private let persists: Bool

    var quietStart: TimeOfDay { didSet { store(quietStart.minutes, "quietStart") } }
    var quietEnd: TimeOfDay { didSet { store(quietEnd.minutes, "quietEnd") } }
    var eveningTime: TimeOfDay { didSet { store(eveningTime.minutes, "eveningTime") } }
    var morningTime: TimeOfDay { didSet { store(morningTime.minutes, "morningTime") } }
    var weekendTime: TimeOfDay { didSet { store(weekendTime.minutes, "weekendTime") } }
    var aiEnabled: Bool { didSet { if persists { defaults.set(aiEnabled, forKey: "aiEnabled") } } }

    init(defaults: UserDefaults = .standard, persists: Bool = true) {
        self.defaults = defaults
        self.persists = persists
        func time(_ key: String, _ fallback: TimeOfDay) -> TimeOfDay {
            guard persists, defaults.object(forKey: key) != nil else { return fallback }
            return TimeOfDay(minutes: defaults.integer(forKey: key))
        }
        quietStart = time("quietStart", QuietHours.standard.start)
        quietEnd = time("quietEnd", QuietHours.standard.end)
        eveningTime = time("eveningTime", ReminderTimes.standard.evening)
        morningTime = time("morningTime", ReminderTimes.standard.morning)
        weekendTime = time("weekendTime", ReminderTimes.standard.weekend)
        aiEnabled = persists && defaults.object(forKey: "aiEnabled") != nil ? defaults.bool(forKey: "aiEnabled") : true
    }

    private func store(_ minutes: Int, _ key: String) {
        if persists { defaults.set(minutes, forKey: key) }
    }

    var quietHours: QuietHours { QuietHours(start: quietStart, end: quietEnd) }
    var reminderTimes: ReminderTimes { ReminderTimes(evening: eveningTime, morning: morningTime, weekend: weekendTime) }
}
