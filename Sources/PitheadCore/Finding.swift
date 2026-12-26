import Foundation

/// What you most likely want from a message: a sign-in code or a confirmation link.
public enum Finding: Equatable, Sendable {
    case code(String)
    case link(URL)

    /// The text to copy.
    public var value: String {
        switch self {
        case .code(let code): code
        case .link(let url): url.absoluteString
        }
    }

    /// Guesses at the code or link in a message.
    ///
    /// A code wins over a link. A link counts only if it looks like a confirmation or sign-in.
    public init?(subject: String, body: MessageBody) {
        if let code = Self.code(subject: subject, body: body) {
            self = .code(code)
        } else if let link = Self.link(in: body) {
            self = .link(link)
        } else {
            return nil
        }
    }

    // Anyone can send mail, so these patterns must stay fast on text made to slow them down. Every repeat
    // is bounded, or can't run past the end of a line or tag. A + after a repeat stops it from trying again
    // with fewer characters.

    /// From the most to the least certain. The first group is the code.
    private static let codePatterns = [
        // "Your code is 123 456"
        #"(?i:\b(?:code|otp|passcode|pin)\b)[^0-9]{0,60}?\b([0-9]{3}[ -][0-9]{3}|[0-9]{4,8})\b"#,
        // "Passcode: AB3-9XK2"
        #"(?i:\b(?:code|otp|passcode|pin)(?: is)?:?)\s+\*?((?=[A-Z-]{0,10}[0-9])[A-Z0-9-]{4,11})\b"#,
        // "123456 is your"
        #"\b([0-9]{4,8}) (?i:is your)"#,
        // A code on a line of its own
        #"(?m)^[\h*]*([0-9]{4,8}|[0-9]{3}[ -][0-9]{3}|(?=[A-Z-]{0,12}[0-9])[A-Z0-9]{2,6}-?[A-Z0-9]{2,6})[\h*]*$"#,
    ]

    private static func code(subject: String, body: MessageBody) -> String? {
        let text = subject + "\n" + (body.text.isEmpty ? body.html.withoutTags : body.text)
        let withoutLinks = text.replacing(/https?:\/\/\S+/, with: " ")
        return codePatterns.lazy
            .flatMap { withoutLinks.captures(of: $0) }
            .compactMap { $0[1] }
            // A bare year is almost never a code.
            .first { $0.wholeMatch(of: /(19|20)\d\d/) == nil }
    }

    /// The groups are the address and the label.
    private static let anchorPattern =
        #"(?i)<a\s[^<>]{0,2000}?href\s{0,9}=\s{0,9}["']?(https?://[^"'\s<>]{1,2000}+)[^<>]{0,2000}+>([\s\S]{0,1000}?)</a>"#

    private static func link(in body: MessageBody) -> URL? {
        let anchors = body.html.captures(of: anchorPattern).compactMap {
            match -> (url: String, label: String)? in
            guard let url = match[1], let label = match[2] else { return nil }
            return (url.replacing("&amp;", with: "&"), label.withoutTags)
        }
        let plain = body.text.captures(of: #"https?://[^\s<>"')\]]+"#).compactMap { match in
            match[0].map { (url: $0, label: "") }
        }
        let links = (anchors + plain).filter { !($0.url + $0.label).matches(#"unsubscribe|preferences"#) }

        let wanted = #"verif|confirm|activat|validat|magic|sign.?in|log.?in|reset|accept|invit|token"#
        let link = links.first { $0.label.matches(wanted) } ?? links.first { $0.url.matches(wanted) }
        return link.flatMap { URL(string: $0.url) }
    }
}
