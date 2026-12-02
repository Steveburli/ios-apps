import Foundation
import WatchConnectivity
import LittlesKit

/// The iPhone side of the Apple Watch app: sends each kid's latest status to
/// the watch after every change, and saves what's logged on the watch.
final class WatchBridge: NSObject, WCSessionDelegate {
    static let shared = WatchBridge()

    func activate() {
        guard WCSession.isSupported(), !Screenshots.isActive else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func push(_ state: FamilyState, now: Date = Date()) {
        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else { return }
        let kids = state.kids.map { kid -> WatchKid in
            let logs = state.logs
            let feed = Summary.last(logs, kidID: kid.id, kinds: [.bottle, .nursing])
            let sleep = Summary.last(logs, kidID: kid.id, kinds: [.sleep])
            let bottle = Summary.last(logs, kidID: kid.id, kinds: [.bottle])
            return WatchKid(id: kid.id, name: kid.name, emoji: kid.emoji,
                            color: Int(Theme.kidHex[((kid.color % Theme.kidHex.count) + Theme.kidHex.count) % Theme.kidHex.count]),
                            ageMonths: kid.ageMonths(on: now),
                            lastFeed: feed?.start, lastFeedDetail: feed?.detail(now: now, units: state.units) ?? "",
                            lastDiaper: Summary.last(logs, kidID: kid.id, kinds: [.diaper])?.start,
                            lastPotty: Summary.last(logs, kidID: kid.id, kinds: [.potty])?.start,
                            sleepingSince: sleep?.isRunning == true ? sleep?.start : nil,
                            lastWake: sleep?.end,
                            lastOz: bottle?.amountOz ?? 4, metric: state.settings.metric)
        }
        guard let data = try? JSONEncoder().encode(kids) else { return }
        try? session.updateApplicationContext([WatchLink.kidsKey: data, "sent": now.timeIntervalSince1970])
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in WatchBridge.shared.push(AppModel.shared.state) }
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}

    func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in WatchBridge.shared.push(AppModel.shared.state) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        Task { @MainActor in AppModel.shared.handleWatch(message) }
    }

    func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        Task { @MainActor in
            AppModel.shared.handleWatch(message)
            replyHandler(["ok": true])
        }
    }

    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        Task { @MainActor in AppModel.shared.handleWatch(userInfo) }
    }
}

extension AppModel {
    /// Saves something logged on the watch. The message's ID becomes the
    /// entry's ID, so a repeat delivery overwrites instead of doubling up.
    func handleWatch(_ message: [String: Any]) {
        guard let action = message[WatchLink.action] as? String, let kidID = message[WatchLink.kid] as? String,
              state.kid(kidID) != nil else { return }
        let id = message[WatchLink.id] as? String ?? UUID().uuidString
        let at = (message[WatchLink.at] as? Double).map { Date(timeIntervalSince1970: $0) } ?? Date()
        let kind = message[WatchLink.kind] as? String ?? ""
        switch action {
        case "bottle":
            let last = Summary.last(state.logs, kidID: kidID, kinds: [.bottle])
            save(LogEntry(id: id, kidID: kidID, kind: .bottle, start: at, amountOz: message[WatchLink.ounces] as? Double ?? last?.amountOz ?? 4,
                          milk: last?.milk ?? .formula))
        case "diaper":
            save(LogEntry(id: id, kidID: kidID, kind: .diaper, start: at, diaper: DiaperKind(rawValue: kind) ?? .wet))
        case "potty":
            save(LogEntry(id: id, kidID: kidID, kind: .potty, start: at, potty: PottyKind(rawValue: kind) ?? .pee))
        case "sleep":
            guard !state.logs.contains(where: { $0.id == id }) else { return }
            for entry in Summary.running(state.logs, kidID: kidID) where entry.kind == .sleep { stop(entry.id, at: at) }
            save(LogEntry(id: id, kidID: kidID, kind: .sleep, start: at))
        case "wake":
            for entry in Summary.running(state.logs, kidID: kidID) where entry.kind == .sleep { stop(entry.id, at: at) }
        default:
            break
        }
    }
}
