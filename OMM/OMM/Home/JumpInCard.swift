import SwiftUI
import OMMKit

/// The home screen's one-tap start: the recommended next lift (one upper, one
/// lower and one core group) at the saved duration, straight to the first set.
struct JumpInCard: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let groups = model.recommendedGroups
        Card {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Up next")
                        .font(.caption.weight(.heavy))
                        .tracking(1)
                        .foregroundStyle(Theme.muted)
                    ForEach(groups, id: \.key) { group in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(group.category.color)
                                .frame(width: 9, height: 9)
                            Text("\(group.area) · \(group.name)")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Theme.text)
                        }
                    }
                    Text(detail(for: groups))
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
                .accessibilityElement(children: .combine)

                Button {
                    model.startRecommendedWorkout()
                } label: {
                    Label("Jump into recommended next lift", systemImage: "bolt.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
    }

    private func detail(for groups: [MuscleGroup]) -> String {
        let sets = groups.count * WorkoutPlan.setsPerGroup
        return "\(sets) sets in \(model.durationMinutes) min. Starts on the first set."
    }
}
