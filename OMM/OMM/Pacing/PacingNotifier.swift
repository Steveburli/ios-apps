import UserNotifications
import OMMKit

/// Local notifications for workday pacing, planned a few workdays ahead by
/// `WorkdayPacing.plan` and replaced whenever anything changes. They use fixed
/// ids `pacing-0` … so old ones can be cleared without asking what's pending.
enum PacingNotifier {
    /// More than `WorkdayPacing.plan` can return (about 7 a day, 3 workdays).
    private static let maxCount = 40
    /// Tapping any of these opens the recommended next lift (`AppDelegate`).
    static let idPrefix = "pacing-"
    private static let ids = (0..<maxCount).map { "\(idPrefix)\($0)" }

    static func replace(with reminders: [PacingReminder]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        for (id, reminder) in zip(ids, reminders) {
            let content = UNMutableNotificationContent()
            content.title = reminder.title
            content.body = reminder.body
            content.sound = .default
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: reminder.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger)) { _ in }
        }
    }
}
