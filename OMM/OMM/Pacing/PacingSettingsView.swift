import SwiftUI
import OMMKit

/// Workday pacing settings: on/off, work hours, minimum rest, how often to
/// nudge, which days are workdays, and the name in "Hey Steve".
struct PacingSettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section {
                    Toggle("Pace my workout across the workday", isOn: $model.pacing.enabled)
                        .tint(Theme.primary)
                } footer: {
                    Text("OMM nudges you during work hours with how long you could rest between sets if you started now, and warns you before it's too late to finish by the end of work. Nudges stop for the day once you start a workout.")
                }

                if model.pacing.enabled {
                    Section {
                        timePicker("Work starts", \.workStart)
                        timePicker("Work ends", \.workEnd)
                        dayPicker
                    } header: {
                        Text("Work hours")
                    }

                    Section {
                        Stepper(value: $model.pacing.minRestMinutes, in: PacingSettings.minRestRange,
                                step: PacingSettings.minRestStep) {
                            Text("Shortest rest: \(model.pacing.minRestMinutes) min")
                        }
                        Picker("Nudge me every", selection: $model.pacing.everyMinutes) {
                            ForEach(PacingSettings.everyChoices, id: \.self) { minutes in
                                Text(WorkdayPacing.durationText(minutes)).tag(minutes)
                            }
                        }
                        LabeledContent("Your first name") {
                            TextField("Optional", text: $model.pacing.name)
                                .textContentType(.givenName)
                                .multilineTextAlignment(.trailing)
                        }
                    } header: {
                        Text("Nudges")
                    } footer: {
                        Text(footer)
                    }
                }
            }
            .navigationTitle("Workday Pacing")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .bold()
                }
            }
        }
    }

    /// Explains the latest start with today's picks.
    private var footer: String {
        let sets = model.pacingSets
        guard sets > 1 else { return "Pick groups on the home screen to see your latest start." }
        let needed = WorkdayPacing.minutesNeeded(sets: sets, restMinutes: model.pacing.minRestMinutes,
                                                 cardioMinutes: model.cardioMinutesForWorkout)
        return "Today's \(sets) sets take about \(WorkdayPacing.durationText(needed)) with the shortest rest, counting about a minute per set. The last nudge comes \(WorkdayPacing.warningLeadMinutes) minutes before the latest start, then a last call."
    }

    private func timePicker(_ title: String, _ keyPath: WritableKeyPath<PacingSettings, TimeOfDay>) -> some View {
        DatePicker(title, selection: Binding(
            get: { model.pacing[keyPath: keyPath].date(on: Date()) ?? Date() },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                model.pacing[keyPath: keyPath] = TimeOfDay(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
            }), displayedComponents: .hourAndMinute)
    }

    /// Seven small round buttons, Sunday to Saturday (in the phone's order).
    private var dayPicker: some View {
        let calendar = Calendar.current
        let symbols = calendar.veryShortWeekdaySymbols
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Workdays")
            HStack(spacing: 6) {
                ForEach(order, id: \.self) { weekday in
                    let on = model.pacing.workdays.contains(weekday)
                    Button {
                        if on { model.pacing.workdays.remove(weekday) } else { model.pacing.workdays.insert(weekday) }
                    } label: {
                        Text(symbols[weekday - 1])
                            .font(.subheadline.weight(.bold))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(on ? Color.white : Theme.text)
                            .background(on ? Theme.primary : Theme.border, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(calendar.weekdaySymbols[weekday - 1])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }
}
