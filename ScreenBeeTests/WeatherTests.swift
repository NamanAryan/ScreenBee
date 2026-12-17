import XCTest
@testable import ScreenBee

final class WeatherTests: XCTestCase {
    private let hour0 = 1_797_465_600.0  // 17 Dec 2026, 00:00 in London

    private func report() throws -> WeatherReport {
        func list(_ n: Int, _ f: (Int) -> String) -> String { "[" + (0..<n).map(f).joined(separator: ",") + "]" }
        let json = """
        {"timezone":"Europe/London",
         "current":{"time":\(hour0 + 36_900),"temperature_2m":9.7,"apparent_temperature":6.8,"is_day":1,"weather_code":3},
         "hourly":{"time":\(list(48) { "\(hour0 + Double($0) * 3600)" }),"temperature_2m":\(list(48) { $0 == 5 ? "null" : "\($0)" }),
                   "precipitation_probability":\(list(48) { $0 == 12 ? "null" : "40" }),"weather_code":\(list(48) { _ in "61" }),"is_day":\(list(48) { _ in "1" })},
         "daily":{"time":[\(hour0),\(hour0 + 86_400)],"weather_code":[3,71],"temperature_2m_max":[11.2,4],"temperature_2m_min":[5,-1.4],"precipitation_probability_max":[30,90]}}
        """
        return try WeatherService.parse(Data(json.utf8), fetched: Date(timeIntervalSince1970: hour0 + 37_000))
    }

    func testReadsAReplyAndSkipsGaps() throws {
        let r = try report()
        XCTAssertEqual(r.current.temperature, 9.7)
        XCTAssertEqual(r.hours.count, 47)  // one hour had no temperature
        XCTAssertNil(r.hours.first { $0.temperature == 12 }?.rain)
        XCTAssertEqual(r.days.map(\.rain), [30, 90])
        XCTAssertEqual(r.days[1].sky, .snow)
        XCTAssertThrowsError(try WeatherService.parse(Data("{\"error\":true}".utf8), fetched: .now))
    }

    func testForecastTakesOverWhenTheReportGetsOld() throws {
        let r = try report()
        XCTAssertEqual(r.conditions(at: r.fetched.addingTimeInterval(600)).temperature, 9.7)
        XCTAssertNotNil(r.feelsLike(at: r.fetched.addingTimeInterval(600)))
        // Four hours on it's 14:16, so the 14:00 forecast.
        let later = r.fetched.addingTimeInterval(4 * 3600)
        XCTAssertEqual(r.conditions(at: later).temperature, 14)
        XCTAssertNil(r.feelsLike(at: later))
        XCTAssertEqual(r.nextHours(after: later, count: 2).map(\.temperature), [15, 16])
        // Past the end of the forecast: the last thing measured, with its age.
        let muchLater = r.fetched.addingTimeInterval(80 * 3600)
        XCTAssertEqual(r.conditions(at: muchLater).temperature, 9.7)
        XCTAssertEqual(r.age(at: muchLater), "3 days old")
    }

    func testAgeAndDays() throws {
        let r = try report()
        XCTAssertNil(r.age(at: r.fetched.addingTimeInterval(2 * 3600)))
        XCTAssertEqual(r.age(at: r.fetched.addingTimeInterval(5 * 3600)), "5h old")
        XCTAssertEqual(r.upcomingDays(from: r.fetched).first?.high, 11.2)
        XCTAssertEqual(r.upcomingDays(from: Date(timeIntervalSince1970: hour0 + 90_000)).first?.high, 4)
    }

    func testUnits() {
        XCTAssertEqual(TemperatureUnit.celsius.text(-0.4), "0°")
        XCTAssertEqual(TemperatureUnit.celsius.text(21.5), "22°")
        XCTAssertEqual(TemperatureUnit.fahrenheit.text(100), "212°")
        XCTAssertEqual(TemperatureUnit.fahrenheit.text(-40), "-40°")
    }

    func testSkyCodes() {
        let pairs: [(Int, Sky)] = [(0, .clear), (2, .partly), (3, .cloudy), (48, .fog), (53, .drizzle), (65, .rain), (81, .rain), (75, .snow), (86, .snow), (96, .storm)]
        for (code, sky) in pairs { XCTAssertEqual(Sky(code: code), sky, "\(code)") }
    }

    func testPlacesAreRoundedToAboutAKilometre() {
        let p = WeatherPlace(name: "Home", latitude: 25.594095, longitude: 85.137566)
        XCTAssertEqual(p.latitude, 25.59)
        XCTAssertEqual(p.key, "25.59,85.14")
    }

    func testOldClocksAndPartialConfigsStillLoad() throws {
        let clock = try JSONDecoder().decode(ClockConfig.self, from: Data(#"{"face":"flower"}"#.utf8))
        XCTAssertFalse(clock.showWeather)
        XCTAssertFalse(clock.weather.isSet)
        let w = try JSONDecoder().decode(WeatherConfig.self, from: Data(#"{"units":"kelvin","showBee":false}"#.utf8))
        XCTAssertEqual(w.units, .phone)
        XCTAssertFalse(w.showBee)
        XCTAssertFalse(WeatherPlugin.isValid(w))
        var c = WeatherConfig()
        c.spot.place = WeatherPlace(name: "Patna", latitude: 25.59, longitude: 85.14)
        XCTAssertEqual(try JSONDecoder().decode(WeatherConfig.self, from: JSONEncoder().encode(c)), c)
        XCTAssertTrue(WeatherPlugin.isValid(c))
    }
}
