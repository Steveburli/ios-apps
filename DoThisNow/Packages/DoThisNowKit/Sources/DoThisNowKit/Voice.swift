import Foundation

// "What should I do now?" asked out loud, through Siri today and Alexa later.
// App only (the web app has no voice). It reuses the recommender unchanged
// and only adds: a spoken place or room, a spoken amount of time, a nudge
// toward tasks that mention the room you're in, and a sentence to say back.

/// Where you say you are: "in the family room", "at the office", "out running errands".
public struct Spot: Equatable, Sendable, Codable {
    public var place: Place
    /// A room at home ("family room", "kitchen", "yard"), when you named one.
    public var room: String?

    public init(place: Place, room: String? = nil) {
        self.place = place
        self.room = room
    }

    /// Rooms at home, each with the words that mean it. The first name is the room's key.
    /// "Home office" counts as the computer, since that's where the computer is.
    public static let roomWords: [(room: String, place: Place, words: [String])] = [
        ("family room", .home, ["family room", "den", "tv room", "rec room"]),
        ("living room", .home, ["living room", "front room", "lounge"]),
        ("kitchen", .home, ["kitchen", "pantry"]),
        ("dining room", .home, ["dining room"]),
        ("garage", .home, ["garage"]),
        ("basement", .home, ["basement"]),
        ("bedroom", .home, ["bedroom", "master bedroom", "our room", "my room"]),
        ("kids room", .home, ["kids room", "kids' room", "playroom", "play room", "nursery"]),
        ("bathroom", .home, ["bathroom", "bath"]),
        ("laundry room", .home, ["laundry room", "mudroom", "mud room"]),
        ("yard", .home, ["yard", "backyard", "back yard", "front yard", "patio", "deck", "porch", "driveway"]),
        ("office", .computer, ["home office"]),
    ]

    /// Places that aren't rooms. Checked after rooms, so "home office" wins over "office".
    static let places: [(place: Place, words: [String])] = [
        (.computer, ["computer", "desk", "laptop"]),
        (.office, ["office", "at work", "the office"]),
        (.errand, ["errand", "errands", "out and about", "in the car", "car", "store", "town", "shopping", "out"]),
        (.phone, ["on my phone", "phone"]),
        (.home, ["home", "house", "inside"]),
    ]

    /// The place and room in a phrase, or nil when it names neither.
    public static func parse(_ text: String?) -> Spot? {
        guard let text else { return nil }
        let words = " " + VoiceText.words(text).joined(separator: " ") + " "
        guard words.count > 2 else { return nil }
        // Longest phrases first, so "laundry room" isn't read as just "room".
        var best: (length: Int, spot: Spot)?
        for entry in roomWords {
            for word in entry.words where words.contains(" \(VoiceText.words(word).joined(separator: " ")) ") {
                if word.count > (best?.length ?? 0) {
                    best = (word.count, Spot(place: entry.place, room: entry.room))
                }
            }
        }
        if let best { return best.spot }
        for entry in places {
            for word in entry.words where words.contains(" \(word) ") {
                return Spot(place: entry.place)
            }
        }
        return nil
    }

    /// The rooms a task's title or notes mention, by key.
    public static func rooms(mentionedIn text: String) -> [String] {
        let words = " " + VoiceText.words(text).joined(separator: " ") + " "
        return roomWords.filter { entry in
            entry.words.contains { words.contains(" \(VoiceText.words($0).joined(separator: " ")) ") }
        }.map(\.room)
    }
}

/// One spoken question.
public struct VoiceQuery: Equatable, Sendable {
    /// Minutes you said you have. nil means "until the next thing on my day".
    public var minutes: Int?
    public var spot: Spot?
    /// "What should I do next?": if a session is running, skip its tasks.
    public var next: Bool
    /// How many answers to skip, for "something else".
    public var skip: Int

    public init(minutes: Int? = nil, spot: Spot? = nil, next: Bool = false, skip: Int = 0) {
        self.minutes = minutes
        self.spot = spot
        self.next = next
        self.skip = skip
    }

