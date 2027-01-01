import SwiftUI

@main
struct OMMApp: App {
    @UIApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @State private var model = AppModel()
    @State private var cardio = CardioStore()
    /// Shared with the "Start a timer" shortcut, which runs without opening the app.
    @State private var timers = QuickTimerStore.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(cardio)
                .environment(timers)
                .onAppear {
                    let model = model
                    appDelegate.open = { destination in
                        switch destination {
                        case .recommendedWorkout: model.startRecommendedWorkout()
                        case .timers: model.openTimers()
                        }
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(CardioStore.self) private var cardio
    @Environment(QuickTimerStore.self) private var timers
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        ZStack {
            Theme.background.ignoresSafeArea()
            switch model.screen {
            case .home:
                MainTabs()
            case .workout:
                if let session = model.session {
                    WorkoutView(session: session)
                }
            case .cardio:
                if let run = model.cardioRun {
                    CardioView(run: run)
                }
            case .stretch:
                if let stretch = model.stretch {
                    StretchView(session: stretch)
                }
            case .complete(let days):
                CompletionView(days: days)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refreshTimers() }
        }
        // Timers tagged as cardio count toward This week, including one stopped by the shortcut.
        .onChange(of: timers.log, initial: true) { _, log in
            log.timers.forEach(cardio.sync)
        }
        .fullScreenCover(isPresented: $model.isEnteringWeights) {
            if let session = model.session {
                WeightEntryView(session: session)
                    .environment(model)
            }
        }
    }
}
