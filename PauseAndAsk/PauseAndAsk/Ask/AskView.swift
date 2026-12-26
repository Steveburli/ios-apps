import SwiftUI
import PauseAndAskKit

/// Type a question about what was just said, and read a guess at how the speakers would answer.
struct AskView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let session: AskSession

    @State private var question = Screenshots.typedQuestion
    @FocusState private var typing: Bool

    private static let starters = ["Can you explain that more simply?", "What would someone who disagrees say?", "Why does that matter?"]

    private var clean: String { question.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scroller in
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        intro
                        ForEach(session.asked, id: \.self) { id in
                            if let moment = model.library.moments.first(where: { $0.id == id }) {
                                Exchange(session: session, moment: moment).id(id)
                            }
                        }
                        if session.asked.isEmpty { starters }
                        Color.clear.frame(height: 1).id("end")
                    }
                    .padding(18)
                }
                .scrollDismissesKeyboard(.interactively)
                .onChange(of: session.asked.count) { withAnimation { scroller.scrollTo("end", anchor: .bottom) } }
                .onChange(of: session.answering) { withAnimation { scroller.scrollTo("end", anchor: .bottom) } }
            }
            .background(Theme.paper)
            .safeAreaInset(edge: .bottom) { inputBar }
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onAppear {
            session.start()
            if session.asked.isEmpty, !Screenshots.isActive { typing = true }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Paused at \(Times.string(session.time))")
                .font(.title3.weight(.bold))
                .foregroundStyle(Theme.ink)
            Text(session.time > AskWindow.length
                 ? "Ask about anything from the last 10 minutes."
                 : "Ask about anything you've heard so far.")
                .foregroundStyle(Theme.muted)
            if let message = session.readiness.message {
                Label(message, systemImage: "info.circle")
                    .font(.subheadline)
                    .foregroundStyle(Theme.ink)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.interestingSoft, in: RoundedRectangle(cornerRadius: 12))
            } else {
                PreparationLine(preparation: session.preparation)
            }
        }
    }

    private var starters: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(AskView.starters, id: \.self) { starter in
                Button {
                    question = starter
                    typing = true
                } label: {
                    Text(starter)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Theme.ask)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .background(Theme.askSoft, in: RoundedRectangle(cornerRadius: 14))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Type your question", text: $question, axis: .vertical)
                .lineLimit(1...5)
                .focused($typing)
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20))
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.line) }
            Button(action: send) {
                Image(systemName: "arrow.up")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Theme.askFill, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(clean.isEmpty || session.answering != nil)
            .opacity(clean.isEmpty || session.answering != nil ? 0.4 : 1)
            .accessibilityLabel("Ask")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Theme.paper)
    }

    private func send() {
        guard !clean.isEmpty, session.answering == nil else { return }
        session.ask(clean)
        question = ""
        typing = false
    }
}

/// What the phone is doing before it can answer.
private struct PreparationLine: View {
    let preparation: AskSession.Preparation

    var body: some View {
        switch preparation {
        case .notNeeded:
            EmptyView()
        case .working(let step):
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(text(for: step))
            }
            .font(.subheadline)
            .foregroundStyle(Theme.muted)
        case .ready:
            Label("Caught up on the show", systemImage: "checkmark")
                .font(.subheadline)
                .foregroundStyle(Theme.muted)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle")
                .font(.subheadline)
                .foregroundStyle(Theme.ink)
        }
    }

    private func text(for step: Transcripts.Step) -> String {
        switch step {
        case .checkingFeed: return "Getting the show's transcript…"
        case .gettingModel: return "Getting Apple's speech tool. This happens once."
        case .listening(let done) where done > 0: return "Listening back, \(Int(done * 100))% done. You can type now."
        case .listening: return "Listening back to what was said. You can type now."
        }
    }
}

/// A question and its answer.
private struct Exchange: View {
    let session: AskSession
    let moment: Moment

    private var isAnswering: Bool { session.answering == moment.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(moment.text)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let answer = moment.answer {
                AnswerCard(text: answer)
            } else if isAnswering, !session.draft.isEmpty {
                AnswerCard(text: session.draft)
            } else if isAnswering {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(session.preparation == .ready ? "Thinking…" : "Listening back first…")
                        .foregroundStyle(Theme.muted)
                }
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    Text(session.problems[moment.id] ?? "No answer yet.")
                        .foregroundStyle(Theme.ink)
                    if session.readiness == .ready {
                        Button("Try again") { session.retry(moment) }
                            .buttonStyle(.bordered)
                    }
                }
            }
        }
    }
}

/// An answer, never shown without saying whose words it is.
struct AnswerCard: View {
    let text: String
    var lineLimit: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").accessibilityHidden(true)
                Text("AI guess. They didn't say this.")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(Theme.ask)
            Text(text)
                .foregroundStyle(Theme.ink)
                .lineLimit(lineLimit)
                .textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.askSoft, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .combine)
    }
}
