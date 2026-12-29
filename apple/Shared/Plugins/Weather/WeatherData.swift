import CoreLocation
import Foundation
import Observation

/// A spot on the map with the name to show for it.
struct WeatherPlace: Codable, Hashable, Identifiable, Sendable {
    var name: String
    var latitude: Double
    var longitude: Double
    /// Region and country, to tell two Springfields apart.
    var detail = ""

    /// About a kilometre: near enough for weather, and no more exact than it needs to be.
    var key: String { String(format: "%.2f,%.2f", latitude, longitude) }
    var id: String { "\(key)|\(name)" }

    init(name: String, latitude: Double, longitude: Double, detail: String = "") {
        self.name = name
        self.latitude = (latitude * 100).rounded() / 100
        self.longitude = (longitude * 100).rounded() / 100
        self.detail = detail
    }
}

/// Where a widget takes its weather from: wherever the phone is, or a picked place.
struct WeatherSpot: Codable, Hashable, Sendable {
    var here = false
    var place: WeatherPlace?

    var isSet: Bool { here || place != nil }
    /// The place to look up. For "here", the last one the phone found.
    var resolved: WeatherPlace? { here ? WeatherStore.herePlace : place }
    var label: String { here ? "Where I am" : place?.name ?? "Choose" }
}

enum TemperatureUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case phone, celsius, fahrenheit
    var id: String { rawValue }
    var label: String {
        switch self {
        case .phone: "Like \(Platform.device)"
        case .celsius: "°C"
        case .fahrenheit: "°F"
        }
    }

    private var isFahrenheit: Bool {
        switch self {
        case .phone: UnitTemperature(forLocale: .autoupdatingCurrent) == .fahrenheit
        case .celsius: false
        case .fahrenheit: true
        }
    }

    /// Reports are always kept in Celsius.
    func text(_ celsius: Double) -> String {
        "\(Int((isFahrenheit ? celsius * 9 / 5 + 32 : celsius).rounded()))°"
    }
}

/// What the sky is doing.
enum Sky: Sendable {
    case clear, partly, cloudy, fog, drizzle, rain, snow, storm

    /// From the standard weather codes.
    init(code: Int) {
        switch code {
        case 0, 1: self = .clear
        case 2: self = .partly
        case 45, 48: self = .fog
        case 51...57: self = .drizzle
        case 61...67, 80...82: self = .rain
        case 71...77, 85, 86: self = .snow
        case 95...99: self = .storm
        default: self = .cloudy
        }
    }

    var isWet: Bool { [.drizzle, .rain, .snow, .storm].contains(self) }

    func label(isDay: Bool) -> String {
        switch self {
        case .clear: isDay ? "Sunny" : "Clear"
        case .partly: isDay ? "Some sun" : "Some clouds"
        case .cloudy: "Cloudy"
        case .fog: "Foggy"
        case .drizzle: "Drizzle"
        case .rain: "Rain"
        case .snow: "Snow"
        case .storm: "Storms"
        }
    }
}

/// Everything known about one place's weather, as last looked up.
struct WeatherReport: Codable, Hashable, Sendable {
    struct Hour: Codable, Hashable, Sendable {
        var time: Date
        var temperature: Double
        var code: Int
        var isDay: Bool
        var rain: Int?
        var sky: Sky { Sky(code: code) }
    }

    struct Day: Codable, Hashable, Sendable {
        var time: Date
        var high: Double
        var low: Double
        var code: Int
        var rain: Int?
        var sky: Sky { Sky(code: code) }
    }

    var fetched: Date
    var zone: String
    var current: Hour
    var feelsLike: Double
    var hours: [Hour]
    var days: [Day]

