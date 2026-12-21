import EventKit
import Foundation
import Observation
@preconcurrency import UserNotifications
import WidgetKit

/// The app's calendar state: phone calendar access, ScreenBee's own events, and saving.
/// Phone calendars stay the source of truth for their events; their accounts handle syncing.
@MainActor @Observable
final class CalendarModel {
    enum SaveError: LocalizedError {
        case noAccess, readOnly, missing, failed(String)
        var errorDescription: String? {
            switch self {
            case .noAccess: "ScreenBee can’t reach your \(Platform.device) calendars. Check \(Platform.calendarSettings)."
            case .readOnly: "This calendar can’t be edited."
            case .missing: "This event was changed or deleted somewhere else."
            case .failed(let m): m
            }
        }
    }

    enum Scope { case thisEvent, futureEvents }

    private(set) var status = CalendarData.status
    private(set) var calendars: [PhoneCalendar] = []
    private(set) var local: [LocalEvent] = []
    /// Bumps on every change, so views reload their events.
    private(set) var revision = 0
    var destination: EventDestination = EventDestination.saved {
        didSet { EventDestination.saved = destination }
    }

    private(set) var store = EKEventStore()
    private let localStore: LocalEventStore
    private var observer: NSObjectProtocol?

    init(localStore: LocalEventStore = .shared) {
        self.localStore = localStore
        local = localStore.load()
        refreshCalendars()
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.externalChange() }
        }
    }

    var hasAccess: Bool { status == .fullAccess }
    var writableCalendars: [PhoneCalendar] { calendars.filter(\.writable) }

    /// Where new events go, falling back to ScreenBee when that calendar is gone or access was revoked.
    var effectiveDestination: EventDestination {
        if case .phone(let id) = destination, hasAccess, writableCalendars.contains(where: { $0.id == id }) { return destination }
        return .local
    }

    func connect() async {
        let granted = await CalendarData.requestAccess()
        // A store made before access was granted may not see calendars.
        store = EKEventStore()
        _ = granted
        refreshCalendars()
        changed()
    }

    func refreshCalendars() {
        status = CalendarData.status
        calendars = CalendarData.calendars(store)
    }

    #if DEBUG
    func debugReload() { externalChange() }
    #endif

    private func externalChange() {
        refreshCalendars()
        local = localStore.load()
        changed()
    }

    private func changed() {
        revision += 1
        WidgetCenter.shared.reloadTimelines(ofKind: CalendarPlugin.info.kind)
    }

    // MARK: Reading

    func events(_ config: CalendarConfig, from: Date, to: Date) -> [CalEvent] {
        CalendarData.events(config, from: from, to: to, store: hasAccess ? store : nil, local: local)
    }

    func localEvent(_ id: UUID) -> LocalEvent? { local.first { $0.id == id } }

    /// The phone event behind an occurrence.
    func phoneEvent(_ e: CalEvent) -> EKEvent? {
        guard hasAccess, case .phone(let eventID, _) = e.source else { return nil }
        let p = store.predicateForEvents(withStart: e.start.addingTimeInterval(-86_400), end: e.end.addingTimeInterval(86_400), calendars: nil)
        return store.events(matching: p).first { ($0.eventIdentifier ?? $0.calendarItemIdentifier) == eventID && $0.startDate == e.start }
            ?? store.event(withIdentifier: eventID)
    }

    /// Finds an occurrence from a widget link id.
    func find(_ id: String, near day: Date) -> CalEvent? {
        let cal = Calendar.current
        let from = cal.date(byAdding: .day, value: -40, to: day) ?? day
        let to = cal.date(byAdding: .day, value: 40, to: day) ?? day
        var all = CalendarConfig()
        all.showAllDay = true
        return events(all, from: from, to: to).first { $0.id == id }
    }

    // MARK: Writing

    /// Saves a new or edited event. `original` is the occurrence being edited, if any.
    func save(_ draft: EventDraft, original: CalEvent?, scope: Scope) throws {
        switch original?.source {
        case .local(let id)?:
            try saveLocal(draft, id: id, occurrence: original!.start, scope: scope)
        case .phone?:
            guard let ek = phoneEvent(original!) else { throw SaveError.missing }
            try savePhone(draft, into: ek, scope: scope)
        case nil:
            switch draft.destination {
            case .local:
                var e = LocalEvent()
                draft.apply(to: &e)
                try writeLocal { $0.append(e) }
            case .phone(let calendarID):
                guard hasAccess, let calendar = store.calendar(withIdentifier: calendarID) else { throw SaveError.noAccess }
                guard calendar.allowsContentModifications else { throw SaveError.readOnly }
                let ek = EKEvent(eventStore: store)
                ek.calendar = calendar
                try savePhone(draft, into: ek, scope: .thisEvent)
            }
        }
        changed()
    }

    func delete(_ event: CalEvent, scope: Scope) throws {
        switch event.source {
        case .local(let id):
            guard let series = localEvent(id) else { throw SaveError.missing }
            if series.repeatRule != .never && scope == .thisEvent {
                try writeLocal { all in
                    if let i = all.firstIndex(where: { $0.id == id }) { all[i].exceptions.append(event.start) }
                }
            } else if series.repeatRule != .never && scope == .futureEvents && event.start > series.start {
                try writeLocal { all in
                    if let i = all.firstIndex(where: { $0.id == id }) {
                        all[i].repeatUntil = Calendar.current.date(byAdding: .day, value: -1, to: event.start)
                    }
                }
            } else {
                try writeLocal { $0.removeAll { $0.id == id } }
            }
        case .phone:
            guard hasAccess else { throw SaveError.noAccess }
            guard let ek = phoneEvent(event) else { throw SaveError.missing }
            guard ek.calendar.allowsContentModifications else { throw SaveError.readOnly }
            do { try store.remove(ek, span: scope == .futureEvents ? .futureEvents : .thisEvent, commit: true) }
            catch { throw SaveError.failed(error.localizedDescription) }
        }
        changed()
    }

    /// Moves a ScreenBee event (the whole series) to a phone calendar. Only on request.
    /// The copy is tagged with the original's id, so it never shows twice even if removing the original fails.
    func move(_ event: CalEvent, to calendarID: String) throws {
        guard case .local(let id) = event.source, let series = localEvent(id) else { throw SaveError.missing }
        guard hasAccess, let calendar = store.calendar(withIdentifier: calendarID) else { throw SaveError.noAccess }
        guard calendar.allowsContentModifications else { throw SaveError.readOnly }
        let marker = CalendarData.movedMarker(id)
        let window = store.predicateForEvents(withStart: series.start.addingTimeInterval(-86_400),
                                              end: series.occurrenceEnd(start: series.start).addingTimeInterval(86_400), calendars: [calendar])
        if !store.events(matching: window).contains(where: { $0.url == marker }) {
            let ek = EKEvent(eventStore: store)
            ek.calendar = calendar
            var draft = EventDraft(series)
            draft.destination = .phone(calendarID)
            draft.write(to: ek, keepingExceptions: series.exceptions)
            ek.url = marker
            do { try store.save(ek, span: .futureEvents, commit: true) }
            catch { throw SaveError.failed(error.localizedDescription) }
        }
        try writeLocal { $0.removeAll { $0.id == id } }
        changed()
    }

    private func saveLocal(_ draft: EventDraft, id: UUID, occurrence: Date, scope: Scope) throws {
        guard let series = localEvent(id) else { throw SaveError.missing }
        try writeLocal { all in
            guard let i = all.firstIndex(where: { $0.id == id }) else { return }
            if series.repeatRule == .never {
                draft.apply(to: &all[i])
            } else if scope == .thisEvent {
                // Skip this occurrence in the series and keep it as its own event.
                all[i].exceptions.append(occurrence)
                var single = LocalEvent()
                draft.apply(to: &single)
                single.repeatRule = .never
                single.repeatUntil = nil
                all.append(single)
            } else {
                // Whole series: move it by the same amount the occurrence moved.
                let shift = draft.start.timeIntervalSince(occurrence)
                var updated = all[i]
                draft.apply(to: &updated)
                updated.start = series.start.addingTimeInterval(shift)
                updated.end = updated.isAllDay
                    ? (Calendar.current.date(byAdding: .day, value: draft.dayCount, to: Calendar.current.startOfDay(for: updated.start)) ?? updated.start)
                    : updated.start.addingTimeInterval(draft.end.timeIntervalSince(draft.start))
                updated.exceptions = series.exceptions
                all[i] = updated
            }
        }
    }

    private func savePhone(_ draft: EventDraft, into ek: EKEvent, scope: Scope) throws {
        guard hasAccess else { throw SaveError.noAccess }
        guard ek.calendar == nil || ek.calendar.allowsContentModifications else { throw SaveError.readOnly }
        draft.write(to: ek, keepingExceptions: [])
        do { try store.save(ek, span: scope == .futureEvents ? .futureEvents : .thisEvent, commit: true) }
        catch { throw SaveError.failed(error.localizedDescription) }
    }

    private func writeLocal(_ change: (inout [LocalEvent]) -> Void) throws {
        var all = localStore.load()
        change(&all)
        do { try localStore.save(all) } catch { throw SaveError.failed("Couldn’t save the event. \(error.localizedDescription)") }
        local = all
        LocalAlerts.schedule(all)
    }
}

