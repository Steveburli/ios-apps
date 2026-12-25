import SwiftUI
import DoThisNowKit

/// "Share my plan": pick the days, tick what she should see, then text the
/// link yourself. Her replies come back as notes on the Suggestions card.
struct SharePlanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var range: ShareRange = .today
    @State private var picked: Set<String> = []
    @State private var message = ""
    @State private var link: URL?
    @State private var working = false
    @State private var problem: String?
    @State private var stopping: SharedPlan?

    var body: some View {
        let rows = model.engine.shareRows(range)
        NavigationStack {
            Form {
                if let link {
                    ready(link)
                } else {
                    choose(rows)
                }
                openPlans
            }
            .tint(Theme.accent)
            .navigationTitle("Share my plan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(link == nil ? "Cancel" : "Done") { dismiss() }
                }
            }
            .onAppear { tickStartingRows() }
            .onChange(of: range) { tickStartingRows() }
            .confirmationDialog("Stop sharing this plan?", isPresented: Binding(get: { stopping != nil }, set: { if !$0 { stopping = nil } }),
                                titleVisibility: .visible, presenting: stopping) { plan in
                Button("Stop sharing", role: .destructive) { Task { await model.stopSharing(plan) } }
            } message: { _ in
                Text("The link stops working. Replies you already have stay.")
            }
        }
    }

    // MARK: Choosing

    @ViewBuilder
    private func choose(_ rows: [ShareRow]) -> some View {
        Section {
            ChoiceChips(options: ShareRange.allCases.map { ($0, $0.label) }, selection: $range)
        } header: {
            Text("Which days?")
        } footer: {
            Text("Only the titles and times you tick are shared. Notes, priorities and everything else stay on this phone.")
        }

        ForEach(range.days(from: model.today, calendar: model.calendar), id: \.self) { day in
            Section(dayName(day)) {
                let mine = rows.filter { $0.day == day }
                if mine.isEmpty {
                    Text("Nothing planned yet").foregroundStyle(Theme.ink3)
                }
                ForEach(mine) { tickRow($0) }
            }
        }

        let others = rows.filter { $0.day == nil }
        if !others.isEmpty {
            Section {
                DisclosureGroup("Add something else from my list") {
                    ForEach(others) { tickRow($0) }
                }
            }
        }

        Section("Add a message") {
            TextField("Optional", text: $message, axis: .vertical)
                .lineLimit(2...5)
        }

        Section {
            Button {
                Task { await makeLink(rows.filter { picked.contains($0.id) }) }
            } label: {
                HStack(spacing: 8) {
                    if working { ProgressView() }
                    Text(working ? "Making the link…" : "Make the link")
                }
            }
            .buttonStyle(.dtn(.primary, size: .big, wide: true))
            .disabled(working || !rows.contains { picked.contains($0.id) })
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
        } footer: {
            if let problem {
                Text(problem)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.bad)
            }
        }
    }

    private func tickRow(_ row: ShareRow) -> some View {
        let isOn = picked.contains(row.id)
        return Button {
            if isOn { picked.remove(row.id) } else { picked.insert(row.id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isOn ? Theme.accent : Theme.ink3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.title)
                        .foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.leading)
                    if let day = row.day, let start = row.start {
                        Text(model.formats.time(day, Double(start)) + (row.minutes.map { " · " + TimeText.duration($0) } ?? ""))
                            .font(.footnote)
                            .foregroundStyle(Theme.ink2)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func dayName(_ day: CalendarDay) -> String {
        "\(model.formats.weekdayName(day)), \(model.formats.monthDay(day.startDate(calendar: model.calendar)))"
    }

    private func tickStartingRows() {
        picked = Set(model.engine.shareRows(range).filter(\.picked).map(\.id))
        problem = nil
    }

    private func makeLink(_ rows: [ShareRow]) async {
        working = true
        problem = nil
        defer { working = false }
        do {
            link = try await model.sharePlan(range, rows: rows, message: message)
        } catch {
            problem = PlanWebsite.Problem.message(for: error)
        }
    }

    // MARK: Sending

    private func ready(_ link: URL) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                Text("Your link is ready")
                    .font(Theme.display(24))
                    .foregroundStyle(Theme.ink)
                Text("Pick Messages and send it. Anyone with the link can read this plan and reply, so send it only to her.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink2)
                ShareLink(item: link, message: Text("\(range.heading). Tell me what you think:")) {
                    Label("Send the link", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.dtn(.primary, size: .big, wide: true))
            }
            .padding(.vertical, 6)
        } footer: {
            Text("Her replies show up on the Suggestions card. The app checks when you open it, and now and then in the background.")
        }
    }

    @ViewBuilder
    private var openPlans: some View {
        let plans = model.openPlans
        if !plans.isEmpty {
            Section {
                ForEach(plans) { plan in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(plan.heading)
                            .foregroundStyle(Theme.ink)
                        Text("Shared \(model.formats.when(plan.made, now: model.now)) · \(plan.seen.count == 1 ? "1 reply" : "\(plan.seen.count) replies")")
                            .font(.footnote)
                            .foregroundStyle(Theme.ink2)
                        FlowLayout {
                            ShareLink(item: plan.link(page: PlanWebsite.page)) { Text("Send again") }
                                .buttonStyle(.dtn(size: .small))
                            Button("Stop sharing") { stopping = plan }
                                .buttonStyle(.dtn(.danger, size: .small))
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Shared now")
            } footer: {
                Text("A link closes on its own a day after the plan ends.")
            }
        }
    }
}
