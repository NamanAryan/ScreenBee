import XCTest
@testable import ScreenBee

final class ClockTests: XCTestCase {
    private let india = TimeZone(identifier: "Asia/Kolkata")!
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    private let newYork = TimeZone(identifier: "America/New_York")!

    private func at(_ h: Int, _ m: Int, _ zone: TimeZone? = nil, month: Int = 12, day: Int = 17) -> ClockTime {
        let z = zone ?? india
        let d = ClockTime.calendar(z).date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m))!
        return ClockTime(d, zone: z)
    }

    func testWords() {
        XCTAssertEqual(at(10, 0).sentence, "ten o'clock")
        XCTAssertEqual(at(10, 2).sentence, "ten o'clock")
        XCTAssertEqual(at(10, 3).sentence, "five past ten")
        XCTAssertEqual(at(22, 15).sentence, "quarter past ten")
        XCTAssertEqual(at(10, 30).sentence, "half past ten")
        XCTAssertEqual(at(10, 33).sentence, "twenty-five to eleven")
        XCTAssertEqual(at(15, 45).sentence, "quarter to four")
        XCTAssertEqual(at(12, 55).sentence, "five to one")
        XCTAssertEqual(at(23, 58).sentence, "twelve o'clock")
        XCTAssertEqual(at(0, 20).sentence, "twenty past twelve")
    }

    func testTimeText() {
        XCTAssertEqual(at(0, 5).text(false), "12:05 AM")
        XCTAssertEqual(at(12, 5).text(false), "12:05 PM")
        XCTAssertEqual(at(0, 5).text(true), "00:05")
        XCTAssertEqual(at(21, 41).text(false), "9:41 PM")
    }

    func testHandsPointTheRightWayAndNeverGoBack() {
        let t = at(9, 30)
        XCTAssertEqual(t.minuteAngle.truncatingRemainder(dividingBy: 360), 180, accuracy: 0.001)
        XCTAssertEqual(t.hourAngle.truncatingRemainder(dividingBy: 360), 285, accuracy: 0.001)
        XCTAssertEqual(at(12, 0).minuteAngle - at(11, 59).minuteAngle, 6, accuracy: 0.001)
    }

    func testDifference() {
        let noon = at(12, 0)
        XCTAssertEqual(ClockTime(noon.date, zone: tokyo).difference(from: india), "+3:30h")
        XCTAssertEqual(ClockTime(noon.date, zone: newYork).difference(from: india), "−10:30h")
        XCTAssertEqual(noon.difference(from: india), "Same time")
        XCTAssertEqual(ClockTime(at(23, 0).date, zone: tokyo).difference(from: india), "+3:30h, tomorrow")
        XCTAssertEqual(ClockTime(at(6, 0).date, zone: newYork).difference(from: india), "−10:30h, yesterday")
    }

    func testDayProgressOnClockChangeDay() {
        XCTAssertEqual(at(12, 0).dayProgress, 0.5, accuracy: 0.001)
        // 8 Mar 2026 has 23 hours in New York, so noon is 11 hours in.
        XCTAssertEqual(at(12, 0, newYork, month: 3, day: 8).dayProgress, 11.0 / 23, accuracy: 0.001)
    }

    func testTimelineIsOnTheMinuteAndOutlastsTheReload() {
        let now = at(10, 0).date.addingTimeInterval(37)
        let dates = ClockPlugin.refreshDates(ClockConfig(), setupID: UUID(), now: now)
        XCTAssertEqual(dates[0], now)
        XCTAssertEqual(dates[1], at(10, 1).date)
        XCTAssertEqual(dates.last, at(13, 0).date)
        XCTAssertGreaterThan(dates.last!, ClockPlugin.reloadDate(ClockConfig(), now: now)!.addingTimeInterval(1800))
    }

    func testNextEventSkipsStartedAllDayAndFarOnes() {
        let now = at(10, 0).date
        func e(_ title: String, _ hours: Double, allDay: Bool = false) -> CalEvent {
            let s = now.addingTimeInterval(hours * 3600)
            return CalEvent(id: title, source: .local(UUID()), title: title, start: s, end: s.addingTimeInterval(3600), isAllDay: allDay, color: .red)
        }
        let list = [e("started", -0.5), e("all day", 1, allDay: true), e("next", 2), e("later", 5)]
        XCTAssertEqual(ClockEvents.next(in: list, after: now)?.title, "next")
        XCTAssertNil(ClockEvents.next(in: [e("far", 48)], after: now))
    }

    func testConfigSurvivesMissingAndUnknownFields() throws {
        let old = try JSONDecoder().decode(ClockConfig.self, from: Data(#"{"face":"sundial","showEvent":true}"#.utf8))
        XCTAssertEqual(old.face, ClockConfig().face)
        XCTAssertTrue(old.showEvent)
        var c = ClockConfig()
        c.home = ClockCity(name: "Tokyo", zone: "Asia/Tokyo")
        c.cities = [ClockCity(name: "Mumbai", zone: "Asia/Kolkata")]
        XCTAssertEqual(try JSONDecoder().decode(ClockConfig.self, from: JSONEncoder().encode(c)), c)
    }

    func testEveryCityHasARealTimeZoneAndAUniqueName() {
        XCTAssertTrue(ClockCity.all.allSatisfy { TimeZone(identifier: $0.zone) != nil })
        XCTAssertEqual(Set(ClockCity.all.map(\.name)).count, ClockCity.all.count)
        XCTAssertTrue(ClockCity.all.contains { $0.name == "Mumbai" })
        XCTAssertTrue(ClockCity.all.contains { $0.name == "London" })
    }
}
