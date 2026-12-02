import SwiftUI

@main
struct LittlesWatchApp: App {
    @StateObject private var store = WatchStore()

    var body: some Scene {
        WindowGroup {
            KidListView()
                .environmentObject(store)
        }
    }
}
