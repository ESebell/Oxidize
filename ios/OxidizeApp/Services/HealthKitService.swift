import Foundation
import HealthKit

final class HealthKitService: Sendable {
    static let shared = HealthKitService()

    private let store = HKHealthStore()

    private let bodyMassType = HKQuantityType(.bodyMass)
    private let activeEnergyType = HKQuantityType(.activeEnergyBurned)
    private let workoutType = HKWorkoutType.workoutType()

    var isAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    // MARK: - Authorization

    /// Share and read sets are requested together in ONE call. On iOS 27 a separate
    /// share-only request reset read access for the workout and effort types.
    private var shareTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = [bodyMassType, activeEnergyType, workoutType]
        if #available(iOS 18.0, *) {
            types.insert(HKQuantityType(.workoutEffortScore))
        }
        return types
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = [bodyMassType, workoutType]
        if #available(iOS 18.0, *) {
            types.insert(HKQuantityType(.workoutEffortScore))
        }
        return types
    }

    func requestAuthorization() async {
        guard isAvailable else { return }

        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
        } catch {
            print("[HealthKit] Authorization failed: \(error)")
        }
    }

    /// Shows the permission sheet only when some type has not been asked for yet
    /// (first launch, or after an update that adds a type).
    func requestAuthorizationIfNeeded() async {
        guard isAvailable else { return }

        do {
            let status = try await store.statusForAuthorizationRequest(toShare: shareTypes, read: readTypes)
            if status == .shouldRequest {
                await requestAuthorization()
            }
        } catch {
            print("[HealthKit] Authorization status failed: \(error)")
        }
    }

    // MARK: - Status

    enum HealthStatus {
        case notDetermined
        case authorized
        case partiallyAuthorized
        case denied
    }

    func healthStatus() -> HealthStatus {
        guard isAvailable else { return .notDetermined }

        let types: [HKSampleType] = [bodyMassType, activeEnergyType, workoutType]
        var authorized = 0
        var denied = 0
        var undetermined = 0

        for type in types {
            switch store.authorizationStatus(for: type) {
            case .sharingAuthorized: authorized += 1
            case .sharingDenied: denied += 1
            case .notDetermined: undetermined += 1
            @unknown default: undetermined += 1
            }
        }

        if undetermined == types.count { return .notDetermined }
        if authorized == types.count { return .authorized }
        if denied == types.count { return .denied }
        return .partiallyAuthorized
    }

    // MARK: - Bodyweight

    func fetchLatestBodyweight() async -> (weight: Double, date: Date)? {
        guard isAvailable else { return nil }

        let sortDescriptor = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)

        return await withCheckedContinuation { continuation in
            let query = HKSampleQuery(
                sampleType: bodyMassType,
                predicate: nil,
                limit: 1,
                sortDescriptors: [sortDescriptor]
            ) { _, results, error in
                guard let sample = results?.first as? HKQuantitySample, error == nil else {
                    continuation.resume(returning: nil)
                    return
                }
                let kg = sample.quantity.doubleValue(for: .gramUnit(with: .kilo))
                continuation.resume(returning: (kg, sample.startDate))
            }
            store.execute(query)
        }
    }

    func saveBodyweight(_ kg: Double) async {
        guard isAvailable else { return }

        let quantity = HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg)
        let sample = HKQuantitySample(
            type: bodyMassType,
            quantity: quantity,
            start: Date(),
            end: Date()
        )

        do {
            try await store.save(sample)
        } catch {
            print("[HealthKit] Save bodyweight failed: \(error)")
        }
    }

    // MARK: - Workout

    func saveWorkout(
        name: String,
        start: Date,
        end: Date,
        calories: Double,
        rpe: Int?
    ) async {
        guard isAvailable else { return }

        let metadata: [String: Any] = [
            HKMetadataKeyWorkoutBrandName: "Oxidize"
        ]

        let config = HKWorkoutConfiguration()
        config.activityType = .traditionalStrengthTraining

        let builder = HKWorkoutBuilder(healthStore: store, configuration: config, device: nil)

        do {
            try await builder.beginCollection(at: start)

            let energySample = HKQuantitySample(
                type: activeEnergyType,
                quantity: HKQuantity(unit: .kilocalorie(), doubleValue: calories),
                start: start,
                end: end
            )
            try await builder.addSamples([energySample])

            try await builder.endCollection(at: end)
            try await builder.addMetadata(metadata)
            let workout = try await builder.finishWorkout()

            if let workout, let rpe {
                await saveEffort(rpe, for: workout, start: start, end: end)
            }
        } catch {
            print("[HealthKit] Save workout failed: \(error)")
        }
    }

    /// Relates an effort score (1–10) to the workout. Without it the workout
    /// does not count towards training load on Apple Watch.
    private func saveEffort(_ rpe: Int, for workout: HKWorkout, start: Date, end: Date) async {
        guard #available(iOS 18.0, *) else { return }

        let sample = HKQuantitySample(
            type: HKQuantityType(.workoutEffortScore),
            quantity: HKQuantity(unit: .appleEffortScore(), doubleValue: Double(min(max(rpe, 1), 10))),
            start: start,
            end: end
        )

        do {
            try await store.relateWorkoutEffortSample(sample, with: workout, activity: nil)
        } catch {
            print("[HealthKit] Save effort failed: \(error)")
        }
    }
}