    /// Reads a whole sentence: "I'm in the family room and I have 20 minutes, what should I do?"
    public static func parse(_ text: String) -> VoiceQuery {
        let words = VoiceText.words(text)
        return VoiceQuery(minutes: VoiceText.minutes(in: text),
                          spot: Spot.parse(text),
                          next: words.contains("next"),
                          skip: 0)
    }
}

/// What Siri or Alexa says back.
public struct VoiceAnswer: Equatable, Sendable {
    public let pick: Candidate?
    public let text: String
    /// The minutes the pick had to fit in.
    public let available: Int
    public let place: Place
    public let room: String?
}

extension Engine {
    /// The room boost: enough to lift a task over others of its tier, not over a higher tier.
    public static let roomBoost: Double = 60

    /// The context for a spoken question. It starts fresh rather than from the
    /// Now tab's toggles, so a TV toggle left on doesn't quietly hide tasks.
    public func voiceContext(_ query: VoiceQuery) -> NowContext {
        var context = NowContext()
        context.place = query.spot?.place ?? state.context.place
        context.timeMinutes = query.minutes
        return context
    }

    /// Suggestions for a spoken question, best first.
    public func voicePicks(_ query: VoiceQuery) -> (picks: [Candidate], available: Int) {
        let context = voiceContext(query)
        var available = availableMinutes(context)
        var skip: Set<String> = []
        if query.next, let active = state.active {
            skip.formUnion(active.taskIDs)
            if query.minutes == nil {
                // The time left after the current session ends.
                let end = active.startedAt.addingTimeInterval(Double(active.planned) * 60)
                available = max(5, available - max(0, Int(end.timeIntervalSince(now) / 60)))
            }
        }
        var picks = recommend(context, available: available, skip: skip)
        if let room = query.spot?.room {
            picks = picks.map { pick in
                let inRoom = pick.tasks.contains { Spot.rooms(mentionedIn: $0.title + "\n" + $0.notes).contains(room) }
                guard inRoom else { return pick }
                return Candidate(kind: pick.kind, id: pick.id, tasks: pick.tasks, title: pick.title, minutes: pick.minutes,
                                 score: pick.score + Engine.roomBoost, reasons: ["It’s in the \(room)"] + pick.reasons,
                                 finish: pick.finish)
            }
            .stableSorted { $0.score > $1.score }
        }
        return (picks, available)
    }

    /// The one best thing, as a sentence to say out loud.
    public func voiceAnswer(_ query: VoiceQuery) -> VoiceAnswer {
        let context = voiceContext(query)
        let (picks, available) = voicePicks(query)
        let pick = picks.count > query.skip ? picks[query.skip] : nil
        let text: String
        if let pick {
            text = VoiceText.say(pick)
        } else if state.activeTasks.isEmpty {
            text = "Your list is empty. Add a few things in Do This Now or Reminders first."
        } else if query.skip > 0 {
            text = "That’s everything that fits right now."
        } else {
            let place = (query.spot?.room).map { "in the \($0)" } ?? context.place.label.lowercased()
            text = "Nothing on your list fits in \(VoiceText.spoken(available)) \(place). Try giving yourself more time, or another place."
        }
        return VoiceAnswer(pick: pick, text: text, available: available, place: context.place, room: query.spot?.room)
    }
}

/// Words and numbers for speech.
public enum VoiceText {
    /// Lowercased words without punctuation. Apostrophes are dropped, so "kids'" is "kids".
    public static func words(_ text: String) -> [String] {
        text.lowercased()
            .replacingOccurrences(of: "’", with: "")
            .replacingOccurrences(of: "'", with: "")
            .split { !$0.isLetter && !$0.isNumber && $0 != "." }
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { !$0.isEmpty }
    }

    /// "20 minutes", "1 hour", "1 hour and 15 minutes".
    public static func spoken(_ minutes: Int) -> String {
        let m = max(0, minutes)
        if m < 60 { return m == 1 ? "1 minute" : "\(m) minutes" }
        let hours = m / 60, rest = m % 60
        let h = hours == 1 ? "1 hour" : "\(hours) hours"
        return rest == 0 ? h : "\(h) and \(spoken(rest))"
    }

    /// A list for speech: "A", "A and B", "A, B and C".
    public static func list(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        if items.count == 1 { return last }
        return items.dropLast().joined(separator: ", ") + " and " + last
    }

