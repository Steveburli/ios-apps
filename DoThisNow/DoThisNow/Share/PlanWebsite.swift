import Foundation
import Security
import DoThisNowKit

/// Talks to the plan web page (`web/plan/api.php`): puts a locked plan up,
/// picks up locked replies, and takes a plan down.
struct PlanWebsite {
    /// Not on steveburlison.com: Cloudflare's bot check there turns the app away.
    static let page = URL(string: "https://fisherswithkids.com/plan/")!

    enum Problem: Error {
        case refused(Int)
        /// Something in front of the page answered instead of the page.
        case notThePage
        case noKey

        /// What to tell you when a link couldn't be made.
        static func message(for error: Error) -> String {
            switch error {
            case Problem.refused(403):
                return "The web page is set up for a different phone, so it didn’t take this plan."
            case Problem.refused(429):
                return "There are too many plans up at once. Stop sharing an old one, then try again."
            case Problem.refused, Problem.notThePage, Problem.noKey:
                return "The web page didn’t take the plan. Try again in a minute."
            default:
                return "Couldn’t reach the web page. Check your connection and try again."
            }
        }
    }

    func share(_ page: PlanPage, as plan: SharedPlan) async throws {
        struct Ask: Encodable { let `do` = "share", key: String, id: String, expires: Int, box: String }
        let box = try PlanBox.seal(JSONEncoder().encode(page), .plan, secret: plan.secret)
        _ = try await send(Ask(key: Self.key(), id: plan.id, expires: Int(plan.expires.timeIntervalSince1970), box: box))
    }

    func replies(to plan: SharedPlan) async throws -> [SealedReply] {
        struct Ask: Encodable { let `do` = "take", key: String, id: String }
        struct Answer: Decodable { let replies: [SealedReply] }
        return try JSONDecoder().decode(Answer.self, from: await send(Ask(key: Self.key(), id: plan.id))).replies
    }

    func stop(_ plan: SharedPlan) async throws {
        struct Ask: Encodable { let `do` = "stop", key: String, id: String }
        _ = try await send(Ask(key: Self.key(), id: plan.id))
    }

    private func send(_ ask: some Encodable) async throws -> Data {
        var request = URLRequest(url: Self.page.appendingPathComponent("api.php"), timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.httpBody = try JSONEncoder().encode(ask)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard response.mimeType == "application/json" else { throw Problem.notThePage }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else { throw Problem.refused(status) }
        return data
    }

    // MARK: The key that makes the page yours

    /// Made once and kept in the Keychain, so it outlives deleting the app.
    /// The page only takes plans from the first key it ever saw.
    private static func key() throws -> String {
        let item: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "plan-page", kSecAttrAccount: "key"]
        var found: CFTypeRef?
        let look = item.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        let status = SecItemCopyMatching(look as CFDictionary, &found)
        if status == errSecSuccess, let data = found as? Data, let key = String(data: data, encoding: .utf8) { return key }
        // Only make a new one when there really is none, not when the phone is locked.
        guard status == errSecItemNotFound else { throw Problem.noKey }
        let key = PlanBox.newSecret() + PlanBox.newSecret()
        let add = item.merging([kSecValueData: Data(key.utf8),
                                kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlock]) { $1 }
        guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw Problem.noKey }
        return key
    }
}
