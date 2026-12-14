import UIKit
import MessageUI

/// Presents UIKit screens (Messages, the contact picker) from whatever is on top, sheets included.
/// Presenting from UIKit avoids SwiftUI sheet-in-sheet problems and works when a notification
/// tap opens the composer straight from launch.
@MainActor
enum Presenter {
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap(\.windows).first { $0.isKeyWindow } ?? scenes.first?.windows.first
        var top = window?.rootViewController
        while let presented = top?.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        return top
    }

    static func present(_ controller: UIViewController) -> Bool {
        guard let top = topViewController() else { return false }
        top.present(controller, animated: true)
        return true
    }
}

/// What happened in Messages.
enum ComposeOutcome {
    case sent, cancelled, failed
    /// This device can't send texts (for example the Simulator), or nothing could present it.
    case unavailable
}

/// The only way Outbox sends anything: Messages, filled in, waiting for Steve to tap Send.
@MainActor
final class MessageComposer: NSObject, MFMessageComposeViewControllerDelegate {
    /// Held while Messages is open, since the controller's delegate is weak.
    private static var current: MessageComposer?
    private let completion: @MainActor (ComposeOutcome) -> Void

    private init(completion: @escaping @MainActor (ComposeOutcome) -> Void) {
        self.completion = completion
    }

    static var canSendText: Bool { MFMessageComposeViewController.canSendText() }

    static func present(recipients: [String], body: String, completion: @escaping @MainActor (ComposeOutcome) -> Void) {
        guard canSendText else {
            completion(.unavailable)
            return
        }
        let composer = MessageComposer(completion: completion)
        let controller = MFMessageComposeViewController()
        controller.recipients = recipients
        controller.body = body
        controller.messageComposeDelegate = composer
        guard Presenter.present(controller) else {
            completion(.unavailable)
            return
        }
        current = composer
    }

    nonisolated func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                                  didFinishWith result: MessageComposeResult) {
        MainActor.assumeIsolated {
            let outcome: ComposeOutcome
            switch result {
            case .sent: outcome = .sent
            case .failed: outcome = .failed
            default: outcome = .cancelled
            }
            controller.dismiss(animated: true)
            completion(outcome)
            MessageComposer.current = nil
        }
    }
}
