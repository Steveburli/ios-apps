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
        let plan = model.plan(pick)
        let second = model.secondStop
        let route = model.route(through: place)
        let origin = model.played.origin
        let text = Outing.shareText(place: place, plan: plan, second: second?.place, origin: origin)
        // A second stop takes about 45 minutes.
        let leaving = second.map { plan.leavePlace.addingTimeInterval(Double(($0.drive + 45) * 60)) } ?? plan.leavePlace
        let lastDrive = second?.place.point.map { $0.driveMinutes(to: origin.point) } ?? pick.drive ?? 0
        let homeAt = leaving.addingTimeInterval(Double(lastDrive * 60))
        var number = 0
        func next() -> String {
            number += 1
            return "\(number)"
        }
        let numbers = (leave: next(), drive: next(), there: next(), half: next(),
                       walk: route == nil ? "" : next(), home: next())
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header(pick, plan: plan)
                step(numbers.leave, "Leave by \(LocalTime.clock(plan.leaveBy))") {
                    Text("From \(origin.phrase).")
                }
                step(numbers.drive, "Drive and park") {
                    Text(pick.drive.map { "About \($0) minutes." } ?? "Drive time not listed.")
                    if let parking = place.practical("parking") { Text(parking) }
                    directions(place)
                }
                StopsMap(places: [place] + [second?.place].compactMap { $0 })
                    .frame(height: 180)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                step(numbers.there, "At \(place.name), \(LocalTime.clock(plan.arrive))–\(LocalTime.clock(plan.leavePlace))") {
                    Text(pick.open.text)
                    if let hours = place.hours { Text("Hours: \(hours)") }
                    Text("Cost: \(Outing.groupCost(place, kids: model.played.who.count) ?? place.costText ?? "not listed")")
                    ForEach(model.played.kids) { band in
                        Text(Engine.ageLine(band, place: place).text)
                    }
                    Text("Restrooms: \(place.practical("restrooms") ?? "not listed")")
                    if let tip = place.parentTip { Text("A parent says: \(tip)") }
                    if let scene {
                        LookAround(scene: scene)
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
                halfDay(pick, second: second, number: numbers.half)
                if let route { walk(route, number: numbers.walk) }
                step(numbers.home, "Head home about \(LocalTime.clock(leaving))") {
                    Text("You'd be back around \(LocalTime.clock(homeAt)).")
                    if let nap = Outing.napVerdict(VisitPlan(leaveBy: plan.leaveBy, arrive: plan.arrive,
                                                             leavePlace: leaving, home: homeAt), kids: model.played.who) {
                        Text(nap)
                    }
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
                        location: place.fullAddress, notes: text) { addingToCalendar = false }
                .ignoresSafeArea()
        }
    }

    private func header(_ pick: Candidate, plan: VisitPlan) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack {
                pick.category.tint
                Image(systemName: pick.category.symbol)
                    .font(.system(size: 64, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.85))
            }
            .frame(height: 120)
            .clipShape(RoundedRectangle(cornerRadius: 20))
            .accessibilityHidden(true)
            Text(LocalTime.text(plan.arrive, "EEEE, MMM d").uppercased())
                .font(.caption.weight(.heavy))
                .foregroundStyle(Theme.accent)
            Text(pick.place.name).font(.largeTitle.weight(.heavy))
            Text(Sentence.text(model.played, labels: model.catalog.index.categories))
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            if let line = model.forecast?.line(for: Day(plan.arrive)) {
                Label(line, systemImage: "cloud.sun.fill").font(.footnote)
            }
        }
    }

    private func halfDay(_ pick: Candidate, second: (place: Place, category: PlaceCategory, drive: Int)?,
                         number: String) -> some View {
        let options = model.secondOptions(after: pick)
        let pairs = model.pairings(for: pick.place)
        return step(number, "Make it a half day") {
            if let second {
                Label(second.place.name, systemImage: second.category.symbol).font(.headline)
                Text("\(model.title(second.category)) · \(second.drive) min away · \(second.place.costLabel)")
                HStack {
                    if options.count > 1 {
                        Button("Swap") { model.secondIndex += 1 }.buttonStyle(.borderedProminent)
                    }
                    Button("Skip it") { model.skipSecond = true }.buttonStyle(.bordered)
                }
                directions(second.place)
            } else if options.isEmpty {
                Text("No treat or meal listed within 10 minutes.")
            } else {
                Button("Add a second stop") { model.skipSecond = false }.buttonStyle(.bordered)
            }
            if !pairs.isEmpty {
                Text("Pairs well with").font(.subheadline.weight(.semibold))
                ForEach(0..<min(3, pairs.count), id: \.self) { offset in
                    let pair = pairs[(model.pairIndex + offset) % pairs.count]
                    Label("\(pair.name) (\(pair.title))", systemImage: "figure.walk")
                }
                if pairs.count > 3 {
                    Button("Swap these") { model.pairIndex += 3 }.buttonStyle(.bordered)
                }
            }
        }
    }

    private func walk(_ route: WalkRoute, number: String) -> some View {
        step(number, "Turn it into a walk") {
            Text(route.title).font(.headline)
            ForEach(Array(route.stops.enumerated()), id: \.offset) { index, stop in
                Text("\(index + 1). \(stop.name)")
            }
            if let distance = route.distance { Text("Distance: \(distance)") }
            if let stroller = route.stroller, !stroller.lines.isEmpty { Text("Stroller: \(stroller.text)") }
            if !route.credit.isEmpty {
                Text(route.credit).font(.caption).foregroundStyle(Theme.muted)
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
        if let point = place.point,
           let url = URL(string: "https://maps.apple.com/?daddr=\(point.lat),\(point.lon)&dirflg=d") {
            Link(destination: url) { Label("Directions in Apple Maps", systemImage: "arrow.triangle.turn.up.right.diamond.fill") }
                .font(.subheadline.weight(.semibold))
        }
    }

    /// Only where Apple has street imagery; otherwise the view stays out.
    private func loadLookAround(_ place: Place) async {
        scene = nil
        guard model.online, let point = place.point else { return }
        let request = MKLookAroundSceneRequest(coordinate: CLLocationCoordinate2D(latitude: point.lat, longitude: point.lon))
        scene = try? await request.scene
    }
}
