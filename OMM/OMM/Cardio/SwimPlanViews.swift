import SwiftUI
import OMMKit

/// The swims to choose from, and how long to wait before the first call.
struct SwimPlanList: View {
    @Environment(CardioStore.self) private var store
    @Binding var chosen: UUID
    @Binding var lead: Int
    let edit: (SwimPlan) -> Void

    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(store.allSwims) { plan in
                    row(plan)
                    Divider().overlay(Theme.border)
                }
                Button {
                    edit(.newCustom())
                } label: {
                    Label("Plan a swim", systemImage: "plus.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Divider().overlay(Theme.border)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Time to get in the water")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                    Picker("Time to get in the water", selection: $lead) {
                        ForEach(SwimPlan.leadChoices, id: \.self) { Text("\($0) sec").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
    }

    private func row(_ plan: SwimPlan) -> some View {
        let selected = plan.id == chosen
        return HStack(spacing: 10) {
            Button {
                chosen = plan.id
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                        .font(.title3)
                        .foregroundStyle(selected ? Theme.primary : Theme.muted)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.text)
                        Text(plan.summary)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(selected ? .isSelected : [])
            if plan.id != SwimPlan.steady30.id {
                Button {
                    edit(plan)
                } label: {
                    Image(systemName: "pencil.circle")
                        .font(.title3)
                        .foregroundStyle(Theme.primary)
                        .frame(width: 44, height: 36)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Edit \(plan.name)")
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

/// Everything the voice will say and when, to read over before getting in.
struct SwimCallsCard: View {
    let plan: SwimPlan

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("What you'll hear")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.text)
                ForEach(Array(plan.cues().enumerated()), id: \.offset) { _, cue in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(Clock.string(cue.at))
                            .font(.footnote.weight(.bold).monospacedDigit())
                            .foregroundStyle(Theme.primary)
                            .frame(width: 52, alignment: .trailing)
                        Text(cue.text)
                            .font(.footnote.weight(cue.sound == .change ? .bold : .regular))
                            .foregroundStyle(Theme.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Goes by time, so count your own laps and type them in at the end. Bluetooth doesn't carry through water: try your headphones in the shallow end first, or turn the phone's speaker up at the pool edge.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Plan a swim on dry land: pick a goal and a length and the parts are laid
/// out, then change any part's words or length.
struct SwimPlanEditor: View {
    @Environment(CardioStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State var plan: SwimPlan
    let isNew: Bool
    var onSave: (SwimPlan) -> Void = { _ in }

    @State private var goal = SwimGoal.steady
    @State private var minutes = 30
    @State private var laps = 40
    @State private var secondsPerLap = 45
    @State private var confirmingDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $plan.name)
                }
                Section {
                    Picker("Goal", selection: $goal) {
                        ForEach(SwimGoal.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    if goal == .distance {
                        number("Laps", value: $laps, range: SwimPlan.lapsRange, step: 2, text: "\(laps)")
                        number("One lap takes", value: $secondsPerLap, range: SwimPlan.secondsPerLapRange, step: 5, text: "\(secondsPerLap) sec")
                    } else {
                        number("How long", value: $minutes, range: SwimPlan.minutesRange, step: 5, text: "\(minutes) min")
                    }
                    Button(isNew ? "Lay out this swim" : "Lay it out again") { layOut() }
                        .bold()
                } header: {
                    Text("Your goal")
                } footer: {
                    Text("This fills in the parts below. It replaces any you changed by hand.")
                }
                Section {
                    ForEach($plan.parts) { $part in
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("What the voice says", text: $part.line)
                            Picker("Length", selection: $part.seconds) {
                                ForEach(lengths(including: part.seconds), id: \.self) { seconds in
                                    Text(IntervalPlan.shortLength(seconds)).tag(seconds)
                                }
                            }
                            .foregroundStyle(Theme.muted)
                        }
                    }
                    .onDelete { plan.parts.remove(atOffsets: $0) }
                    .onMove { plan.parts.move(fromOffsets: $0, toOffset: $1) }
                    Button {
                        plan.parts.append(SwimPart(line: "Steady laps", seconds: 300))
                    } label: {
                        Label("Add a part", systemImage: "plus")
                    }
                } header: {
                    HStack {
                        Text("Parts")
                        Spacer()
                        EditButton()
                            .font(.footnote)
                    }
                } footer: {
                    Text(plan.parts.isEmpty ? "Add at least one part." : plan.summary)
                }
                Section {
                    Picker("Say the time left", selection: $plan.checkInMinutes) {
                        ForEach(SwimPlan.checkInChoices, id: \.self) { minutes in
                            Text(minutes == 0 ? "Only halfway" : "Every \(minutes) min").tag(minutes)
                        }
                    }
                }
                if !isNew {
                    Section {
                        Button("Delete Swim", role: .destructive) { confirmingDelete = true }
                    }
                }
            }
            .navigationTitle(isNew ? "Plan a swim" : "Edit swim")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.saveSwim(plan)
                        onSave(plan)
                        dismiss()
                    }
                    .bold()
                    .disabled(plan.parts.isEmpty)
                }
            }
            .alert("Delete this swim?", isPresented: $confirmingDelete) {
                Button("Delete", role: .destructive) {
                    store.deleteSwim(plan)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            }
        }
        .tint(Theme.primary)
    }

    private func layOut() {
        switch goal {
        case .steady: plan.parts = SwimPlan.steadyParts(minutes: minutes)
        case .intervals: plan.parts = SwimPlan.intervalParts(minutes: minutes)
        case .distance: plan.parts = SwimPlan.distanceParts(laps: laps, secondsPerLap: secondsPerLap)
        }
    }

    private func number(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int, text: String) -> some View {
        Stepper(value: value, in: range, step: step) {
            HStack {
                Text(title)
                Spacer()
                Text(text)
                    .font(.body.weight(.bold).monospacedDigit())
                    .foregroundStyle(Theme.primary)
            }
        }
    }

    /// Keeps a laid-out length in the list even if it isn't one of the usual choices.
    private func lengths(including seconds: Int) -> [Int] {
        let usual = SwimPlan.lengthChoices
        return usual.contains(seconds) ? usual : (usual + [seconds]).sorted()
    }
}
