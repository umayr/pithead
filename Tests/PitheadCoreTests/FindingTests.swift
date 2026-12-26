import Foundation
import Testing

@testable import PitheadCore

@Suite struct FindingTests {
    @Test(arguments: [
        ("Use code 70518 to sign in.", "70518"),
        ("Hi\n\n482913\n\nBye", "482913"),
        ("Hi\n\n** 482913 **\n\nBye", "482913"),
        ("Your passcode is: AB3-9XK2", "AB3-9XK2"),
        ("Your OTP: 123 456", "123 456"),
        ("834201 is your login number", "834201"),
        ("In 2026 your code is 4821", "4821"),
    ])
    func findsCode(text: String, code: String) {
        #expect(Finding(subject: "Hello", body: MessageBody(text: text)) == .code(code))
    }

    @Test func findsCodeInSubject() {
        #expect(Finding(subject: "Your code: 551204", body: MessageBody()) == .code("551204"))
    }

    @Test func findsCodeInHTML() {
        let html = "<style>a{width:9999}</style><p>Your code</p><h1>551204</h1>"
        #expect(Finding(subject: "Sign in", body: MessageBody(html: html)) == .code("551204"))
    }

    @Test(arguments: [
        "Order 1042 was placed on 2026-12-20.",
        "The zip code changes in 2026.",
        "2026",
        "Read https://example.com/issue/5",
        "Stop: https://example.com/unsubscribe?token=1",
    ])
    func ignoresOtherText(text: String) {
        #expect(Finding(subject: "News", body: MessageBody(text: text)) == nil)
    }

    @Test func prefersLinkWithWantedLabel() throws {
        let html = """
            <a href="https://example.com/unsubscribe?token=1">Stop</a>
            <a href="https://example.com/login">Home</a>
            <a class=b href="https://example.com/x?a=1&amp;b=2"><b>Confirm</b> email</a>
            """
        let url = try #require(URL(string: "https://example.com/x?a=1&b=2"))
        #expect(Finding(subject: "Welcome", body: MessageBody(html: html)) == .link(url))
    }

    @Test func findsLinkInPlainText() throws {
        let url = try #require(URL(string: "https://example.com/verify/abc"))
        let body = MessageBody(text: "Go to <https://example.com/verify/abc> now")
        #expect(Finding(subject: "Welcome", body: body) == .link(url))
    }

    @Test(arguments: ["javascript:confirm(1)", "file:///etc/passwd", "ftp://example.com/confirm"])
    func ignoresLinksThatAreNotWebPages(url: String) {
        let body = MessageBody(html: #"<a href="\#(url)">Confirm</a>"#)
        #expect(Finding(subject: "Welcome", body: body) == nil)
    }

    /// Anyone can send a message made to keep Pithead busy.
    @Test(
        .timeLimit(.minutes(1)),
        arguments: [
            "<", "<a href=", "<a href='https://example.com/", "<a href=http://a>", "<a href=http://a ",
            "<style>",
            "href=http://a", "<a " + String(repeating: "href=http://a ", count: 140), "code ", "code: A-",
            "CODE-", "A", "7", "\n", " ", "* ", "\n* ", "https://",
            "&nbsp;",
        ])
    func staysFastOnHostileText(piece: String) {
        let text = String(repeating: piece, count: 300_000 / piece.count)
        let duration = ContinuousClock().measure {
            _ = Finding(subject: "Hello", body: MessageBody(text: text))
            _ = Finding(subject: "Hello", body: MessageBody(html: "<a " + text))
            _ = Finding(subject: "Hello", body: MessageBody(html: text))
        }
        #expect(duration < .seconds(10))
    }
}

@Suite struct HTMLTextTests {
    @Test(arguments: [
        ("a<b>b</b>c", "a b c"), ("a<br>b<BR/>c</p>d", "a\nb\nc\nd"), ("1 &nbsp;2", "1  2"),
        ("a<style>x</style>b<Script src=x>if (a<b) {}</SCRIPT>c", "a b c"),
        ("a<style>b", "a"), ("a<b", "a"), ("a > b", "a > b"), ("", ""),
    ])
    func removesTags(html: String, text: String) {
        #expect(html.withoutTags == text)
    }
}
