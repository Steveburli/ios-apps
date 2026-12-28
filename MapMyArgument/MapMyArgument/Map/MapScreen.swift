import SwiftUI
import Charts
import ArgumentKit

/// One argument: the tower, the stress tests, what to shore up, the claims, and sharing.
struct MapScreen: View {
    @Environment(Store.self) private var store
    let mapID: String

    @State private var scene = TowerScene()
    @State private var quake = 0
    @State private var gust = 0
    /// A test is playing. The buttons make room for it and come back when it's done.
    @State private var testing = false
    /// Bump to scroll the tower into view.
    @State private var towerCue = 0
    @State private var testNote: TestNote?
    @State private var dialogue: [ToonLine] = []
    @State private var dialogueLabel = ""
    @State private var editing: EditTarget?
    @State private var confirmDelete = false
    @State private var replyText = ""
    @State private var replyError = ""
    @State private var copied = false

    struct TestNote: Equatable {
        let title: String
        let body: String
        let fell: Bool
        let toppled: Bool
        /// The claims that fell, for "Revise your position?".
        let fallenIDs: [String]
    }

    struct EditTarget: Identifiable {
        let id: String
    }

    var map: ArgumentMap { store.map(mapID) ?? ArgumentMap(id: mapID) }
    var isFriend: Bool { store.isFriend(mapID) }
    var readOnly: Bool { store.isExample(mapID) || isFriend }
    var who: String { map.author.isEmpty ? "your friend" : map.author }

