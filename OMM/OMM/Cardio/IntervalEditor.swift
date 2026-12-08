import SwiftUI
import OMMKit

/// Make or change your own interval timer: hard and easy lengths, rounds,
/// and an optional warm-up and cool-down.
struct IntervalEditor: View {
    @Environment(CardioStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var plan: IntervalPlan
    let isNew: Bool
    var onSave: (IntervalPlan) -> Void = { _ in }
    @State private var confirmingDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $plan.name)
                }
                Section {
                    lengthPicker("Hard", value: $plan.hard, choices: IntervalPlan.lengthChoices)
                    TextField("What the voice says", text: $plan.hardLabel)
                        .foregroundStyle(Theme.muted)
                    lengthPicker("Easy", value: $plan.easy, choices: IntervalPlan.lengthChoices)
                    TextField("What the voice says", text: $plan.easyLabel)
                        .foregroundStyle(Theme.muted)
                    Stepper(value: $plan.rounds, in: IntervalPlan.roundsRange) {
                        HStack {
                            Text("Rounds")
                            Spacer()
                            Text("\(plan.rounds)")
                                .font(.body.weight(.bold).monospacedDigit())
                                .foregroundStyle(Theme.primary)
                        }
                    }
                } header: {
                    Text("Intervals")
                }
                Section {
                    lengthPicker("Warm-up", value: $plan.warmUp, choices: IntervalPlan.edgeChoices)
                    lengthPicker("Cool-down", value: $plan.coolDown, choices: IntervalPlan.edgeChoices)
                } footer: {
                    Text(plan.summary)
                }
                if !isNew {
                    Section {
                        Button("Delete Timer", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "New Interval Timer" : "Edit Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if plan.hardLabel.trimmingCharacters(in: .whitespaces).isEmpty { plan.hardLabel = "Hard" }
                        if plan.easyLabel.trimmingCharacters(in: .whitespaces).isEmpty { plan.easyLabel = "Easy" }
                        store.savePlan(plan)
                        onSave(plan)
                        dismiss()
                    }
                    .bold()
                }
            }
            .alert("Delete this timer?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) {
                    store.deletePlan(plan)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private func lengthPicker(_ title: String, value: Binding<Int>, choices: [Int]) -> some View {
        Picker(title, selection: value) {
            ForEach(allChoices(choices, including: value.wrappedValue), id: \.self) { seconds in
                Text(seconds == 0 ? "None" : IntervalPlan.shortLength(seconds)).tag(seconds)
            }
        }
    }

    /// Keeps a saved length in the list even if it isn't one of the usual choices.
    private func allChoices(_ choices: [Int], including value: Int) -> [Int] {
        choices.contains(value) ? choices : (choices + [value]).sorted()
    }
}
