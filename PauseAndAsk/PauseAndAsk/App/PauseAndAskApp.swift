import SwiftUI
import UIKit
import PauseAndAskKit

@main
struct PauseAndAskApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model = Screenshots.isActive ? Screenshots.makeModel() : AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(Theme.ask)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    /// iOS wakes the app when a download finishes while it's in the background.
    func application(_ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
                     completionHandler: @escaping () -> Void) {
        Downloads.backgroundEventsDone = completionHandler
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Listen", systemImage: "headphones", value: AppTab.listen) {
                NavigationStack(path: $model.listenPath) {
                    ListenView()
                        .navigationDestination(for: Show.self) { ShowView(show: $0) }
                }
                .safeAreaInset(edge: .bottom) { MiniPlayer() }
            }
            Tab("My Moments", systemImage: "bookmark", value: AppTab.moments) {
                NavigationStack {
                    MomentsView()
                }
                .safeAreaInset(edge: .bottom) { MiniPlayer() }
            }
        }
        .sheet(isPresented: $model.playerOpen) {
            PlayerView()
        }
        .alert("Something went wrong", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK") { model.notice = nil }
        } message: {
            Text(model.notice ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { model.savePlace() }
        }
        .task { await Screenshots.prepare(model) }
    }
}
