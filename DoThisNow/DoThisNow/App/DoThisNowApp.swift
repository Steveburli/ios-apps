import SwiftUI
import UIKit
import EventKit
import CloudKit
import UserNotifications
import DoThisNowKit

@main
struct DoThisNowApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel.shared

    init() {
        // Widget and Lock Screen buttons run here when iOS launches the app for them.
        TimerControl.handler = { command in
            AppModel.shared.handleTimerCommand(command)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Silent pushes tell the trip sync engines when someone else changes a shared trip.
        // CKSyncEngine handles them itself; the app only has to register.
        application.registerForRemoteNotifications()
        // Place rules: notification buttons, and the place watcher, which iOS may
        // have launched the app in the background for.
        UNUserNotificationCenter.current().delegate = NotificationActions.shared
        PlaceNotices.registerCategories()
        PlaceWatcher.shared.attach(AppModel.shared)
        // Re-reads the work calendar now and then, so the "meeting's over"
        // notifications follow meetings that move while the app is closed.
        BackgroundRefresh.register()
        // After a restart the saved files can't be read until the first unlock.
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification,
                                               object: nil, queue: .main) { _ in
            Task { @MainActor in
                AppModel.shared.finishLoading()
                TripStore.shared.finishLoading()
            }
        }
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Receives trip invitations: tapping a shared trip's link opens the app here.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            accept(metadata)
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        accept(metadata)
    }

    private func accept(_ metadata: CKShare.Metadata) {
        Task { @MainActor in
            await TripStore.shared.accept(metadata)
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Screen { NowView() }
                .tabItem { Label("Now", systemImage: "bolt.fill") }
                .tag(AppModel.Tab.now)
            Screen { TasksView() }
                .tabItem { Label("Tasks", systemImage: "list.bullet") }
                .badge(model.engine.nudges().count)
                .tag(AppModel.Tab.tasks)
            Screen { DayView() }
                .tabItem { Label("Day", systemImage: "calendar.day.timeline.left") }
                .tag(AppModel.Tab.day)
            if model.state.settings.showTrack {
                Screen { TrackView() }
                    .tabItem { Label("Track", systemImage: "stopwatch") }
                    .tag(AppModel.Tab.track)
            }
            if model.state.settings.showWake {
                Screen { WakeView() }
                    .tabItem { Label("Wake", systemImage: "alarm") }
                    .tag(AppModel.Tab.wake)
            }
        }
        .tint(Theme.accent)
        .overlay {
            if model.tab == .day && model.dayFullScreen && model.dayPage != .trip {
                DayFullScreen()
                    .transition(.move(edge: .bottom))
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .sheet(item: $model.sheet) { sheet in
            SheetContent(sheet: sheet)
                .environment(model)
        }
        .alert("Couldn’t open your saved tasks",
               isPresented: Binding(get: { model.loadProblem != nil }, set: { if !$0 { model.dismissLoadProblem() } }),
               presenting: model.loadProblem) { _ in
            Button("OK") { model.dismissLoadProblem() }
        } message: { problem in
            Text(problem.message)
        }
        .fullScreenCover(item: $model.scanMode) { mode in
            ScanView(mode: mode)
                .environment(model)
        }
        .onReceive(clock) { model.tick($0) }
        .onReceive(NotificationCenter.default.publisher(for: InboxDropbox.arrived)) { _ in
            model.takeDroppedTasks()
        }
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in
            Task { await model.refreshSources() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                BackgroundRefresh.schedule()
            }
            if phase == .active {
                model.tick(Date())
                model.takeDroppedTasks()
                model.syncAlarms()
                Task { await model.refreshSources() }
                Task { await model.refreshReplies() }
            }
        }
        .onChange(of: model.tab) { _, tab in
            if tab == .day {
                model.openDayTab()
                Task { await model.refreshSources() }
            }
        }
        .task { await model.refreshSources() }
        .task { await model.refreshReplies() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await TripStore.shared.refresh() } }
        }
        .onChange(of: TripStore.shared.openRequests) {
            // Just joined a shared trip: show it.
            model.tab = .day
            model.dayPage = .trip
        }
        .onChange(of: TripStore.shared.notice, initial: true) { _, notice in
            guard let notice else { return }
            model.show(notice)
            TripStore.shared.notice = nil
        }
    }
}

