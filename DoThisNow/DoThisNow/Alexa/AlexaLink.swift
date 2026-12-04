import BackgroundTasks
import CryptoKit
import DoThisNowKit
import Foundation
import Observation
import Security
import UIKit

/// What the setup code on the computer holds: the relay's address, its token,
/// and the key that locks the snapshot. Kept in the Keychain, never in planner.json.
struct AlexaSetup: Equatable {
    var url: URL
    var token: String
    /// 32 random bytes, base64.
    var key: String

    /// Reads `{"dtnAlexa":1,"u":"https://…","t":"…","k":"…"}`.
    init?(code: String) {
        guard let data = code.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
              let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              (json["dtnAlexa"] as? Int) == 1,
              let address = json["u"] as? String, let url = URL(string: address), url.scheme == "https",
              let token = json["t"] as? String, !token.isEmpty,
              let key = json["k"] as? String, Data(base64Encoded: key)?.count == 32 else { return nil }
        self.url = url
        self.token = token
        self.key = key
    }

    var code: String {
        let json: [String: Any] = ["dtnAlexa": 1, "u": url.absoluteString, "t": token, "k": key]
        let data = (try? JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])) ?? Data()
        return String(decoding: data, as: UTF8.self)
    }
}

/// Sends Alexa a locked snapshot of what to do (Kit `Engine.voiceSnapshot`)
/// through the relay on steveburlison.com. Off until a setup code is scanned.
/// See ALEXA-PLAN.md and alexa/README.md.
@Observable
@MainActor
final class AlexaLink {
    static let shared = AlexaLink()
    static let refreshID = "com.steveburlison.dothisnow.alexa-refresh"
    private static let sentKey = "alexaLastSent"

    private(set) var setup: AlexaSetup?
    private(set) var lastSent: Date?
    private(set) var lastError: String?
    private(set) var sending = false
    @ObservationIgnored private var pending: Task<Void, Never>?

    var isOn: Bool { setup != nil }

    init() {
        setup = AlexaKeychain.load().flatMap(AlexaSetup.init(code:))
        lastSent = UserDefaults.standard.object(forKey: Self.sentKey) as? Date
    }

    /// Saves a scanned or pasted setup code and sends the first snapshot.
    @discardableResult
    func connect(code: String) -> Bool {
        guard let parsed = AlexaSetup(code: code) else { return false }
        AlexaKeychain.save(parsed.code)
        setup = parsed
        lastError = nil
        scheduleRefresh()
        Task { await send() }
        return true
    }

    func disconnect() {
        pending?.cancel()
        AlexaKeychain.delete()
        setup = nil
        lastSent = nil
        lastError = nil
        UserDefaults.standard.removeObject(forKey: Self.sentKey)
        BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: Self.refreshID)
    }

    /// After every saved change: send once things settle for 20 seconds.
    func changed() {
        guard isOn, !Screenshots.isActive else { return }
        pending?.cancel()
        pending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            guard !Task.isCancelled else { return }
            await self?.send()
        }
    }

    /// When the app goes to the background: send now, with a little time to finish.
    func sendOnLeave() {
        guard isOn, !Screenshots.isActive else { return }
        pending?.cancel()
        let id = UIApplication.shared.beginBackgroundTask(withName: "Alexa snapshot")
        Task {
            await send()
            UIApplication.shared.endBackgroundTask(id)
        }
        scheduleRefresh()
    }

    @discardableResult
    func send() async -> Bool {
        guard let setup, let keyData = Data(base64Encoded: setup.key) else { return false }
        sending = true
        defer { sending = false }
        let model = AppModel.shared
        model.refreshNow()
        do {
            let plain = try VoiceSnapshot.encoder.encode(model.engine.voiceSnapshot())
            guard let sealed = try AES.GCM.seal(plain, using: SymmetricKey(data: keyData)).combined else {
                lastError = "Couldn’t lock the snapshot."
                return false
            }
            var request = URLRequest(url: setup.url, timeoutInterval: 20)
            request.httpMethod = "POST"
            request.setValue(setup.token, forHTTPHeaderField: "X-DTN-Token")
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            request.httpBody = sealed
            let (_, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                lastError = status == 403
                    ? "The relay didn’t accept this phone’s setup code. Scan the code again."
                    : "The relay answered with error \(status)."
                return false
            }
            let now = Date()
            lastSent = now
            lastError = nil
            UserDefaults.standard.set(now, forKey: Self.sentKey)
            return true
        } catch {
            lastError = "Couldn’t reach the relay: \(error.localizedDescription)"
            return false
        }
    }

    // MARK: Background refresh, so Alexa stays fresh when the app isn't opened

    /// Called once at launch, before the app finishes launching.
    nonisolated static func registerBackgroundRefresh() {
        BGTaskScheduler.shared.register(forTaskWithIdentifier: refreshID, using: nil) { task in
            guard let task = task as? BGAppRefreshTask else { return }
            let work = Task { @MainActor in
                let link = AlexaLink.shared
                link.scheduleRefresh()
                // Pick up Reminders changes made on other devices first.
                await AppModel.shared.refreshSources()
                let ok = await link.send()
                task.setTaskCompleted(success: ok)
            }
            task.expirationHandler = { work.cancel() }
        }
    }

    /// Asks iOS for a refresh in about an hour. iOS decides when, usually a few times a day.
    func scheduleRefresh() {
        guard isOn else { return }
        let request = BGAppRefreshTaskRequest(identifier: Self.refreshID)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }
}

/// The setup code in the Keychain, readable after the first unlock so
/// background refreshes can send.
enum AlexaKeychain {
    private static let base: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.steveburlison.dothisnow.alexa",
        kSecAttrAccount as String: "setup",
    ]

    static func load() -> String? {
        var query = base
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ code: String) {
        delete()
        var item = base
        item[kSecValueData as String] = Data(code.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete() {
        SecItemDelete(base as CFDictionary)
    }
}
