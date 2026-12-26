import Foundation

/// Times the way a player shows them.
public enum Times {
    /// "4:07" or "1:02:03".
    public static func string(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "0:00" }
        let total = Int(seconds)
        let (h, m, s) = (total / 3600, total / 60 % 60, total % 60)
        let ss = s < 10 ? "0\(s)" : "\(s)"
        guard h > 0 else { return "\(m):\(ss)" }
        return "\(h):" + (m < 10 ? "0\(m)" : "\(m)") + ":\(ss)"
    }

    /// "48 min" or "1 hr 12 min".
    public static func length(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds > 0 else { return "" }
        let minutes = max(1, Int((seconds / 60).rounded()))
        let (h, m) = (minutes / 60, minutes % 60)
        if h == 0 { return "\(m) min" }
        return m == 0 ? "\(h) hr" : "\(h) hr \(m) min"
    }

    /// Reads "3723", "62:03", "1:02:03" or "00:00:12.500" (a comma works too).
    public static func seconds(_ text: String) -> Double? {
        let parts = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
            .split(separator: ":", omittingEmptySubsequences: false)
        guard (1...3).contains(parts.count) else { return nil }
        var total = 0.0
        for part in parts {
            guard let value = Double(part), value >= 0, value.isFinite else { return nil }
            total = total * 60 + value
        }
        return total
    }
}

public enum PlainText {
    private static let lineBreaks: Set<String> = ["br", "p", "div", "li", "ul", "ol", "h1", "h2", "h3", "h4", "tr"]
    private static let named: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "rsquo": "’", "lsquo": "‘",
        "rdquo": "”", "ldquo": "“", "ndash": "–", "mdash": "—", "hellip": "…", "bull": "•", "copy": "©",
        "reg": "®", "trade": "™", "eacute": "é",
    ]

    /// Turns a feed's HTML description into plain lines.
    public static func fromHTML(_ html: String) -> String {
        var out = ""
        out.reserveCapacity(html.count)
        var index = html.startIndex
        while index < html.endIndex {
            let character = html[index]
            if character == "<", let close = html[index...].firstIndex(of: ">"), startsTag(html, at: index) {
                let name = html[html.index(after: index)..<close].lowercased()
                    .drop { $0 == "/" }.prefix { $0.isLetter || $0.isNumber }
                if lineBreaks.contains(String(name)) { out.append("\n") }
                index = html.index(after: close)
            } else if character == "&", let (text, next) = entity(html, at: index) {
                out.append(text)
                index = next
            } else {
                out.append(character)
                index = html.index(after: index)
            }
        }
        return tidy(out)
    }

    /// "a < b" isn't a tag; "<b>", "</b>" and "<!--" are.
    private static func startsTag(_ text: String, at index: String.Index) -> Bool {
        let next = text.index(after: index)
        guard next < text.endIndex else { return false }
        return text[next].isLetter || text[next] == "/" || text[next] == "!"
    }

    private static func entity(_ text: String, at index: String.Index) -> (String, String.Index)? {
        let start = text.index(after: index)
        let limit = text.index(start, offsetBy: 10, limitedBy: text.endIndex) ?? text.endIndex
        guard let end = text[start..<limit].firstIndex(of: ";") else { return nil }
        let name = text[start..<end]
        let after = text.index(after: end)
        if name.hasPrefix("#") {
            let digits = name.dropFirst()
            let code = digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            guard let code, let scalar = Unicode.Scalar(code) else { return nil }
            return (scalar == "\u{A0}" ? " " : String(Character(scalar)), after)
        }
        guard let found = named[String(name)] else { return nil }
        return (found, after)
    }

    /// Single spaces, no spaces at line ends, and at most one empty line in a row.
    public static func tidy(_ text: String) -> String {
        var lines: [String] = []
        let text = text.replacingOccurrences(of: "\u{A0}", with: " ").replacingOccurrences(of: "\r\n", with: "\n")
        for line in text.components(separatedBy: .newlines) {
            let clean = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if clean.isEmpty, lines.last?.isEmpty ?? true { continue }
            lines.append(clean)
        }
        while lines.last?.isEmpty == true { lines.removeLast() }
        return lines.joined(separator: "\n")
    }

    /// Cuts at a word and adds "…" when the text is too long.
    public static func shortened(_ text: String, to limit: Int) -> String {
        guard text.count > limit else { return text }
        let cut = text.prefix(limit)
        let end = cut.lastIndex(where: \.isWhitespace) ?? cut.endIndex
        return cut[..<end].trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }
}
