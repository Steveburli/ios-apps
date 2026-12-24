import SwiftUI
import UserNotifications
import DoThisNowKit
#if canImport(AlarmKit)
import AlarmKit
#endif

/// Puts heads-ups and staged timer alerts on the phone, so they arrive with
/// the app closed. Called from `Notifier.sync` after every change.
enum TimerAlertCenter {
    static let timerCategory = "timer-alert"
    static let headsUpCategory = "heads-up"
    static let endAction = "timer-end"
    private static let scheduledKey = "alertNotificationIDs"
    static let alarmIDsKey = "timerAlarmIDs"
    private static let alarmSignatureKey = "timerAlarmSignature"
    /// iOS keeps 64 pending notifications per app.
    private static let headsUpLimit = 10

    /// The alarms this set, so the wake-up alarm leaves them alone.
    static var alarmIDs: Set<UUID> {
        Set((UserDefaults.standard.stringArray(forKey: alarmIDsKey) ?? []).compactMap(UUID.init(uuidString:)))
    }

    static var category: UNNotificationCategory {
        let end = UNNotificationAction(identifier: endAction, title: "End timer", options: [])
        return UNNotificationCategory(identifier: timerCategory, actions: [end], intentIdentifiers: [], options: [])
    }

    static func chimeFile(_ choice: String) -> String {
        switch choice {
        case "quiet": return "chime-quiet.wav"
        case "bright": return "chime-bright.wav"
        default: return "chime-gentle.wav"
        }
    }

    /// A timer that alerts as it runs out.
    private struct Target {
        let kind: String
        let title: String
        /// When it would have started with no pauses.
        let anchor: Date
        let total: TimeInterval
    }

    private static func targets(_ state: PlannerState) -> [Target] {
        guard state.settings.timerAlerts else { return [] }
        var out: [Target] = []
        if let session = state.active, session.pausedAt == nil {
            out.append(Target(kind: "session", title: session.title,
                              anchor: session.startedAt.addingTimeInterval(session.pausedSeconds),
                              total: TimeInterval(session.planned * 60)))
        }
        if let run = state.running {
            // Only a time of your own: a guess from the title isn't worth an alarm.
            let estimate = state.estimate(title: run.title, activityID: run.activityID)
            switch estimate.basis {
            case .custom, .history:
                out.append(Target(kind: "track", title: run.title, anchor: run.startedAt,
                                  total: TimeInterval(estimate.minutes * 60)))
            case .source, .guess:
                break
            }
        }
        return out
    }

