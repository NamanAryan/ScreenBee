import Foundation
import SwiftUI
import os

/// A city on the clock: the name shown, and the time zone behind it.
struct ClockCity: Codable, Hashable, Identifiable, Sendable {
    let name: String
    let zone: String
    var id: String { "\(name)|\(zone)" }
    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }

    /// Every city iOS knows, plus big ones that share a time zone with another city.
    static let all: [ClockCity] = {
        let extra: [(String, String)] = [
            ("Mumbai", "Asia/Kolkata"), ("Delhi", "Asia/Kolkata"), ("Bengaluru", "Asia/Kolkata"), ("Chennai", "Asia/Kolkata"),
            ("Hyderabad", "Asia/Kolkata"), ("Pune", "Asia/Kolkata"), ("Patna", "Asia/Kolkata"), ("Kolkata", "Asia/Kolkata"),
            ("San Francisco", "America/Los_Angeles"), ("Seattle", "America/Los_Angeles"), ("Las Vegas", "America/Los_Angeles"),
            ("Washington, D.C.", "America/New_York"), ("Boston", "America/New_York"), ("Miami", "America/New_York"),
            ("Atlanta", "America/New_York"), ("Dallas", "America/Chicago"), ("Houston", "America/Chicago"), ("Austin", "America/Chicago"),
            ("Montreal", "America/Toronto"), ("Rio de Janeiro", "America/Sao_Paulo"),
            ("Beijing", "Asia/Shanghai"), ("Shenzhen", "Asia/Shanghai"), ("Osaka", "Asia/Tokyo"), ("Kyoto", "Asia/Tokyo"),
            ("Abu Dhabi", "Asia/Dubai"), ("Doha", "Asia/Qatar"), ("Hanoi", "Asia/Bangkok"), ("Bali", "Asia/Makassar"),
            ("Islamabad", "Asia/Karachi"), ("Lahore", "Asia/Karachi"),
            ("Edinburgh", "Europe/London"), ("Manchester", "Europe/London"), ("Barcelona", "Europe/Madrid"), ("Milan", "Europe/Rome"),
            ("Munich", "Europe/Berlin"), ("Frankfurt", "Europe/Berlin"), ("Hamburg", "Europe/Berlin"), ("Geneva", "Europe/Zurich"),
            ("Canberra", "Australia/Sydney"), ("Wellington", "Pacific/Auckland"), ("Cape Town", "Africa/Johannesburg"),
        ]
        // iOS still uses these old spellings for some zones.
        let renamed = ["Calcutta": nil, "Katmandu": "Kathmandu", "Saigon": "Ho Chi Minh City", "Rangoon": "Yangon"] as [String: String?]
        var out = extra.map { ClockCity(name: $0.0, zone: $0.1) }
        var seen = Set(out.map(\.name))
        for id in TimeZone.knownTimeZoneIdentifiers where id.contains("/") {
            let raw = (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
            guard let name = renamed[raw, default: raw], seen.insert(name).inserted else { continue }
            out.append(ClockCity(name: name, zone: id))
        }
        return out.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }()
}

struct ClockConfig: Codable, Hashable, Sendable {
    /// Raw values are stored: never rename.
    enum Face: String, Codable, CaseIterable, Identifiable, Sendable {
        case analog, digital, words, bee, flower
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        var isDial: Bool { self == .analog || self == .bee || self == .flower }
    }

    enum Hours: String, Codable, CaseIterable, Identifiable, Sendable {
        case phone, h12, h24
        var id: String { rawValue }
        var label: String {
            switch self {
            case .phone: "Like \(Platform.device)"
            case .h12: "12-hour"
            case .h24: "24-hour"
            }
        }
    }

    enum Numerals: String, Codable, CaseIterable, Identifiable, Sendable {
        case all, quarters, none
        var id: String { rawValue }
        var label: String {
            switch self {
            case .all: "All"
            case .quarters: "12 3 6 9"
            case .none: "None"
            }
        }
    }

    static let maxCities = 4

    var face: Face = .bee
    /// Nil follows the phone.
    var home: ClockCity?
    /// Shown next to the clock on medium and large.
    var cities: [ClockCity] = []
    var hours: Hours = .phone
    var numerals: Numerals = .quarters
    /// Digital: hours above minutes.
    var stacked = false
    var showDate = true
    var showEvent = false
    var showProgress = false
    var showGreeting = false
    var greetingName = ""
    var showWeather = false
    var weather = WeatherSpot()
    var units: TemperatureUnit = .phone

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = ClockConfig()
        func v<T: Decodable>(_ k: CodingKeys, _ fallback: T) -> T { (try? c.decode(T.self, forKey: k)) ?? fallback }
        face = v(.face, d.face)
        home = try? c.decodeIfPresent(ClockCity.self, forKey: .home)
        cities = Array(v(.cities, d.cities).prefix(Self.maxCities))
        hours = v(.hours, d.hours)
        numerals = v(.numerals, d.numerals)
        stacked = v(.stacked, d.stacked)
        showDate = v(.showDate, d.showDate)
        showEvent = v(.showEvent, d.showEvent)
        showProgress = v(.showProgress, d.showProgress)
        showGreeting = v(.showGreeting, d.showGreeting)
        greetingName = v(.greetingName, d.greetingName)
        showWeather = v(.showWeather, d.showWeather)
        weather = v(.weather, d.weather)
        units = v(.units, d.units)
    }

    var zone: TimeZone { home?.timeZone ?? .autoupdatingCurrent }

    var uses24: Bool {
        switch hours {
        case .h24: true
        case .h12: false
        case .phone: !(DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .autoupdatingCurrent) ?? "").contains("a")
        }
    }
}

