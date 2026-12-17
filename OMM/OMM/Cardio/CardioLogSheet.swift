import SwiftUI
import OMMKit

/// "What did you do?": the activity, minutes and one number that fits it
/// (miles, laps, level or floors), with a "Try a little more" goal from last
/// time. Shown after a cardio session and from the Cardio tab's Log cardio.
struct CardioLogSheet: View {
    @Environment(CardioStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let request: CardioStore.LogRequest

    @State private var activity: CardioActivity?
    @State private var minutes = 20
    @State private var amountText = ""
    @FocusState private var amountFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Activity", selection: $activity) {
                        Text("Pick one").tag(CardioActivity?.none)
                        pickerGroup("On your own", CardioActivity.outdoor)
                        pickerGroup("Gym", CardioActivity.gym)
                        pickerGroup("No equipment", CardioActivity.noEquipment)
                        pickerGroup("More", CardioActivity.more)
                        Text(CardioActivity.intervals.name).tag(Optional(CardioActivity.intervals))
                    }
                    Stepper(value: $minutes, in: 1...300) {
                        HStack {
                            Text("Minutes")
                            Spacer()
                            Text("\(minutes)")
                                .font(.body.weight(.bold).monospacedDigit())
                                .foregroundStyle(Theme.primary)
                        }
                    }
                    if let activity, activity.measure != .minutes {
                        HStack {
                            Text(activity.measure.question)
                            Spacer()
                            TextField("Optional", text: $amountText)
                                .keyboardType(activity.measure.allowsDecimals ? .decimalPad : .numberPad)
                                .multilineTextAlignment(.trailing)
                                .focused($amountFocused)
                                .frame(maxWidth: 120)
                        }
                    }
                } footer: {
                    Text("Only minutes are needed. The extra number lets OMM suggest a little more next time.")
                }

                if let activity, let goal = store.goal(for: activity) {
                    Section("Try a little more") {
                        Button {
                            fill(goal)
                        } label: {
                            GoalChip(goal: goal, selected: isFilled(goal))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Fills in the goal")
                    }
                }
            }
            .navigationTitle("Log cardio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(request.onDone == nil ? "Cancel" : "Skip") { close() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveAndClose() }
                        .bold()
                        .disabled(activity == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { amountFocused = false }
                }
            }
        }
        .onAppear {
            activity = request.activity
            minutes = max(1, request.minutes)
        }
    }

    @ViewBuilder
    private func pickerGroup(_ title: String, _ list: [CardioActivity]) -> some View {
        Section(title) {
            ForEach(list) { item in
                Text(item.name).tag(Optional(item))
            }
        }
    }

    private var amount: Double? {
        let text = amountText.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(text), value > 0 else { return nil }
        return value
    }

    private func fill(_ goal: CardioGoal) {
        if goal.measure == .minutes {
            minutes = Int(goal.target.rounded())
        } else {
            amountText = goal.measure.allowsDecimals ? String(format: "%.1f", goal.target) : String(Int(goal.target.rounded()))
        }
    }

    private func isFilled(_ goal: CardioGoal) -> Bool {
        if goal.measure == .minutes { return minutes == Int(goal.target.rounded()) }
        guard let amount else { return false }
        return abs(amount - goal.target) < 0.001
    }

    private func saveAndClose() {
        guard let activity else { return }
        store.add(activity: activity, minutes: minutes, amount: activity.measure == .minutes ? nil : amount)
        close()
    }

    private func close() {
        let onDone = request.onDone
        dismiss()
        onDone?()
    }
}

/// "1.5 mi last time, try 1.6", tappable like the weight suggestion.
struct GoalChip: View {
    let goal: CardioGoal
    var selected = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: goal.raised ? "arrow.up.right.circle.fill" : "arrow.clockwise.circle.fill")
                .font(.title3)
            Text(goal.text)
                .font(.subheadline.weight(.bold))
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if selected {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.heavy))
            }
        }
        .foregroundStyle(selected ? Color.white : Theme.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(selected ? Theme.primary : Theme.labelBackground,
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
    }
}
