import UIKit
import UserNotifications

/// Handles taps on OMM's notifications. A tap on a workday pacing reminder
/// ("Time to start your workout?", "Start by …", "Last call") opens the
/// recommended next lift on its first set. A tap on the evening reminder to
/// name timers opens the list of timers. Other taps just open the app.
///
/// The delegate is set at launch so a tap that cold-starts the app is caught;
/// if it arrives before the model is hooked up, it waits in `pending`.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// Set by `OMMApp` once the model exists.
    var open: (@MainActor (Destination) -> Void)? {
        didSet { runPending() }
    }
    private var pending: Destination?

    enum Destination {
        case recommendedWorkout
        case timers
    }

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let identifier = response.notification.request.identifier
        let isTap = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        completionHandler()
        guard isTap else { return }
        let destination: Destination
        if identifier.hasPrefix(PacingNotifier.idPrefix) {
            destination = .recommendedWorkout
        } else if identifier == TimerNotifier.identifier {
            destination = .timers
        } else {
            return
        }
        Task { @MainActor in
            self.pending = destination
            self.runPending()
        }
    }

    private func runPending() {
        guard let destination = pending, let open else { return }
        pending = nil
        open(destination)
    }
}
