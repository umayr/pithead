import Foundation

/// The thing you most likely want from a message: a sign-in code or a confirmation link.
public enum Finding: Equatable, Sendable {
    case code(String)
    case link(URL)

    public var value: String {
        switch self {
        case .code(let code): code
        case .link(let url): url.absoluteString
        }
    }

    /// A guess: a code near a word like "code", then one on a line of its own, then a link that looks
    /// like a confirmation or sign-in.
    public static func find(subject: String, content: Content) -> Finding? {
        let body = content.text.isEmpty ? content.html.withoutTags : content.text
        let text = (subject + "\n" + body).replacingOccurrences(of: #"https?://\S+"#, with: " ", options: .regularExpression)

        var codes = text.matches(#"(?i:\b(?:code|otp|passcode|pin)\b)[^0-9]{0,60}?\b([0-9]{3}[ -][0-9]{3}|[0-9]{4,8})\b"#)
        codes += text.matches(#"(?i:\b(?:code|otp|passcode|pin)(?: is)?:?)\s+\*?((?=[A-Z-]*[0-9])[A-Z0-9-]{4,11})\b"#)
        codes += text.matches(#"\b([0-9]{4,8}) (?i:is your)"#)
        codes += text.matches(#"(?m)^[\s*]*([0-9]{4,8}|[0-9]{3}[ -][0-9]{3}|(?=[A-Z-]*[0-9])[A-Z0-9]{2,6}-?[A-Z0-9]{2,6})[\s*]*$"#)
        // A bare year is almost never a code.
        if let code = codes.lazy.compactMap({ $0[1] }).first(where: { !$0.has("^(19|20)[0-9]{2}$") }) {
            return .code(code)
        }

        let anchors = content.html.matches(#"(?i:<a)\s[^>]*?(?i:href)\s*=\s*["']?(https?://[^"'\s>]+)[^>]*>([\s\S]*?)</(?i:a)>"#)
            .map { (url: $0[1]!.replacingOccurrences(of: "&amp;", with: "&"), label: $0[2]!.withoutTags) }
        let bare = content.text.matches(#"https?://[^\s<>"')\]]+"#).map { (url: $0[0]!, label: "") }
        let links = (anchors + bare).filter { !($0.url + $0.label).has("(?i)unsubscribe|preferences") }
        let wanted = "(?i)verif|confirm|activat|validat|magic|sign.?in|log.?in|reset|accept|invit|token"
        let link = links.first { $0.label.has(wanted) } ?? links.first { $0.url.has(wanted) }
        return link.flatMap { URL(string: $0.url) }.map(Finding.link)
    }
}

extension String {
    var withoutTags: String {
        replacingOccurrences(of: #"(?is)<(style|script)\b.*?</\1>"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"(?i)<(br|/p|/div|/td|/tr|/h[1-6])\b[^>]*>"#, with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
    }
}
