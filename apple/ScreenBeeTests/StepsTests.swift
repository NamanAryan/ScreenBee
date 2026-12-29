import Foundation
import Testing
@testable import ScreenBee

struct StepsTests {
    @Test func decodesOldOrOddConfigs() throws {
        let empty = try JSONDecoder().decode(StepsConfig.self, from: Data("{}".utf8))
        #expect(empty.goal == 10_000 && empty.sample == nil)
        let tiny = try JSONDecoder().decode(StepsConfig.self, from: Data(#"{"goal":5}"#.utf8))
        #expect(tiny.goal == 1_000)
    }

    @Test func shortNumbers() {
        #expect(StepsView.short(10_000) == "10k")
        #expect(StepsView.short(12_400) == "12.4k")
    }

    @Test func refreshesAtMidnight() {
        let now = Date.now
        let dates = StepsPlugin.refreshDates(StepsConfig(), setupID: UUID(), now: now)
        #expect(dates.count == 2)
        #expect(dates[1] == Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)))
    }
}
