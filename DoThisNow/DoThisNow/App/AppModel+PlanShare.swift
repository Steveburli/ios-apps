import Foundation
import UserNotifications
import DoThisNowKit

/// "Share my plan" and the replies that come back (Kit `PlanShare`).
extension AppModel {
    /// Plans whose page still opens, newest first.
    var openPlans: [SharedPlan] {
        state.sharedPlans.filter { $0.isOpen(at: now) }.sorted { $0.made > $1.made }
    }

    /// Puts the ticked rows on the web page and returns the link to text.
    func sharePlan(_ range: ShareRange, rows: [ShareRow], message: String) async throws -> URL {
        refreshNow()
        let (page, plan) = engine.sharePlan(range, rows: rows, message: message)
        // Kept only once it's up. If the answer gets lost, nobody has that link and it closes on its own.
        try await PlanWebsite().share(page, as: plan)
        state.sharedPlans.append(plan)
        commit()
        Notifier.requestPermission()
        return plan.link(page: PlanWebsite.page)
    }

    /// Asks the web page for new replies. In the background they arrive as a notification.
    func refreshReplies(inBackground: Bool = false) async {
        guard !Screenshots.isActive, finishLoading() else { return }
        for plan in state.sharedPlans {
            guard let replies = try? await PlanWebsite().replies(to: plan) else { continue }
            let known = Set(state.sharedPlans.first { $0.id == plan.id }?.seen ?? [])
            guard replies.contains(where: { !known.contains($0.id) }) else { continue }
            let added = state.takeReplies(replies, for: plan.id)
            commit()
            guard let last = added.last else { continue }
            let words = added.count == 1 ? "New reply about “\(last.title ?? "your plan")”" : "\(added.count) new replies to your plan"
            if inBackground {
                let content = UNMutableNotificationContent()
                content.title = words
                content.body = added.count == 1 ? last.text : "They’re on the Suggestions card."
                content.sound = .default
                try? await UNUserNotificationCenter.current()
                    .add(UNNotificationRequest(identifier: "plan-reply-" + last.id, content: content, trigger: nil))
            } else {
                show(words)
            }
        }
    }

    /// Picks up any last replies, then takes the page down.
    func stopSharing(_ plan: SharedPlan) async {
        if let replies = try? await PlanWebsite().replies(to: plan) {
            state.takeReplies(replies, for: plan.id)
        }
        do {
            try await PlanWebsite().stop(plan)
            state.sharedPlans.removeAll { $0.id == plan.id }
            commit()
            show("That link doesn’t work any more")
        } catch {
            commit()
            show("Couldn’t reach the web page, so the link still works. Try again later.")
        }
    }

    func deleteComment(_ commentID: String, on taskID: String) {
        state.updateTask(taskID) { $0.comments.removeAll { $0.id == commentID } }
        commit()
    }

    /// A reply on an example task, for the cloud screenshots.
    func loadReplyExample() {
        guard let task = state.activeTasks.first(where: { $0.kind == .task }) else { return }
        let plan = engine.sharePlan(.today, rows: engine.shareRows(.today).filter { $0.ref.id == task.id }, message: "").plan
        state.sharedPlans = [plan]
        let words = Data(#"{"item":"i1","text":"Could this one wait until tomorrow? I need the car this afternoon."}"#.utf8)
        guard let box = try? PlanBox.seal(words, .reply, secret: plan.secret) else { return }
        state.takeReplies([SealedReply(id: "example", at: now.timeIntervalSince1970 - 600, box: box)], for: plan.id)
    }
}
