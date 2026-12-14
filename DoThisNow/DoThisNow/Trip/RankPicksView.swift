import SwiftUI
import DoThisNowKit

/// "Rank your picks": when the flexible stops don't all fit, each person puts
/// them in their own order on their own phone. Only the combined result is
/// shown, never one person's list. When everyone has ranked (or the trip's
/// organizer decides not to wait), the group's winners go on the day around
/// the fixed stops and the rest go to the wish list.
struct RankPicksView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let tripID: String
    @State private var order: [String] = []
    @State private var name = ""
    @State private var loaded = false
    @State private var showEarly = false

    private var store: TripStore { .shared }

    var body: some View {
        let entry = store.trips[tripID]
        let planner = store.planner(for: tripID)
        let candidates = planner.map(TripRanking.candidates) ?? []
        let rankings = entry?.trip.rankings ?? [:]
        let people = store.peopleCount(tripID)
        let ranked = rankings.count
        let mine = rankings[store.rankerID]
        let everyone = ranked >= people
        let canWrite = entry.map { !$0.readOnly } ?? false
        let isOrganizer = entry?.isOwned ?? true
        NavigationStack {
            List {
                Section {
                    Text("Not everything fits in the time you have. Drag these into your own order, first choice at the top. Your order stays private: everyone only sees the group’s result.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink2)
                    if people > 1 {
                        TextField("Your name", text: $name)
                            .textInputAutocapitalization(.words)
                    }
                }

                Section {
                    ForEach(Array(order.enumerated()), id: \.element) { index, id in
                        if let stop = candidates.first(where: { $0.id == id }) {
                            HStack(spacing: 12) {
                                Text("\(index + 1)")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Theme.accentInk)
                                    .frame(width: 28, height: 28)
                                    .background(index == 0 ? Theme.accent : Theme.ink3, in: Circle())
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(stop.title).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                    Text(TimeText.duration(stop.stayMinutes))
                                        .font(.caption)
                                        .foregroundStyle(Theme.ink3)
                                }
                            }
                        }
                    }
                    .onMove { source, destination in order.move(fromOffsets: source, toOffset: destination) }
                } header: {
                    Text("My order")
                } footer: {
                    if let mine {
                        Text("You saved your order \(mine.at.formatted(date: .omitted, time: .shortened)). Save again if you change it.")
                    }
                }

                Section {
                    Button(mine == nil ? "Save my order" : "Save my new order") {
                        store.submitRanking(tripID: tripID, order: order, name: name)
                        model.show(people > 1 ? "Saved. You’ll see the result when everyone has ranked." : "Saved.")
                    }
                    .buttonStyle(.dtn(.primary, wide: true))
                    .disabled(!canWrite || order.isEmpty)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if people > 1 {
                    Section {
                        Label(everyone ? "Everyone has ranked." : "\(ranked) of \(people) people have ranked.",
                              systemImage: everyone ? "checkmark.circle.fill" : "hourglass")
                            .foregroundStyle(everyone ? Theme.good : Theme.ink2)
                        if !everyone && isOrganizer && ranked > 0 && !showEarly {
                            Button("Don’t wait: show the result so far") { showEarly = true }
                        }
                    }
                }

                if let planner, ranked > 0, everyone || showEarly {
                    resultSection(TripRanking.combine(planner, rankings: Array(rankings.values)), canWrite: canWrite)
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Rank your picks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                name = store.rankerName
                let saved = rankings[store.rankerID]?.order ?? candidates.map(\.id)
                order = TripRanking.normalized(saved, candidates: candidates)
            }
        }
    }

    @ViewBuilder
    private func resultSection(_ result: RankResult, canWrite: Bool) -> some View {
        Section {
            ForEach(result.picks, id: \.stop.id) { pick in
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: pick.included ? "checkmark.circle.fill" : "star.circle")
                        .foregroundStyle(pick.included ? Theme.good : Theme.ink3)
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(pick.place). \(pick.stop.title)")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(pick.included ? Theme.ink : Theme.ink3)
                        Text(pick.reason)
                            .font(.caption)
                            .foregroundStyle(Theme.ink3)
                    }
                }
            }
            if canWrite {
                Button("Use this plan") {
                    store.use(result)
                    model.show("\(result.included.count) on the day, \(result.left.count) on the wish list. Swap anything by hand.")
                    dismiss()
                }
                .buttonStyle(.dtn(.primary, wide: true))
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
        } header: {
            Text("The group’s result")
        } footer: {
            Text("Everyone’s orders are added up, so a stop that’s everyone’s second choice beats one that’s one person’s first and another’s last. A tie goes to the shorter stop. Fixed times stay put. After you use it, swipe a stop to the wish list or tap + on a wish to swap by hand.")
        }
    }
}