    var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }

    /// Conditions at a moment: what was measured, or once that's old, the forecast for that hour.
    func conditions(at now: Date) -> Hour {
        if now.timeIntervalSince(fetched) < 45 * 60 { return current }
        guard let i = hours.lastIndex(where: { $0.time <= now }), now.timeIntervalSince(hours[i].time) < 3600 else { return current }
        return hours[i]
    }

    /// Only meaningful while the measured conditions are shown.
    func feelsLike(at now: Date) -> Double? { now.timeIntervalSince(fetched) < 45 * 60 ? feelsLike : nil }

    func nextHours(after now: Date, count: Int) -> [Hour] { Array(hours.filter { $0.time > now }.prefix(count)) }

    /// Today first.
    func upcomingDays(from now: Date) -> [Day] {
        guard let i = days.lastIndex(where: { $0.time <= now }) else { return days }
        return Array(days[i...])
    }

    /// Set once the report is old enough to mention, e.g. "4h old".
    func age(at now: Date) -> String? {
        let h = Int(now.timeIntervalSince(fetched) / 3600)
        if h < 3 { return nil }
        return h < 24 ? "\(h)h old" : h < 48 ? "1 day old" : "\(h / 24) days old"
    }

    /// For the Gallery and the iOS widget picker.
    static func sample(now: Date = .now, code: Int = 2) -> WeatherReport {
        let cal = Calendar.current
        let hour = cal.dateInterval(of: .hour, for: now)?.start ?? now
        let today = cal.startOfDay(for: now)
        let codes = [code, 2, 0, 3, 61, 80, 3, 2]
        let hours = (0..<30).map { i -> Hour in
            let t = hour.addingTimeInterval(Double(i) * 3600)
            return Hour(time: t, temperature: 22 + 4 * sin(Double(i) / 3), code: codes[i % codes.count],
                        isDay: (6..<19).contains(cal.component(.hour, from: t)), rain: [10, 5, 0, 20, 70, 80, 30, 10][i % 8])
        }
        let days = (0..<6).map { i in
            Day(time: cal.date(byAdding: .day, value: i, to: today) ?? today, high: [26, 25, 22, 24, 28, 27][i], low: [17, 18, 15, 14, 18, 19][i],
                code: i == 0 ? code : [2, 80, 61, 3, 0, 2][i], rain: [20, 60, 80, 20, 0, 10][i])
        }
        return WeatherReport(fetched: now, zone: TimeZone.current.identifier,
                             current: Hour(time: now, temperature: 24, code: code, isDay: true), feelsLike: 26, hours: hours, days: days)
    }
}

/// Looks weather up online. Sends the place being asked about, and nothing else.
enum WeatherService {
    enum Failure: Error { case badResponse }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 6
        c.timeoutIntervalForResource = 8
        c.httpCookieStorage = nil
        c.urlCache = nil
        return URLSession(configuration: c)
    }()

    private static func get(_ base: String, _ items: [String: String]) async throws -> Data {
        var u = URLComponents(string: base)!
        u.queryItems = items.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await session.data(from: u.url!)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw Failure.badResponse }
        return data
    }

    static func report(for place: WeatherPlace) async throws -> WeatherReport {
        let data = try await get("https://api.open-meteo.com/v1/forecast", [
            "latitude": String(format: "%.2f", place.latitude), "longitude": String(format: "%.2f", place.longitude),
            "current": "temperature_2m,apparent_temperature,is_day,weather_code",
            "hourly": "temperature_2m,precipitation_probability,weather_code,is_day",
            "daily": "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
            "timezone": "auto", "timeformat": "unixtime", "forecast_days": "7",
        ])
        return try parse(data, fetched: .now)
    }

    static func parse(_ data: Data, fetched: Date) throws -> WeatherReport {
        struct Reply: Decodable {
            struct Current: Decodable { let time: Double, temperature_2m: Double, apparent_temperature: Double, is_day: Int, weather_code: Int }
            struct Hourly: Decodable { let time: [Double], temperature_2m: [Double?], precipitation_probability: [Double?]?, weather_code: [Int?], is_day: [Int?] }
            struct Daily: Decodable { let time: [Double], weather_code: [Int?], temperature_2m_max: [Double?], temperature_2m_min: [Double?], precipitation_probability_max: [Double?]? }
            let timezone: String, current: Current, hourly: Hourly, daily: Daily
        }
        let r = try JSONDecoder().decode(Reply.self, from: data)
        // Lists can have gaps or end early: skip those entries instead of failing.
        func at<T>(_ list: [T?]?, _ i: Int) -> T? { list.flatMap { $0.indices.contains(i) ? $0[i] : nil } }
        let hours = r.hourly.time.enumerated().compactMap { i, t -> WeatherReport.Hour? in
            guard let temp = at(r.hourly.temperature_2m, i), let code = at(r.hourly.weather_code, i) else { return nil }
            return .init(time: Date(timeIntervalSince1970: t), temperature: temp, code: code, isDay: at(r.hourly.is_day, i) != 0,
                         rain: at(r.hourly.precipitation_probability, i).map { Int($0) })
        }
        let days = r.daily.time.enumerated().compactMap { i, t -> WeatherReport.Day? in
            guard let hi = at(r.daily.temperature_2m_max, i), let lo = at(r.daily.temperature_2m_min, i), let code = at(r.daily.weather_code, i) else { return nil }
            return .init(time: Date(timeIntervalSince1970: t), high: hi, low: lo, code: code,
                         rain: at(r.daily.precipitation_probability_max, i).map { Int($0) })
        }
        return WeatherReport(fetched: fetched, zone: r.timezone,
                             current: .init(time: Date(timeIntervalSince1970: r.current.time), temperature: r.current.temperature_2m,
                                            code: r.current.weather_code, isDay: r.current.is_day != 0),
                             feelsLike: r.current.apparent_temperature, hours: hours, days: days)
    }

    static func places(matching query: String) async throws -> [WeatherPlace] {
        struct Reply: Decodable {
            struct Row: Decodable { let name: String, latitude: Double, longitude: Double, admin1: String?, country: String? }
            let results: [Row]?
        }
        let data = try await get("https://geocoding-api.open-meteo.com/v1/search", ["name": query, "count": "12", "language": "en", "format": "json"])
        var seen = Set<String>()
        return (try JSONDecoder().decode(Reply.self, from: data).results ?? []).map { r in
            WeatherPlace(name: r.name, latitude: r.latitude, longitude: r.longitude,
                         detail: [r.admin1, r.country].compactMap { $0 }.filter { $0 != r.name }.joined(separator: ", "))
        }
        .filter { seen.insert($0.id).inserted }
    }
}

