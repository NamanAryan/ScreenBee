import XCTest
@testable import ScreenBee

final class RandomQuoteTests: XCTestCase {
    private let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!  // has DST
        return c
    }()

    private func d(_ m: Int, _ day: Int, _ h: Int, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: 2026, month: m, day: day, hour: h, minute: min))!
    }

    func testPeriodsAndNextChange() {
        let t = d(12, 17, 14, 25)
        XCTAssertEqual(QuoteConfig.Every.hour.periodStart(t, cal: cal), d(12, 17, 14))
        XCTAssertEqual(QuoteConfig.Every.hour.nextChange(after: t, cal: cal), d(12, 17, 15))
        XCTAssertEqual(QuoteConfig.Every.halfDay.periodStart(t, cal: cal), d(12, 17, 12))
        XCTAssertEqual(QuoteConfig.Every.halfDay.nextChange(after: t, cal: cal), d(12, 18, 0))
        XCTAssertEqual(QuoteConfig.Every.halfDay.nextChange(after: d(12, 17, 9), cal: cal), d(12, 17, 12))
        XCTAssertEqual(QuoteConfig.Every.day.periodStart(t, cal: cal), d(12, 17, 0))
        XCTAssertEqual(QuoteConfig.Every.day.nextChange(after: t, cal: cal), d(12, 18, 0))
    }

    func testHalfDayOnClockChangeStillFlipsAtNoon() {
        // 29 Mar 2026: clocks go forward in London, so the day is 23 hours long.
        XCTAssertEqual(QuoteConfig.Every.halfDay.nextChange(after: d(3, 29, 6), cal: cal), d(3, 29, 12))
        XCTAssertEqual(QuoteConfig.Every.halfDay.periodStart(d(3, 29, 15), cal: cal), d(3, 29, 12))
    }

    func testOlderQuoteSetupsStayInMyQuotesMode() throws {
        let old = #"{"quotes":[{"text":"Hi","author":""}]}"#
        let c = try JSONDecoder().decode(QuoteConfig.self, from: Data(old.utf8))
        XCTAssertEqual(c.source, .mine)
        XCTAssertEqual(c.every, .day)
        XCTAssertEqual(c.nonEmpty.first?.text, "Hi")
    }
}
