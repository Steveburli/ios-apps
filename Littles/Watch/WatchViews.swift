import SwiftUI

extension Color {
    init(hexValue: Int) {
        self.init(red: Double((hexValue >> 16) & 0xFF) / 255, green: Double((hexValue >> 8) & 0xFF) / 255,
                  blue: Double(hexValue & 0xFF) / 255)
    }
}

/// "2h 10m", "35m".
func watchDuration(_ seconds: TimeInterval) -> String {
    let minutes = max(0, Int(seconds / 60))
    if minutes < 60 { return "\(minutes)m" }
    return minutes % 60 == 0 ? "\(minutes / 60)h" : "\(minutes / 60)h \(minutes % 60)m"
}

struct KidListView: View {
    @EnvironmentObject var store: WatchStore

    var body: some View {
        NavigationStack {
            List {
                if store.kids.isEmpty {
                    Text("Open Littles on your iPhone to connect.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(store.kids) { kid in
                    NavigationLink(value: kid.id) {
                        KidRow(kid: kid)
                    }
                    .listItemTint(Color(hexValue: kid.color))
                }
            }
            .navigationTitle("Littles")
            .navigationDestination(for: String.self) { id in
                KidView(kidID: id)
            }
        }
    }
}

struct KidRow: View {
    let kid: WatchKid

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 2) {
                Text("\(kid.emoji) \(kid.name)").font(.headline)
                if let since = kid.sleepingSince {
                    Text("😴 asleep \(watchDuration(context.date.timeIntervalSince(since)))").font(.caption2)
                } else if kid.showsBottle, let fed = kid.lastFeed {
                    Text("🍼 \(watchDuration(context.date.timeIntervalSince(fed))) ago").font(.caption2)
                } else if let potty = kid.lastPotty {
                    Text("🚽 \(watchDuration(context.date.timeIntervalSince(potty))) ago").font(.caption2)
                }
            }
        }
    }
}

struct KidView: View {
    @EnvironmentObject var store: WatchStore
    let kidID: String
    @State private var logged: String?

    var body: some View {
        if let kid = store.kid(kidID) {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                ScrollView {
                    VStack(spacing: 8) {
                        status(kid, now: context.date)
                        if let logged {
                            Text("✓ \(logged)").font(.footnote).foregroundStyle(.green)
                        }
                        Button {
                            store.log(kid.sleepingSince == nil ? "sleep" : "wake", kid: kid.id)
                            logged = kid.sleepingSince == nil ? "Nap started" : "Awake"
                        } label: {
                            Label(kid.sleepingSince == nil ? "Start sleep" : "Awake", systemImage: kid.sleepingSince == nil ? "moon.zzz.fill" : "sun.max.fill")
                        }
                        .tint(.indigo)
                        if kid.showsBottle {
                            NavigationLink {
                                BottleView(kid: kid) { logged = $0 }
                            } label: {
                                Label("Bottle", systemImage: "drop.fill")
                            }
                        }
                        if kid.showsDiaper {
                            HStack(spacing: 4) {
                                diaperButton("Wet", "wet", kid)
                                diaperButton("Dirty", "dirty", kid)
                                diaperButton("Both", "mixed", kid)
                            }
                        }
                        if kid.showsPotty {
                            HStack(spacing: 4) {
                                pottyButton("Pee", "pee", kid)
                                pottyButton("Poop", "poop", kid)
                                pottyButton("Oops", "accident", kid)
                            }
                        }
                    }
                }
            }
            .navigationTitle("\(kid.emoji) \(kid.name)")
        } else {
            Text("Not found")
        }
    }

    private func status(_ kid: WatchKid, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if let since = kid.sleepingSince {
                Text("😴 Asleep \(watchDuration(now.timeIntervalSince(since)))")
            } else if let woke = kid.lastWake {
                Text("🌤️ Awake \(watchDuration(now.timeIntervalSince(woke)))")
            }
            if kid.showsBottle, let fed = kid.lastFeed {
                Text("🍼 \(watchDuration(now.timeIntervalSince(fed))) ago")
            }
            if kid.showsDiaper, let diaper = kid.lastDiaper {
                Text("🧷 \(watchDuration(now.timeIntervalSince(diaper))) ago")
            }
            if kid.showsPotty, let potty = kid.lastPotty {
                Text("🚽 \(watchDuration(now.timeIntervalSince(potty))) ago")
            }
        }
        .font(.footnote)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diaperButton(_ title: String, _ kind: String, _ kid: WatchKid) -> some View {
        Button(title) {
            store.log("diaper", kid: kid.id, extra: [WatchLink.kind: kind])
            logged = "\(title) diaper"
        }
        .font(.footnote)
    }

    private func pottyButton(_ title: String, _ kind: String, _ kid: WatchKid) -> some View {
        Button(title) {
            store.log("potty", kid: kid.id, extra: [WatchLink.kind: kind])
            logged = "Potty: \(title.lowercased())"
        }
        .font(.footnote)
    }
}

/// Pick the amount with the Digital Crown, then log it.
struct BottleView: View {
    @EnvironmentObject var store: WatchStore
    @Environment(\.dismiss) private var dismiss
    let kid: WatchKid
    let onLogged: (String) -> Void
    @State private var ounces: Double = 4

    var body: some View {
        VStack(spacing: 10) {
            Stepper(value: $ounces, in: 0.5...16, step: 0.5) {
                Text(label).font(.title3.weight(.bold))
            }
            Button {
                store.log("bottle", kid: kid.id, extra: [WatchLink.ounces: ounces])
                onLogged("\(label) bottle")
                dismiss()
            } label: {
                Label("Log it", systemImage: "checkmark")
            }
            .tint(.green)
        }
        .navigationTitle("Bottle")
        .onAppear { ounces = kid.lastOz }
    }

    private var label: String {
        if kid.metric { return "\(Int((ounces * 29.5735 / 5).rounded() * 5)) ml" }
        return ounces == ounces.rounded() ? "\(Int(ounces)) oz" : String(format: "%.1f oz", ounces)
    }
}
