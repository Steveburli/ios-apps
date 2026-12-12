import SwiftUI
import UIKit
import OMMKit

/// One set: the body area, the exercises to choose from, and the rest timer
/// pinned to the bottom.
struct WorkoutView: View {
    @Environment(AppModel.self) private var model
    let session: WorkoutSession
    @State private var confirmingExit = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        confirmingExit = true
                    } label: {
                        Label("Back to Home", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .padding(.vertical, 6)
                    }
                    .id("top")

                    if let group = session.group {
                        header(group)
                        if session.chosenExercise(for: group) == nil {
                            Label("Tap the exercise you're doing to log it.", systemImage: "hand.tap.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.white)
                                .padding(.horizontal, 4)
                        }
                        ExerciseSection(title: "No Equipment", tint: Theme.primary, group: group,
                                        exercises: group.noEquipment)
                        ExerciseSection(title: "Gym / Equipment", tint: Theme.deep, group: group,
                                        exercises: group.gym)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: session.index) {
                proxy.scrollTo("top", anchor: .top)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            TimerBar(session: session)
        }
        .sensoryFeedback(.success, trigger: session.rest.endedCount)
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .confirmationDialog("End this workout?", isPresented: $confirmingExit, titleVisibility: .visible) {
            Button("End Workout", role: .destructive) { model.endWorkoutEarly() }
            Button("Keep Going", role: .cancel) {}
        } message: {
            Text("Sets from this workout won't be saved.")
        }
    }

    private func header(_ group: MuscleGroup) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(group.category.title.uppercased())
                .font(.caption.weight(.heavy))
                .tracking(1)
                .opacity(0.85)
            Text(group.area)
                .font(.system(size: 32, weight: .heavy))
                .padding(.trailing, 56)
            Text("\(group.name) — Set \(session.step.set) of \(WorkoutPlan.setsPerGroup)")
                .font(.headline.weight(.medium))
                .opacity(0.92)
        }
        .foregroundStyle(Color.white)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(group.category.color, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.3)))
        .overlay(alignment: .topTrailing) {
            Text(session.progressLabel)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.2), in: Capsule())
                .padding(14)
                .accessibilityLabel("Step \(session.index + 1) of \(session.plan.steps.count)")
        }
        .shadow(color: Theme.shadow.opacity(0.3), radius: 14, y: 10)
        .accessibilityElement(children: .combine)
    }
}

/// A numbered list of five exercises under a colored heading. With a muscle
/// group, each row shows your last weight and reps and a suggested weight.
struct ExerciseSection: View {
    @Environment(AppModel.self) private var model
    let title: String
    let tint: Color
    var group: MuscleGroup?
    let exercises: [String]
    @State private var howTo: HowToItem?

    var body: some View {
        VStack(spacing: 0) {
            Text(title.uppercased())
                .font(.footnote.weight(.heavy))
                .tracking(1)
                .foregroundStyle(Color.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 11)
                .background(tint)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(exercises.enumerated()), id: \.offset) { index, exercise in
                if index > 0 {
                    Divider().overlay(Theme.border)
                }
                row(number: index + 1, exercise: exercise)
            }
        }
        .background(Color.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Theme.shadow.opacity(0.18), radius: 12, y: 8)
        .sheet(item: $howTo) { item in
            HowToSheet(move: item.move)
        }
        .onAppear {
            // `-screenshots howto` opens the first drawing in the list.
            if Screenshots.screen == "howto", howTo == nil, let group, let first = exercises.first,
               group.noEquipment.first == first, let move = HowTo.move(groupKey: group.key, exercise: first) {
                howTo = HowToItem(move: move)
            }
        }
    }

    private func row(number: Int, exercise: String) -> some View {
        let chosen = group.map { model.session?.chosenExercise(for: $0) == exercise } ?? false
        return VStack(alignment: .leading, spacing: 10) {
            rowContent(number: number, exercise: exercise, chosen: chosen)
                .contentShape(Rectangle())
                .onTapGesture { choose(exercise) }
            if chosen, let group, let session = model.session {
                SetLogPanel(session: session, group: group, exercise: exercise, tint: tint)
                    .padding(.leading, 36)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(chosen ? tint.opacity(0.08) : Color.clear)
        .animation(.easeOut(duration: 0.2), value: chosen)
    }

    private func choose(_ exercise: String) {
        guard let group else { return }
        model.session?.choose(exercise, for: group)
    }

    private func rowContent(number: Int, exercise: String, chosen: Bool) -> some View {
        let text = ExerciseText.split(exercise)
        let lift = group.flatMap { model.program.lift(for: $0, exercise: exercise) }
        let lastWeight = group.flatMap { model.program.weight(for: $0, exercise: exercise) }
        return HStack(alignment: .top, spacing: 12) {
            Group {
                if chosen {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 24))
                        .foregroundStyle(tint)
                } else {
                    Text("\(number)")
                        .font(.footnote.weight(.heavy))
                        .foregroundStyle(tint)
                        .frame(width: 24, height: 24)
                        .background(Theme.labelBackground, in: Circle())
                }
            }
            .frame(width: 24, height: 24)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    if let note = text.note {
                        Text(note)
                            .font(.footnote)
                            .foregroundStyle(Theme.muted)
                    }
                    if let lift, !lift.reps.isEmpty || lift.tooHeavy {
                        Text(lastLine(lift))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.primary)
                            .padding(.top, 2)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(group == nil ? [] : (chosen ? [.isButton, .isSelected] : .isButton))
                .accessibilityHint(group == nil ? "" : (chosen ? "Doing this one. Double-tap to clear." : "Marks this as the exercise you're doing"))
                if chosen {
                    Text("Doing this one")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(tint)
                        .padding(.top, 2)
                        .accessibilityHidden(true)
                }
                if let group, let move = HowTo.move(groupKey: group.key, exercise: exercise) {
                    Button {
                        howTo = HowToItem(move: move)
                    } label: {
                        Label("How to", systemImage: "play.circle.fill")
                            .font(.footnote.weight(.bold))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(tint.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                    .accessibilityLabel("How to do \(text.title)")
                    .accessibilityHint("Shows a looping drawing of the move and form tips")
                }
                if let group, let lift, let advice = WeightAdvice(log: lift) {
                    AdviceChip(advice: advice, key: ProgramState.weightKey(group: group, exercise: exercise))
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if lift == nil, let lastWeight {
                Text("Last: \(lastWeight) lbs")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Theme.primary)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.primary.opacity(0.12), in: Capsule())
            }
        }
    }

    /// "Last: 35 lbs × 12, 10, 9" or "Last: 35 lbs, too heavy".
    private func lastLine(_ lift: LiftLog) -> String {
        var line = Double(lift.weight) == nil ? "Last: \(lift.weight)" : "Last: \(lift.weight) lbs"
        if !lift.reps.isEmpty {
            line += " × " + lift.reps.map(String.init).joined(separator: ", ")
        }
        if lift.tooHeavy {
            line += ", too heavy"
        }
        return line
    }
}

