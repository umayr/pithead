import Foundation
import Testing

@testable import PitheadCore

@Suite struct MessageTests {
    @Test func decodesListing() throws {
        let json = #"""
            {"total": 9, "unread": 2, "messages": [{
              "ID": "a", "Read": false, "From": {"Name": "", "Address": "x@example.com"},
              "To": [{"Name": "", "Address": "ops@example.com"}], "Cc": null, "Subject": "Hi",
              "Created": "2026-12-25T21:16:53.446-05:00", "Tags": [], "Size": 3
            }, {
              "ID": "b", "Read": true, "From": null, "To": null, "Subject": "",
              "Created": "2026-12-25T21:16:53Z", "Tags": ["shop", "x"]
            }]}
            """#
        let listing = try Mailpit.decoder.decode(Listing.self, from: Data(json.utf8))
        #expect(listing.total == 9)
        #expect(listing.unread == 2)
        #expect(listing.messages.map(\.sender) == ["x@example.com", "Unknown sender"])
        #expect(listing.messages.map(\.inbox) == ["ops", "shop"])
        #expect(listing.messages.map(\.title) == ["Hi", "(no subject)"])
        #expect(listing.messages.map(\.isRead) == [false, true])
    }

    @Test(arguments: [
        ("2026-12-25T21:16:53Z", 1_798_233_413),
        ("2026-12-25T21:16:53.5Z", 1_798_233_413.5),
        ("2026-12-25T21:16:53.123456789-05:00", 1_798_251_413.123456789),
    ])
    func readsDate(text: String, seconds: TimeInterval) throws {
        let date = try #require(Mailpit.date(from: text))
        #expect(abs(date.timeIntervalSince1970 - seconds) < 0.00001)
    }

    @Test(arguments: ["", "yesterday", "2026-12-25"])
    func rejectsOtherDates(text: String) {
        #expect(Mailpit.date(from: text) == nil)
    }

    @Test func removesDisguisesFromText() {
        #expect("a\u{202E}b\u{7}\u{2066}c\n ".printable == "abc")
        #expect("Zoë 👩‍💻 שלום".printable == "Zoë 👩‍💻 שלום")
    }
}
