import CoreGraphics
import Foundation

/// The one geometry calculation for a month grid: cells, date headers, event rows,
/// "+N more" rows and tap targets all come from here. Drawing options (opacity, line style)
/// never change it; size, padding and spacing do.
struct CalendarGridLayout: Sendable {
    struct Metrics: Hashable, Sendable {
        /// Fixed area at the top of each cell for the date. Events never cover it.
        var dateHeader: CGFloat
        var chipHeight: CGFloat
        var chipGap: CGFloat
        /// Horizontal inset of an event inside its cell(s), each side.
        var inset: CGFloat = 3
        /// Space kept free at the bottom of each cell.
        var bottom: CGFloat = 2
    }

    struct Placement: Identifiable, Hashable, Sendable {
        let event: CalEvent
        let week: Int
        let startCol: Int
        let endCol: Int
        let lane: Int
        let rect: CGRect
        /// The event started in an earlier week / goes on into the next one.
        let continuesBefore: Bool
        let continuesAfter: Bool
        var id: String { "\(event.id)#\(week)" }
        var spansDays: Bool { endCol > startCol || continuesBefore || continuesAfter }
    }

    struct More: Identifiable, Hashable, Sendable {
        let week: Int
        let col: Int
        let day: Date
        let count: Int
        let rect: CGRect
        var id: String { "\(week)-\(col)" }
    }

    let size: CGSize
    let metrics: Metrics
    /// `days[week][col]`, start of day each.
    let days: [[Date]]
    let colWidth: CGFloat
    let rowHeight: CGFloat
    /// Event rows that fit under each date.
    let lanes: Int
    let placements: [Placement]
    let more: [More]

    var weeks: Int { days.count }

    init(size: CGSize, weekStarts: [Date], events: [CalEvent], metrics: Metrics, calendar cal: Calendar = .current) {
        self.size = size
        self.metrics = metrics
        days = weekStarts.map { start in (0..<7).map { cal.date(byAdding: .day, value: $0, to: start) ?? start } }
        colWidth = size.width / 7
        rowHeight = weekStarts.isEmpty ? 0 : size.height / CGFloat(weekStarts.count)
        let free = rowHeight - metrics.dateHeader - metrics.bottom + metrics.chipGap
        lanes = max(0, Int((free / (metrics.chipHeight + metrics.chipGap)).rounded(.down)))

        var placements: [Placement] = []
        var more: [More] = []
        for (w, start) in weekStarts.enumerated() {
            let week = Self.layoutWeek(start: start, events: events, lanes: lanes, cal: cal)
            for item in week.visible {
                // A piece that continues into the next/previous week runs to the grid edge.
                let lead = item.before ? 0 : metrics.inset, trail = item.after ? 0 : metrics.inset
                let x = CGFloat(item.startCol) * colWidth + lead
                let y = CGFloat(w) * rowHeight + metrics.dateHeader + CGFloat(item.lane) * (metrics.chipHeight + metrics.chipGap)
                let width = CGFloat(item.endCol - item.startCol + 1) * colWidth - lead - trail
                placements.append(Placement(event: item.event, week: w, startCol: item.startCol, endCol: item.endCol,
                                            lane: item.lane, rect: CGRect(x: x, y: y, width: max(0, width), height: metrics.chipHeight),
                                            continuesBefore: item.before, continuesAfter: item.after))
            }
            for (col, count) in week.hidden.sorted(by: { $0.key < $1.key }) where count > 0 && lanes > 0 {
                let lane = lanes - 1
                let rect = CGRect(x: CGFloat(col) * colWidth + metrics.inset,
                                  y: CGFloat(w) * rowHeight + metrics.dateHeader + CGFloat(lane) * (metrics.chipHeight + metrics.chipGap),
                                  width: max(0, colWidth - metrics.inset * 2), height: metrics.chipHeight)
                more.append(More(week: w, col: col, day: days[w][col], count: count, rect: rect))
            }
        }
        self.placements = placements
        self.more = more
    }

    // MARK: Geometry

    func cellRect(week: Int, col: Int) -> CGRect {
        CGRect(x: CGFloat(col) * colWidth, y: CGFloat(week) * rowHeight, width: colWidth, height: rowHeight)
    }

    /// The fixed date area at the top of a cell.
    func dateRect(week: Int, col: Int) -> CGRect {
        CGRect(x: CGFloat(col) * colWidth, y: CGFloat(week) * rowHeight, width: colWidth, height: metrics.dateHeader)
    }

    /// x positions of the inner column lines and y positions of the inner week lines.
    var columnLines: [CGFloat] { (1..<7).map { CGFloat($0) * colWidth } }
    var weekLines: [CGFloat] { weeks > 1 ? (1..<weeks).map { CGFloat($0) * rowHeight } : [] }

    func cell(at point: CGPoint) -> (week: Int, col: Int)? {
        guard colWidth > 0, rowHeight > 0 else { return nil }
        let col = Int(point.x / colWidth), week = Int(point.y / rowHeight)
        guard (0..<7).contains(col), (0..<weeks).contains(week) else { return nil }
        return (week, col)
    }

    // MARK: Week packing

    struct WeekItem: Hashable, Sendable {
        let event: CalEvent
        let startCol: Int
        let endCol: Int
        let lane: Int
        let before: Bool
        let after: Bool
    }