/// What the event editor edits; the same for both kinds of event.
struct EventDraft: Equatable {
    var title = ""
    var location = ""
    var notes = ""
    var isAllDay = false
    var start: Date
    var end: Date
    var repeatRule: RepeatRule = .never
    var repeatUntil: Date?
    var alerts: [Int] = []
    var destination: EventDestination = .local

    /// A new event on `day` at the next whole hour (or 9:00 on another day).
    init(day: Date, destination: EventDestination, now: Date = .now) {
        let cal = Calendar.current
        let base = cal.startOfDay(for: day)
        let hour = cal.isDate(day, inSameDayAs: now) ? min(23, cal.component(.hour, from: now) + 1) : 9
        start = cal.date(byAdding: .hour, value: hour, to: base) ?? base
        end = start.addingTimeInterval(3600)
        self.destination = destination
    }

    init(_ e: LocalEvent) {
        title = e.title; location = e.location; notes = e.notes; isAllDay = e.isAllDay
        start = e.start; end = e.end; repeatRule = e.repeatRule; repeatUntil = e.repeatUntil; alerts = e.alerts
        destination = .local
        if isAllDay { end = Calendar.current.date(byAdding: .day, value: -1, to: e.end) ?? e.end }
    }

    /// For one occurrence of a ScreenBee event.
    init(_ e: LocalEvent, occurrence: Date) {
        self.init(e)
        let cal = Calendar.current
        start = occurrence
        end = e.isAllDay ? (cal.date(byAdding: .day, value: -1, to: e.occurrenceEnd(start: occurrence)) ?? occurrence)
            : occurrence.addingTimeInterval(e.end.timeIntervalSince(e.start))
    }

