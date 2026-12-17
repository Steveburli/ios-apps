import Foundation

// Sunrise and sunset, the morning and pace alerts, and away-from-home guesses
// for the sunlight card (app only). Worked out on the phone: no weather account.

/// Today's sunrise and sunset for a spot.
public struct SunTimes: Equatable, Sendable {
    public let sunrise: Date
    public let sunset: Date

    /// The usual sunrise equation (the Sun's center 0.833° below the horizon,
    /// which allows for its size and the air bending the light). Good to a
    /// minute or two away from the poles. Nil when the Sun doesn't rise or set that day.
    public static func on(_ day: CalendarDay, at spot: Coordinate) -> SunTimes? {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard let noon = utc.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)) else { return nil }
        let julianNoon = noon.timeIntervalSince1970 / 86_400 + 2_440_587.5
        // Whole days since noon on Jan 1 2000 (the J2000 epoch).
        let n = (julianNoon - 2_451_545.0).rounded()
        let meanNoon = n - spot.longitude / 360
        let anomaly = normalized(357.5291 + 0.985_600_28 * meanNoon)
        let m = radians(anomaly)
        let center = 1.9148 * sin(m) + 0.0200 * sin(2 * m) + 0.0003 * sin(3 * m)
        let lambda = radians(normalized(anomaly + center + 180 + 102.9372))
        let transit = 2_451_545.0 + meanNoon + 0.0053 * sin(m) - 0.0069 * sin(2 * lambda)
        let declination = asin(sin(lambda) * sin(radians(23.4397)))
        let latitude = radians(spot.latitude)
        let cosHour = (sin(radians(-0.833)) - sin(latitude) * sin(declination)) / (cos(latitude) * cos(declination))
        guard cosHour >= -1, cosHour <= 1 else { return nil }
        let half = acos(cosHour) * 180 / .pi / 360
        return SunTimes(sunrise: date(julian: transit - half), sunset: date(julian: transit + half))
    }

    private static func radians(_ degrees: Double) -> Double { degrees * .pi / 180 }

    private static func normalized(_ degrees: Double) -> Double {
        let value = degrees.truncatingRemainder(dividingBy: 360)
        return value < 0 ? value + 360 : value
    }

    private static func date(julian: Double) -> Date {
        Date(timeIntervalSince1970: (julian - 2_440_587.5) * 86_400)
    }
}

/// The afternoon "you're short of your goal" alert.
public struct SunPace: Equatable, Sendable {
    /// When to send it.
    public let at: Date
    /// Minutes still needed to reach the goal.
    public let need: Int
    /// Minutes from `at` until sunset.
    public let untilDark: Int
}

extension PlannerState {
    /// The place that counts as home for away guesses: the one picked in
    /// Settings, else a watched place called Home.
    public var sunHome: WatchedPlace? {
        if let id = settings.sunHomeID, let place = placeTimers.place(id) { return place }
        return placeTimers.places.first { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == "home" }
    }

    /// Sunrise and sunset for a day where you are (home first, else the last spot seen).
    public func sunTimes(on day: CalendarDay) -> SunTimes? {
        guard let spot = sunHome?.coordinate ?? sunlight.spot else { return nil }
        return SunTimes.on(day, at: spot)
    }

    /// The morning nudge: at the cut-off (10 AM to start) on a day with no
    /// daylight yet. Nil when it's off, you've been out, or it's past.
    public func morningSunAlert(on day: CalendarDay, now: Date, calendar: Calendar) -> Date? {
        guard settings.sunCheckIn, settings.sunMorning else { return nil }
        guard outsideMinutes(on: day, now: now, calendar: calendar) == 0 else { return nil }
        let at = day.date(atMinute: Double(settings.sunMorningBy), calendar: calendar)
        return at > now ? at : nil
    }

    /// The pace alert: in the afternoon, when you're short of the goal, early
    /// enough to make up the rest before dark (with half an hour to spare).
    /// Only confirmed minutes count: Watch daylight, your timer, ticks, and
    /// guesses you said yes to, never guesses still waiting for an answer.
    public func sunPaceAlert(on day: CalendarDay, now: Date, calendar: Calendar) -> SunPace? {
        guard settings.sunCheckIn, settings.sunPace, let times = sunTimes(on: day) else { return nil }
        let have = outsideMinutes(on: day, now: now, calendar: calendar)
        guard have < settings.sunGoal else { return nil }
        let need = settings.sunGoal - have
        let afternoon = day.date(atMinute: 13 * 60, calendar: calendar)
        let at = max(afternoon, times.sunset.addingTimeInterval(-Double(need + 30) * 60))
        guard at > now, at < times.sunset else { return nil }
        return SunPace(at: at, need: need, untilDark: Int((times.sunset.timeIntervalSince(at) / 60).rounded()))
    }

    /// Daylight left today, in minutes (nil before sunrise is known or after dark).
    public func daylightLeft(on day: CalendarDay, now: Date) -> Int? {
        guard let times = sunTimes(on: day), now < times.sunset else { return nil }
        return Int((times.sunset.timeIntervalSince(max(now, times.sunrise)) / 60).rounded())
    }

    /// The phone crossed home's edge. Leaving starts an away stretch; coming
    /// back offers its daylight part as a guess (10 minutes or more).
    /// Returns true when something changed.
    @discardableResult
    public mutating func sunCrossed(placeID: String, _ crossing: PlaceCrossing, at time: Date, calendar: Calendar) -> Bool {
        guard settings.sunCheckIn, let home = sunHome, home.id == placeID else { return false }
        switch crossing {
        case .leave:
            sunlight.awaySince = time
            return true
        case .arrive:
            guard let since = sunlight.awaySince else { return false }
            sunlight.awaySince = nil
            var start = since
            var end = time
            if let times = sunTimes(on: CalendarDay(since, calendar: calendar)) {
                start = max(start, times.sunrise)
                end = min(end, times.sunset)
            }
            let guess = SunGuess(start: start, end: end)
            if end > start, guess.minutes >= SunGuess.minimum {
                sunlight.guesses.append(guess)
            }
            return true
        }
    }

    /// Guesses still waiting for an answer, from the last day and a half.
    public func openSunGuesses(now: Date) -> [SunGuess] {
        sunlight.guesses.filter { $0.isOpen && now.timeIntervalSince($0.end) < 36 * 3600 }
    }

    /// Your answer to a guess: the minutes to count, or 0 for "not outside".
    public mutating func answerSunGuess(_ id: String, minutes: Int) {
        guard let index = sunlight.guesses.firstIndex(where: { $0.id == id }) else { return }
        sunlight.guesses[index].counted = max(0, min(minutes, sunlight.guesses[index].minutes))
    }

    /// Drops a guess the Watch already covered.
    public mutating func dropSunGuess(_ id: String) {
        sunlight.guesses.removeAll { $0.id == id && $0.isOpen }
    }
}
