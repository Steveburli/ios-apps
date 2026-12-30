import CoreLocation
import FWKKit
import SwiftUI

/// Builds the sentence one blank per screen, then the Refine row and Show my deck.
struct BuilderView: View {
    @Environment(AppModel.self) private var model
    @State private var showHidden = Screenshots.screen == "hidden"
    @State private var showOutings = Screenshots.screen == "outings"

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { showOutings = true } label: { Label("Our outings", systemImage: "clock.arrow.circlepath") }
                Spacer()
                if !model.never.isEmpty {
                    Button { showHidden = true } label: { Label("Hidden places", systemImage: "eye.slash") }
                }
            }
            .font(.footnote.weight(.semibold))
            .frame(minHeight: 36)
            .padding(.horizontal, 20)

            SentenceView()
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

            ScrollView {
                VStack(spacing: 12) {
                    switch model.editing {
                    case .who: WhoStep()
                    case .what: WhatStep()
                    case .when: WhenStep()
                    case .place: WhereStep()
                    case nil: ReviewStep()
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .sheet(isPresented: $showHidden) { HiddenPlacesView() }
        .sheet(isPresented: $showOutings) { OutingsView() }
    }
}

/// The sentence at the top. Any blank can be tapped to change it.
struct SentenceView: View {
    @Environment(AppModel.self) private var model
    var size: Font = .title2

    private struct Word: Identifiable {
        let id: Int
        let part: SentencePart
    }

    /// Plain words wrap one by one; each blank stays together unless it's long.
    private var words: [Word] {
        var out: [SentencePart] = []
        for part in model.sentence {
            for word in part.text.split(separator: " ") {
                out.append(SentencePart(text: String(word), slot: part.slot, filled: part.filled))
            }
        }
        return out.enumerated().map { Word(id: $0.offset, part: $0.element) }
    }

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(words) { word in
                if let slot = word.part.slot {
                    Button {
                        model.edit(slot)
                    } label: {
                        Text(word.part.text)
                            .underline(true, color: Theme.accent.opacity(model.editing == slot ? 1 : 0.4))
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Changes this part of the sentence")
                } else {
                    Text(word.part.text)
                }
            }
        }
        .font(size.weight(.bold))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StepTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

private let twoColumns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

private struct WhoStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.whoDone, model.who.isEmpty, let last = model.lastQuery {
            Panel {
                Text("Same as last time?").font(.headline)
                Text(Sentence.text(last, labels: model.catalog.index.categories))
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                Button("Yes, use that") { model.useLastTime() }
                    .buttonStyle(BigButtonStyle(primary: true))
            }
        }
        StepTitle("Who's coming? Pick all of them.")
        LazyVGrid(columns: twoColumns, spacing: 12) {
            ForEach(AgeBand.allCases) { band in
                Button {
                    model.who.formSymmetricDifference([band])
                } label: {
                    VStack(spacing: 2) {
                        Text(band.title)
                        Text(band.ages).font(.subheadline).foregroundStyle(Theme.muted)
                    }
                }
                .buttonStyle(BigButtonStyle(selected: model.who.contains(band)))
                .accessibilityAddTraits(model.who.contains(band) ? .isSelected : [])
            }
        }
        Button("Done") { finish() }
            .buttonStyle(BigButtonStyle(primary: true))
            .disabled(model.who.isEmpty)
        Button("Other: just say my kids") {
            model.who = []
            finish()
        }
        .buttonStyle(BigButtonStyle())
    }

    private func finish() {
        model.whoDone = true
        model.advance()
    }
}

private struct WhatStep: View {
    @Environment(AppModel.self) private var model
    @State private var all = false
    @State private var faith = false

    var body: some View {
        if faith {
            faiths
        } else {
            StepTitle("Where to?")
            choice("Surprise me", "sparkles", .surprise)
            if all {
                ForEach(PlaceCategory.groups, id: \.title) { group in
                    StepTitle(group.title)
                    LazyVGrid(columns: twoColumns, spacing: 12) {
                        ForEach(group.categories) { category in
                            choice(model.title(category), category.symbol, .category(category))
                        }
                    }
                }
            } else {
                LazyVGrid(columns: twoColumns, spacing: 12) {
                    ForEach(model.engine.quickCategories()) { category in
                        choice(model.title(category), category.symbol, .category(category))
                    }
                }
                Button("Other") { all = true }
                    .buttonStyle(BigButtonStyle())
            }
        }
    }

    @ViewBuilder
    private var faiths: some View {
        let options = model.catalog.faiths()
        StepTitle("Which faith?")
        ForEach(options.main) { row($0) }
        if !options.other.isEmpty {
            StepTitle("Services in another language")
            ForEach(options.other) { row($0) }
        }
        Button("Back") { faith = false }
            .font(.footnote.weight(.semibold))
    }

    private func row(_ option: Catalog.Faiths.Row) -> some View {
        Button("\(option.title) (\(option.count))") {
            model.faith = option.id
            model.what = .category(.worship)
            model.advance()
        }
        .buttonStyle(BigButtonStyle(selected: model.faith == option.id && model.what == .category(.worship)))
    }

    private func choice(_ title: String, _ symbol: String, _ what: What) -> some View {
        Button {
            if what == .category(.worship) {
                faith = true
            } else {
                model.faith = ""
                model.what = what
                model.advance()
            }
        } label: {
            Label(title, systemImage: symbol)
        }
        .buttonStyle(BigButtonStyle(selected: model.what == what))
    }
}

private struct WhenStep: View {
    @Environment(AppModel.self) private var model
    @State private var picking = false
    @State private var day = Date()
    @State private var part = DayPart.morning