    init(_ e: EKEvent) {
        title = e.title ?? ""; location = e.location ?? ""; notes = e.notes ?? ""; isAllDay = e.isAllDay
        start = e.startDate; end = e.endDate
        if isAllDay { end = Calendar.current.startOfDay(for: e.endDate.addingTimeInterval(-1)) }
        if let rule = e.recurrenceRules?.first {
            switch (rule.frequency, rule.interval) {
            case (.daily, 1): repeatRule = .daily
            case (.weekly, 1): repeatRule = .weekly
            case (.weekly, 2): repeatRule = .biweekly
            case (.monthly, 1): repeatRule = .monthly
            case (.yearly, 1): repeatRule = .yearly
            default: repeatRule = .weekly
            }
            repeatUntil = rule.recurrenceEnd?.endDate
        }
        alerts = (e.alarms ?? []).compactMap { a in a.absoluteDate == nil ? Int((-a.relativeOffset / 60).rounded()) : nil }
        destination = .phone(e.calendar.calendarIdentifier)
    }

    /// All-day: number of days, counting both ends.
    var dayCount: Int {
        let cal = Calendar.current
        return max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 0) + 1)
    }

    var isValid: Bool { end >= start }

    func apply(to e: inout LocalEvent) {
        let cal = Calendar.current
        e.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        e.location = location
        e.notes = notes
        e.isAllDay = isAllDay
        if isAllDay {
            e.start = cal.startOfDay(for: start)
            e.end = cal.date(byAdding: .day, value: dayCount, to: e.start) ?? e.start  // exclusive
        } else {
            e.start = start
            e.end = max(start, end)
        }
        e.repeatRule = repeatRule
        e.repeatUntil = repeatRule == .never ? nil : repeatUntil
        e.alerts = alerts
        e.updatedAt = .now
    }

    func write(to ek: EKEvent, keepingExceptions: [Date]) {
        let cal = Calendar.current
        ek.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        ek.location = location.isEmpty ? nil : location
        ek.notes = notes.isEmpty ? nil : notes
        ek.isAllDay = isAllDay
        if isAllDay {
            ek.startDate = cal.startOfDay(for: start)
            ek.endDate = cal.startOfDay(for: end)  // EventKit treats an all-day end as inclusive
        } else {
            ek.startDate = start
            ek.endDate = max(start, end)
        }
        let frequency: (EKRecurrenceFrequency, Int)? = switch repeatRule {
        case .never: nil
        case .daily: (.daily, 1)
        case .weekly: (.weekly, 1)
        case .biweekly: (.weekly, 2)
        case .monthly: (.monthly, 1)
        case .yearly: (.yearly, 1)
        }
        if let (f, n) = frequency {
            let end = repeatUntil.map { EKRecurrenceEnd(end: cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: $0))!.addingTimeInterval(-1)) }
            ek.recurrenceRules = [EKRecurrenceRule(recurrenceWith: f, interval: n, end: end)]
        } else if ek.hasRecurrenceRules {
            ek.recurrenceRules = nil
        }
        ek.alarms = alerts.map { EKAlarm(relativeOffset: TimeInterval(-$0 * 60)) }
    }
}

