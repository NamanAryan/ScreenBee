import SwiftUI
import XCTest
@testable import ScreenBee

final class CalendarLayoutTests: XCTestCase {
    /// Gregorian, UTC, Sunday first: results don't depend on the machine running the tests.
    private func calendar(firstWeekday: Int = 1) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = firstWeekday
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, cal: Calendar) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false) -> CalEvent {
        CalEvent(id: "\(title)|\(start.timeIntervalSince1970)", source: .local(UUID()), title: title,
                 start: start, end: end, isAllDay: allDay, color: .orange)
    }

    private let metrics = CalendarGridLayout.Metrics(dateHeader: 16, chipHeight: 12, chipGap: 2, inset: 3, bottom: 2)

    // MARK: Date boundaries

    func testOneDayFixtureEndsInsideItsDay() {
        let cal = calendar()
        let match = event("⚽ Football", date(2026, 12, 2, 20, cal: cal), date(2026, 12, 2, 22, cal: cal))
        let week = CalendarGridLayout.layoutWeek(start: date(2026, 11, 29, cal: cal), events: [match], lanes: 3, cal: cal)
        XCTAssertEqual(week.visible.count, 1)
        XCTAssertEqual(week.visible[0].startCol, 3)  // Wed Dec 2
        XCTAssertEqual(week.visible[0].endCol, 3)
    }

    func testEventEndingAtMidnightStaysOnItsDay() {
        let cal = calendar()
        let late = event("Late", date(2026, 12, 2, 22, cal: cal), date(2026, 12, 3, cal: cal))
        XCTAssertEqual(late.days(cal).last, date(2026, 12, 2, cal: cal))
    }

    func testAllDayEndIsExclusive() {
        let cal = calendar()
        // ScreenBee stores the midnight after the last day; EventKit gives 23:59:59 of it. Both cover Dec 2–3.
        let local = event("Trip", date(2026, 12, 2, cal: cal), date(2026, 12, 4, cal: cal), allDay: true)
        let phone = event("Trip", date(2026, 12, 2, cal: cal), date(2026, 12, 3, 23, 59, cal: cal).addingTimeInterval(59), allDay: true)
        for e in [local, phone] {
            let week = CalendarGridLayout.layoutWeek(start: date(2026, 11, 29, cal: cal), events: [e], lanes: 3, cal: cal)
            XCTAssertEqual(week.visible.first?.startCol, 3)
            XCTAssertEqual(week.visible.first?.endCol, 4)
        }
        let oneDay = event("Day", date(2026, 12, 2, cal: cal), date(2026, 12, 3, cal: cal), allDay: true)
        XCTAssertEqual(oneDay.days(cal).first, oneDay.days(cal).last)
    }

    func testWeekendSpanContinuesOnNextRowWhenSundayStartsTheWeek() {
        let cal = calendar(firstWeekday: 1)
        let trip = event("Weekend", date(2026, 12, 5, cal: cal), date(2026, 12, 7, cal: cal), allDay: true)  // Sat–Sun
        let layout = CalendarGridLayout(size: CGSize(width: 350, height: 400), weekStarts: CalendarGridLayout.monthWeeks(date(2026, 12, 1, cal: cal), cal: cal),
                                        events: [trip], metrics: metrics, calendar: cal)
        let pieces = layout.placements.filter { $0.event == trip }
        XCTAssertEqual(pieces.count, 2)
        XCTAssertEqual(pieces[0].week, 0)
        XCTAssertEqual(pieces[0].startCol, 6)
        XCTAssertTrue(pieces[0].continuesAfter)
        XCTAssertEqual(pieces[1].week, 1)
        XCTAssertEqual(pieces[1].startCol, 0)
        XCTAssertEqual(pieces[1].endCol, 0)
        XCTAssertTrue(pieces[1].continuesBefore)
    }

    func testWeekendSpanStaysInOneRowWhenMondayStartsTheWeek() {
        let cal = calendar(firstWeekday: 2)
        let trip = event("Weekend", date(2026, 12, 5, cal: cal), date(2026, 12, 7, cal: cal), allDay: true)
        let week = CalendarGridLayout.layoutWeek(start: date(2026, 11, 30, cal: cal), events: [trip], lanes: 3, cal: cal)
        XCTAssertEqual(week.visible.first?.startCol, 5)
        XCTAssertEqual(week.visible.first?.endCol, 6)
        XCTAssertEqual(week.visible.first?.after, false)
    }

    // MARK: Overflow

    func testThreeEventsInTwoRowsShowOneAndTwoMore() {
        let cal = calendar()
        let day = date(2026, 12, 24, cal: cal)
        let events = (0..<3).map { event("E\($0)", day.addingTimeInterval(Double(9 + $0) * 3600), day.addingTimeInterval(Double(10 + $0) * 3600)) }
        let week = CalendarGridLayout.layoutWeek(start: date(2026, 12, 20, cal: cal), events: events, lanes: 2, cal: cal)
        XCTAssertEqual(week.visible.count, 1)
        XCTAssertEqual(week.hidden[4], 2)
    }

    func testEventsThatFitShowWithoutMore() {
        let cal = calendar()
        let day = date(2026, 12, 24, cal: cal)
        let events = (0..<2).map { event("E\($0)", day.addingTimeInterval(Double(9 + $0) * 3600), day.addingTimeInterval(Double(10 + $0) * 3600)) }
        let week = CalendarGridLayout.layoutWeek(start: date(2026, 12, 20, cal: cal), events: events, lanes: 2, cal: cal)
        XCTAssertEqual(week.visible.count, 2)
        XCTAssertTrue(week.hidden.isEmpty)
    }

    func testSpanHiddenOnABusyDayIsCountedOnEveryDayItCovers() {
        let cal = calendar()
        let span = event("Span", date(2026, 12, 21, cal: cal), date(2026, 12, 24, cal: cal), allDay: true)  // Mon–Wed
        let busy = date(2026, 12, 22, cal: cal)
        let singles = (0..<2).map { event("B\($0)", busy.addingTimeInterval(Double(9 + $0) * 3600), busy.addingTimeInterval(Double(10 + $0) * 3600)) }
        let week = CalendarGridLayout.layoutWeek(start: date(2026, 12, 20, cal: cal), events: [span] + singles, lanes: 2, cal: cal)
        // Tue has 3 events in 2 rows: 1 shown + "+2 more". Every visible event fits its rows.
        let shownTue = week.visible.filter { (($0.startCol)...($0.endCol)).contains(2) }
        XCTAssertEqual(shownTue.count + (week.hidden[2] ?? 0), 3)
        XCTAssertTrue(week.visible.allSatisfy { $0.lane < 2 })
        for item in week.visible {
            for c in item.startCol...item.endCol where (week.hidden[c] ?? 0) > 0 {
                XCTAssertLessThan(item.lane, 1, "the last row of a day with \"+N more\" stays free")
            }
        }
    }

    func testBusyDayKeepsItsDateAndAgendaListsEverything() {
        let cal = calendar()
        let day = date(2026, 12, 24, cal: cal)
        let events = (0..<6).map { event("E\($0)", day.addingTimeInterval(Double(8 + $0) * 3600), day.addingTimeInterval(Double(9 + $0) * 3600)) }
        let layout = CalendarGridLayout(size: CGSize(width: 300, height: 250), weekStarts: CalendarGridLayout.monthWeeks(day, cal: cal),
                                        events: events, metrics: metrics, calendar: cal)
        let week = layout.days.firstIndex { $0.contains(day) }!
        let col = layout.days[week].firstIndex(of: day)!
        let dateRect = layout.dateRect(week: week, col: col)
        let cell = layout.cellRect(week: week, col: col)
        XCTAssertEqual(dateRect.minY, cell.minY)
        XCTAssertGreaterThan(dateRect.height, 0)
        for p in layout.placements { XCTAssertGreaterThanOrEqual(p.rect.minY, layout.dateRect(week: p.week, col: p.startCol).maxY) }
        let more = layout.more.first { $0.day == day }
        XCTAssertNotNil(more)
        XCTAssertEqual(layout.placements.count + (more?.count ?? 0), 6)
        XCTAssertGreaterThanOrEqual(more!.rect.minY, dateRect.maxY)
        XCTAssertLessThanOrEqual(more!.rect.maxY, cell.maxY)
        XCTAssertEqual(CalendarGridLayout.events(on: day, in: events, cal: cal).count, 6)
    }

    // MARK: Geometry

    func testSingleDayEventsStayInsideTheirColumn() {
        let cal = calendar()
        let day = date(2026, 12, 2, cal: cal)
        let e = event("A very long football fixture title", day.addingTimeInterval(3600 * 20), day.addingTimeInterval(3600 * 22))
        let layout = CalendarGridLayout(size: CGSize(width: 314, height: 280), weekStarts: CalendarGridLayout.monthWeeks(day, cal: cal),
                                        events: [e], metrics: metrics, calendar: cal)
        let p = layout.placements[0]
        let cell = layout.cellRect(week: p.week, col: p.startCol)
        XCTAssertEqual(p.rect.minX, cell.minX + 3, accuracy: 0.001)
        XCTAssertEqual(p.rect.maxX, cell.maxX - 3, accuracy: 0.001)
        XCTAssertLessThanOrEqual(p.rect.maxY, cell.maxY)
    }

    func testLanesAndRectsFollowSize() {
        let cal = calendar()
        let weeks = CalendarGridLayout.monthWeeks(date(2026, 12, 1, cal: cal), cal: cal)
        let small = CalendarGridLayout(size: CGSize(width: 300, height: 5 * 40), weekStarts: weeks, events: [], metrics: metrics, calendar: cal)
        let big = CalendarGridLayout(size: CGSize(width: 300, height: 5 * 80), weekStarts: weeks, events: [], metrics: metrics, calendar: cal)
        XCTAssertEqual(small.lanes, 1)  // (40 - 16 - 2 + 2) / 14
        XCTAssertEqual(big.lanes, 4)    // (80 - 16 - 2 + 2) / 14
        let r = small.cellRect(week: 2, col: 3)
        XCTAssertEqual(r.minX, 3 * 300.0 / 7, accuracy: 0.001)
        XCTAssertEqual(r.width, 300.0 / 7, accuracy: 0.001)
        XCTAssertEqual(r.minY, 80, accuracy: 0.001)
        XCTAssertEqual(r.height, 40, accuracy: 0.001)
        XCTAssertEqual(small.cell(at: CGPoint(x: 150, y: 90))?.col, 3)
        XCTAssertEqual(small.cell(at: CGPoint(x: 150, y: 90))?.week, 2)
    }

    func testMonthsOfFourFiveAndSixWeeks() {
        let sun = calendar(firstWeekday: 1)
        XCTAssertEqual(CalendarGridLayout.monthWeeks(date(2026, 2, 10, cal: sun), cal: sun).count, 4)  // Feb 2026 starts Sunday
        XCTAssertEqual(CalendarGridLayout.monthWeeks(date(2026, 12, 10, cal: sun), cal: sun).count, 5)
        XCTAssertEqual(CalendarGridLayout.monthWeeks(date(2026, 8, 10, cal: sun), cal: sun).count, 6)  // Aug 2026 starts Saturday
        let mon = calendar(firstWeekday: 2)
        let weeks = CalendarGridLayout.monthWeeks(date(2026, 2, 10, cal: mon), cal: mon)
        XCTAssertEqual(weeks.count, 5)
        XCTAssertEqual(mon.component(.weekday, from: weeks[0]), 2)
        XCTAssertEqual(CalendarGridLayout.weekdaySymbols(mon).first, mon.veryShortStandaloneWeekdaySymbols[1])
    }

    // MARK: Local events

    func testWeeklyRepeatWithSkippedOccurrence() {
        let cal = calendar()
        var gym = LocalEvent()
        gym.start = date(2026, 12, 1, 7, cal: cal)
        gym.end = date(2026, 12, 1, 8, cal: cal)
        gym.repeatRule = .weekly
        gym.exceptions = [date(2026, 12, 15, 7, cal: cal)]
        let starts = gym.occurrenceStarts(from: date(2026, 12, 1, cal: cal), to: date(2027, 1, 1, cal: cal), calendar: cal)
        XCTAssertEqual(starts, [1, 8, 22, 29].map { date(2026, 12, $0, 7, cal: cal) })
        gym.repeatUntil = date(2026, 12, 22, cal: cal)
        XCTAssertEqual(gym.occurrenceStarts(from: date(2026, 12, 1, cal: cal), to: date(2027, 1, 1, cal: cal), calendar: cal).count, 3)
    }

    func testLocalEventsPersistAcrossStoreInstances() throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "sb-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appending(path: "events.json")
        var e = LocalEvent()
        e.title = "Dentist"
        e.alerts = [30]
        try LocalEventStore(url: url).upsert(e)
        // A fresh store, as after relaunching the app, needs no calendar access.
        let reloaded = LocalEventStore(url: url).load()
        XCTAssertEqual(reloaded.map(\.id), [e.id])
        XCTAssertEqual(reloaded.first?.title, "Dentist")
        XCTAssertEqual(reloaded.first?.alerts, [30])
        try LocalEventStore(url: url).delete(e.id)
        XCTAssertTrue(LocalEventStore(url: url).load().isEmpty)
    }

    func testUnreadableEventIsSkippedNotEverything() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "sb-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let good = UUID()
        let json = #"{"version":1,"events":[{"id":"\#(good.uuidString)","title":"Ok","start":0},{"title":"no id"}]}"#
        try Data(json.utf8).write(to: url)
        XCTAssertEqual(LocalEventStore(url: url).load().map(\.id), [good])
    }

    func testOlderCalendarSetupsKeepTheirCalendars() throws {
        let old = #"{"calendarIDs":["work","football"],"showAllDay":false}"#
        let c = try JSONDecoder().decode(CalendarConfig.self, from: Data(old.utf8))
        XCTAssertEqual(c.calendarIDs, ["work", "football"])
        XCTAssertFalse(c.showAllDay)
        XCTAssertTrue(c.showLocal)
        XCTAssertEqual(c.grid, CalendarGridStyle())
        var g = CalendarGridStyle()
        g.setOpacity(0)
        g.lines = .none
        let round = try JSONDecoder().decode(CalendarGridStyle.self, from: JSONEncoder().encode(g))
        XCTAssertEqual(round, g)
    }

    @MainActor func testNewEventDraftUsesSelectedDay() {
        let cal = Calendar.current
        let dec17 = cal.date(from: DateComponents(year: 2026, month: 12, day: 17))!
        let draft = EventDraft(day: dec17, destination: .local, now: cal.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 10))!)
        XCTAssertTrue(cal.isDate(draft.start, inSameDayAs: dec17))
        XCTAssertEqual(cal.component(.hour, from: draft.start), 9)
        var stored = LocalEvent()
        var allDay = draft
        allDay.isAllDay = true
        allDay.apply(to: &stored)
        XCTAssertEqual(stored.end, cal.date(byAdding: .day, value: 1, to: dec17))  // exclusive end
    }

    func testCalendarLinkRoundTrip() {
        let id = UUID()
        let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 24))!
        let url = DeepLink.calendar(id, day: day, event: "local:x|1", agenda: true)
        let c = URLComponents(url: url, resolvingAgainstBaseURL: false)!
        XCTAssertEqual(c.host, "calendar")
        XCTAssertEqual(c.path, "/" + id.uuidString)
        XCTAssertEqual(c.queryItems?.first { $0.name == "day" }?.value, "2026-12-24")
        XCTAssertEqual(c.queryItems?.first { $0.name == "event" }?.value, "local:x|1")
        XCTAssertEqual(DayKey.date("2026-12-24"), day)
    }
}