/// The suggested weight. A tap fills it into the weight sheet for this workout;
/// a second tap takes it back out.
private struct AdviceChip: View {
    @Environment(AppModel.self) private var model
    let advice: WeightAdvice
    let key: String

    var body: some View {
        let chosen = model.session?.plannedWeights[key] == advice.weightText
        VStack(alignment: .leading, spacing: 4) {
            Button {
                model.session?.toggleWeight(advice.weightText, forKey: key)
            } label: {
                Label(chosen ? "\(advice.weightText) lbs set for today" : advice.label,
                      systemImage: chosen ? "checkmark.circle.fill" : icon)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(chosen ? Color.white : color)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(chosen ? color : color.opacity(0.12), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityHint(chosen ? "Takes it back out of the weight sheet" : "Fills it into the weight sheet for today")
            Text(advice.reason)
                .font(.caption2)
                .foregroundStyle(Theme.muted)
        }
    }

    private var icon: String {
        switch advice.direction {
        case .up: return "arrow.up.circle.fill"
        case .same: return "equal.circle.fill"
        case .down: return "arrow.down.circle.fill"
        }
    }

    private var color: Color {
        switch advice.direction {
        case .up: return Theme.success
        case .same: return Theme.primary
        case .down: return Theme.core
        }
    }
}

/// Under the exercise you picked: today's weight and this set's reps, so the
/// record is ready before the weight sheet. Earlier sets' reps show below.
private struct SetLogPanel: View {
    let session: WorkoutSession
    let group: MuscleGroup
    let exercise: String
    let tint: Color
    @Environment(AppModel.self) private var model
    @FocusState private var focused: Field?

    private enum Field: Hashable {
        case weight
        case reps
    }

    private var key: String {
        ProgramState.weightKey(group: group, exercise: exercise)
    }

    /// The set on screen for this group (0-based), or the last one once the
    /// group's sets have moved on.
    private var setIndex: Int {
        session.step.groupKey == group.key ? session.step.set - 1 : WorkoutPlan.setsPerGroup - 1
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                field(title: "Weight (lbs)", prompt: model.program.weights[key] ?? "0",
                      text: Binding(get: { session.plannedWeights[key] ?? "" },
                                    set: { session.setWeight($0, forKey: key) }),
                      which: .weight, width: 100, decimal: true)
                    .accessibilityLabel("\(exercise) weight in pounds")
                field(title: "Set \(setIndex + 1) reps", prompt: "–",
                      text: Binding(get: { session.reps(forKey: key, set: setIndex) },
                                    set: { session.setReps($0, forKey: key, set: setIndex) }),
                      which: .reps, width: 76, decimal: false)
                    .accessibilityLabel("\(exercise), set \(setIndex + 1) reps")
                Spacer(minLength: 0)
            }
            if let earlier = earlierSets {
                Text(earlier)
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = nil }
            }
        }
    }

    /// "Set 1: 12 · Set 2: 10"
    private var earlierSets: String? {
        let parts = (0..<setIndex).compactMap { set -> String? in
            let reps = session.reps(forKey: key, set: set).trimmingCharacters(in: .whitespaces)
            return reps.isEmpty ? nil : "Set \(set + 1): \(reps)"
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func field(title: String, prompt: String, text: Binding<String>, which: Field,
                       width: CGFloat, decimal: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            TextField(prompt, text: text)
                .keyboardType(decimal ? .decimalPad : .numberPad)
                .multilineTextAlignment(.center)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.text)
                .focused($focused, equals: which)
                .padding(.vertical, 8)
                .frame(width: width)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(focused == which ? tint : Theme.border, lineWidth: 1.5)
                )
        }
    }
}