    var body: some View {
        StepTitle("When?")
        choice("Right now", .rightNow)
        choice("Today", .today)
        choice("Tomorrow", .tomorrow)
        choice("This weekend", .weekend)
        choice("This week", .week)
        Button("Other: pick a date") {
            day = model.now
            picking = true
        }
        .buttonStyle(BigButtonStyle())
        .sheet(isPresented: $picking) {
            NavigationStack {
                VStack(spacing: 16) {
                    DatePicker("Date", selection: $day, in: model.now..., displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .environment(\.timeZone, LocalTime.zone)
                    Picker("Time of day", selection: $part) {
                        ForEach(DayPart.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    Button("Use this day") {
                        picking = false
                        model.when = .custom(day: day, part: part)
                        model.advance()
                    }
                    .buttonStyle(BigButtonStyle(primary: true))
                    Spacer()
                }
                .padding(20)
                .navigationTitle("Pick a date")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { picking = false } }
                }
            }
        }
    }

    private func choice(_ title: String, _ when: When) -> some View {
        Button(title) {
            model.when = when
            model.advance()
        }
        .buttonStyle(BigButtonStyle(selected: model.when == when))
    }
}

private struct WhereStep: View {
    @Environment(AppModel.self) private var model
    @State private var location = OneLocation()
    @State private var finding = false
    @State private var message: String?
    @State private var zip = ""
    @State private var onMap = false

    var body: some View {
        StepTitle("Starting from where?")
        Button {
            Task { await nearMe() }
        } label: {
            Label(finding ? "Finding you…" : "Near me", systemImage: "location.fill")
        }
        .buttonStyle(BigButtonStyle(selected: model.origin?.kind == .nearMe))
        .disabled(finding)

        LazyVGrid(columns: twoColumns, spacing: 12) {
            ForEach(Town.all) { town in
                Button(town.name) {
                    choose(Origin(kind: .town, label: town.name, point: town.point))
                }
                .buttonStyle(BigButtonStyle(selected: model.origin?.label == town.name))
            }
        }
        HStack(spacing: 12) {
            TextField("ZIP code", text: $zip)
                .keyboardType(.numberPad)
                .font(.title3)
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line))
            Button("Use") { Task { await useZip() } }
                .buttonStyle(BigButtonStyle())
                .frame(width: 100)
                .disabled(zip.count != 5)
        }
        Button("Other: pick on a map") { onMap = true }
            .buttonStyle(BigButtonStyle())
            .sheet(isPresented: $onMap) {
                MapPickView { point in
                    choose(Origin(kind: .map, label: "Map spot", point: point))
                }
            }
        if model.origin?.outside == true {
            Text("That's outside our area, so plans start from the closest edge of it.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        if let message {
            Text(message).font(.footnote).foregroundStyle(Theme.muted)
        }
    }

    private func choose(_ origin: Origin) {
        model.origin = origin
        model.advance()
    }

    private func nearMe() async {
        finding = true
        defer { finding = false }
        if let here = await location.current() {
            choose(Origin(kind: .nearMe, label: "Near me",
                          point: GeoPoint(lat: here.coordinate.latitude, lon: here.coordinate.longitude)))
        } else {
            message = location.isRefused
                ? "Location is off for FishersWithKids. Turn it on in Settings, or pick a town."
                : "Couldn't find where you are. Pick a town instead."
        }
    }

    private func useZip() async {
        let entered = zip
        if let point = await ZipLookup.point(entered, known: model.catalog.zips) {
            choose(Origin(kind: .zip, label: entered, point: point))
        } else {
            message = "That ZIP code isn't near Fishers."
        }
    }
}

/// The last screen: Refine, then Show my deck.
private struct ReviewStep: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        StepTitle("Refine, if you like")
        FlowLayout(spacing: 8) {
            chip("Free only", $model.refine.freeOnly)
            chip("Indoors", $model.refine.indoorsOnly)
            chip("Stroller-friendly", $model.refine.strollerOnly)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        Panel {
            Text("How far").font(.subheadline.weight(.semibold))
            Picker("How far", selection: $model.refine.maxDrive) {
                Text("15 min").tag(Int?.some(15))
                Text("30 min").tag(Int?.some(30))
                Text("Any").tag(Int?.none)
            }
            .pickerStyle(.segmented)
            HStack {
                Text("Home by").font(.subheadline.weight(.semibold))
                Spacer()
                Picker("Home by", selection: $model.refine.homeBy) {
                    Text("No limit").tag(Int?.none)
                    ForEach(Array(stride(from: 11 * 60, through: 21 * 60, by: 30)), id: \.self) { minutes in
                        Text(label(minutes)).tag(Int?.some(minutes))
                    }
                }
            }
        }
        if model.origin?.outside == true {
            Text("That start is outside our area, so plans start from the closest edge of it.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        if model.when?.isSoon == true, model.forecast?.current.isBad == true {
            Label("Rough weather today, so indoor places come first.", systemImage: "cloud.rain.fill")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        Button("Show my deck") { model.showDeck() }
            .buttonStyle(BigButtonStyle(primary: true))
            .padding(.top, 4)
        Button("Start over") { model.startOver() }
            .font(.footnote.weight(.semibold))
            .padding(.top, 4)
    }

    private func label(_ minutes: Int) -> String {
        let hour = minutes / 60
        let text = String(format: "%d:%02d", hour > 12 ? hour - 12 : hour, minutes % 60)
        return text + (hour >= 12 ? " PM" : " AM")
    }

    private func chip(_ title: String, _ isOn: Binding<Bool>) -> some View {
        Button {
            isOn.wrappedValue.toggle()
        } label: {
            Label(title, systemImage: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
                .font(.subheadline.weight(.semibold))
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(isOn.wrappedValue ? Theme.accentSoft : Theme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(isOn.wrappedValue ? Theme.accent : Theme.line))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
    }
}
