import SwiftUI
import DoThisNowKit

// Cards for the December 2026 additions: sunlight, Needs details, Plan
// tomorrow and the "This note may have changed" nudge.

/// The daily sunlight check-in: a sun that lights up once you've been out.
struct SunlightCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let minutes = model.outsideToday
        let lit = minutes > 0
        let running = model.state.outsideRunning
        let week = model.state.sunWeek(today: model.today, now: model.now, calendar: model.calendar)
        let streak = model.state.sunStreak(today: model.today, now: model.now, calendar: model.calendar)
        let goal = model.state.settings.sunGoal
        let watch = model.state.watchMinutes(on: model.today)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: lit ? "sun.max.fill" : "sun.max")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(lit ? Theme.meal : Theme.ink3)
                    .symbolEffect(.bounce, value: lit)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lit ? "You got outside today" : "Been outside yet?")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(lit ? "\(TimeText.duration(minutes)) of your \(TimeText.duration(goal)) goal" + (streak > 1 ? " · \(streak) days in a row" : "")
                             : "Any time outside counts. Morning light helps most.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                }
                Spacer(minLength: 0)
            }
            FlowLayout {
                Button {
                    model.toggleOutside()
                } label: {
                    Label(running ? "Stop Outside" : "Start Outside", systemImage: running ? "stop.fill" : "figure.walk")
                }
                .buttonStyle(.dtn(running ? .normal : .primary, size: .small))
                Menu {
                    ForEach([10, 20, 30], id: \.self) { minutes in
                        Button("\(minutes) minutes") { model.logOutside(minutes) }
                    }
                    if (model.state.sunlight.manual[model.today.key] ?? 0) > 0 {
                        Button("Take back what I ticked today", role: .destructive) { model.undoManualOutside() }
                    }
                } label: {
                    Text("I was outside")
                }
                .buttonStyle(.dtn(size: .small))
            }
            if let times = model.state.sunTimes(on: model.today) {
                SunTimesLine(times: times, left: model.state.daylightLeft(on: model.today, now: model.now))
            }
            if watch > 0 {
                Label("Includes \(TimeText.duration(watch)) of daylight from your Apple Watch", systemImage: "applewatch")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink2)
            }
            ForEach(model.state.openSunGuesses(now: model.now)) { guess in
                SunGuessRow(guess: guess)
            }
            HStack(spacing: 6) {
                ForEach(week, id: \.day) { sunDay in
                    VStack(spacing: 3) {
                        Circle()
                            .fill(sunDay.counts ? Theme.meal : Theme.surface2)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().strokeBorder(sunDay.day == model.today ? Theme.ink2 : .clear, lineWidth: 1.5))
                        Text(model.formats.weekdayLetter(sunDay.day))
                            .font(.caption2)
                            .foregroundStyle(Theme.ink3)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(model.formats.weekdayName(sunDay.day) + (sunDay.counts ? ", outside \(sunDay.minutes) minutes" : ", not outside"))
                }
            }
            SunResearchNote()
        }
        .card(padding: 16)
    }
}

/// "Sunrise 7:58 AM · Sunset 5:22 PM · 2 h 10 min of daylight left".
private struct SunTimesLine: View {
    @Environment(AppModel.self) private var model
    let times: SunTimes
    let left: Int?

    private var text: String {
        var parts = ["Sunrise \(model.formats.time(times.sunrise))", "Sunset \(model.formats.time(times.sunset))"]
        if let left, left > 0 { parts.append("\(TimeText.duration(left)) of daylight left") }
        return parts.joined(separator: " · ")
    }

    var body: some View {
        Label(text, systemImage: "sunset")
            .font(.footnote)
            .foregroundStyle(Theme.ink2)
    }
}

