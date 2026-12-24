import CoreLocation
import GuideKit
import SwiftUI

/// A compass ring for a passenger: your car in the middle, the way you're
/// heading at the top, and each place at its real direction.
struct AroundView: View {
    @Environment(GuideModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @AppStorage("around.miles") private var miles = 5
    @AppStorage("around.speak") private var speak = true
    /// Kinds switched off, separated by "|".
    @AppStorage("around.hidden") private var hiddenKinds = ""
    @State private var places: [AroundPlace] = []
    @State private var heading = 0.0
    @State private var said: Set<String> = []
    @State private var startedLocation = false

    private var hidden: Set<String> { Set(hiddenKinds.split(separator: "|").map(String.init)) }

    private var here: GeoPoint? {
        if Screenshots.screen == "around" { return GeoPoint(lat: 39.956, lon: -86.013) }
        if model.isTouring, let fix = model.lastFix { return fix.point }
        return model.location.lastLocation.map { GeoPoint(lat: $0.coordinate.latitude, lon: $0.coordinate.longitude) }
    }

    /// The way you're going, when you're moving enough to know it.
    private var course: Double? {
        if model.isTouring, let fix = model.lastFix { return fix.speed >= 2 ? fix.course : nil }
        guard let location = model.location.lastLocation, location.speed >= 2, location.course >= 0 else { return nil }
        return location.course
    }

    private var everything: [AroundPlace] {
        places + model.listStops.map {
            AroundPlace(id: $0.id, name: $0.title, kind: "My List", point: $0.location, isMine: true)
        }
    }

    private var marks: [AroundMark] {
        guard let here else { return [] }
        return Around.marks(places: everything, from: here, heading: heading,
                            range: Double(miles) * Around.metersPerMile, hidden: hidden)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("For a passenger. Drivers, keep your eyes on the road.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)

                Picker("How far", selection: $miles) {
                    Text("1 mi").tag(1)
                    Text("5 mi").tag(5)
                    Text("10 mi").tag(10)
                }
                .pickerStyle(.segmented)

                ring

                if here == nil {
                    Text(model.location.isDenied ? "Turn on location for Fishers Guide in Settings." : "Finding where you are…")
                        .foregroundStyle(.secondary)
                } else if marks.isEmpty {
                    Text("Nothing that close. Try a longer distance.")
                        .foregroundStyle(.secondary)
                } else if course == nil {
                    Text("Start moving and the top turns to where you're headed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Toggle("Say what's ahead", isOn: $speak)
                kinds
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .navigationTitle("Around me")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            places = AroundPlace.bundled()
            if !model.isTouring && !model.location.isRunning && Screenshots.screen == nil {
                model.location.start()
                startedLocation = true
            }
            update()
        }
        .onDisappear {
            if startedLocation && !model.isTouring { model.location.stop() }
        }
        .onChange(of: model.location.lastLocation) { update() }
        .onChange(of: model.lastFix) { update() }
    }

    private func update() {
        // Stopped at a light keeps the last heading.
        if let course { heading = course }
        guard speak, course != nil, !model.narrator.isBusy,
              let next = Around.nextAhead(marks, said: said) else { return }
        said.insert(next.id)
        model.narrator.play(Narrator.Narration(stopID: "around-" + next.id, title: next.place.name,
                                               script: Around.sentence(next), audioFile: nil, isTeaser: true))
    }

    private var ring: some View {
        GeometryReader { geo in
            let radius = min(geo.size.width, geo.size.height) / 2 - 34
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle().stroke(.secondary.opacity(0.35), lineWidth: 2)
                    .frame(width: radius * 2, height: radius * 2)
                Circle().stroke(.secondary.opacity(0.2), style: StrokeStyle(lineWidth: 1, dash: [4, 6]))
                    .frame(width: radius, height: radius)
                Image(systemName: "car.top.radiowaves.rear.right.fill")
                    .font(.system(size: 30))
                    .accessibilityLabel("Your car")
                ForEach(marks) { mark in
                    badge(mark)
                        .position(position(mark, center: center, radius: radius))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .frame(minHeight: 280)
    }

    /// Farther places sit nearer the edge; the square root spreads out the close ones.
    private func position(_ mark: AroundMark, center: CGPoint, radius: CGFloat) -> CGPoint {
        let share = (mark.distance / (Double(miles) * Around.metersPerMile)).squareRoot()
        let r = radius * CGFloat(0.28 + 0.72 * min(1, share))
        let a = mark.angle * .pi / 180
        return CGPoint(x: center.x + r * CGFloat(sin(a)), y: center.y - r * CGFloat(cos(a)))
    }

    private func badge(_ mark: AroundMark) -> some View {
        VStack(spacing: 1) {
            Image(systemName: mark.place.isMine ? "star.fill" : symbol(mark.place.kind))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(mark.place.isMine ? Color.yellow : Color.white)
                .frame(width: 36, height: 36)
                .background(Color.accentColor, in: Circle())
            Text(mark.place.name)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .frame(maxWidth: 96)
            Text(Around.distanceLabel(mark.distance))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .opacity(mark.isBehind ? 0.35 : 1)
        .accessibilityElement(children: .combine)
    }

    private func symbol(_ kind: String) -> String {
        switch kind {
        case "Playground": "figure.play"
        case "Park & Trail": "tree.fill"
        case "Indoor Play": "house.fill"
        case "Sports & Active": "figure.run"
        case "Museum & Learning": "building.columns.fill"
        case "Splash & Swim": "drop.fill"
        case "Library": "books.vertical.fill"
        case "Farm & Animals": "pawprint.fill"
        case "Food": "fork.knife"
        case "Seasonal": "snowflake"
        default: "mappin"
        }
    }

    private var kinds: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(Set(places.map(\.kind))).sorted(), id: \.self) { kind in
                    let on = !hidden.contains(kind)
                    Button {
                        var next = hidden
                        if on { next.insert(kind) } else { next.remove(kind) }
                        hiddenKinds = next.sorted().joined(separator: "|")
                    } label: {
                        Label(kind, systemImage: symbol(kind))
                            .font(.footnote.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(on ? Color.accentColor.opacity(0.2) : Color.secondary.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}
