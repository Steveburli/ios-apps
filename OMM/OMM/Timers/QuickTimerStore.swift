import Foundation
import Observation
import UserNotifications
import OMMKit

/// One-tap timers: start now, name it later (App HQ, 2026-12-31). Saved apart
/// from the program (`quickTimers.v1`), so Reset Program keeps them. One shared
/// store, because the "Start a timer" shortcut runs in the app's process
/// without opening it.
@Observable
@MainActor
final class QuickTimerStore {
    static let shared = QuickTimerStore()

    private(set) var log: QuickTimerLog {
        didSet { if log != oldValue { save() } }
    }
    /// The evening reminder to name timers. On until it's turned off in Settings.
    var reminds: Bool {
        didSet {
            defaults.set(reminds, forKey: Self.remindsKey)
            planReminder()
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private nonisolated static let logKey = "quickTimers.v1"
    private nonisolated static let remindsKey = "quickTimers.reminds"

    init(defaults: UserDefaults = .standard) {
        if Screenshots.isActive {
            self.defaults = UserDefaults(suiteName: "screenshots") ?? defaults
            log = Screenshots.sampleTimers()
            reminds = true
            return
        }
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.logKey),
           let saved = try? JSONDecoder().decode(QuickTimerLog.self, from: data) {
            log = saved
        } else {
            log = QuickTimerLog()
        }
        reminds = defaults.object(forKey: Self.remindsKey) as? Bool ?? true
    }

    /// False when one is already running.
    @discardableResult
    func start(now: Date = Date()) -> Bool {
        log.start(at: now)
    }

    @discardableResult
    func stop(now: Date = Date()) -> QuickTimer? {
        log.stop(at: now)
    }

    func describe(id: UUID, title: String, details: String, cardioActivity: String?) {
        log.describe(id: id, title: title, details: details, cardioActivity: cardioActivity)
    }

    func remove(id: UUID) {
        log.remove(id: id)
    }

    private func save() {
        guard !Screenshots.isActive else { return }
        if let data = try? JSONEncoder().encode(log) { defaults.set(data, forKey: Self.logKey) }
        planReminder()
    }

    private func planReminder() {
        guard !Screenshots.isActive else { return }
        TimerNotifier.replace(with: reminds ? log.reminder(now: Date()) : nil)
    }
}

/// The evening reminder to name timers. A tap opens the list (`AppDelegate`).
enum TimerNotifier {
    static let identifier = "timer-names"

    static func replace(with reminder: QuickTimerLog.Reminder?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        guard let reminder else { return }
        let content = UNMutableNotificationContent()
        content.title = reminder.count == 1 ? "What was that timer for?" : "What were those timers for?"
        content.body = reminder.count == 1 ? "One timer from today has no title. Tap to name it."
            : "\(reminder.count) timers from today have no title. Tap to name them."
        content.sound = .default
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)) { _ in }
    }
}

extension Screenshots {
    /// One running with no title, one to name and two already named.
    static func sampleTimers(now: Date = Date()) -> QuickTimerLog {
        func timer(_ hoursAgo: Double, minutes: Double, _ title: String = "", _ details: String = "", cardio: String? = nil) -> QuickTimer {
            let start = now.addingTimeInterval(-hoursAgo * 3_600)
            return QuickTimer(start: start, end: start.addingTimeInterval(minutes * 60), title: title, details: details,
                              cardioActivity: cardio)
        }
        var timers = [timer(3, minutes: 24), timer(26, minutes: 48, "Raked the yard", "Front and side, 6 bags"),
                      timer(50, minutes: 35, "Pickleball", cardio: CardioActivity.sport.name)]
        if screen == "timers" { timers.append(QuickTimer(start: now.addingTimeInterval(-754))) }
        return QuickTimerLog(timers: timers)
    }
}