/// Each tab's navigation bar: the brand in the middle, Settings on the right.
private struct Screen<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder var content: Content

    var body: some View {
        NavigationStack {
            content
                .background(Theme.bg.ignoresSafeArea())
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        HStack(spacing: 9) {
                            Circle()
                                .fill(Theme.accent)
                                .frame(width: 10, height: 10)
                                .overlay(Circle().stroke(Theme.accentWash, lineWidth: 3))
                            Text("Do this now")
                                .font(.system(size: 18, weight: .heavy, design: .rounded))
                                .foregroundStyle(Theme.ink)
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isHeader)
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            model.sheet = .settings
                        } label: {
                            Image(systemName: "gearshape")
                                .foregroundStyle(Theme.ink2)
                        }
                        .accessibilityLabel("Settings")
                    }
                }
                .toolbarBackground(Theme.bg, for: .navigationBar)
        }
    }
}

private struct SheetContent: View {
    @Environment(AppModel.self) private var model
    let sheet: AppModel.Sheet

    var body: some View {
        switch sheet {
        case .newTask:
            TaskFormView(task: nil)
        case .editTask(let id):
            TaskFormView(task: model.state.task(id))
        case .newEvent(let day):
            EventFormView(event: nil, day: day)
        case .editEvent(let id):
            EventFormView(event: model.state.events.first { $0.id == id }, day: model.dayShown)
        case .settings:
            SettingsView()
        case .dayItem(let id):
            DayItemSheet(chunkID: id)
        case .meal:
            MealSheet()
        case .schedule(let key):
            ScheduleSheet(key: key)
        case .block(let id):
            BlockSheet(blockID: id)
        case .inboxSettings:
            InboxSettingsView()
        case .activity(let id):
            ActivitySheet(activityID: id)
        case .newActivity:
            ActivityFormView(activity: nil)
        case .timing(let id):
            TimingFormView(timing: model.state.timings.first { $0.id == id }, activityID: nil)
        case .newTiming(let activityID):
            TimingFormView(timing: nil, activityID: activityID)
        case .routineStep(let id):
            RoutineStepForm(stepID: id)
        case .sleep:
            SleepSettingsForm()
        case .alarm:
            AlarmSettingsView()
        case .replan:
            ReplanSheet()
        case .sendToDay(let key):
            SendToDaySheet(key: key)
        case .places:
            PlacesView()
        case .useGap(let gap):
            GapSheet(gap: gap)
        case .newSomeday(let category):
            SomedayFormView(item: nil, categoryID: category)
        case .outings:
            OutingsSheet()
        case .editSomeday(let id):
            SomedayFormView(item: model.state.someday.item(id), categoryID: nil)
        case .somedayCategories:
            SomedayCategoriesView()
        case .somedayCheckIn:
            SomedayCheckInView()
        case .quickCapture:
            QuickCaptureSheet()
        case .finishRaw:
            FinishRawSheet()
        case .importNote(let id):
            NoteImportView(sourceID: id, initialText: model.pendingNoteText ?? "")
        case .planTomorrow:
            PlanTomorrowView()
        case .stages(let day):
            StagesSheet(day: day)
        case .editStage(let id, let day):
            StageFormView(stage: id.flatMap { id in model.state.stages.first { $0.id == id } }, day: day)
        case .editRoutine(let id):
            RoutineFormView(routine: id.flatMap { model.state.routine($0) })
        case .sharePlan:
            SharePlanView()
        }
    }
}

private struct ToastView: View {
    @Environment(AppModel.self) private var model
    let toast: AppModel.Toast

    var body: some View {
        Text(toast.message)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.bg)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 16)
            .accessibilityAddTraits(.updatesFrequently)
            .task(id: toast.id) {
                UIAccessibility.post(notification: .announcement, argument: toast.message)
                try? await Task.sleep(for: .seconds(2.8))
                model.clearToast(toast.id)
            }
    }
}
