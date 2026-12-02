import Foundation

/// What the iPhone tells the watch about one kid, sent as JSON in the
/// WatchConnectivity application context. Compiled into the app and the watch.
struct WatchKid: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var emoji: String
    /// 0xRRGGBB.
    var color: Int
    var ageMonths: Int
    var lastFeed: Date?
    var lastFeedDetail: String
    var lastDiaper: Date?
    var lastPotty: Date?
    var sleepingSince: Date?
    var lastWake: Date?
    /// The last bottle's size, in ounces, to start the amount at.
    var lastOz: Double
    var metric: Bool

    /// Babies and young toddlers get bottle and diaper buttons; older kids get potty.
    var showsBottle: Bool { ageMonths < 18 }
    var showsDiaper: Bool { ageMonths < 36 }
    var showsPotty: Bool { ageMonths >= 18 }
}

/// Keys for messages from the watch. Each message has an `id`, used as the
/// log entry's ID on the phone, so a message that arrives twice is saved once.
enum WatchLink {
    static let kidsKey = "kids"
    static let action = "action"
    static let kid = "kid"
    static let id = "id"
    static let at = "at"
    static let ounces = "oz"
    static let kind = "kind"

    /// Actions: "bottle" (oz), "diaper" (kind: wet, dirty, mixed), "potty" (kind: pee, poop, accident), "sleep", "wake".
    static func message(_ action: String, kid: String, extra: [String: Any] = [:]) -> [String: Any] {
        var message: [String: Any] = [WatchLink.action: action, WatchLink.kid: kid, WatchLink.id: UUID().uuidString,
                                      WatchLink.at: Date().timeIntervalSince1970]
        for (key, value) in extra { message[key] = value }
        return message
    }
}
