import Foundation
import UserNotifications
import OutboxKit

/// Local reminders for scheduled drafts. One notification per draft, identified by the draft's id,
/// so rescheduling replaces it and deleting removes it. A reminder never sends anything: tapping it
/// opens Messages filled in.
enum Notifier {
    static let draftKey = "draftID"

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
        default:
            return false
        }
    }

    /// Adds, replaces or removes the draft's reminder to match it.
    @MainActor
    static func sync(_ draft: Draft) {
        let id = draft.id.uuidString
        let center = UNUserNotificationCenter.current()
        guard draft.status == .scheduled, let at = draft.scheduledAt, at > Date() else {
            center.removePendingNotificationRequests(withIdentifiers: [id])
            return
        }
        let content = UNMutableNotificationContent()
        content.title = draft.recipients.isEmpty ? "Time to send your text" : "Text \(draft.toLine)"
        content.body = TextBits.firstLine(draft.body, limit: 120)
        content.sound = .default
        content.userInfo = [draftKey: id]
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: at)
        let trigger = UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func remove(_ draftID: UUID) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [draftID.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: [draftID.uuidString])
    }
}
