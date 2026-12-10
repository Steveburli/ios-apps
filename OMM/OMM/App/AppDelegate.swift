import UIKit
import UserNotifications

/// Handles taps on OMM's notifications. A tap on a workday pacing reminder
/// ("Time to start your workout?", "Start by …", "Last call") opens the
/// recommended next lift on its first set. Other taps just open the app.
///
/// The delegate is set at launch so a tap that cold-starts the app is caught;
/// if it arrives before the model is hooked up, it waits in `pendingStart`.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by `OMMApp` once the model exists.
    var startRecommendedWorkout: (@MainActor () -> Void)? {
        didSet { runPendingStart() }
    }
    private var pendingStart = false

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let isPacing = response.notification.request.identifier.hasPrefix(PacingNotifier.idPrefix)
            && response.actionIdentifier == UNNotificationDefaultActionIdentifier
        completionHandler()
        guard isPacing else { return }
        Task { @MainActor in
            self.pendingStart = true
            self.runPendingStart()
        }
    }

    private func runPendingStart() {
        guard pendingStart, let startRecommendedWorkout else { return }
        pendingStart = false
        startRecommendedWorkout()
    }
}
