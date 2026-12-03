import Foundation

/// A style inside a block's text.
public enum InlineMark: Equatable, Hashable, Sendable {
    case bold
    case italic
    case strike
    case code
    /// A link, with its address.
    case link(String)

    /// The characters around text with this style. Links are written `[label](address)`.
    public var marker: String {
        switch self {
        case .bold: return "**"
        case .italic: return "*"
        case .strike: return "~~"
        case .code: return "`"
        case .link: return ""
        }
    }

    var isLink: Bool {
        if case .link = self { return true }
        return false
    }
}

/// One styled stretch of text. Ranges are UTF-16 offsets, the units UITextView uses.
public struct InlineSpan: Equatable, Sendable {
    public var mark: InlineMark
    /// The text that shows the style.
    public var content: Range<Int>
    /// The Markdown characters around it, shown faintly in the editor.
    public var markers: [Range<Int>]

    /// Everything from the first marker to the last.
    public var whole: Range<Int> {
        let all = markers + [content]
        return (all.map(\.lowerBound).min() ?? content.lowerBound)..<(all.map(\.upperBound).max() ?? content.upperBound)
    }
}

/// Inline Markdown inside one block: **bold**, *italic* or _italic_, ~~strikethrough~~,
/// `code` and [links](https://example.com). The marks stay in the saved text, so it
/// exports as Markdown as it is; the editor styles the text and dims the marks.
public enum InlineMarkdown {
    private static func regex(_ pattern: String) -> NSRegularExpression {
        // The patterns are fixed, so this can't fail.
        try! NSRegularExpression(pattern: pattern, options: [])
    }

    private static let codePattern = regex("`([^`\\n]+)`")
    private static let linkPattern = regex("\\[([^\\]\\n]+)\\]\\(([^)\\s]+)\\)")
    private static let boldPattern = regex("\\*\\*(?=\\S)(.+?)(?<=\\S)\\*\\*")
    private static let strikePattern = regex("~~(?=\\S)(.+?)(?<=\\S)~~")
    private static let starItalicPattern = regex("(?<![*\\w])\\*(?=[^\\s*])(.+?)(?<=[^\\s*])\\*(?![*\\w])")
    private static let underscoreItalicPattern = regex("(?<!\\w)_(?=[^\\s_])(.+?)(?<=[^\\s_])_(?!\\w)")

    /// Every styled stretch, in order of where it starts.
    public static func spans(in text: String) -> [InlineSpan] {
        let ns = text as NSString
        let all = NSRange(location: 0, length: ns.length)
        var spans: [InlineSpan] = []
        // Code and link addresses are taken first; nothing else is styled inside them.
        var taken: [Range<Int>] = []

        func range(_ r: NSRange) -> Range<Int> { r.location..<(r.location + r.length) }
        func overlapsTaken(_ r: Range<Int>) -> Bool { taken.contains { $0.overlaps(r) } }

        for match in codePattern.matches(in: text, range: all) {
            let whole = range(match.range), inner = range(match.range(at: 1))
            spans.append(InlineSpan(mark: .code, content: inner,
                                    markers: [whole.lowerBound..<inner.lowerBound, inner.upperBound..<whole.upperBound]))
            taken.append(whole)
        }
        for match in linkPattern.matches(in: text, range: all) {
            let whole = range(match.range), label = range(match.range(at: 1))
            guard !overlapsTaken(whole) else { continue }
            let address = ns.substring(with: match.range(at: 2))
            spans.append(InlineSpan(mark: .link(address), content: label,
                                    markers: [whole.lowerBound..<label.lowerBound, label.upperBound..<whole.upperBound]))
            taken.append(label.upperBound..<whole.upperBound)
            taken.append(whole.lowerBound..<label.lowerBound)
        }
        let paired: [(NSRegularExpression, InlineMark)] = [
            (boldPattern, .bold), (strikePattern, .strike),
            (starItalicPattern, .italic), (underscoreItalicPattern, .italic),
        ]
        for (pattern, mark) in paired {
            for match in pattern.matches(in: text, range: all) {
                let whole = range(match.range), inner = range(match.range(at: 1))
                let open = whole.lowerBound..<inner.lowerBound, close = inner.upperBound..<whole.upperBound
                guard !overlapsTaken(open), !overlapsTaken(close) else { continue }
                spans.append(InlineSpan(mark: mark, content: inner, markers: [open, close]))
            }
        }
        return spans.sorted { $0.whole.lowerBound < $1.whole.lowerBound }
    }

