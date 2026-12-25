import SwiftUI
import UIKit
import CloudKit
import MutualKit

@main
struct MutualSwipeApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = CloudStore.shared
    @State private var session = Session()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(session)
        }
        // Closes a join code after its 24 hours even if Mutual isn't opened.
        .backgroundTask(.appRefresh(CloudStore.joinCodeTaskID)) {
            await CloudStore.shared.closeExpiredJoinCodes()
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        // Silent pushes tell the sync engines when someone else changes a shared deck.
        // CKSyncEngine handles them itself; the app only has to register.
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// Receives iCloud invitations: tapping a share link opens the app here.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata {
            accept(metadata)
        }
        // A CSV or text file opened in Mutual from another app.
        for context in connectionOptions.urlContexts {
            receive(context.url)
        }
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) {
        for context in contexts {
            receive(context.url)
        }
    }

    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        accept(metadata)
    }

    private func accept(_ metadata: CKShare.Metadata) {
        Task { @MainActor in
            await CloudStore.shared.accept(metadata)
        }
    }

    private func receive(_ url: URL) {
        Task { @MainActor in IncomingFiles.receive(url) }
    }
}

/// Files opened in Mutual from Mail, Messages or Files. They can arrive
/// through SwiftUI or the scene delegate, and before the screen is ready,
/// so this holds them and makes sure each is handled once.
@MainActor
enum IncomingFiles {
    static var handler: ((URL) -> Void)? {
        didSet {
            guard let handler else { return }
            let waiting = pending
            pending = []
            waiting.forEach(handler)
        }
    }
    private static var pending: [URL] = []
    private static var recent: [URL: Date] = [:]

    static func receive(_ url: URL) {
        guard url.isFileURL else { return }
        if let last = recent[url], Date().timeIntervalSince(last) < 5 { return }
        recent[url] = Date()
        if let handler {
            handler(url)
        } else {
            pending.append(url)
        }
    }
}

struct RootView: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(\.scenePhase) private var scenePhase
    private let poll = Timer.publish(every: 30, on: .main, in: .common).autoconnect()

    var body: some View {
        @Bindable var session = session
        NavigationStack(path: $session.path) {
            HomeView()
                .navigationDestination(for: String.self) { deckID in
                    DeckView(deckID: deckID)
                }
        }
        .tint(Theme.accent)
        .sheet(item: $session.sheet) { sheet in
            Group {
                switch sheet {
                case .player(let groupID): PlayerSheet(groupID: groupID)
                case .groups: GroupsSheet()
                case .newDeck: NewDeckSheet()
                case .card(let id): CardSheet(cardID: id)
                case .importCards(let deckID): ImportSheet(deckID: deckID)
                case .spin(let deckID): SpinSheet(deckID: deckID)
                case .qr(let groupID): QRSheet(groupID: groupID)
                case .startRound(let deckID): StartRoundSheet(deckID: deckID)
                case .starter(let deckID): StarterSheet(initialDeckID: deckID)
                case .questions(let deckID): QuestionsSheet(deckID: deckID)
                case .answer(let deckID, let playerID): AnswerSheet(deckID: deckID, playerID: playerID)
                case .allAnswers(let deckID): AllAnswersSheet(deckID: deckID)
                case .calendar(let deckID): CalendarSheet(deckID: deckID)
                case .plan(let deckID, let cardID): PlanSheet(deckID: deckID, cardID: cardID)
                case .journey: JourneyView()
                }
            }
            .environment(store)
            .environment(session)
        }
        .overlay(alignment: .top) {
            if let made = session.journeyMade, session.path.last == made.deckID, session.sheet == nil {
                JourneyMadeBanner(made: made)
                    .padding(.top, 54)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: session.journeyMade)
        .overlay(alignment: .bottom) {
            if let toast = session.toast {
                ToastView(toast: toast)
                    .padding(.bottom, 20)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: session.toast)
        .alert("Turn off the join code?", isPresented: Binding(get: { store.expiredCodeGroupID != nil && session.sheet == nil },
                                                               set: { if !$0 { store.expiredCodeGroupID = nil } }),
               presenting: store.expiredCodeGroupID.flatMap { store.groups[$0] }) { group in
            Button("Keep it on 24 more hours") { store.startJoinCodeClock(group.id) }
            Button("Turn it off", role: .destructive) {
                Task {
                    do {
                        try await store.setOpenToAnyone(false, groupID: group.id)
                        session.show("The join code is off")
                    } catch {
                        session.show(error.localizedDescription)
                    }
                }
            }
            Button("Not now", role: .cancel) {}
        } message: { group in
            Text("The code for “\(group.name)” has been on for 24 hours. " + JoinCodeWords.removes(group.joinedByCode ?? 0))
        }
        .onOpenURL { url in IncomingFiles.receive(url) }
        .onAppear {
            IncomingFiles.handler = { url in
                guard let pending = Session.PendingImport(fileURL: url) else {
                    session.show("Couldn’t read that file. Save it as CSV or plain text and try again.")
                    return
                }
                session.pendingImport = pending
                let open = session.path.last
                session.sheet = .importCards(open.flatMap { store.decks[$0] } == nil ? nil : open)
            }
        }
        .onChange(of: store.notice) { _, notice in
            if let notice {
                session.show(notice)
                store.notice = nil
            }
        }
        .onChange(of: store.joinedGroupID) { _, id in
            guard let id else { return }
            session.currentGroupID = id
            session.path = []
            session.sheet = nil
            session.show("You joined “\(store.groups[id]?.name ?? "the group")”")
            store.joinedGroupID = nil
            session.openPlannedIn = id
            openPlannedDeck()
        }
        .onChange(of: store.decks.count) { _, _ in openPlannedDeck() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await store.refresh() }
            } else if phase == .background {
                store.writeNow()
            }
        }
        .onReceive(poll) { _ in
            if scenePhase == .active { Task { await store.refresh() } }
        }
    }
}

extension RootView {
    /// Someone who opens a link to a group with a planned deck goes straight into it.
    fileprivate func openPlannedDeck() {
        guard let groupID = session.openPlannedIn else { return }
        guard let deck = store.decks(in: groupID).first(where: { Journey.isPlanned(blurb: $0.blurb) }) else { return }
        session.openPlannedIn = nil
        session.openingTab[deck.id] = .swipe
        session.path = [deck.id]
    }
}

private struct ToastView: View {
    @Environment(Session.self) private var session
    let toast: Session.Toast

    var body: some View {
        Text(toast.message)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.bg)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .padding(.horizontal, 16)
            .task(id: toast.id) {
                UIAccessibility.post(notification: .announcement, argument: toast.message)
                try? await Task.sleep(for: .seconds(2.8))
                if session.toast?.id == toast.id { session.toast = nil }
            }
    }
}
