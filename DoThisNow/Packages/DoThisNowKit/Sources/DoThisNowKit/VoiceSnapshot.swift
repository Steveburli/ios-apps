import Foundation

// What the phone would send to a relay so Alexa can answer while the phone is
// in a pocket. Alexa can't run this Swift, so the phone does the ranking
// ahead of time for every place and a ladder of time amounts. The skill only
// looks up the right cell, adds the room boost (Engine.roomBoost) to picks
// whose `rooms` include the room you named, and reads out the best one.
// See ALEXA-PLAN.md.

public struct VoiceSnapshot: Codable, Equatable, Sendable {
    public static let version = 1
    /// The amounts of time precomputed. The skill rounds down to one of these.
    public static let buckets = [10, 15, 20, 30, 45, 60, 90, 120, 180]
    /// Picks kept per cell, so the room boost and "something else" have choices.
    public static let perCell = 5

    public var version = VoiceSnapshot.version
    public var made: Date
    /// The phone's time zone, for "until 5:00".
    public var timeZone: String
    /// The place the Now tab was last set to, used when you don't say one.
    public var defaultPlace: Place
    /// Today's coming fixed points (work, events, meetings, blocks, dinner, bed),
    /// so "until the next thing" still works hours after the snapshot was made.
    public var boundaries: [Point]
    public var cells: [Cell]
    /// Room words the phone knows, so the skill matches rooms the same way.
    public var rooms: [String: [String]]
    /// The place each room counts as ("office" is the computer, the rest are home).
    public var roomPlaces: [String: Place]
    /// Active tasks, so the skill can tell an empty list from nothing fitting.
    public var taskCount: Int
    /// The session running on the Now tab, for "what should I do next?"
    public var active: Active?

    public struct Active: Codable, Equatable, Sendable {
        public var taskIDs: [String]
        public var title: String
        public var endsAt: Date
    }

    /// Dates as seconds since 1970, which JavaScript reads directly.
    public static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        return encoder
    }

    public static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return decoder
    }

    public struct Point: Codable, Equatable, Sendable {
        public var at: Date
        public var label: String
    }

    public struct Cell: Codable, Equatable, Sendable {
        public var place: Place
        public var minutes: Int
        public var picks: [Pick]
    }

    public struct Pick: Codable, Equatable, Sendable {
        public var taskIDs: [String]
        public var title: String
        public var minutes: Int
        public var score: Double
        /// Rooms its tasks mention, by key.
        public var rooms: [String]
        /// The sentence to say, with its best reason.
        public var text: String
        /// The same without the reason. When the room boost applies, the skill
        /// says this plus "It’s in the family room.", as `Engine.voiceAnswer` does.
        public var lead: String
    }
}

extension Engine {
    /// The upcoming fixed points today, in order, at most `limit`.
    public func boundaries(limit: Int = 16) -> [VoiceSnapshot.Point] {
        var out: [VoiceSnapshot.Point] = []
        var at = now
        let midnight = today.startDate(calendar: calendar).addingTimeInterval(86_400)
        while out.count < limit {
            let probe = Engine(state: state, now: at, formats: formats, preferredEventID: preferredEventID)
            guard let next = probe.nextBoundary() else { break }
            let date = at.addingTimeInterval(Double(next.minutes) * 60)
            if date >= midnight { break }
            out.append(VoiceSnapshot.Point(at: date, label: next.label))
            // Step past it; nextBoundary only looks five or more minutes ahead.
            at = date.addingTimeInterval(60)
        }
        return out
    }

    /// Everything Alexa needs to answer for the next few hours.
    public func voiceSnapshot() -> VoiceSnapshot {
        var cells: [VoiceSnapshot.Cell] = []
        for place in Place.current {
            for minutes in VoiceSnapshot.buckets {
                let query = VoiceQuery(minutes: minutes, spot: Spot(place: place))
                let picks = voicePicks(query).picks.prefix(VoiceSnapshot.perCell).map { pick in
                    VoiceSnapshot.Pick(taskIDs: pick.tasks.map(\.id), title: pick.title, minutes: pick.minutes,
                                       score: pick.score,
                                       rooms: Array(Set(pick.tasks.flatMap { Spot.rooms(mentionedIn: $0.title + "\n" + $0.notes) })).sorted(),
                                       text: VoiceText.say(pick), lead: VoiceText.say(pick, reason: false))
                }
                cells.append(VoiceSnapshot.Cell(place: place, minutes: minutes, picks: Array(picks)))
            }
        }
        var rooms: [String: [String]] = [:]
        var roomPlaces: [String: Place] = [:]
        for entry in Spot.roomWords {
            rooms[entry.room] = entry.words
            roomPlaces[entry.room] = entry.place
        }
        let active = state.active.map {
            VoiceSnapshot.Active(taskIDs: $0.taskIDs, title: $0.title,
                                 endsAt: $0.startedAt.addingTimeInterval($0.pausedSeconds + Double($0.planned) * 60))
        }
        return VoiceSnapshot(made: now, timeZone: calendar.timeZone.identifier, defaultPlace: state.context.place,
                             boundaries: boundaries(), cells: cells, rooms: rooms, roomPlaces: roomPlaces,
                             taskCount: state.activeTasks.count, active: active)
    }
}
