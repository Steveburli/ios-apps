import Foundation
import WatchConnectivity

/// The watch side: the kids' latest status from the iPhone, and sending
/// what's logged here back to it. The last status is kept so the watch shows
/// something while the phone is out of reach.
final class WatchStore: NSObject, ObservableObject, WCSessionDelegate {
    @Published var kids: [WatchKid] = []
    @Published var lastSync: Date?

    private let cacheKey = "kids"

    override init() {
        super.init()
        if let data = UserDefaults.standard.data(forKey: cacheKey),
           let cached = try? JSONDecoder().decode([WatchKid].self, from: data) {
            kids = cached
        }
        if WCSession.isSupported() {
            WCSession.default.delegate = self
            WCSession.default.activate()
        }
    }

    func kid(_ id: String) -> WatchKid? {
        kids.first { $0.id == id }
    }

    /// Sends a log to the phone right away when it's reachable, otherwise queued
    /// until it is. Updates the watch's own copy now, so it feels instant.
    func log(_ action: String, kid: String, extra: [String: Any] = [:]) {
        let message = WatchLink.message(action, kid: kid, extra: extra)
        let session = WCSession.default
        if session.activationState == .activated && session.isReachable {
            session.sendMessage(message, replyHandler: { _ in }, errorHandler: { _ in session.transferUserInfo(message) })
        } else {
            session.transferUserInfo(message)
        }
        guard let index = kids.firstIndex(where: { $0.id == kid }) else { return }
        let now = Date()
        switch action {
        case "bottle":
            kids[index].lastFeed = now
            if let oz = extra[WatchLink.ounces] as? Double { kids[index].lastOz = oz }
        case "diaper": kids[index].lastDiaper = now
        case "potty": kids[index].lastPotty = now
        case "sleep": kids[index].sleepingSince = now
        case "wake":
            kids[index].sleepingSince = nil
            kids[index].lastWake = now
        default: break
        }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(kids) { UserDefaults.standard.set(data, forKey: cacheKey) }
    }

    private func apply(_ context: [String: Any]) {
        guard let data = context[WatchLink.kidsKey] as? Data, let decoded = try? JSONDecoder().decode([WatchKid].self, from: data) else { return }
        DispatchQueue.main.async {
            self.kids = decoded
            self.lastSync = Date()
            self.save()
        }
    }

    // MARK: WCSessionDelegate

    func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        apply(session.receivedApplicationContext)
    }

    func session(_ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        apply(applicationContext)
    }
}
