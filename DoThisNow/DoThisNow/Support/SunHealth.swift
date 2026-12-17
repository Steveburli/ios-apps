import Foundation
import HealthKit

/// Reads the Apple Watch's "Time in Daylight" from Apple Health, read-only,
/// for the sunlight card. Needs the HealthKit capability on the app; until a
/// build has it, every read quietly returns nil and the card works as before.
@Observable
@MainActor
final class SunHealth {
    static let shared = SunHealth()

    /// Plain words for Settings when the Watch's daylight can't be read.
    private(set) var problem: String?
    @ObservationIgnored private let store = HKHealthStore()
    @ObservationIgnored private var asked = false

    private var daylight: HKQuantityType { HKQuantityType(.timeInDaylight) }

    /// Asks once per launch; iOS only shows its sheet the first time.
    func ready() async -> Bool {
        guard HKHealthStore.isHealthDataAvailable() else {
            problem = "Apple Health isn’t available on this device."
            return false
        }
        if asked { return problem == nil }
        asked = true
        do {
            try await store.requestAuthorization(toShare: [], read: [daylight])
            problem = nil
            return true
        } catch {
            problem = "This build can’t read Apple Health yet. Your timer and ticks still count."
            return false
        }
    }

    /// Minutes the Watch saw in daylight between two times, or nil if Health can't be read.
    func minutes(from start: Date, to end: Date) async -> Int? {
        guard end > start, await ready() else { return nil }
        let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
        let type = daylight
        return await withCheckedContinuation { continuation in
            let query = HKStatisticsQuery(quantityType: type, quantitySamplePredicate: predicate, options: .cumulativeSum) { _, stats, error in
                if let error = error as? HKError, error.code == .errorNoData {
                    continuation.resume(returning: 0)
                } else if error != nil {
                    continuation.resume(returning: nil)
                } else {
                    let value = stats?.sumQuantity()?.doubleValue(for: .minute()) ?? 0
                    continuation.resume(returning: Int(value.rounded()))
                }
            }
            store.execute(query)
        }
    }
}
