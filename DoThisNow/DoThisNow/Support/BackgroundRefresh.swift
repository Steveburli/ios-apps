import BackgroundTasks
import DoThisNowKit

/// A background app refresh that re-reads the locked work calendars, so the
/// notifications at the end of each meeting stay right when a meeting moves
/// and the app isn't opened. It also picks up replies to a shared plan. iOS decides when it runs; the app asks for
/// about once an hour.
enum BackgroundRefresh {
    static let identifier = "com.steveburlison.dothisnow.refresh"

    /// Call once, before launch finishes.
    static func register() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(task)
        }
    }

    /// Asks for the next run. Called when the app goes to the background and after each run.
    static func schedule() {
        guard !Screenshots.isActive else { return }
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private static func handle(_ task: BGAppRefreshTask) {
        schedule()
        let work = Task { @MainActor in
            let model = AppModel.shared
            // Saving re-syncs every notification, including the meeting gaps.
            if model.state.meetingSettings.on {
                model.refreshMeetings()
                model.commit()
            }
            await model.refreshReplies(inBackground: true)
            task.setTaskCompleted(success: true)
        }
        task.expirationHandler = {
            work.cancel()
            task.setTaskCompleted(success: false)
        }
    }
}