    struct Week: Sendable {
        let visible: [WeekItem]
        /// Events per column that didn't fit and are counted in "+N more".
        let hidden: [Int: Int]
    }

    /// Packs one week. Multi-day events are split at the week edges. When a day has more events
    /// than rows, its last row is kept for "+N more": 3 events in 2 rows → 1 event + "+2 more".
    static func layoutWeek(start weekStart: Date, events: [CalEvent], lanes: Int, cal: Calendar = .current) -> Week {
        let weekStart = cal.startOfDay(for: weekStart)
        let weekEnd = cal.date(byAdding: .day, value: 7, to: weekStart) ?? weekStart
        func col(_ d: Date) -> Int { cal.dateComponents([.day], from: weekStart, to: d).day ?? 0 }

        var items: [(event: CalEvent, start: Int, end: Int, before: Bool, after: Bool)] = []
        for e in events {
            let (first, last) = e.days(cal)
            guard last >= weekStart, first < weekEnd else { continue }
            items.append((e, max(0, col(first)), min(6, col(last)), first < weekStart, last >= weekEnd))
        }
        // Longer spans first so they keep one row across the week, then all-day, then by time.
        items.sort {
            if $0.start != $1.start { return $0.start < $1.start }
            let l0 = $0.end - $0.start, l1 = $1.end - $1.start
            if l0 != l1 { return l0 > l1 }
            if $0.event.isAllDay != $1.event.isAllDay { return $0.event.isAllDay }
            if $0.event.start != $1.event.start { return $0.event.start < $1.event.start }
            return $0.event.id < $1.event.id
        }

        // Unbounded rows first; what fits is decided after.
        var laneEnds: [Int] = []
        var laned: [(item: (event: CalEvent, start: Int, end: Int, before: Bool, after: Bool), lane: Int)] = []
        for item in items {
            if let lane = laneEnds.firstIndex(where: { $0 < item.start }) {
                laneEnds[lane] = item.end
                laned.append((item, lane))
            } else {
                laneEnds.append(item.end)
                laned.append((item, laneEnds.count - 1))
            }
        }

        var count = Array(repeating: 0, count: 7)
        for (item, _) in laned { for c in item.start...item.end { count[c] += 1 } }
        // Rows each day may use for events.
        var cap = count.map { $0 > lanes ? max(0, lanes - 1) : lanes }
        var visible = Array(repeating: false, count: laned.count)
        // A spanning event shows only if it fits on every day it covers; a day that then hides
        // something needs its last row for "+N more". Repeat until nothing changes.
        while true {
            for (i, entry) in laned.enumerated() {
                visible[i] = (entry.item.start...entry.item.end).allSatisfy { entry.lane < cap[$0] }
            }
            var changed = false
            for c in 0..<7 {
                let hiddenHere = laned.indices.contains { !visible[$0] && (laned[$0].item.start...laned[$0].item.end).contains(c) }
                if hiddenHere && cap[c] == lanes && lanes > 0 {
                    cap[c] = lanes - 1
                    changed = true
                }
            }
            if !changed { break }
        }

        var hidden: [Int: Int] = [:]
        var out: [WeekItem] = []
        for (i, entry) in laned.enumerated() {
            if visible[i] {
                out.append(WeekItem(event: entry.item.event, startCol: entry.item.start, endCol: entry.item.end,
                                    lane: entry.lane, before: entry.item.before, after: entry.item.after))
            } else {
                for c in entry.item.start...entry.item.end { hidden[c, default: 0] += 1 }
            }
        }
        return Week(visible: out, hidden: hidden)
    }

    // MARK: Weeks of a month

    static func startOfWeek(_ d: Date, cal: Calendar = .current) -> Date {
        let day = cal.startOfDay(for: d)
        let back = (cal.component(.weekday, from: day) - cal.firstWeekday + 7) % 7
        return cal.date(byAdding: .day, value: -back, to: day) ?? day
    }

    /// 4, 5 or 6 week starts covering the month of `date`, in the calendar's first weekday.
    static func monthWeeks(_ date: Date, cal: Calendar = .current) -> [Date] {
        guard let month = cal.dateInterval(of: .month, for: date) else { return [startOfWeek(date, cal: cal)] }
        var out: [Date] = []
        var w = startOfWeek(month.start, cal: cal)
        while w < month.end {
            out.append(w)
            w = cal.date(byAdding: .day, value: 7, to: w) ?? month.end
        }
        return out
    }

    /// Weekday symbols in column order.
    static func weekdaySymbols(_ cal: Calendar = .current) -> [String] {
        let s = cal.veryShortStandaloneWeekdaySymbols
        let f = cal.firstWeekday - 1
        return Array(s[f...] + s[..<f])
    }

    /// Every event on a day, sorted the way the agenda lists them.
    static func events(on day: Date, in events: [CalEvent], cal: Calendar = .current) -> [CalEvent] {
        let d = cal.startOfDay(for: day)
        return events.filter { let r = $0.days(cal); return r.first <= d && r.last >= d }
            .sorted {
                if $0.isAllDay != $1.isAllDay { return $0.isAllDay }
                if $0.start != $1.start { return $0.start < $1.start }
                return $0.title < $1.title
            }
    }
}
