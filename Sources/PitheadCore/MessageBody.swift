import Foundation

/// The readable text of a message: its first plain-text part and its first HTML part.
public struct MessageBody: Equatable, Sendable {
    public private(set) var text = ""
    public private(set) var html = ""

    public init(text: String = "", html: String = "") {
        self.text = text
        self.html = html
    }

    /// Reads the parts of a message's MIME source. Whatever can't be read is left empty.
    public init(source: Data) {
        // Latin-1 maps every byte to one character, so the parts can be cut out before decoding them.
        let source = String(data: source, encoding: .isoLatin1) ?? ""
        read(source.replacingOccurrences(of: "\r\n", with: "\n"), depth: 0)
    }

    private mutating func read(_ source: String, depth: Int) {
        // Real mail nests a few levels. A message made to nest thousands must not exhaust the stack.
        guard depth < 10 else { return }
        let part = MIMEPart(source)

        if part.contentType.hasPrefix("multipart/") {
            for child in part.children { read(child, depth: depth + 1) }
        } else if part.isAttachment {
            return
        } else if part.contentType.hasPrefix("text/html"), html.isEmpty {
            html = part.decodedText
        } else if part.contentType.hasPrefix("text/plain"), text.isEmpty {
            text = part.decodedText
        }
    }
}

/// One part of a MIME message: headers, a blank line and content.
private struct MIMEPart {
    private var headers: [String: String] = [:]
    private var content = ""

    init(_ source: String) {
        var head = source
        if source.hasPrefix("\n") {
            head = ""
            content = String(source.dropFirst())
        } else if let blankLine = source.firstRange(of: "\n\n") {
            head = String(source[..<blankLine.lowerBound])
            content = String(source[blankLine.upperBound...])
        }
        // A line that starts with a space continues the header before it.
        for line in head.replacing(/\n[ \t]+/, with: " ").split(separator: "\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let value = line[line.index(after: colon)...]
            headers[line[..<colon].lowercased()] = value.trimmingCharacters(in: .whitespaces)
        }
    }

    var contentType: String { headers["content-type"]?.lowercased() ?? "text/plain" }

    var isAttachment: Bool { headers["content-disposition"]?.lowercased().hasPrefix("attachment") ?? false }

    /// The source of each part between this one's boundaries.
    var children: [String] {
        guard let boundary = parameter("boundary") else { return [] }
        var children: [String] = []
        var lines: [Substring]?
        for line in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let marker = line.trimmingCharacters(in: .whitespaces)
            guard marker == "--\(boundary)" || marker == "--\(boundary)--" else {
                lines?.append(line)
                continue
            }
            if let lines { children.append(lines.joined(separator: "\n")) }
            lines = marker == "--\(boundary)" ? [] : nil
        }
        if let lines { children.append(lines.joined(separator: "\n")) }
        return children
    }

    var decodedText: String {
        let data =
            switch headers["content-transfer-encoding"]?.lowercased() {
            case "base64": Data(base64Encoded: content, options: .ignoreUnknownCharacters) ?? Data()
            case "quoted-printable": Self.decodeQuotedPrintable(content)
            default: content.data(using: .isoLatin1) ?? Data()
            }
        let text =
            encoding.flatMap { String(data: data, encoding: $0) } ?? String(decoding: data, as: UTF8.self)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var encoding: String.Encoding? {
        guard let charset = parameter("charset") else { return .utf8 }
        let encoding = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
        guard encoding != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(encoding))
    }

    /// A parameter of the content type, such as `utf-8` for `charset` in `text/plain; charset=utf-8`.
    private func parameter(_ name: String) -> String? {
        let pattern = #"(?i)[;\s]"# + name + #"\s*=\s*(?:"([^"]+)"|([^;\s]+))"#
        guard let match = headers["content-type"]?.captures(of: pattern).first else { return nil }
        return match[1] ?? match[2]
    }

    private static func decodeQuotedPrintable(_ content: String) -> Data {
        // An equals sign at the end of a line joins it to the next.
        let bytes = Array(content.replacing(/=[ \t]*\n/, with: "").data(using: .isoLatin1) ?? Data())
        var decoded = Data(capacity: bytes.count)
        var index = 0
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "="), index + 2 < bytes.count,
                let byte = UInt8(String(decoding: bytes[index + 1...index + 2], as: UTF8.self), radix: 16)
            {
                decoded.append(byte)
                index += 3
            } else {
                decoded.append(bytes[index])
                index += 1
            }
        }
        return decoded
    }
}
