import SwiftUI
import ArgumentKit

@main
struct MapMyArgumentApp: App {
    @State private var store = Screenshots.isActive ? Screenshots.store() : Store()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .tint(Theme.accent)
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
        NavigationStack(path: $store.path) {
            HomeView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .map(let id): MapScreen(mapID: id)
                    case .build: BuildFlow()
                    case .edit(let id, let part): EditMap(mapID: id, part: part)
                    case .rate: RateFlow()
                    case .compare: CompareView()
                    case .how: HowView()
                    }
                }
        }
        .onOpenURL { url in open(url) }
        .alert("That link didn't open", isPresented: Binding(get: { !store.linkError.isEmpty }, set: { if !$0 { store.linkError = "" } })) {
            Button("OK") {}
        } message: {
            Text(store.linkError)
        }
    }

    /// The website's "Open in the app" button uses mapmyargument://open#m=MMA2.…, which carries a whole map.
    func open(_ url: URL) {
        let received: Store.Received
        do { received = try store.receive(url.absoluteString) } catch {
            store.linkError = error.localizedDescription
            return
        }
        switch received {
        case .rate: store.path = [.rate]
        case .compare: store.path = [.compare]
        case .alreadyHave(let id): store.path = [.map(id)]
        }
    }
}
