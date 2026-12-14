import SwiftUI
import UIKit
import UserNotifications

@main
struct OutboxApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model: AppModel = Screenshots.isActive ? Screenshots.makeModel() : AppModel.live()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .modelContainer(model.container)
                .tint(Theme.accent)
                .onAppear {
                    let model = model
                    appDelegate.openDraft = { id in model.composeFromNotification(id) }
                }
        }
    }
}

/// Catches taps on reminders, including one that launches the app. A tap that arrives before the
/// model is hooked up waits in `pendingDraftID`.
@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    var openDraft: (@MainActor (UUID) -> Void)? {
        didSet { runPending() }
    }
    private var pendingDraftID: UUID?

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let raw = response.notification.request.content.userInfo[Notifier.draftKey] as? String
        let tapped = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        completionHandler()
        guard tapped, let raw, let id = UUID(uuidString: raw) else { return }
        Task { @MainActor in
            self.pendingDraftID = id
            self.runPending()
        }
    }

    private func runPending() {
        guard let id = pendingDraftID, let openDraft else { return }
        pendingDraftID = nil
        // Give the window a moment to appear when the tap launched the app.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            openDraft(id)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Today", systemImage: "sun.max", value: AppTab.today) {
                NavigationStack { TodayView() }
            }
            Tab("People", systemImage: "person.2", value: AppTab.people) {
                NavigationStack(path: $model.peoplePath) { PeopleView() }
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                NavigationStack { SettingsView() }
            }
        }
        .sheet(item: $model.writing) { request in
            WriteView(request: request)
        }
        .alert("Outbox", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.notice ?? "")
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, !Screenshots.isActive { model.resyncNotifications() }
            if phase != .active { model.save() }
        }
        .onAppear { Screenshots.prepare(model) }
    }
}