/// "You were away 11:05–11:50. Were you outside?" Only counts after a yes.
private struct SunGuessRow: View {
    @Environment(AppModel.self) private var model
    let guess: SunGuess

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Away from home \(model.formats.time(guess.start))–\(model.formats.time(guess.end)), and your Watch didn’t count daylight. Were you outside?")
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout {
                Button("Count \(TimeText.duration(guess.minutes))") {
                    model.answerSunGuess(guess.id, minutes: guess.minutes)
                }
                .buttonStyle(.dtn(.primary, size: .small))
                let parts = [10, 20, 30, 45, 60].filter { $0 < guess.minutes }
                if !parts.isEmpty {
                    Menu {
                        ForEach(parts, id: \.self) { minutes in
                            Button("\(minutes) minutes") { model.answerSunGuess(guess.id, minutes: minutes) }
                        }
                    } label: {
                        Text("Only part of it")
                    }
                    .buttonStyle(.dtn(size: .small))
                }
                Button("Not outside") {
                    model.answerSunGuess(guess.id, minutes: 0)
                }
                .buttonStyle(.dtn(size: .small))
            }
        }
        .padding(12)
        .background(Theme.surface2, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// A short, plain summary of the research, behind a tap.
private struct SunResearchNote: View {
    @State private var open = false

    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 8) {
                Text("**Morning light matters most.** Bright light early in the day sets your body clock earlier, which helps you feel sleepy at bedtime and alert in the morning.")
                Text("**More daylight through the day helps too.** A 2022 expert consensus (Brown and others, PLOS Biology) recommends bright light all through the day, at a level indoor lighting rarely reaches but even a cloudy sky usually beats. There’s no good evidence you need to go out every couple of hours; a morning stretch plus time outside in the afternoon is a sensible goal.")
                Text("**Glass counts for less.** A window lets much of the visible light through, but it drops off quickly as you move away from it, and glass blocks the UVB that makes vitamin D.")
                Text("**Dim the evening.** The same experts suggest keeping light low in the last hours before bed.")
                Text("General reading, not medical advice.")
                    .foregroundStyle(Theme.ink3)
            }
            .font(.footnote)
            .foregroundStyle(Theme.ink2)
            .padding(.top, 6)
            .fixedSize(horizontal: false, vertical: true)
        } label: {
            Text("What the research says")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.ink2)
        }
    }
}

extension Formats {
    /// "M", "T", "W" for the 7-day row.
    func weekdayLetter(_ day: CalendarDay) -> String {
        String(weekdayName(day).prefix(1))
    }
}

/// "Quick add": one text box, saved in a few seconds.
struct QuickCaptureButton: View {
    @Environment(AppModel.self) private var model
    var compact = true

    var body: some View {
        Button {
            model.sheet = .quickCapture
        } label: {
            Label(compact ? "Quick add" : "Quick add a task", systemImage: "bolt.badge.clock")
        }
        .buttonStyle(.dtn(size: compact ? .small : .regular))
        .accessibilityHint("Saves a raw task now. You add the details later.")
    }
}

/// How many raw tasks are waiting, and a way through them.
struct NeedsDetailsCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.state.rawTasks.count
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Needs details: \(count)")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text("Quick adds waiting for a time and priority. They stay off Now until you finish them.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 6)
            Button("Finish these") { model.sheet = .finishRaw }
                .buttonStyle(.dtn(.primary, size: .small))
        }
        .banner()
    }
}

/// "Plan tomorrow": the bedtime planning game.
struct PlanTomorrowCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let count = model.tomorrowCandidates.count
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: "moon.stars.fill")
                .font(.title2)
                .foregroundStyle(Theme.core)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("Plan tomorrow")
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                Text(count == 0 ? "Nothing left to sort." : "\(count) task\(count == 1 ? "" : "s") to sort. Swipe, pick winners, then fit the puzzle.")
                    .font(.footnote)
                    .foregroundStyle(Theme.ink2)
            }
            Spacer(minLength: 6)
            Button("Play") { model.sheet = .planTomorrow }
                .buttonStyle(.dtn(.primary, size: .small))
                .disabled(count == 0)
        }
        .card(padding: 14)
    }
}

/// "This note may have changed. Paste it again?"
struct NoteNudgeCard: View {
    @Environment(AppModel.self) private var model
    let source: NoteSource

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(source.label.isEmpty ? "A note you imported may have changed. Paste it again?"
                                      : "“\(source.label)” note may have changed. Paste it again?")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text("Pasting it again updates the tasks: new lines are added and you choose what to finish.")
                .font(.footnote)
                .foregroundStyle(Theme.ink2)
            FlowLayout {
                Button("Paste it again") {
                    model.pendingNoteText = nil
                    model.sheet = .importNote(source.id)
                }
                .buttonStyle(.dtn(.primary, size: .small))
                Button("Not now") { model.putOffNoteNudge(source.id) }
                    .buttonStyle(.dtn(.quiet, size: .small))
            }
        }
        .banner()
    }
}
