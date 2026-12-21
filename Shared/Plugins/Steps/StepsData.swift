import Foundation
import HealthKit

/// Today's step count from the Health app, kept in the App Group.
/// Health can't be read while the phone is locked, so widgets show the last count read today.
enum StepsStore {
    private static let key = "steps.today"
    private static let health = HKHealthStore()
    private static var stepType: HKQuantityType { HKQuantityType(.stepCount) }

    struct Reading: Codable, Equatable, Sendable {
        let steps: Int
        /// When it was read.
        let at: Date
    }

    static var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    static var last: Reading? {
        AppGroup.defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Reading.self, from: $0) }
    }

    /// Steps so far on the day of `now`. 0 once a new day starts and nothing was read yet.
    static func steps(now: Date) -> Int {
        guard let r = last, Calendar.current.isDate(r.at, inSameDayAs: now) else { return 0 }
        return r.steps
    }

    /// Shows the Health permission sheet once. Only works in the app.
    static func requestAccess() async -> Bool {
        guard isAvailable else { return false }
        do {
            try await health.requestAuthorization(toShare: [], read: [stepType])
            return true
        } catch {
            return false
        }
    }

    /// True until the person has seen the Health permission sheet.
    static func needsAsking() async -> Bool {
        guard isAvailable else { return false }
        let status = try? await health.statusForAuthorizationRequest(toShare: [], read: [stepType])
        return status == .shouldRequest
    }

    /// Reads today's total. Keeps the last count when Health is locked or unavailable.
    @discardableResult
    static func refresh(now: Date = .now) async -> Int {
        guard isAvailable else { return steps(now: now) }
        let start = Calendar.current.startOfDay(for: now)
        let predicate = HKQuery.predicateForSamples(withStart: start, end: now)
        let query = HKStatisticsQueryDescriptor(predicate: .quantitySample(type: stepType, predicate: predicate), options: .cumulativeSum)
        do {
            let total = try await query.result(for: health)?.sumQuantity()?.doubleValue(for: .count()) ?? 0
            let reading = Reading(steps: Int(total.rounded()), at: now)
            // A locked read can come back empty: never go down within a day.
            if let old = last, Calendar.current.isDate(old.at, inSameDayAs: now), old.steps > reading.steps {
                return old.steps
            }
            AppGroup.defaults.set(try? JSONEncoder().encode(reading), forKey: key)
            return reading.steps
        } catch {
            return steps(now: now)
        }
    }
}
