import EventKit
import SwiftUI

/// Phone calendar info for pickers.
struct PhoneCalendar: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    let color: Color
    let source: String
    /// False for subscribed, birthday and other read-only calendars.
    let writable: Bool
}

/// Reads events for the widget and the app: phone calendars (when allowed) plus ScreenBee's own.
/// Phone calendars stay the source of truth for their events; nothing is uploaded by ScreenBee.
enum CalendarData {
    /// Colour of events kept only in ScreenBee.
    static let localColor = RGB(hex: "#E0A100").color

    static var status: EKAuthorizationStatus { EKEventStore.authorizationStatus(for: .event) }
    static var hasAccess: Bool { status == .fullAccess }

    static func requestAccess() async -> Bool {
        (try? await EKEventStore().requestFullAccessToEvents()) ?? false
    }

    static func calendars(_ store: EKEventStore = EKEventStore()) -> [PhoneCalendar] {
        guard hasAccess else { return [] }
        return store.calendars(for: .event)
            .sorted { ($0.source.title, $0.title) < ($1.source.title, $1.title) }
            .map { PhoneCalendar(id: $0.calendarIdentifier, title: $0.title, color: Color(cgColor: $0.cgColor),
                                 source: $0.source.title, writable: $0.allowsContentModifications) }
    }

    /// Every event of this setup overlapping `[from, to)`, sorted by start.
    static func events(_ config: CalendarConfig, from: Date, to: Date,
                       store: EKEventStore? = nil, local: [LocalEvent]? = nil) -> [CalEvent] {
        var out: [CalEvent] = []
        var movedLocalIDs: Set<String> = []
        if hasAccess, config.phoneCalendarFilter?.isEmpty != true {
            let store = store ?? EKEventStore()
            var calendars: [EKCalendar]? = nil
            if let ids = config.phoneCalendarFilter {
                calendars = store.calendars(for: .event).filter { ids.contains($0.calendarIdentifier) }
            }
            if calendars?.isEmpty != true {
                let predicate = store.predicateForEvents(withStart: from, end: to, calendars: calendars)
                for e in store.events(matching: predicate) {
                    if let moved = movedLocalID(e) { movedLocalIDs.insert(moved) }
                    out.append(event(e))
                }
            }
        }
        if config.showLocal {
            for e in local ?? LocalEventStore.shared.load() where !movedLocalIDs.contains(e.id.uuidString) {
                out += e.occurrences(from: from, to: to, color: localColor)
            }
        }
        return out
            .filter { config.showAllDay || !$0.isAllDay }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
    }

    static func event(_ e: EKEvent) -> CalEvent {
        let eventID = e.eventIdentifier ?? e.calendarItemIdentifier
        return CalEvent(id: CalEvent.occurrenceID("phone:\(eventID)", start: e.startDate),
                        source: .phone(eventID: eventID, calendarID: e.calendar.calendarIdentifier),
                        title: e.title ?? "", start: e.startDate, end: e.endDate, isAllDay: e.isAllDay,
                        color: Color(cgColor: e.calendar.cgColor), location: e.location ?? "",
                        calendarTitle: e.calendar.title, isEditable: e.calendar.allowsContentModifications,
                        isRecurring: e.hasRecurrenceRules)
    }

    /// Events moved from ScreenBee to a phone calendar carry a link back, so they never show twice.
    static func movedLocalID(_ e: EKEvent) -> String? {
        guard let url = e.url, url.scheme == DeepLink.scheme, url.host() == "moved" else { return nil }
        return url.pathComponents.dropFirst().first
    }

    static func movedMarker(_ id: UUID) -> URL { URL(string: "\(DeepLink.scheme)://moved/\(id.uuidString)")! }
}
