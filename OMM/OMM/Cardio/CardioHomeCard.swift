import SwiftUI
import OMMKit

/// On the home screen: the "Going up" line, this week's small wins (lifting
/// and cardio). HomeView shows it only when Going up is on in Settings and
/// there's a real win (App HQ, 2026-12-14). Log cardio lives under Up next.
struct CardioHomeCard: View {
    let line: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Going up")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .foregroundStyle(Theme.success)
                        .accessibilityHidden(true)
                }
                Text(line)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.success)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A small button for logging a swim, run or ride done on its own.
struct LogCardioButton: View {
    @Environment(CardioStore.self) private var store

    var body: some View {
        Button {
            store.logRequest = CardioStore.LogRequest(activity: nil, minutes: 30)
        } label: {
            Label("Log cardio", systemImage: "figure.run")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.18), in: Capsule())
        }
        .accessibilityHint("Log a swim, run or ride done on its own")
    }
}
