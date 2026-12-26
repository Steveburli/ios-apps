import Foundation

extension KeyedDecodingContainer {
    /// Reads a field, or uses the fallback when it's missing or can't be read. Older saved
    /// files keep loading after new fields are added.
    func value<T: Decodable>(_ key: Key, or fallback: @autoclosure () -> T) -> T {
        guard let found = try? decodeIfPresent(T.self, forKey: key) else { return fallback() }
        return found
    }

    /// Same, for a field that may be empty.
    func optional<T: Decodable>(_ key: Key) -> T? {
        guard let found = try? decodeIfPresent(T.self, forKey: key) else { return nil }
        return found
    }

    /// Reads a list and skips only the entries that can't be read.
    func list<T: Decodable>(_ key: Key) -> [T] {
        guard let found = try? decodeIfPresent([Lossy<T>].self, forKey: key) else { return [] }
        return found.compactMap(\.value)
    }
}

private struct Lossy<T: Decodable>: Decodable {
    let value: T?

    init(from decoder: Decoder) throws {
        value = try? T(from: decoder)
    }
}

/// A short name for a long ID (a feed's episode ID can be a whole web address), safe to use
/// as a file name and the same on every launch. FNV-1a, 64 bits.
public enum StableID {
    public static func fileSafe(_ text: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }
}
