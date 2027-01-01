import SwiftUI
import OMMKit

/// On the home screen: one tap starts a timer, with nothing to fill in. While
/// it runs, Stop ends it and tapping the time opens its title and details.
struct QuickTimerCard: View {
    @Environment(AppModel.self) private var model
    @Environment(QuickTimerStore.self) private var timers
    @Environment(CardioStore.self) private var cardio
    @State private var editing: QuickTimer?

    var body: some View {
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 10) {
                if let timer = timers.log.running {
                    running(timer)
                } else {
                    Button {
                        timers.start()
                        RestNotifier.requestPermission()
                    } label: {
                        Label("Start Timer", systemImage: "timer")
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityHint("Starts counting right away. Name it later.")
                }
                if !timers.log.timers.isEmpty {
                    Button {
                        model.showingTimers = true
                    } label: {
                        HStack {
                            Text(listTitle)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.primary)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .sheet(item: $editing) { timer in
            TimerEditor(timer: timer)
                .environment(timers)
                .environment(cardio)
        }
    }

    private var listTitle: String {
        let count = timers.log.untitled.count
        return count == 0 ? "Your timers" : "Name \(count.counted("timer"))"
    }

    private func running(_ timer: QuickTimer) -> some View {
        HStack(spacing: 12) {
            Button {
                editing = timer
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    TimelineView(.periodic(from: timer.start, by: 1)) { context in
                        Text(Clock.string(timer.seconds(now: context.date)))
                            .font(.system(size: 34, weight: .heavy).monospacedDigit())
                            .foregroundStyle(Theme.primary)
                    }
                    Text(timer.isUntitled ? "Tap to add a title" : timer.title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens its title and details")
            Button("Stop") { timers.stop() }
                .buttonStyle(PrimaryButtonStyle())
                .frame(width: 110)
        }
    }
}