/// Local notifications for ScreenBee events' alerts (phone calendars handle their own).
enum LocalAlerts {
    private static let prefix = "sb-event-"

    static func requestIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
        }
    }

    /// Replaces every pending ScreenBee alert with the next ones (iOS keeps at most 64).
    static func schedule(_ events: [LocalEvent]) {
        Task.detached { await reschedule(events) }
    }

    private static func reschedule(_ events: [LocalEvent]) async {
        let now = Date.now
        let horizon = now.addingTimeInterval(45 * 86_400)
        var pending: [(Date, LocalEvent, Date, Int)] = []
        for e in events where !e.alerts.isEmpty {
            for s in e.occurrenceStarts(from: now, to: horizon) {
                for m in e.alerts {
                    let fire = s.addingTimeInterval(TimeInterval(-m * 60))
                    if fire > now { pending.append((fire, e, s, m)) }
                }
            }
        }
        pending.sort { $0.0 < $1.0 }
        let requests = pending.prefix(60).map { fire, e, s, m in
            let content = UNMutableNotificationContent()
            content.title = e.title.isEmpty ? "Event" : e.title
            content.body = e.isAllDay ? s.formatted(date: .complete, time: .omitted)
                : (m == 0 ? "Now" : "\(AlertOption.label(m).replacingOccurrences(of: " before", with: "")) · ") + s.formatted(date: .omitted, time: .shortened)
            content.sound = .default
            let comps = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
            return UNNotificationRequest(identifier: "\(prefix)\(e.id.uuidString)-\(Int(s.timeIntervalSince1970))-\(m)",
                                         content: content, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
        }
        let center = UNUserNotificationCenter.current()
        let old = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers: old.map(\.identifier).filter { $0.hasPrefix(prefix) })
        for r in requests { try? await center.add(r) }
    }
}
