import Foundation
import Testing
@testable import PitheadCore

private func find(_ subject: String, text: String = "", html: String = "") -> String? {
    Finding.find(subject: subject, content: Content(text: text, html: html))?.value
}

@Test func findsCodes() {
    #expect(find("Your code", text: "Use code 70518 to sign in.") == "70518")
    #expect(find("Hello", text: "Hi\n\n482913\n\nBye") == "482913")
    #expect(find("Hello", text: "Your passcode is: AB3-9XK2") == "AB3-9XK2")
    #expect(find("123 456 is it", text: "Your OTP: 123 456") == "123 456")
    #expect(find("Sign in", html: "<style>a{width:9999}</style><p>Your code</p><h1>551204</h1>") == "551204")
}

@Test func ignoresThingsThatAreNotCodes() {
    #expect(find("Thanks", text: "Order 1042 was placed on 2026-12-20.") == nil)
    #expect(find("Zip code changes in 2026", text: "Nothing to do.") == nil)
    #expect(find("News", text: "Read https://example.com/issue/5 or https://example.com/unsubscribe?token=1") == nil)
}

@Test func findsLinks() {
    let html = #"<a href="https://e.com/unsubscribe?token=1">Stop</a><a class=b href="https://e.com/x?a=1&amp;b=2"><b>Confirm</b> email</a>"#
    #expect(find("Welcome", html: html) == "https://e.com/x?a=1&b=2")
    #expect(find("Welcome", text: "Go to https://e.com/verify/abc now") == "https://e.com/verify/abc")
    #expect(find("Welcome", html: #"<a href="javascript:confirm(1)">Confirm</a>"#) == nil)
}

@Test func readsMultipartMail() {
    let source = """
    Subject: x\r
    Content-Type: multipart/mixed;\r
     boundary="outer one"\r
    \r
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
    #expect(Content(source: Data(source.utf8)) == Content(text: "Café code 1234", html: "<b>hi</b>"))
}

@Test func readsOtherCharsets() {
    let source = Data("Content-Type: text/plain; charset=iso-8859-1\n\nCaf".utf8) + [0xE9]
    #expect(Content(source: source).text == "Café")
}

@Test func survivesBrokenMail() {
    #expect(Content(source: Data()) == Content())
    #expect(Content(source: Data("Content-Type: multipart/mixed\n\n--x\n".utf8)) == Content())
    #expect(Content(source: Data("Content-Transfer-Encoding: quoted-printable\n\n=E=".utf8)).text == "=E=")
}

@Test func readsServerAddresses() throws {
    #expect(try Mailpit.url(" localhost:8025/ ").absoluteString == "http://localhost:8025")
    #expect(try Mailpit.url("https://e.com/mail/").absoluteString == "https://e.com/mail")
    #expect(throws: MailpitError.badAddress) { try Mailpit.url("ftp://e.com") }
    #expect(throws: MailpitError.badAddress) { try Mailpit.url("") }
    let mailpit = try Mailpit(address: "https://e.com/mail", username: "a", password: "b")
    #expect(mailpit.request("api/v1/messages").url?.absoluteString == "https://e.com/mail/api/v1/messages")
    #expect(mailpit.request("x").value(forHTTPHeaderField: "Authorization") == "Basic YTpi")
    #expect(mailpit.events().originalRequest?.url?.absoluteString == "wss://e.com/mail/api/events")
}

@Test func decodesMessages() throws {
    let json = #"""
    {"total":1,"unread":1,"messages":[{"ID":"a","Read":false,"From":{"Name":"","Address":"x@e.com"},
    "To":[{"Name":"","Address":"ops@e.com"}],"Subject":"a\u202eb\u0007","Created":"2026-12-25T21:16:53.446-05:00","Tags":[],"Size":3}]}
    """#
    let message = try #require(try JSONDecoder().decode(Listing.self, from: Data(json.utf8)).messages.first)
    #expect(message.sender == "x@e.com")
    #expect(message.inbox == "ops")
    #expect(message.title == "ab")
    #expect(abs(message.created.timeIntervalSince1970 - 1_798_251_413.446) < 0.001)
    #expect(Message.date("2026-12-25T21:16:53Z") != nil)
}
