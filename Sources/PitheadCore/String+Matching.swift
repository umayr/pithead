import Foundation

// These use NSRegularExpression because Swift's Regex is many times slower on a large message.
extension String {
    /// The groups of every match. Group 0 is the whole match, and a group that took no part is nil.
    func captures(of pattern: String) -> [[String?]] {
        guard let expression = try? NSRegularExpression(pattern: pattern) else {
            assertionFailure("Invalid pattern: \(pattern)")
            return []
        }
        return expression.matches(in: self, range: NSRange(startIndex..., in: self)).map { match in
            (0..<match.numberOfRanges).map { group in
                Range(match.range(at: group), in: self).map { String(self[$0]) }
            }
        }
    }

    /// Whether the pattern is anywhere in the text, in upper or lower case.
    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// The text of a piece of HTML, with a line for each block.
    var withoutTags: String {
        var text = ""
        var rest = self[...]
        while let start = rest.firstIndex(of: "<") {
            text += rest[..<start]
            // An unfinished tag, script or style sheet runs to the end, as in a browser.
            guard let end = rest[start...].firstIndex(of: ">") else { return text }
            let name = rest[start..<end].dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "/" }
            rest = rest[rest.index(after: end)...]

            switch name.lowercased() {
            case let name where name == "script" || name == "style":
                guard let close = rest.range(of: "</\(name)", options: .caseInsensitive) else { return text }
                rest = rest[close.lowerBound...]
            case "br", "br/", "/p", "/div", "/td", "/tr", "/h1", "/h2", "/h3", "/h4", "/h5", "/h6":
                text += "\n"
            default:
                text += " "
            }
        }
        return (text + rest).replacing("&nbsp;", with: " ")
    }
}
