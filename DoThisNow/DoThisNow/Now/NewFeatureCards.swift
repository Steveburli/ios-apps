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
                    Text(lit ? "\(TimeText.duration(minutes)) so far" + (streak > 1 ? " · \(streak) days in a row" : "")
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
        }
        .card(padding: 16)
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