    /// The text without its marks: "**Hi** [there](x)" becomes "Hi there".
    public static func plain(_ text: String) -> String {
        let markers = spans(in: text).flatMap(\.markers).sorted { $0.lowerBound > $1.lowerBound }
        let result = NSMutableString(string: text)
        var removed = IndexSet()
        for marker in markers where !removed.intersects(integersIn: marker) {
            result.deleteCharacters(in: NSRange(location: marker.lowerBound, length: marker.count))
            removed.insert(integersIn: marker)
        }
        return result as String
    }

    /// The address of the link the cursor is in, if any.
    public static func link(at offset: Int, in text: String) -> String? {
        for span in spans(in: text) {
            if case .link(let address) = span.mark, span.whole.lowerBound <= offset, offset <= span.whole.upperBound {
                return address
            }
        }
        return nil
    }

    /// Turns a style on or off for the selection, the way the B and I buttons do.
    /// - Inside text that already has the style (or selecting all of it): the marks come off.
    /// - With text selected: it's wrapped in marks, leaving spaces at its edges outside.
    /// - With nothing selected: an empty pair goes in with the cursor between, ready to type.
    /// Returns the new text and the new selection.
    public static func toggle(_ mark: InlineMark, in text: String, selection: Range<Int>) -> (text: String, selection: Range<Int>) {
        let ns = text as NSString
        let length = ns.length
        let lower = max(0, min(selection.lowerBound, length))
        let upper = max(lower, min(selection.upperBound, length))
        var selection = lower..<upper

        let existing = spans(in: text).first { span in
            span.mark.marker == mark.marker && !mark.isLink
                && span.whole.lowerBound <= selection.lowerBound && selection.upperBound <= span.whole.upperBound
                && (selection.isEmpty || span.content.lowerBound <= selection.lowerBound || selection == span.whole
                    || selection.upperBound <= span.content.upperBound)
        }
        if let span = existing {
            let result = NSMutableString(string: text)
            var shift = 0
            for marker in span.markers.sorted(by: { $0.lowerBound > $1.lowerBound }) {
                result.deleteCharacters(in: NSRange(location: marker.lowerBound, length: marker.count))
                if marker.upperBound <= span.content.lowerBound { shift += marker.count }
            }
            let start = span.content.lowerBound - shift
            let newSelection: Range<Int>
            if selection.isEmpty {
                let caret = min(max(selection.lowerBound, span.content.lowerBound), span.content.upperBound) - shift
                newSelection = caret..<caret
            } else {
                newSelection = start..<(start + span.content.count)
            }
            return (result as String, newSelection)
        }

        let marker = mark.marker
        let width = (marker as NSString).length
        if selection.isEmpty {
            let result = ns.replacingCharacters(in: NSRange(location: lower, length: 0), with: marker + marker)
            return (result, (lower + width)..<(lower + width))
        }
        // Keep spaces at the edges outside the marks: "** bold**" wouldn't count as bold.
        while selection.count > 0, isSpace(ns.character(at: selection.lowerBound)) {
            selection = (selection.lowerBound + 1)..<selection.upperBound
        }
        while selection.count > 0, isSpace(ns.character(at: selection.upperBound - 1)) {
            selection = selection.lowerBound..<(selection.upperBound - 1)
        }
        guard !selection.isEmpty else { return (text, lower..<upper) }
        let inner = ns.substring(with: NSRange(location: selection.lowerBound, length: selection.count))
        let result = ns.replacingCharacters(in: NSRange(location: selection.lowerBound, length: selection.count),
                                            with: marker + inner + marker)
        return (result, (selection.lowerBound + width)..<(selection.upperBound + width))
    }

    /// Makes the selection a link, or puts the address in as its own link when nothing is selected.
    /// Returns the new text and where the cursor goes (just after the link).
    public static func addLink(_ address: String, in text: String, selection: Range<Int>) -> (text: String, cursor: Int) {
        let ns = text as NSString
        let lower = max(0, min(selection.lowerBound, ns.length))
        let upper = max(lower, min(selection.upperBound, ns.length))
        let cleaned = address.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: " ", with: "%20")
        let selected = ns.substring(with: NSRange(location: lower, length: upper - lower))
        let label = selected.trimmingCharacters(in: .whitespaces).isEmpty ? cleaned : selected
        let link = "[\(label)](\(cleaned))"
        let result = ns.replacingCharacters(in: NSRange(location: lower, length: upper - lower), with: link)
        return (result, lower + (link as NSString).length)
    }

    /// An address people can open: "example.com" gets "https://" in front.
    public static func openableURL(_ address: String) -> URL? {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("://") || trimmed.hasPrefix("mailto:") || trimmed.hasPrefix("tel:") {
            return URL(string: trimmed)
        }
        return URL(string: "https://" + trimmed)
    }

    private static func isSpace(_ unit: unichar) -> Bool {
        unit == 0x20 || unit == 0x09 || unit == 0xA0
    }
}
