import Foundation
import Testing

@testable import Pithead

@Suite struct DateTests {
    @Test func describesAge() throws {
        let calendar = Calendar.current
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 25, hour: 1)))
        func description(daysAgo days: Int) throws -> String {
            try #require(calendar.date(byAdding: .day, value: -days, to: now))
                .shortDescription(now: now, calendar: calendar)
        }
        #expect(try description(daysAgo: 0) == now.formatted(date: .omitted, time: .shortened))
        #expect(try description(daysAgo: 1) == "Yesterday")
        #expect(now.addingTimeInterval(-7200).shortDescription(now: now, calendar: calendar) == "Yesterday")

        let sixDaysAgo = now.addingTimeInterval(-6 * 86_400)
        #expect(try description(daysAgo: 6) == sixDaysAgo.formatted(.dateTime.weekday()))
        let weekAgo = now.addingTimeInterval(-7 * 86_400)
        #expect(try description(daysAgo: 7) == weekAgo.formatted(.dateTime.month().day()))
    }
}
