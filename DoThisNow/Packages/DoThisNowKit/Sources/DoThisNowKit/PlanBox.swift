import CryptoKit
import Foundation

/// Locks and unlocks what goes through the plan web page. The secret is only
/// in the link (after the #, which browsers never send), so the website keeps
/// text it can't read. `web/plan/plan.js` does the same on the page, and
/// `PlanShareTests` checks a box made by that code.
public enum PlanBox {
    /// Says what's inside, so a reply can't be passed off as a plan.
    public enum Kind: String, Sendable {
        case plan, reply
    }

    public enum Failure: Error {
        case notSealed
    }

    /// 32 letters and digits. Plain hex, so Messages never cuts the link short.
    public static func newSecret() -> String {
        hex(SymmetricKey(size: .bits128).withUnsafeBytes { Array($0) })
    }

    /// The name the website knows the plan by. It says nothing about the secret.
    public static func id(for secret: String) -> String {
        String(hex(Array(SHA256.hash(data: Data("dtn-plan-id:\(secret)".utf8)))).prefix(32))
    }

    public static func seal(_ data: Data, _ kind: Kind, secret: String) throws -> String {
        let box = try AES.GCM.seal(data, using: key(for: secret), authenticating: Data(kind.rawValue.utf8))
        guard let combined = box.combined else { throw Failure.notSealed }
        return combined.base64EncodedString()
    }

    public static func open(_ box: String, _ kind: Kind, secret: String) throws -> Data {
        guard let data = Data(base64Encoded: box) else { throw Failure.notSealed }
        return try AES.GCM.open(AES.GCM.SealedBox(combined: data), using: key(for: secret),
                                authenticating: Data(kind.rawValue.utf8))
    }

    private static func key(for secret: String) -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data("dtn-plan-key:\(secret)".utf8)))
    }

    private static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { String(format: "%02x", $0) }.joined()
    }
}
