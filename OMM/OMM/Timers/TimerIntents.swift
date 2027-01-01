import AppIntents
import OMMKit

/// "Start a timer" for Shortcuts, Siri and the iPhone's Action button. It starts
/// counting without opening OMM. In the Shortcuts app it can be added to the
/// Home Screen as its own button.
struct StartTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Start a timer"
    static let description = IntentDescription("Starts an OMM timer right away. Add a title and details later in OMM.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let started = QuickTimerStore.shared.start()
        let dialog: IntentDialog = started ? "Timer started. Name it later in OMM." : "A timer is already running."
        return .result(dialog: dialog)
    }
}

struct StopTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Stop the timer"
    static let description = IntentDescription("Stops the OMM timer that's running.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let timer = QuickTimerStore.shared.stop() else {
            return .result(dialog: "No timer is running.")
        }
        let length = IntervalPlan.spokenLength(timer.seconds(now: Date()))
        return .result(dialog: "Stopped at \(length).")
    }
}

/// Makes both show up in Shortcuts, Siri and Spotlight with nothing to set up.
struct OMMShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: StartTimerIntent(),
                    phrases: ["Start a timer in \(.applicationName)", "Start an \(.applicationName) timer"],
                    shortTitle: "Start Timer", systemImageName: "timer")
        AppShortcut(intent: StopTimerIntent(),
                    phrases: ["Stop the timer in \(.applicationName)", "Stop my \(.applicationName) timer"],
                    shortTitle: "Stop Timer", systemImageName: "stop.circle")
    }
}
