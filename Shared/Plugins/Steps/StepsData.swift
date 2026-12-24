import Foundation
import HealthKit
import WidgetKit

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
        /// The last 7 days, oldest first, today last. Missing in counts saved by older versions.
        var week: [Int]?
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

    /// The last 7 days for the day of `now`, oldest first. Days not read yet count as 0.
    static func week(now: Date) -> [Int] {
        guard let r = last, let week = r.week, week.count == 7 else { return Array(repeating: 0, count: 6) + [steps(now: now)] }
        let cal = Calendar.current
        let shift = cal.dateComponents([.day], from: cal.startOfDay(for: r.at), to: cal.startOfDay(for: now)).day ?? 0
        guard shift > 0 else { return week }
        guard shift < 7 else { return Array(repeating: 0, count: 7) }
        return Array(week.dropFirst(shift)) + Array(repeating: 0, count: shift)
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
            let reading = Reading(steps: Int(total.rounded()), at: now, week: await readWeek(now: now, today: Int(total.rounded())))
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

    private static func readWeek(now: Date, today: Int) async -> [Int]? {
        let cal = Calendar.current
        let todayStart = cal.startOfDay(for: now)
        guard let start = cal.date(byAdding: .day, value: -6, to: todayStart) else { return nil }
        let query = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: stepType, predicate: HKQuery.predicateForSamples(withStart: start, end: now)),
            options: .cumulativeSum, anchorDate: todayStart, intervalComponents: DateComponents(day: 1))
        guard let days = try? await query.result(for: health) else { return nil }
        var week: [Int] = []
        days.enumerateStatistics(from: start, to: now) { stats, _ in
            week.append(Int((stats.sumQuantity()?.doubleValue(for: .count()) ?? 0).rounded()))
        }
        guard week.count == 7 else { return nil }
        week[6] = today
        return week
    }

    // MARK: Waking up when Health changes

    @MainActor private static var watching = false

    /// Asks Health to wake the app when steps change (about hourly at most), then hands the widgets a new count.
    /// Call at launch: iOS needs the query set up again each time the app starts.
    @MainActor static func watch() {
        guard isAvailable, !watching, SetupStore.load().contains(where: { $0.kind == "steps" }) else { return }
        watching = true
        let query = HKObserverQuery(sampleType: stepType, predicate: nil) { _, done, error in
            guard error == nil else { done(); return }
            nonisolated(unsafe) let done = done
            Task {
                await refresh()
                WidgetCenter.shared.reloadTimelines(ofKind: "steps")
                done()
            }
        }
        health.execute(query)
        health.enableBackgroundDelivery(for: stepType, frequency: .hourly) { _, _ in }
    }
}

/// The widget's hidden refresh button: one tap shows it for a few seconds, a tap on it reads Health.
enum StepsReveal {
    static let seconds: TimeInterval = 4
    private static func key(_ id: UUID) -> String { "steps.reveal.\(id.uuidString)" }

    static func until(_ id: UUID) -> Date? { AppGroup.defaults.object(forKey: key(id)) as? Date }
    static func isShown(_ id: UUID, at date: Date) -> Bool { (until(id) ?? .distantPast) > date }
    static func show(_ id: UUID) { AppGroup.defaults.set(Date.now.addingTimeInterval(seconds), forKey: key(id)) }
    static func hide(_ id: UUID) { AppGroup.defaults.removeObject(forKey: key(id)) }
}
