import Foundation
import UserNotifications
import DoThisNowKit

/// Local notifications for what the web app could only show when it was
/// open: the end of a timed session, and tasks you asked to be reminded about.
enum Notifier {
    private static let sessionID = "session-end"
    private static let reminderPrefix = "reminder-"
    private static let breakEndID = "break-end"
    private static let stillWorkingID = "still-working"
    /// iOS keeps 64 pending notifications per app.
    private static let reminderLimit = 40
    private static let sunIDs = ["sun-today", "sun-tomorrow"]
    private static let sunMorningIDs = ["sun-morning-today", "sun-morning-tomorrow"]
    private static let sunPaceID = "sun-pace-today"
    private static let planTomorrowIDs = ["plan-tomorrow-today", "plan-tomorrow-tomorrow"]
    static let sunCategory = "sun-check-in"
    static let planTomorrowCategory = "plan-tomorrow"

    static func requestPermission() {
        // No permission prompt over the screenshots.
        guard !Screenshots.isActive else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
    }

    /// Schedules (or clears) everything to match the saved state.
    static func sync(_ state: PlannerState, now: Date) {
        let center = UNUserNotificationCenter.current()

        center.removePendingNotificationRequests(withIdentifiers: [sessionID])
        // With timer alerts on, their last stage says this instead.
        if !state.settings.timerAlerts, let session = state.active, !session.chimed, let endsAt = session.endsAt, endsAt > now {
            let content = UNMutableNotificationContent()
            content.title = "Time’s up"
            content.body = "You planned \(TimeText.duration(session.planned)) for “\(session.title)”. Keep going, or call it here?"
            content.sound = .default
            add(center, id: sessionID, content: content, at: endsAt, now: now)
        }

        center.removePendingNotificationRequests(withIdentifiers: [breakEndID, stillWorkingID])
        if let current = state.breaks.current {
            let content = UNMutableNotificationContent()
            content.title = "Break’s over"
            content.body = "Back to it? Start the focus timer to earn your next break."
            content.sound = .default
            add(center, id: breakEndID, content: content, at: current.endsAt, now: now)
        }
        if let focus = state.breaks.focus {
            let content = UNMutableNotificationContent()
            content.title = "Still working?"
            content.body = "Your focus timer has run 90 minutes. Open Do This Now to keep earning break time."
            content.sound = .default
            add(center, id: stillWorkingID, content: content, at: focus.checkedAt.addingTimeInterval(BreakBank.checkAfter), now: now)
        }

        center.removePendingNotificationRequests(withIdentifiers: state.tasks.map { reminderPrefix + $0.id })
        let upcoming = state.activeTasks
            .compactMap { task in task.snoozeUntil.map { (task, $0) } }
            // A work task snoozed past work hours stays quiet (see WorkLife).
            .filter { $0.1 > now && state.allows($0.0, at: $0.1, calendar: .current) }
            .sorted { $0.1 < $1.1 }
            .prefix(reminderLimit)
        for (task, date) in upcoming {
            let content = UNMutableNotificationContent()
            content.title = "Reminder"
            content.body = "You asked me to bring back “\(task.title)”."
            content.sound = .default
            add(center, id: reminderPrefix + task.id, content: content, at: date, now: now)
        }

        center.removePendingNotificationRequests(withIdentifiers: sunIDs + sunMorningIDs + [sunPaceID] + planTomorrowIDs)
        if !Screenshots.isActive {
            let calendar = Calendar.current
            let today = CalendarDay(now, calendar: calendar)
            let tomorrow = today.adding(days: 1, calendar: calendar)
            for (id, day) in zip(sunIDs, [today, tomorrow]) {
                guard let at = state.sunReminder(on: day, now: now, calendar: calendar) else { continue }
                let content = UNMutableNotificationContent()
                content.title = "Been outside yet?"
                content.body = "A few minutes of daylight counts. Tap Outside on the sunlight card when you head out."
                content.sound = .default
                content.categoryIdentifier = sunCategory
                add(center, id: id, content: content, at: at, now: now)
            }
            for (id, day) in zip(sunMorningIDs, [today, tomorrow]) {
                guard let at = state.morningSunAlert(on: day, now: now, calendar: calendar) else { continue }
                let content = UNMutableNotificationContent()
                content.title = "No daylight yet this morning"
                content.body = "A few minutes outside now does the most for your body clock. Tap Outside on the sunlight card when you head out."
                content.sound = .default
                content.categoryIdentifier = sunCategory
                add(center, id: id, content: content, at: at, now: now)
            }
            if let pace = state.sunPaceAlert(on: today, now: now, calendar: calendar) {
                let content = UNMutableNotificationContent()
                content.title = "\(TimeText.duration(pace.need)) more outside today?"
                content.body = "You’re short of your daylight goal, and it gets dark in about \(TimeText.duration(pace.untilDark))."
                content.sound = .default
                content.categoryIdentifier = sunCategory
                add(center, id: sunPaceID, content: content, at: pace.at, now: now)
            }
            if state.settings.planTomorrowNudge {
                let minute = max(0, state.settings.bed - 30)
                for (id, day) in zip(planTomorrowIDs, [today, tomorrow]) {
                    let at = day.date(atMinute: Double(minute), calendar: calendar)
                    guard at > now else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "Plan tomorrow?"
                    content.body = "A few swipes and a quick puzzle, and tomorrow is ready before you sleep."
                    content.sound = .default
                    content.categoryIdentifier = planTomorrowCategory
                    add(center, id: id, content: content, at: at, now: now)
                }
            }
        }

        PlaceNotices.sync(state, now: now)
        TimerAlertCenter.sync(state, now: now, calendar: .current)
        if !Screenshots.isActive {
            GapNotices.sync(state, now: now, formats: Formats(calendar: .current), center: center)
        }
    }

    private static func add(_ center: UNUserNotificationCenter, id: String, content: UNNotificationContent, at date: Date, now: Date) {
        let interval = date.timeIntervalSince(now)
        guard interval >= 1 else { return }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
    }
}
