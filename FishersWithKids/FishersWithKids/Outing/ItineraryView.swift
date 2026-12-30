import FWKKit
import MapKit
import SwiftUI

struct ItineraryView: View {
    @Environment(AppModel.self) private var model
    @State private var scene: MKLookAroundScene?
    @State private var addingToCalendar = false

    var body: some View {
        if let pick = model.pick {
            content(pick)
                .task(id: pick.id) { await loadLookAround(pick.place) }
        }
    }

    private func content(_ pick: Candidate) -> some View {
        let place = pick.place
        let plan = pick.plan
        let second = model.secondStop
        let origin = model.origin ?? .fishers
        let text = Outing.shareText(place: place, plan: plan, second: second, origin: origin)
        let leaving = Outing.end(plan, place: place, second: second)
        let homeAt = leaving.addingTimeInterval(Double((second ?? place).point.driveMinutes(to: origin.point) * 60))
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(LocalTime.text(plan.arrive, "EEEE, MMM d").uppercased())
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Theme.accent)
                    Text(place.name).font(.largeTitle.weight(.heavy))
                    if model.catalog.isSample { SampleNotice() }
                }
                step("1", "Leave by \(LocalTime.clock(plan.leaveBy))") {
                    Text("From \(origin.phrase).")
                }
                step("2", "Drive and park") {
                    Text("About \(pick.drive) minutes. \(place.parking)")
                    directions(place)
                }
                StopsMap(places: [place] + [second].compactMap { $0 })
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                step("3", "At \(place.name), \(LocalTime.clock(plan.arrive))–\(LocalTime.clock(plan.leavePlace))") {
                    Text(pick.openStatus)
                    if let nap = Outing.napVerdict(plan, kids: model.who) { Text(nap) }
                    if !place.restrooms.isEmpty { Text("Restrooms: \(place.restrooms)") }
                    if !place.parentTip.isEmpty { Text("Tip: \(place.parentTip)") }
                    if let scene {
                        LookAround(scene: scene)
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                halfDay(pick, second: second)
                step("5", "Head home about \(LocalTime.clock(leaving))") {
                    Text("You'd be back around \(LocalTime.clock(homeAt)).")
                }

                ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }
                    .buttonStyle(BigButtonStyle(primary: true))
                Button { addingToCalendar = true } label: { Label("Add to calendar", systemImage: "calendar.badge.plus") }
                    .buttonStyle(BigButtonStyle())
                Button("Swipe again") { model.swipeAgain() }
                    .buttonStyle(BigButtonStyle())
                Button("Start over") { model.startOver() }
                    .buttonStyle(BigButtonStyle())
            }
            .padding(20)
        }
        .sheet(isPresented: $addingToCalendar) {
            EventEditor(title: "\(place.name) with the kids", start: plan.leaveBy, end: homeAt,
                        location: place.address, notes: text) { addingToCalendar = false }
                .ignoresSafeArea()
        }
    }

    private func halfDay(_ pick: Candidate, second: Place?) -> some View {
        let options = model.secondOptions
        return step("4", "Make it a half day") {
            if let second {
                Label(second.name, systemImage: second.category.symbol).font(.headline)
                Text("\(second.category.title) · \(pick.place.point.driveMinutes(to: second.point)) min away · \(second.cost.label)")
                HStack {
                    if options.count > 1 {
                        Button("Swap") { model.secondIndex += 1 }.buttonStyle(.borderedProminent)
                    }
                    Button("Skip it") { model.skipSecond = true }.buttonStyle(.bordered)
                }
                directions(second)
            } else if options.isEmpty {
                Text("Nothing nearby is open afterwards.")
            } else {
                Button("Add a second stop") { model.skipSecond = false }.buttonStyle(.bordered)
            }
        }
    }

    private func step<Content: View>(_ number: String, _ title: String, @ViewBuilder content: () -> Content) -> some View {
        let inner = content()
        return Panel {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(number)
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(Theme.accentInk)
                    .frame(width: 24, height: 24)
                    .background(Theme.accent, in: Circle())
                    .accessibilityHidden(true)
                Text(title).font(.headline)
            }
            inner.font(.subheadline)
        }
    }

    @ViewBuilder
    private func directions(_ place: Place) -> some View {
        if let url = URL(string: "https://maps.apple.com/?daddr=\(place.lat),\(place.lon)&dirflg=d") {
            Link(destination: url) { Label("Directions in Apple Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                .font(.subheadline.weight(.semibold))
        }
    }

    /// Only where Apple has street imagery; otherwise the view stays out.
    private func loadLookAround(_ place: Place) async {
        scene = nil
        let request = MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: place.lat, longitude: place.lon))
        scene = try? await request.scene
    }
}