    static func sync(_ state: PlannerState, now: Date, calendar: Calendar) {
        guard !Screenshots.isActive else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: UserDefaults.standard.stringArray(forKey: scheduledKey) ?? [])
        var ids: [String] = []
        func add(_ id: String, _ content: UNNotificationContent, at date: Date) {
            let interval = date.timeIntervalSince(now)
            guard interval >= 1 else { return }
            ids.append(id)
            center.add(UNNotificationRequest(identifier: id, content: content,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))) { _ in }
        }

        var alarm: (title: String, date: Date)?
        let useAlarm = canRingAlarm
        for target in targets(state) {
            for (stage, offset) in TimerAlerts.stages(total: target.total) {
                let date = target.anchor.addingTimeInterval(offset)
                guard date.timeIntervalSince(now) >= 1 else { continue }
                if stage == .final && useAlarm && (alarm == nil || date < alarm!.date) {
                    alarm = (target.title, date)
                    continue
                }
                // The final alarm repeats until you end the timer.
                let repeats = stage == .final ? 5 : 1
                for n in 0..<repeats {
                    add("timer-\(target.kind)-\(stage.rawValue)-\(n)", content(stage, target: target),
                        at: date.addingTimeInterval(Double(n) * 30))
                }
            }
        }

        let formats = Formats(calendar: calendar)
        let upcoming = state.headsUpWindows(calendar: calendar).filter { $0.warnAt > now }.prefix(headsUpLimit)
        for window in upcoming {
            let content = UNMutableNotificationContent()
            content.title = "\(window.title) in \(TimeText.duration(window.warn))"
            content.body = "Start by \(formats.time(window.day, Double(calendar.component(.hour, from: window.deadline) * 60 + calendar.component(.minute, from: window.deadline)))). Open to see the countdown."
            content.sound = UNNotificationSound(named: UNNotificationSoundName(chimeFile(state.settings.headsUpChime)))
            content.categoryIdentifier = headsUpCategory
            content.interruptionLevel = .timeSensitive
            add("heads-up-\(window.id)", content, at: window.warnAt)
        }
        UserDefaults.standard.set(ids, forKey: scheduledKey)
        // A timer that has just run out leaves its alarm ringing until you end it.
        if alarm == nil && isStillRinging(state, now: now) { return }
        syncAlarm(alarm)
    }

    private static func content(_ stage: TimerStage, target: Target) -> UNNotificationContent {
        let content = UNMutableNotificationContent()
        let left = max(1, Int((target.total * (1 - stage.fraction) / 60).rounded()))
        switch stage {
        case .gentle:
            content.title = "About \(TimeText.duration(left)) left"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("timer-80.wav"))
        case .firm:
            content.title = "\(TimeText.duration(left)) left"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("timer-90.wav"))
        case .strong:
            content.title = "Almost up"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("timer-95.wav"))
        case .final:
            content.title = "Time’s up"
            content.sound = UNNotificationSound(named: UNNotificationSoundName("timer-alarm.wav"))
        }
        content.body = "“\(target.title)”. It keeps running if you ignore this."
        content.categoryIdentifier = timerCategory
        content.userInfo = ["timer": target.kind]
        content.interruptionLevel = .timeSensitive
        return content
    }

    // MARK: The real alarm (iOS 26)

    private static var canRingAlarm: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            return AlarmManager.shared.authorizationState == .authorized
        }
        #endif
        return false
    }

    /// Asks to ring alarms the first time a timer with alerts starts.
    @MainActor
    static func authorize() {
        guard !Screenshots.isActive else { return }
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            Task { _ = await AlarmKitAlarms.authorize() }
        }
        #endif
    }

    private static func syncAlarm(_ alarm: (title: String, date: Date)?) {
        #if canImport(AlarmKit)
        if #available(iOS 26.0, *) {
            let signature = alarm.map { "\(Int($0.date.timeIntervalSince1970)) \($0.title)" } ?? ""
            let old = alarmIDs
            guard signature != UserDefaults.standard.string(forKey: alarmSignatureKey) else { return }
            UserDefaults.standard.set(signature, forKey: alarmSignatureKey)
            for id in old {
                try? AlarmManager.shared.stop(id: id)
                try? AlarmManager.shared.cancel(id: id)
            }
            UserDefaults.standard.set([String](), forKey: alarmIDsKey)
            guard let alarm else { return }
            let id = UUID()
            UserDefaults.standard.set([id.uuidString], forKey: alarmIDsKey)
            let title = LocalizedStringResource(stringLiteral: "Time’s up: \(alarm.title)")
            Task { @MainActor in
                _ = try? await AlarmManager.shared.schedule(id: id, configuration: configuration(title: title, at: alarm.date))
            }
        }
        #endif
    }

    /// Keeps a ringing alarm when the timer it belongs to has just run out.
    static func isStillRinging(_ state: PlannerState, now: Date) -> Bool {
        targets(state).contains { $0.anchor.addingTimeInterval($0.total) <= now }
    }

    #if canImport(AlarmKit)
    @available(iOS 26.0, *)
    private static func configuration(title: LocalizedStringResource, at date: Date) -> AlarmManager.AlarmConfiguration<WakeAlarmMetadata> {
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: title)
        } else {
            alert = AlarmPresentation.Alert(title: title, stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"))
        }
        let attributes = AlarmAttributes<WakeAlarmMetadata>(presentation: AlarmPresentation(alert: alert), metadata: WakeAlarmMetadata(),
                                                            tintColor: Color(red: 0.88, green: 0.26, blue: 0.11))
        return .alarm(schedule: .fixed(date), attributes: attributes, stopIntent: nil, secondaryIntent: nil)
    }
    #endif
}
