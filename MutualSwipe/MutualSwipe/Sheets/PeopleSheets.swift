import SwiftUI
import CloudKit
import MutualKit

/// "Who’s swiping?": pick your name, or add it.
struct PlayerSheet: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    let groupID: String
    @State private var name = ""
    /// A name someone else may be using, until this person says it's right.
    @State private var checking: Player?
    @FocusState private var nameFocused: Bool

    var body: some View {
        let me = session.me(in: groupID, store: store)
        let players = store.players(in: groupID)
        // Someone who just joined adds their own name first. The names already
        // here belong to other people, and swiping as one replaces their votes.
        let isNew = me == nil && !players.isEmpty && store.groups[groupID]?.isShared == true
        NavigationStack {
            List {
                if isNew {
                    newPerson(title: "Add your name", footer: "Your swipes count under this name. This phone remembers it.")
                }
                Section {
                    if players.isEmpty {
                        Text("No one yet. Add your name to start.").foregroundStyle(Theme.muted)
                    }
                    ForEach(players) { player in
                        Button {
                            pick(player)
                        } label: {
                            HStack(spacing: 12) {
                                PlayerDot(player: player, size: 34)
                                Text(player.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                Spacer()
                                if player.id == me {
                                    Text("On this phone").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                                }
                            }
                        }
                        .accessibilityAddTraits(player.id == me ? .isSelected : [])
                    }
                } header: {
                    if isNew { Text("Already in the group") }
                } footer: {
                    Text(isNew
                         ? "Only pick one of these if it’s you, or if that person is swiping on this phone."
                         : "Pick your name. This phone remembers it. Passing the phone around? Switch here between turns.")
                }

                if !isNew {
                    newPerson(title: "New person", footer: nil)
                }
            }
            .navigationTitle("Who’s swiping?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Swipe as \(checking?.name ?? "")?", isPresented: Binding(get: { checking != nil }, set: { if !$0 { checking = nil } }),
                   presenting: checking) { player in
                Button("Yes, swipe as \(player.name)") { choose(player) }
                Button("Cancel", role: .cancel) { nameFocused = isNew }
            } message: { player in
                Text("\(player.name) is already in this group. Your swipes will replace \(player.name)’s votes. If that’s not you, add your own name instead.")
            }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder
    private func newPerson(title: String, footer: String?) -> some View {
        if store.canWrite(groupID) || store.groups[groupID] == nil {
            Section {
                HStack {
                    TextField("Add your name", text: $name)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                        .focused($nameFocused)
                        .onSubmit(add)
                    Button("Add", action: add)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } header: {
                Text(title)
            } footer: {
                if let footer { Text(footer) }
            }
        }
    }

    /// Asks first when the name isn't one this phone has used in a shared group.
    private func pick(_ player: Player) {
        if store.groups[groupID]?.isShared == true && !session.knows(player.id) {
            checking = player
        } else {
            choose(player)
        }
    }

    private func choose(_ player: Player) {
        session.setMe(player.id, in: groupID)
        session.show("Swiping as \(player.name)")
        dismiss()
    }

    private func add() {
        // Typing a name that's already here is the same as picking it.
        let taken = Set(store.players(in: groupID).map(\.id))
        guard let player = store.addPlayer(named: name, to: groupID) else { return }
        name = ""
        if taken.contains(player.id) { pick(player) } else { choose(player) }
    }
}

/// Groups: which one you're in, inviting people, and leaving or deleting.
struct GroupsSheet: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var renaming: SwipeGroup?
    @State private var renameText = ""
    @State private var removing: SwipeGroup?

    var body: some View {
        let current = session.group(in: store)
        NavigationStack {
            List {
                if !store.isSignedIn && store.accountStatus != .couldNotDetermine {
                    Section {
                        Text("Sign in to iCloud in the Settings app to share groups with people on other iPhones. Until then, everything stays on this phone.")
                            .font(.subheadline)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Section {
                    ForEach(store.sortedGroups) { group in
                        VStack(alignment: .leading, spacing: 8) {
                            Button {
                                session.currentGroupID = group.id
                                session.path = []
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(group.name).font(.body.weight(.semibold)).foregroundStyle(Theme.ink)
                                        Text(subtitle(group)).font(.caption).foregroundStyle(Theme.muted)
                                    }
                                    Spacer()
                                    if group.id == current?.id {
                                        Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            FlowLayout(spacing: 8) {
                                if group.isOwned {
                                    Button(group.isShared ? "Manage people" : "Invite people") { invite(group) }
                                        .buttonStyle(.mutual())
                                    Button("QR code") { session.sheet = .qr(group.id) }
                                        .buttonStyle(.mutual(.quiet))
                                    Button("Rename") {
                                        renameText = group.name
                                        renaming = group
                                    }
                                    .buttonStyle(.mutual(.quiet))
                                }
                                Button(group.isOwned ? "Delete" : "Leave") { removing = group }
                                    .buttonStyle(.mutual(.danger))
                            }
                            .font(.footnote)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Your groups")
                } footer: {
                    Text("Invite people so they can swipe your decks on their own iPhones. They need to be signed in to iCloud. Everyone in a group sees all of its decks, so make separate groups for, say, family and friends.\n\nSharing one phone? Tap your name at the top of the home screen to switch who’s swiping.")
                }

                Section("New group") {
                    HStack {
                        TextField("Name it", text: $newName)
                            .submitLabel(.done)
                            .onSubmit(create)
                        Button("Create", action: create)
                            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .navigationTitle("People and groups")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .alert("Rename group", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField("Name", text: $renameText)
                Button("Save") {
                    if let group = renaming { store.renameGroup(group.id, to: renameText) }
                    renaming = nil
                }
                Button("Cancel", role: .cancel) { renaming = nil }
            }
            .confirmationDialog(removeTitle, isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                                titleVisibility: .visible, presenting: removing) { group in
                Button(group.isOwned ? "Delete for everyone" : "Leave group", role: .destructive) {
                    store.removeGroup(group.id)
                    if session.currentGroupID == group.id { session.currentGroupID = nil }
                    session.path = []
                    removing = nil
                }
            } message: { group in
                Text(group.isOwned
                     ? "Its decks, cards and votes are deleted from iCloud, and anyone you invited loses access."
                     : "Its decks disappear from this phone. You can rejoin if someone invites you again.")
            }
        }
    }

    private var removeTitle: String {
        guard let group = removing else { return "" }
        return group.isOwned ? "Delete “\(group.name)”?" : "Leave “\(group.name)”?"
    }

    private func subtitle(_ group: SwipeGroup) -> String {
        let decks = store.decks(in: group.id).count
        var bits = ["\(decks) deck\(decks == 1 ? "" : "s")"]
        if group.isOwned {
            bits.append(group.isShared ? (group.participants.isEmpty ? "Shared" : "With \(group.participants.formatted(.list(type: .and)))") : "Only you")
        } else {
            bits.append(group.readOnly ? "Shared with you, view only" : "Shared with you")
        }
        return bits.joined(separator: " · ")
    }

    private func create() {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let group = store.createGroup(named: trimmed)
        session.currentGroupID = group.id
        session.path = []
        newName = ""
        dismiss()
    }

    private func invite(_ group: SwipeGroup) {
        Task {
            do {
                let share = try await store.share(for: group.id)
                dismiss()
                try? await Task.sleep(for: .milliseconds(400))
                SharingPresenter.present(share: share, container: store.container, title: group.name)
            } catch {
                session.show(error.localizedDescription)
            }
        }
    }
}

/// Name a new deck and say what's in it.
struct NewDeckSheet: View {
    @Environment(CloudStore.self) private var store
    @Environment(Session.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var kind: DeckKind = .dates
    @State private var blurb = ""
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Button {
                        session.sheet = .starter(nil)
                    } label: {
                        Label("Start from a ready-made deck", systemImage: "square.stack.3d.up")
                    }
                    .buttonStyle(.mutual(.quiet, wide: true))
                    Button {
                        createOutingGuide()
                    } label: {
                        Label("Day outings: build a guide with AI", systemImage: "map")
                    }
                    .buttonStyle(.mutual(.quiet, wide: true))
                    Text("Say what you want to see, like Christmas lights with the kids. Copy the prompt into any AI app, paste its ranked answer back, and swipe on it. The deck stays saved, so you can start a new round next year.")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
                    Text("Or name your own, then add the cards you want to swipe on.")
                        .foregroundStyle(Theme.muted)
                    Field(label: "Name", text: $title, placeholder: "Friday movie night")
                        .focused($titleFocused)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("What’s in it?").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                        FlowLayout {
                            ForEach(DeckKind.allCases) { option in
                                Button {
                                    kind = option
                                } label: {
                                    Text(option.plural)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(kind == option ? Theme.bg : Theme.ink)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(kind == option ? Theme.ink : Theme.surface, in: Capsule())
                                        .overlay(Capsule().strokeBorder(kind == option ? Theme.ink : Theme.line, lineWidth: 1.5))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(kind == option ? .isSelected : [])
                            }
                        }
                    }
                    Field(label: "Note (optional)", text: $blurb, placeholder: "Budget, timing, anything to keep in mind")
                    Button("Create deck", action: create)
                        .buttonStyle(.mutual(wide: true))
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(16)
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("New deck")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                titleFocused = true
                if let start = session.newDeckKind {
                    kind = start
                    session.newDeckKind = nil
                }
            }
        }
    }

    /// A Day outings deck, opened straight on "Add many cards".
    private func createOutingGuide() {
        let group = session.group(in: store) ?? store.ensureGroup()
        guard store.canWrite(group.id) else {
            session.show(Session.readOnlyMessage)
            return
        }
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let deck = store.createDeck(in: group.id, title: name.isEmpty ? "Outing guide" : name, kind: .outings, blurb: blurb) else { return }
        session.currentGroupID = group.id
        session.openingTab[deck.id] = .cards
        session.path.append(deck.id)
        session.sheet = .importCards(deck.id)
    }

    private func create() {
        let group = session.group(in: store) ?? store.ensureGroup()
        guard store.canWrite(group.id) else {
            session.show(Session.readOnlyMessage)
            return
        }
        guard let deck = store.createDeck(in: group.id, title: title, kind: kind, blurb: blurb) else { return }
        session.currentGroupID = group.id
        session.openingTab[deck.id] = .cards
        dismiss()
        session.path.append(deck.id)
    }
}
