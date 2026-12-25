import Foundation

/// The cloud build launches the app with `-screenshots <screen>` to photograph
/// each screen with the example tasks: now, pick, doing, gap, tasks, day, dayfull, week,
/// inbox, inboxpage, replan, trip, tripcatchup, triprank, track, places, wake, someday,
/// somedaypick, somedayadd, somedaycheckin, shareplan or replies. On iPad, day
/// shows the two-column layout.
/// Nothing here runs in normal use.
enum Screenshots {
    static let screen: String? = {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-screenshots"), index + 1 < arguments.count else { return nil }
        return arguments[index + 1]
    }()

    static var isActive: Bool {
        screen != nil
    }
}
