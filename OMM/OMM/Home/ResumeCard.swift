import SwiftUI
import OMMKit

/// On the home screen when the app was closed in the middle of a workout: go
/// back to the same set, or drop it.
struct ResumeCard: View {
    @Environment(AppModel.self) private var model
    let workout: SavedWorkout
    @State private var confirmingDiscard = false

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(workout.isFinished ? "Log your last workout" : "Pick up where you left off")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(Theme.text)
                    Text(groups)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.text)
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)
                Button {
                    model.resumeWorkout()
                } label: {
                    Label(workout.isFinished ? "Log Weights" : "Resume Workout", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("Discard") { confirmingDiscard = true }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .confirmationDialog("Discard this workout?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { model.discardUnfinished() }
            Button("Keep It", role: .cancel) {}
        } message: {
            Text(workout.isFinished ? "Your sets are already counted. Only the weights and reps won't be saved."
                 : "Sets from this workout won't be saved.")
        }
    }

    private var groups: String {
        workout.groupKeys.compactMap(Catalog.group).map(\.name).joined(separator: ", ")
    }

    private var detail: String {
        if workout.isFinished { return "All sets done. Your weights and reps aren't saved yet." }
        let plan = workout.plan
        return "Next: set \(workout.index + 1) of \(plan.steps.count)"
    }
}