/// One moment read in one time zone.
struct ClockTime: Sendable {
    let date: Date
    let zone: TimeZone
    let hour: Int
    let minute: Int

    init(_ date: Date, zone: TimeZone) {
        self.date = date
        self.zone = zone
        let c = Self.calendar(zone).dateComponents([.hour, .minute], from: date)
        hour = c.hour ?? 0
        minute = c.minute ?? 0
    }

    static func calendar(_ zone: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c
    }

    /// Local minutes since a fixed day. Only ever grows, so hands never sweep backwards at 12.
    private var total: Double {
        ((date.timeIntervalSinceReferenceDate + Double(zone.secondsFromGMT(for: date))) / 60).rounded(.down)
    }
    var minuteAngle: Double { total * 6 }
    var hourAngle: Double { total * 0.5 }

    var isDay: Bool { (6..<18).contains(hour) }

    func hourText(_ uses24: Bool) -> String {
        uses24 ? String(format: "%02d", hour) : "\(hour % 12 == 0 ? 12 : hour % 12)"
    }
    var minuteText: String { String(format: "%02d", minute) }
    var period: String { hour < 12 ? "AM" : "PM" }

    func text(_ uses24: Bool) -> String {
        "\(hourText(uses24)):\(minuteText)" + (uses24 ? "" : " \(period)")
    }

    func format(_ style: Date.FormatStyle) -> String {
        var s = style
        s.timeZone = zone
        return date.formatted(s)
    }

    /// The time as people say it, to the nearest five minutes: ("quarter past", "ten").
    var words: (lead: String, hour: String) {
        let names = ["twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven"]
        let step = (minute + 2) / 5  // 0...12
        func name(_ h: Int) -> String { names[h % 12] }
        switch step {
        case 0: return ("", name(hour))
        case 12: return ("", name(hour + 1))
        case 1...6: return (["five", "ten", "quarter", "twenty", "twenty-five", "half"][step - 1] + " past", name(hour))
        default: return (["twenty-five", "twenty", "quarter", "ten", "five"][step - 7] + " to", name(hour + 1))
        }
    }

    var sentence: String {
        let w = words
        return w.lead.isEmpty ? "\(w.hour) o'clock" : "\(w.lead) \(w.hour)"
    }

    var greeting: String {
        switch hour {
        case 5..<12: "Good morning"
        case 12..<17: "Good afternoon"
        case 17..<22: "Good evening"
        default: "Good night"
        }
    }

    /// 0…1 of the local day; right on clock-change days too.
    var dayProgress: Double {
        guard let day = Self.calendar(zone).dateInterval(of: .day, for: date), day.duration > 0 else { return 0 }
        return min(max(date.timeIntervalSince(day.start) / day.duration, 0), 1)
    }

    /// "+5:30h", "Same time", with the day when it differs.
    func difference(from home: TimeZone) -> String {
        let mins = (zone.secondsFromGMT(for: date) - home.secondsFromGMT(for: date)) / 60
        var out = "Same time"
        if mins != 0 {
            let h = abs(mins) / 60, m = abs(mins) % 60
            out = (mins > 0 ? "+" : "−") + (m == 0 ? "\(h)h" : "\(h):\(String(format: "%02d", m))h")
        }
        // Compare calendar days as plain dates.
        func day(_ z: TimeZone) -> Int {
            Int(((date.timeIntervalSinceReferenceDate + Double(z.secondsFromGMT(for: date))) / 86_400).rounded(.down))
        }
        let d = day(zone) - day(home)
        return d > 0 ? out + ", tomorrow" : d < 0 ? out + ", yesterday" : out
    }
}

/// The next event, looked up once per redraw of the timeline instead of once per minute shown.
enum ClockEvents {
    private struct Cache: Sendable {
        var fetched = Date.distantPast
        var events: [CalEvent] = []
    }
    private static let cache = OSAllocatedUnfairLock(initialState: Cache())
    /// How far ahead counts as "next".
    static let reach: TimeInterval = 36 * 3600

    static func next(after now: Date) -> CalEvent? {
        let events = cache.withLock { c -> [CalEvent] in
            if abs(c.fetched.timeIntervalSinceNow) > 15 {
                c = Cache(fetched: .now, events: CalendarData.events(CalendarConfig(), from: .now, to: .now.addingTimeInterval(reach * 1.2)))
            }
            return c.events
        }
        return next(in: events, after: now)
    }

    static func next(in events: [CalEvent], after now: Date) -> CalEvent? {
        events.first { !$0.isAllDay && $0.start > now && $0.start <= now.addingTimeInterval(reach) }
    }

    static func forget() { cache.withLock { $0.fetched = .distantPast } }
}
