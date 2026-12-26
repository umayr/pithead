import Foundation
import Testing

@testable import PitheadCore

@Suite struct MessageBodyTests {
    @Test func readsNestedParts() {
        let source = """
            Subject: x\r
            Content-Type: multipart/mixed;\r
             boundary="outer one"\r
            \r
            Ignored preamble\r
            --outer one\r
            Content-Type: multipart/alternative; boundary=inner\r
            \r
            --inner\r
            Content-Type: text/plain; charset=utf-8\r
            Content-Transfer-Encoding: quoted-printable\r
            \r
            Caf=C3=A9 code=\r
             1234\r
            --inner\r
            Content-Type: text/html; charset=utf-8\r
            Content-Transfer-Encoding: base64\r
            \r
            PGI+aGk8\r
            L2I+\r
            --inner--\r
            --outer one\r
            Content-Type: text/plain\r
            Content-Disposition: attachment; filename=a.txt\r
            \r
            attached\r
            --outer one--\r
            """
        let body = MessageBody(source: Data(source.utf8))
        #expect(body == MessageBody(text: "Café code 1234", html: "<b>hi</b>"))
    }

    @Test func skipsAttachmentBeforeText() {
        let source = """
            Content-Type: multipart/mixed; boundary=b

            --b
            Content-Type: text/plain
            Content-Disposition: attachment

            attached
            --b
            Content-Type: text/plain

            hello
            --b--
            """
        #expect(MessageBody(source: Data(source.utf8)).text == "hello")
    }

    @Test(
        arguments: [
            ("iso-8859-1", [0x43, 0x61, 0x66, 0xE9]),
            ("\"windows-1252\"", [0x43, 0x61, 0x66, 0xE9]),
            ("utf-8", [0x43, 0x61, 0x66, 0xC3, 0xA9]),
            ("made-up", [0x43, 0x61, 0x66, 0xC3, 0xA9]),
        ] as [(String, [UInt8])])
    func decodesCharset(charset: String, bytes: [UInt8]) {
        let source = Data("Content-Type: text/plain; charset=\(charset)\n\n".utf8) + bytes
        #expect(MessageBody(source: source).text == "Café")
    }

    @Test func readsMessageWithoutHeaders() {
        #expect(MessageBody(source: Data("\nhello".utf8)).text == "hello")
    }

    @Test(arguments: [
        "", "\n", "no colon", "Content-Type: multipart/mixed\n\n--x\n",
        "Content-Type: multipart/mixed; boundary=x\n\n--y\n",
        "Content-Type: text/plain\nContent-Transfer-Encoding: base64\n\n!",
    ])
    func survivesBrokenSource(source: String) {
        #expect(MessageBody(source: Data(source.utf8)) == MessageBody())
    }

    @Test func keepsBrokenQuotedPrintable() {
        let source = "Content-Transfer-Encoding: quoted-printable\n\n=E= =ZZ"
        #expect(MessageBody(source: Data(source.utf8)).text == "=E= =ZZ")
    }

    @Test(
        .timeLimit(.minutes(1)),
        arguments: [
            "\n", "\n ", "=\n", "= ", "a:", "--x\n", "--x\n\n",
            "--x\nContent-Type: multipart/mixed; boundary=x\n\n",
        ])
    func staysFastOnHostileSource(piece: String) {
        let repeated = String(repeating: piece, count: 500_000 / piece.count)
        let duration = ContinuousClock().measure {
            for head in [
                "", "Content-Transfer-Encoding: quoted-printable\n\n",
                "Content-Type: multipart/mixed; boundary=x\n\n",
            ] {
                _ = MessageBody(source: Data((head + repeated).utf8))
            }
        }
        #expect(duration < .seconds(10))
    }

    @Test func stopsAtDeepNesting() {
        let nested = (0..<5_000).map { "Content-Type: multipart/mixed; boundary=b\($0)\n\n--b\($0)\n" }
        #expect(MessageBody(source: Data(nested.joined().utf8)) == MessageBody())
    }
}
