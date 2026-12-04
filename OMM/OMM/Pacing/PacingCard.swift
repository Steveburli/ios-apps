import SwiftUI
import OMMKit

/// The workday pacing card on the home screen: how long each rest could be if
/// the workout started now, and the latest start that still ends with work.
struct PacingCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Card {
            TimelineView(.periodic(from: .now, by: 60)) { context in
                let now = Screenshots.isActive ? Self.screenshotNow : context.date
                content(status: model.pacingStatus(now: now), now: now)
            }
        }
        .sheet(isPresented: $model.showingPacingSettings) {
            PacingSettingsView()
                .environment(model)
        }
    }

    /// 1:00 PM today, so the screenshot always shows an afternoon plan.
    private static var screenshotNow: Date {
        Calendar.current.date(bySettingHour: 13, minute: 0, second: 0, of: Date()) ?? Date()
    }

    private func content(status: WorkdayPacing.Status, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("Workday Pacing")
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Theme.text)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    model.showingPacingSettings = true
                } label: {
                    Label(status == .off ? "Set up" : "Settings", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.primary)
                }
            }
            switch status {
            case .off:
                note("Spread today's sets across your workday. OMM nudges you with how long you can rest between sets and warns you before it's too late to finish by the end of work.")
            case .dayOff:
                note("Day off. Nudges pick up on your next workday.")
            case .doneToday:
                note("Workout started today. Nudges are off until your next workday.")
            case .nothingToDo:
                note("Pick groups below to see your pace.")
            case .afterWork:
                note("Work's over for today. Nudges pick up on your next workday.")
            case .beforeWork(let startsAt, let rest, let latest, let end):
                pace(rest, "between sets if you start at \(time(startsAt))")
                deadline(latest: latest, end: end, urgent: false)
            case .open(let rest, let latest, let end):
                pace(rest, "between sets if you start now")
                deadline(latest: latest, end: end, urgent: latest.timeIntervalSince(now) < Double(WorkdayPacing.warningLeadMinutes * 60))
            case .tight(let rest, let end):
                pace(rest, "between sets if you start now")
                Text("That's under your \(model.pacing.minRestMinutes)-minute minimum. Start now to finish close to \(time(end)), or it's a workout after work.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.core)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func pace(_ minutes: Int, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("\(minutes) min")
                .font(.title.weight(.heavy).monospacedDigit())
                .foregroundStyle(Theme.primary)
            Text("rest \(detail)")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func deadline(latest: Date, end: Date, urgent: Bool) -> some View {
        Label("Start by \(time(latest)) to finish by \(time(end)) with \(model.pacing.minRestMinutes)-minute rests.",
              systemImage: urgent ? "exclamationmark.triangle.fill" : "clock")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(urgent ? Theme.core : Theme.text)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }
}
