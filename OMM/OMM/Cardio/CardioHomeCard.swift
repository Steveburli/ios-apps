import SwiftUI
import OMMKit

/// On the home screen: the "Going up" line (this week's small wins, lifting
/// and cardio) and Log cardio, for a swim, run or ride done on its own.
struct CardioHomeCard: View {
    @Environment(AppModel.self) private var model
    @Environment(CardioStore.self) private var store

    var body: some View {
        @Bindable var store = store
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
                Text(line ?? "Log a swim, run or ride and OMM suggests a little more next time. Lifting wins show here too.")
                    .font(.footnote.weight(line == nil ? .regular : .semibold))
                    .foregroundStyle(line == nil ? Theme.muted : Theme.success)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    store.logRequest = CardioStore.LogRequest(activity: nil, minutes: 30)
                } label: {
                    Label("Log cardio", systemImage: "figure.run")
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .sheet(item: $store.logRequest) { request in
            CardioLogSheet(request: request)
                .environment(store)
        }
    }

    private var line: String? {
        GoingUp.line(lifts: model.liftWins, cardio: store.wins(), now: Date())
    }
}
