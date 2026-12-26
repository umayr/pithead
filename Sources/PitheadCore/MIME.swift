import Foundation

/// The readable text of a message: its first plain-text and first HTML part.
public struct Content: Equatable, Sendable {
    public var text = ""
    public var html = ""

    public init(text: String = "", html: String = "") {
        self.text = text
        self.html = html
    }

    public init(source: Data) {
        // Latin-1 maps every byte to one character, so the parts can be cut out before decoding them.
        let raw = (String(data: source, encoding: .isoLatin1) ?? "").replacingOccurrences(of: "\r\n", with: "\n")
        read(raw, depth: 0)
    }

    private mutating func read(_ entity: String, depth: Int) {
        guard depth < 10 else { return }
        var head = "", body = ""
        if entity.hasPrefix("\n") {
            body = String(entity.dropFirst())
        } else if let gap = entity.range(of: "\n\n") {
            head = String(entity[..<gap.lowerBound])
            body = String(entity[gap.upperBound...])
        } else {
            head = entity
        }

        var headers: [String: String] = [:]
        let unfolded = head.replacingOccurrences(of: #"\n[ \t]+"#, with: " ", options: .regularExpression)
        for line in unfolded.split(separator: "\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            headers[line[..<colon].lowercased()] = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        let type = headers["content-type"] ?? "text/plain"
        let kind = type.lowercased()

        if kind.hasPrefix("multipart/") {
            guard let boundary = Self.parameter("boundary", in: type) else { return }
            var part: [Substring]?
            for line in body.split(separator: "\n", omittingEmptySubsequences: false) {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed == "--" + boundary || trimmed == "--" + boundary + "--" {
                    if let part { read(part.joined(separator: "\n"), depth: depth + 1) }
                    part = trimmed.count == boundary.count + 2 ? [] : nil
                } else {
                    part?.append(line)
                }
            }
            if let part { read(part.joined(separator: "\n"), depth: depth + 1) }
            return
        }

        if headers["content-disposition"]?.lowercased().hasPrefix("attachment") == true { return }
        let isHTML = kind.hasPrefix("text/html")
        guard isHTML ? html.isEmpty : kind.hasPrefix("text/plain") && text.isEmpty else { return }

        let bytes: Data
        switch headers["content-transfer-encoding"]?.lowercased() {
        case "base64": bytes = Data(base64Encoded: body, options: .ignoreUnknownCharacters) ?? Data()
        case "quoted-printable": bytes = Self.quotedPrintable(body)
        default: bytes = body.data(using: .isoLatin1) ?? Data()
        }
        let decoded = Self.decode(bytes, charset: Self.parameter("charset", in: type) ?? "utf-8")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if isHTML { html = decoded } else { text = decoded }
    }

    private static func parameter(_ name: String, in header: String) -> String? {
        let match = header.matches(#"(?i)[;\s]"# + name + #"\s*=\s*(?:"([^"]+)"|([^;\s]+))"#).first
        return match.flatMap { $0[1] ?? $0[2] }
    }

    private static func quotedPrintable(_ body: String) -> Data {
        let bytes = Array(body.replacingOccurrences(of: #"=[ \t]*\n"#, with: "", options: .regularExpression)
            .data(using: .isoLatin1) ?? Data())
        var out = Data(capacity: bytes.count)
        var i = 0
        while i < bytes.count {
            if bytes[i] == 0x3D, i + 2 < bytes.count,
               let byte = UInt8(String(decoding: bytes[(i + 1)...(i + 2)], as: UTF8.self), radix: 16) {
                out.append(byte)
                i += 3
            } else {
                out.append(bytes[i])
                i += 1
            }
        }
        return out
    }

    private static func decode(_ data: Data, charset: String) -> String {
        let code = CFStringConvertIANACharSetNameToEncoding(charset as CFString)
        if code != kCFStringEncodingInvalidId,
           let text = String(data: data, encoding: .init(rawValue: CFStringConvertEncodingToNSStringEncoding(code))) {
            return text
        }
        return String(decoding: data, as: UTF8.self)
    }
}

extension String {
    /// Every match, each as its groups (0 is the whole match).
    func matches(_ pattern: String) -> [[String?]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: self, range: NSRange(startIndex..., in: self)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: self).map { String(self[$0]) } }
        }
    }

    func has(_ pattern: String) -> Bool { range(of: pattern, options: .regularExpression) != nil }
}