/// The last report for each place, shared by the app, the Weather widget and the clock.
enum WeatherStore {
    static let freshFor: TimeInterval = 15 * 60
    private static let hereKey = "weather.here"

    static func report(for place: WeatherPlace) -> WeatherReport? {
        AppGroup.defaults.data(forKey: "weather.\(place.key)").flatMap { try? JSONDecoder().decode(WeatherReport.self, from: $0) }
    }

    static func save(_ report: WeatherReport, for place: WeatherPlace) {
        AppGroup.defaults.set(try? JSONEncoder().encode(report), forKey: "weather.\(place.key)")
    }

    static var herePlace: WeatherPlace? {
        get { AppGroup.defaults.data(forKey: hereKey).flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) } }
        set { AppGroup.defaults.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: hereKey) }
    }

    /// Brings the report up to date. Keeps the old one when there's no connection.
    static func refresh(_ spot: WeatherSpot) async {
        if spot.here { await Whereabouts.update() }
        guard let place = spot.resolved else { return }
        if let r = report(for: place), abs(r.fetched.timeIntervalSinceNow) < freshFor { return }
        if let new = try? await WeatherService.report(for: place) { save(new, for: place) }
        await WeatherChanges.shared.bump()
    }

    /// When a widget should ask again: sooner if the last try didn't work.
    static func nextLook(_ spot: WeatherSpot, now: Date) -> Date {
        let age = spot.resolved.flatMap(report(for:)).map { now.timeIntervalSince($0.fetched) } ?? .infinity
        return now.addingTimeInterval(age < 30 * 60 ? 45 * 60 : 20 * 60)
    }
}

/// Lets previews in the app redraw when new weather arrives.
@MainActor @Observable
final class WeatherChanges {
    static let shared = WeatherChanges()
    private(set) var count = 0
    func bump() { count += 1 }
}

/// Finds roughly where the phone is. Only used by widgets set to "Where I am".
@MainActor
final class Whereabouts: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var found: CheckedContinuation<CLLocation?, Never>?
    private var answered: CheckedContinuation<Void, Never>?

    static var status: CLAuthorizationStatus { CLLocationManager().authorizationStatus }
    #if os(macOS)
    static var isAllowed: Bool { status == .authorizedAlways }
    #else
    static var isAllowed: Bool { [.authorizedAlways, .authorizedWhenInUse].contains(status) }
    #endif

    override private init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Asks the first time; afterwards iOS remembers the answer.
    static func requestAccess() async -> Bool {
        if status == .notDetermined {
            let w = Whereabouts()
            await withCheckedContinuation { c in
                w.answered = c
                w.manager.requestWhenInUseAuthorization()
            }
        }
        return isAllowed
    }

    /// Remembers the current place. Leaves the last one alone if it can't tell.
    static func update() async {
        guard isAllowed, let spot = await Whereabouts().locate() else { return }
        var place = WeatherPlace(name: "Here", latitude: spot.coordinate.latitude, longitude: spot.coordinate.longitude)
        let old = WeatherStore.herePlace
        if let old, old.key == place.key, old.name != "Here" { return }
        if let mark = try? await CLGeocoder().reverseGeocodeLocation(spot).first {
            place.name = mark.locality ?? mark.subAdministrativeArea ?? mark.administrativeArea ?? mark.name ?? "Here"
        }
        WeatherStore.herePlace = place
    }

    private func locate() async -> CLLocation? {
        let timeout = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            self?.finish(nil)
        }
        defer { timeout.cancel() }
        return await withCheckedContinuation { c in
            found = c
            manager.requestLocation()
        }
    }

    private func finish(_ location: CLLocation?) {
        // A recent fix beats nothing when a new one is slow.
        found?.resume(returning: location ?? manager.location)
        found = nil
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { finish(locations.last) }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) { finish(nil) }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard manager.authorizationStatus != .notDetermined else { return }
        answered?.resume()
        answered = nil
    }
}