    /// The sentence for a pick, with its best reason unless `reason` is false.
    public static func say(_ pick: Candidate, reason: Bool = true) -> String {
        var parts: [String] = []
        switch pick.kind {
        case .task:
            parts.append("Do this now: \(pick.title).")
            parts.append(pick.finish ? "It takes about \(spoken(pick.minutes))." : "Give it \(spoken(pick.minutes)).")
        case .errands:
            parts.append("Do an errand run: \(list(pick.tasks.map(\.title))).")
            parts.append("About \(spoken(pick.minutes)) in all.")
        case .sweep:
            parts.append("Knock out \(pick.tasks.count) little things: \(list(pick.tasks.map(\.title))).")
            parts.append("About \(spoken(pick.minutes)) in all.")
        }
        if reason, let why = pick.reasons.first(where: { !$0.hasPrefix("You can finish it") }) {
            parts.append(why + ".")
        }
        return parts.joined(separator: " ")
    }

    private static let ones: [String: Int] = [
        "zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
        "seventeen": 17, "eighteen": 18, "nineteen": 19, "a": 1, "an": 1, "couple": 2, "few": 3,
    ]
    private static let tens: [String: Int] = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "ninety": 90]

    /// The amount of time in a sentence, in minutes: "20 minutes", "twenty-five mins",
    /// "an hour", "half an hour", "an hour and a half", "1.5 hours", "2 hours 15 minutes".
    /// nil when the sentence names no time.
    public static func minutes(in text: String) -> Int? {
        let w = words(text)
        // Turn number words into numbers ("twenty five" → 25, "a couple of" → 2) and drop "of".
        var tokens: [String] = []
        var i = 0
        while i < w.count {
            if let t = tens[w[i]] {
                if i + 1 < w.count, let o = ones[w[i + 1]], o > 0, o < 10 {
                    tokens.append(String(t + o)); i += 2; continue
                }
                tokens.append(String(t)); i += 1; continue
            }
            if let o = ones[w[i]] {
                tokens.append(String(o)); i += 1; continue
            }
            if w[i] == "of" { i += 1; continue }
            tokens.append(w[i]); i += 1
        }

        func isHour(_ s: String) -> Bool { ["hour", "hours", "hr", "hrs", "h"].contains(s) }
        func isMinute(_ s: String) -> Bool { ["minute", "minutes", "min", "mins", "m"].contains(s) }

        var total = 0.0
        var found = false
        var k = 0
        while k < tokens.count {
            let token = tokens[k]
            // "half an hour", "half hour"
            if token == "half", k + 1 < tokens.count,
               isHour(tokens[k + 1]) || (tokens[k + 1] == "1" && k + 2 < tokens.count && isHour(tokens[k + 2])) {
                total += 30; found = true
                k += isHour(tokens[k + 1]) ? 2 : 3; continue
            }
            // "quarter of an hour", "quarter hour"
            if token == "quarter", k + 1 < tokens.count,
               isHour(tokens[k + 1]) || (tokens[k + 1] == "1" && k + 2 < tokens.count && isHour(tokens[k + 2])) {
                total += 15; found = true
                k += isHour(tokens[k + 1]) ? 2 : 3; continue
            }
            if let n = Double(token), k + 1 < tokens.count {
                var unitAt = k + 1
                var amount = n
                // "2 and a half hours"
                if tokens[unitAt] == "and", unitAt + 2 < tokens.count, tokens[unitAt + 1] == "1", tokens[unitAt + 2] == "half",
                   unitAt + 3 < tokens.count, isHour(tokens[unitAt + 3]) {
                    amount += 0.5; unitAt += 3
                }
                if isHour(tokens[unitAt]) {
                    total += amount * 60; found = true
                    k = unitAt + 1
                    // "an hour and a half"
                    if k + 2 < tokens.count, tokens[k] == "and", tokens[k + 1] == "1", tokens[k + 2] == "half" {
                        total += 30; k += 3
                    }
                    continue
                }
                if isMinute(tokens[unitAt]) {
                    total += amount; found = true
                    k = unitAt + 1; continue
                }
            }
            k += 1
        }
        guard found else { return nil }
        let rounded = Int(total.rounded())
        return rounded > 0 ? rounded : nil
    }
}