    var body: some View {
        let map = self.map
        let evaluation = store.evaluate(map)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header(map, evaluation)
                TowerView(map: map, evaluation: evaluation, scene: scene, quake: quake, gust: gust)
                    .id("tower")
                testPanel(map)
                beliefSystem(map)
                diagnostics(map, evaluation)
                outline(map, evaluation)
                knowledge(map)
                if isFriend {
                    friendCard(map)
                } else if readOnly {
                    exampleCompare
                } else {
                    share(map)
                    manage
                }
            }
            .padding(16)
        }
        .onChange(of: towerCue) {
            withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo("tower", anchor: .top) }
        }
        }
        .background(Theme.bg)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { target in
            ClaimEditor(map: store.binding(for: mapID), claimID: target.id, showsSurvey: true)
        }
        .onAppear(perform: runScreenshotTest)
    }

    // MARK: Header

    func header(_ map: ArgumentMap, _ e: Evaluation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(map.topic != map.thesis && !map.topic.isEmpty ? "Topic: " + map.topic
                    : !isFriend ? "Your argument" : map.author.isEmpty ? "A friend's argument" : map.author + "'s argument")
            HStack(alignment: .top) {
                Text(map.thesis.isEmpty ? map.topic : map.thesis)
                    .font(Theme.display(26))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Pill(map.stance.label.uppercased(), color: Theme.accent, background: Theme.accentSoft)
            }
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(map.claims.isEmpty ? "–" : e.score.percent)
                    .font(Theme.display(34))
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.grade.label).font(.headline)
                    Text(e.grade.line).font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            Text("LEAN \(String(format: "%.1f", e.lean))° · LOAD \(e.weight)")
                .font(Theme.mono(12))
                .foregroundStyle(Theme.muted)
            if isFriend {
                Notice(title: "This is \(map.author.isEmpty ? "your friend's" : map.author + "'s") map.",
                       text: "Test it all you like. Only \(who) can change it.")
            } else if readOnly {
                Notice(title: "This is the example map.",
                       text: "Try the stress tests, then make an editable copy to change it.")
                Button("Make an editable copy") {
                    let id = store.copyExample()
                    store.path.removeLast()
                    store.path.append(.map(id))
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
    }

    // MARK: Tests

    @ViewBuilder
    func testPanel(_ map: ArgumentMap) -> some View {
        if !testing || !dialogue.isEmpty {
            Card {
                if let note = testNote {
                    Notice(title: note.title, text: note.body, tone: note.toppled ? .bad : note.fell ? .warn : .good)
                    revise(map, note)
                    Button("Rebuild the tower") { reset() }
                        .buttonStyle(SecondaryButtonStyle())
                }
                if !dialogue.isEmpty {
                    ArguingScene(label: dialogueLabel, lines: dialogue)
                }
                if !testing {
                    testButtons(map)
                }
                if !dialogue.isEmpty {
                    transcript
                }
            }
        }
    }

    @ViewBuilder
    func testButtons(_ map: ArgumentMap) -> some View {
        Text(testNote == nil ? "Test it" : "Test it again").font(.headline)
        HStack {
            Button("Gust of wind") { Task { await runWind() } }
                .buttonStyle(SecondaryButtonStyle())
            Button("Earthquake") { Task { await runQuake() } }
                .buttonStyle(SecondaryButtonStyle())
        }
        .disabled(map.claims.isEmpty)
        Text("Send in an opponent").font(.subheadline.weight(.semibold))
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(Perspective.all) { p in
                    Button(p.label) { Task { await runCombat(p) } }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Theme.surface, in: Capsule())
                        .overlay(Capsule().stroke(Theme.line))
                        .foregroundStyle(Theme.ink)
                        .accessibilityHint(p.blurb)
                }
            }
        }
        .disabled(map.claims.isEmpty)
    }

    var transcript: some View {
        DisclosureGroup("Everything that was said") {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(dialogue.enumerated()), id: \.offset) { _, line in
                    Text((line.who == .you ? "You: " : line.who == .them ? dialogueLabel + ": " : "") + line.text)
                        .font(line.who == .narrator ? .footnote.italic() : .footnote)
                        .foregroundStyle(line.who == .narrator ? Theme.muted : Theme.ink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, 6)
        }
        .font(.subheadline.weight(.semibold))
        .tint(Theme.accent)
    }

    /// "Revise your position?": quick ways to deal with each claim that fell.
    @ViewBuilder
    func revise(_ map: ArgumentMap, _ note: TestNote) -> some View {
        let labels = map.labels
        let fell = note.fallenIDs.compactMap { id in map.claims.first { $0.id == id } }
        if !fell.isEmpty && readOnly {
            Text(isFriend ? "Worth asking \(who) about." : "Make an editable copy of the example to revise it.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        } else if !fell.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Eyebrow("Revise your position?")
                ForEach(fell) { claim in
                    VStack(alignment: .leading, spacing: 6) {
                        Text("\(labels[claim.id] ?? "")  \(claim.text)  ·  \(claim.confidence)% sure")
                            .font(.subheadline)
                        HStack(spacing: 14) {
                            Button("Shore it up") { editing = EditTarget(id: claim.id) }
                            Button("I'm less sure now") {
                                var copy = map
                                if let i = copy.index(of: claim.id) {
                                    copy.claims[i].confidence = max(0, copy.claims[i].confidence - 20)
                                    store.upsert(copy)
                                }
                            }
                            .disabled(claim.confidence <= 0)
                            Button("Drop it", role: .destructive) {
                                var copy = map
                                copy.removeClaim(claim.id)
                                store.upsert(copy)
                            }
                        }
                        .font(.footnote.weight(.semibold))
                        .buttonStyle(.borderless)
                    }
                    Divider()
                }
                if note.toppled {
                    Button("Rethink my position") {
                        store.path.append(.edit(mapID, .position))
                    }
                    .font(.footnote.weight(.semibold))
                }
            }
        }
    }

    func reset() {
        withAnimation(.easeInOut(duration: 0.4)) {
            scene = TowerScene()
            testNote = nil
            dialogue = []
            testing = false
        }
    }

    /// Clears the last test and brings the tower into view for the next one.
    func start() async {
        reset()
        testing = true
        towerCue += 1
        await pause(0.4)
    }

    /// Shows what happened and brings the buttons back.
    func done(_ note: TestNote) {
        withAnimation(.easeInOut(duration: 0.3)) {
            testNote = note
            testing = false
        }
    }

    func pause(_ seconds: Double) async {
        try? await Task.sleep(for: .milliseconds(Int(seconds * 1000)))
    }

    func finish(title: String, map: ArgumentMap, fallen: [String], before: Double, after: Double, toppled: Bool, lean: Double) async -> TestNote {
        withAnimation(.easeIn(duration: 0.9)) { scene.fallen = fallen }
        await pause(0.9)
        withAnimation(.spring(duration: 0.9)) {
            scene.lean = lean
            scene.toppled = toppled
        }
        let labels = map.labels
        let names = fallen.compactMap { id in map.claims.first { $0.id == id }.map { "\(labels[id] ?? "") “\(Engine.short($0.text, 40))”" } }
        return TestNote(
            title: toppled ? "\(title): it toppled" : "\(title): \(after.percent) stable (was \(before.percent))",
            body: names.isEmpty ? "Nothing fell." : "\(names.count == 1 ? "This fell" : "These fell"): \(names.joined(separator: "; ")).",
            fell: !names.isEmpty, toppled: toppled, fallenIDs: fallen)
    }

    func runWind() async {
        let map = self.map
        await start()
        let outcome = Engine.wind(map, in: store.maps)
        gust += 1
        withAnimation(.easeIn(duration: 1.1)) { scene.cloudsGone = Set(map.claims.filter(\.cloud).map(\.id)) }
        await pause(1.0)
        done(await finish(title: "After the wind", map: map, fallen: outcome.fallen, before: outcome.before, after: outcome.after,
                          toppled: outcome.toppled, lean: outcome.result.lean))
    }

    func runQuake() async {
        let map = self.map
        await start()
        let outcome = Engine.earthquake(map, in: store.maps)
        quake += 1
        await pause(0.8)
        done(await finish(title: "After the earthquake", map: map, fallen: outcome.fallen, before: outcome.before, after: outcome.after,
                          toppled: outcome.toppled, lean: outcome.result.lean))
    }

    func runCombat(_ p: Perspective) async {
        let map = self.map
        await start()
        dialogueLabel = "The " + p.label
        let outcome = Engine.combat(map, p, in: store.maps)
        let lines = ToonLine.script(Engine.lines(map, outcome), toppled: outcome.toppled)
        var note: TestNote?
        for phase in 0...3 {
            for line in lines where line.phase == phase {
                withAnimation { dialogue.append(line) }
                await pause(Screenshots.isActive ? 0.3 : 1.2)
            }
            switch phase {
            case 0:
                withAnimation(.easeIn(duration: 0.7)) {
                    scene.pulled = Set(outcome.sourcesOut.compactMap(\.source))
                    scene.cloudsGone = Set(outcome.cloudsOut)
                }
                await pause(0.7)
            case 1:
                withAnimation(.easeIn(duration: 0.8)) { scene.fallen = outcome.rejected }
                await pause(0.8)
            case 2:
                withAnimation { scene.pressed = true }
                await pause(0.5)
                withAnimation { scene.pressed = false }
                note = await finish(title: "After the \(p.label.lowercased())", map: map, fallen: outcome.rejected + outcome.attackFallen,
                             before: outcome.before, after: outcome.after, toppled: outcome.toppled, lean: outcome.result.lean)
            default:
                break
            }
        }
        if let note { done(note) }
    }

    /// The cloud build's "test" and "combat" screenshots show a stress test that has already run.
    func runScreenshotTest() {
        switch Screenshots.screen {
        case "test": Task { await runQuake() }
        case "combat": Task { await runCombat(Perspective.find("progressive")!) }
        default: break
        }
    }

    // MARK: Belief system

    @ViewBuilder
    func beliefSystem(_ map: ArgumentMap) -> some View {
        let below = Set(map.claims.map(\.link).filter { !$0.isEmpty })
        let above = store.resting(on: map.id)
        if !below.isEmpty || !above.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Part of a belief system").font(.subheadline.weight(.bold))
                if !below.isEmpty {
                    Text("This map rests on \(below.count) other map\(below.count == 1 ? "" : "s"). Wind, earthquakes and opponents shake \(below.count == 1 ? "it" : "them") too.")
                        .font(.subheadline)
                }
                if !above.isEmpty {
                    Text("It holds up \(above.count == 1 ? "another map" : "\(above.count) other maps"). If it weakens, so \(above.count == 1 ? "does that map" : "do they"):")
                        .font(.subheadline)
                    ForEach(above) { other in
                        Button("“\(Engine.short(other.thesis.isEmpty ? other.topic : other.thesis, 60))”") {
                            store.path.append(.map(other.id))
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.sunk, in: RoundedRectangle(cornerRadius: Theme.radius))
        }
    }

    // MARK: Diagnostics

    func diagnostics(_ map: ArgumentMap, _ e: Evaluation) -> some View {
        let labels = map.labels
        let byID = Dictionary(map.claims.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func list(_ ids: [String]) -> String {
            ids.map { "\(labels[$0] ?? "?")  \(Engine.short(byID[$0]?.text ?? "", 70))" }.joined(separator: "\n")
        }
        let f = e.flags
        return VStack(alignment: .leading, spacing: 10) {
            Text("What to shore up").font(Theme.display(20))
            if map.claims.isEmpty {
                Notice(title: "Nothing here yet", text: "Add your first reason to raise a pillar.")
            }
            if !f.termites.isEmpty {
                Notice(title: "Termites", text: "You're very sure of these but said you haven't looked into them much. They're hollow until you do.",
                       detail: list(f.termites), tone: .bad)
            }
            if !f.unsupported.isEmpty {
                Notice(title: "Nothing underneath", text: "No sources you trust, no supporting points, no belief cloud. These are floating.",
                       detail: list(f.unsupported), tone: .warn)
            }
            if f.headInClouds {
                Notice(title: "Head in the clouds", text: "\(f.clouds) of your claims rest on belief alone. That's a lot of sky for one building.", tone: .warn)
            }
            if f.cherryPicking {
                Notice(title: "Only good news?", text: "You haven't written down a single point against your own argument. If you only collect facts that agree with you, the tower looks sturdier than it is.", tone: .warn)
            }
            if f.unansweredCounters > 0 {
                Notice(title: "\(f.unansweredCounters) unanswered counter-argument\(f.unansweredCounters == 1 ? "" : "s")",
                       text: "Each one leans on its pillar until you have an answer.")
            }
            if !f.humble.isEmpty {
                Notice(title: "You know more than you're claiming", text: list(f.humble), tone: .good)
            }
            if !map.claims.isEmpty && f.termites.isEmpty && f.unsupported.isEmpty && !f.headInClouds && !f.cherryPicking && f.unansweredCounters == 0 {
                Notice(title: "No obvious weak spots.", text: "Try an opponent to see it from the other side.", tone: .good)
            }
        }
    }

    // MARK: Outline

    func outline(_ map: ArgumentMap, _ e: Evaluation) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("The structure").font(Theme.display(20))
                Spacer()
                if !readOnly {
                    Button("Add a reason") {
                        let claim = Claim()
                        var copy = map
                        copy.claims.append(claim)
                        store.upsert(copy)
                        editing = EditTarget(id: claim.id)
                    }
                    .font(.subheadline.weight(.semibold))
                }
            }
            ForEach(map.outline) { item in
                ClaimCard(map: map, claim: item.claim, label: item.label, depth: item.depth, result: e.claims[item.claim.id],
                          linkedTitle: store.map(item.claim.link).map { $0.thesis.isEmpty ? $0.topic : $0.thesis })
                    .contentShape(Rectangle())
                    .onTapGesture { if !readOnly { editing = EditTarget(id: item.claim.id) } }
                    .contextMenu {
                        if !readOnly {
                            Button("Edit") { editing = EditTarget(id: item.claim.id) }
                            if item.depth < 2 {
                                Button("Add a supporting point") {
                                    let claim = Claim(parent: item.claim.id)
                                    var copy = map
                                    copy.claims.append(claim)
                                    store.upsert(copy)
                                    editing = EditTarget(id: claim.id)
                                }
                            }
                            Button("Remove", role: .destructive) {
                                var copy = map
                                copy.removeClaim(item.claim.id)
                                store.upsert(copy)
                            }
                        }
                    }
            }
            if !readOnly && !map.claims.isEmpty {
                Text("Tap a claim to edit it. Touch and hold for more.")
                    .font(.footnote)
                    .foregroundStyle(Theme.muted)
            }
        }
    }

    // MARK: Knowledge

    func knowledge(_ map: ArgumentMap) -> some View {
        let labels = map.labels
        let points = Engine.knowledge(map)
        return Card {
            Text("What you know against how sure you are").font(.headline)
            Text("Top left is the termite zone: very sure, little research. Bottom right is humble: you know more than you're claiming.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Chart {
                RectangleMark(xStart: .value("Familiarity", 0.6), xEnd: .value("Familiarity", 2.5),
                              yStart: .value("Confidence", 70), yEnd: .value("Confidence", 100))
                    .foregroundStyle(Theme.failingSoft)
                RectangleMark(xStart: .value("Familiarity", 3.5), xEnd: .value("Familiarity", 5.4),
                              yStart: .value("Confidence", 0), yEnd: .value("Confidence", 35))
                    .foregroundStyle(Theme.solidSoft)
                ForEach(Array(points.enumerated()), id: \.offset) { i, p in
                    PointMark(x: .value("Familiarity", Double(p.familiarity) + Double(i % 3 - 1) * 0.08),
                              y: .value("Confidence", p.confidence))
                        .symbolSize(260)
                        .foregroundStyle(p.verdict == .termites ? Theme.failing : p.verdict == .humble ? Theme.solid : Theme.ink)
                        .annotation(position: .overlay) {
                            Text(labels[p.id] ?? "")
                                .font(Theme.mono(8, weight: .bold))
                                .foregroundStyle(Theme.bg)
                        }
                }
            }
            .chartXScale(domain: 0.6...5.4)
            .chartYScale(domain: 0...100)
            .chartXAxis {
                AxisMarks(values: [1.0, 2.0, 3.0, 4.0, 5.0]) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .chartYAxis {
                AxisMarks(values: [0, 50, 100]) { value in
                    AxisGridLine()
                    AxisValueLabel { Text("\(value.as(Int.self) ?? 0)%") }
                }
            }
            .chartXAxisLabel("how much you know →")
            .chartYAxisLabel("how sure you are →")
            .frame(height: 220)
        }
    }

    // MARK: Sharing

    var exampleCompare: some View {
        Card {
            Text("See a comparison").font(.headline)
            Text("Sam rated this example map. See where they agree and where the conversation should start.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Button("Compare with Sam") {
                store.comparison = Comparison(mine: Catalog.example, theirs: Catalog.exampleFriend, meLabel: "Example")
                store.path.append(.compare)
            }
            .buttonStyle(SecondaryButtonStyle())
        }
    }

    /// A friend's map: my answers to it, and taking it off the list.
    func friendCard(_ map: ArgumentMap) -> some View {
        let mine = store.myRating(of: map.id)
        return Card {
            Text(mine == nil ? "What do you think?" : "Your answers").font(.headline)
            Text(mine == nil ? "Rate each claim, and see where you and \(who) agree." : "See where you and \(who) agree, or send your answers again.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            Button(mine == nil ? "Rate it" : "See where we agree") {
                if let mine {
                    store.comparison = Comparison(mine: mine, theirs: map, reply: true)
                    store.path.append(.compare)
                } else {
                    store.startRating(map)
                    store.path.append(.rate)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("Remove from my list", role: .destructive) { confirmDelete = true }
                .frame(maxWidth: .infinity)
                .confirmationDialog("Remove it from this phone?", isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) {
                        if !store.path.isEmpty { store.path.removeLast() }
                        store.delete(mapID)
                    }
                }
        }
    }

    func share(_ map: ArgumentMap) -> some View {
        @Bindable var store = store
        return Card {
            Text("Send it to a friend").font(.headline)
            Text("They tap the link on any phone or computer, rate each of your claims, and send a link back. No app, no account. Then you'll see exactly where you agree.")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
            TextField("Your name, so they know who it's from", text: $store.name)
                .textFieldStyle(.roundedBorder)
                .onSubmit { store.save() }
            ShareLink(item: store.mapMessage(map)) {
                Label("Send it", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(PrimaryButtonStyle())
            Button(copied ? "Copied" : "Copy just the link") {
                UIPasteboard.general.string = store.mapLink(map)
                copied = true
            }
            .buttonStyle(SecondaryButtonStyle())
            Divider()
            Text("Got their answer?").font(.subheadline.weight(.semibold))
            Text("Copy their whole message, then paste it here.")
                .font(.footnote)
                .foregroundStyle(Theme.muted)
            HStack {
                PasteButton(payloadType: String.self) { strings in
                    replyText = strings.first ?? ""
                    openReply(map)
                }
                .labelStyle(.titleAndIcon)
                TextField("Or type it here", text: $replyText)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { openReply(map) }
            }
            if !replyError.isEmpty {
                Notice(title: "Couldn't open that", text: replyError, tone: .bad)
            }
        }
    }

    func openReply(_ map: ArgumentMap) {
        do {
            let reply = try ShareCode.decode(replyText)
            if reply.basedOn != map.id && Compare.run(map, reply).items.isEmpty {
                replyError = "That doesn't seem to be about this map. Ask them to open this map's link first."
                return
            }
            replyError = ""
            store.comparison = Comparison(mine: map, theirs: reply, canAdopt: true)
            store.path.append(.compare)
        } catch {
            replyError = error.localizedDescription
        }
    }

    var manage: some View {
        Card {
            Text("This map").font(.headline)
            Button("Change my position") { store.path.append(.edit(mapID, .position)) }
                .buttonStyle(SecondaryButtonStyle())
            Button("Change which sources I trust") { store.path.append(.edit(mapID, .sources)) }
                .buttonStyle(SecondaryButtonStyle())
            Button("Delete this map", role: .destructive) { confirmDelete = true }
                .frame(maxWidth: .infinity)
                .confirmationDialog(store.resting(on: mapID).isEmpty ? "Delete this map for good?"
                                    : "Delete this map for good? \(store.resting(on: mapID).count) of your maps rest on it.",
                                    isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button("Delete", role: .destructive) {
                        store.delete(mapID)
                        if !store.path.isEmpty { store.path.removeLast() }
                    }
                }
        }
    }
}

/// One claim in the outline.
struct ClaimCard: View {
    let map: ArgumentMap
    let claim: Claim
    let label: String
    let depth: Int
    let result: ClaimResult?
    /// The title of the map this claim rests on, when it's on this phone.
    var linkedTitle: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                Text(label)
                    .font(Theme.mono(12, weight: .bold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.sunk, in: RoundedRectangle(cornerRadius: 6))
                Text(claim.text.isEmpty ? "(no words yet)" : claim.text)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let result { Pill(status: result.status) }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.sunk)
                    Capsule().fill(Theme.color(result?.status ?? .failing))
                        .frame(width: geo.size.width * CGFloat(min(1, max(0, result?.stability ?? 0))))
                }
            }
            .frame(height: 6)
            .accessibilityLabel("Stability \((result?.stability ?? 0).percent)")
            FlowText(parts: meta)
            if !claim.link.isEmpty {
                if let linkedTitle {
                    Text("Rests on your map “\(Engine.short(linkedTitle, 60))”\(result?.linked.map { " · \($0.percent)" } ?? "")")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                } else {
                    Text("Rests on a map that isn't on this phone, so it holds nothing up here.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                }
            }
            ForEach(claim.sources) { source in
                let distrusted = map.trust(source.kind) == .distrust
                Text("• \(source.title.isEmpty ? "Untitled source" : source.title) · \(source.kind.label.lowercased())\(source.lean == .neutral ? "" : ", \(source.lean.rawValue)-leaning")\(distrusted ? " · you don't trust these" : "")")
                    .font(.footnote)
                    .strikethrough(distrusted)
                    .foregroundStyle(distrusted ? Theme.muted : Theme.ink)
            }
            ForEach(claim.counters.filter { !$0.text.isEmpty }) { counter in
                Text("\(counter.answered ? "Answered" : "Against"): \(counter.text) (\(counter.strength)/5)")
                    .font(.footnote)
            }
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.radius))
        .overlay(RoundedRectangle(cornerRadius: Theme.radius).stroke(Theme.line))
        .padding(.leading, CGFloat(depth) * 18)
    }

    var meta: [String] {
        var parts = [result?.tier.isEmpty == false ? result!.tier : "no sources",
                     "weight \(claim.importance)/5", "\(claim.confidence)% sure", Familiarity.label(claim.familiarity)]
        if result?.termites == true { parts.append("termites") }
        if claim.cloud { parts.append("belief cloud") }
        if claim.votes > 0 { parts.append("\(claim.votes) agree") }
        return parts
    }
}

/// Small grey facts separated by dots, wrapping as needed.
struct FlowText: View {
    let parts: [String]

    var body: some View {
        Text(parts.joined(separator: " · "))
            .font(.caption)
            .foregroundStyle(Theme.muted)
    }
}
