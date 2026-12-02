import Foundation
import HealthKit
import SwiftData

/// Two-way Apple Health sync.
/// - Writes: food energy + nutrients, water and weigh-ins logged in Bite.
/// - Reads: workouts (become exercise entries) and weigh-ins from other apps/scales.
/// Bite rewrites its *own* samples per day, so edits and deletes in the diary stay in sync.
@MainActor
@Observable
final class HealthManager {
    private let store = HKHealthStore()

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    var isEnabled = UserDefaults.standard.bool(forKey: "healthSyncEnabled") {
        didSet { UserDefaults.standard.set(isEnabled, forKey: "healthSyncEnabled") }
    }

    private(set) var lastSync: Date?
    var errorMessage: String?

    private static let foodTypes: [(HKQuantityTypeIdentifier, HKUnit, KeyPath<Nutrients, Double>, Double)] = [
        (.dietaryEnergyConsumed, .kilocalorie(), \.calories, 1),
        (.dietaryProtein, .gram(), \.protein, 1),
        (.dietaryCarbohydrates, .gram(), \.carbs, 1),
        (.dietaryFatTotal, .gram(), \.fat, 1),
        (.dietaryFiber, .gram(), \.fiber, 1),
        (.dietarySugar, .gram(), \.sugar, 1),
        (.dietarySodium, .gramUnit(with: .milli), \.sodium, 1),
    ]

    private var shareTypes: Set<HKSampleType> {
        var types = Set(Self.foodTypes.map { HKQuantityType($0.0) as HKSampleType })
        types.insert(HKQuantityType(.dietaryWater))
        types.insert(HKQuantityType(.bodyMass))
        return types
    }

    private var readTypes: Set<HKObjectType> {
        [HKQuantityType(.bodyMass), HKObjectType.workoutType(), HKQuantityType(.activeEnergyBurned),
         HKQuantityType(.stepCount)]
    }

    // MARK: - Setup

    /// People who declined some Health permissions shouldn't get an alert on every sync.
    private func report(_ error: Error) {
        if let hkError = error as? HKError,
           hkError.code == .errorAuthorizationDenied || hkError.code == .errorAuthorizationNotDetermined {
            return
        }
        errorMessage = error.localizedDescription
    }

    func enable() async {
        guard isAvailable else {
            errorMessage = "Apple Health isn't available on this device."
            return
        }
        do {
            try await store.requestAuthorization(toShare: shareTypes, read: readTypes)
            isEnabled = true
        } catch {
            report(error)
        }
    }

    // MARK: - Writing

    /// Replaces Bite's food and water samples for one day with what's in the diary.
    func syncDay(_ day: Date, foods: [FoodEntry], water: [WaterEntry]) async {
        guard isEnabled, isAvailable else { return }
        let start = day.startOfDay, end = start.adding(days: 1)
        let ours = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: start, end: end),
        ])

        var samples: [HKQuantitySample] = []
        for entry in foods {
            let time = sampleTime(for: entry.createdAt, on: start)
            let n = entry.nutrients
            for (id, unit, keyPath, _) in Self.foodTypes {
                let value = n[keyPath: keyPath]
                guard value > 0 else { continue }
                samples.append(HKQuantitySample(
                    type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value),
                    start: time, end: time,
                    metadata: [HKMetadataKeyFoodType: entry.name, "BiteMeal": entry.meal.title]))
            }
        }
        for glass in water {
            let time = sampleTime(for: glass.createdAt, on: start)
            samples.append(HKQuantitySample(
                type: HKQuantityType(.dietaryWater),
                quantity: HKQuantity(unit: .literUnit(with: .milli), doubleValue: glass.cups * 236.588),
                start: time, end: time))
        }

        do {
            for type in Self.foodTypes.map({ HKQuantityType($0.0) }) + [HKQuantityType(.dietaryWater)] {
                _ = try await store.deleteObjects(of: type, predicate: ours)
            }
            if !samples.isEmpty { try await store.save(samples) }
            lastSync = .now
        } catch {
            report(error)
        }
    }

    /// Replaces Bite's weigh-ins in Health with Bite's own (non-imported) weigh-ins from the last 60 days.
    func syncWeights(_ weights: [WeightEntry]) async {
        guard isEnabled, isAvailable else { return }
        let since = Date.now.startOfDay.adding(days: -60)
        let ours = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForObjects(from: HKSource.default()),
            HKQuery.predicateForSamples(withStart: since, end: .distantFuture),
        ])
        let samples = weights
            .filter { $0.healthID == nil && $0.date >= since }
            .map { w in
                HKQuantitySample(type: HKQuantityType(.bodyMass),
                                 quantity: HKQuantity(unit: .pound(), doubleValue: w.pounds),
                                 start: w.date, end: w.date)
            }
        do {
            _ = try await store.deleteObjects(of: HKQuantityType(.bodyMass), predicate: ours)
            if !samples.isEmpty { try await store.save(samples) }
        } catch {
            report(error)
        }
    }

    /// Past days have no real time, so put their samples at noon.
    private func sampleTime(for created: Date, on dayStart: Date) -> Date {
        created >= dayStart && created < dayStart.adding(days: 1) ? created : dayStart.addingTimeInterval(12 * 3600)
    }

    // MARK: - Reading

    /// Imports the last week of workouts and the last 60 days of outside weigh-ins.
    func importFromHealth(context: ModelContext, profile: UserProfile) async {
        guard isEnabled, isAvailable else { return }
        do {
            try await importWorkouts(context: context)
            try await importWeights(context: context)
            if profile.useActivityCalories {
                try await importActivity(context: context)
            }
            syncCurrentWeight(profile: profile, context: context)
        } catch {
            report(error)
        }
    }

    /// Daily steps and active calories for the last week (today included).
    func importActivity(context: ModelContext) async throws {
        guard isEnabled, isAvailable else { return }
        let since = Date.now.startOfDay.adding(days: -6)
        async let steps = dailySums(.stepCount, unit: .count(), since: since)
        async let active = dailySums(.activeEnergyBurned, unit: .kilocalorie(), since: since)
        let (stepsByDay, activeByDay) = try await (steps, active)

        let existing = (try? context.fetch(FetchDescriptor<ActivityDay>(predicate: #Predicate { $0.date >= since }))) ?? []
        var byDay = Dictionary(existing.map { ($0.date.startOfDay, $0) }, uniquingKeysWith: { a, _ in a })
        for day in Set(stepsByDay.keys).union(activeByDay.keys) {
            let record = byDay[day] ?? {
                let new = ActivityDay(date: day)
                context.insert(new)
                return new
            }()
            record.steps = stepsByDay[day] ?? 0
            record.activeCalories = activeByDay[day] ?? 0
            record.updatedAt = .now
            byDay[day] = record
        }
    }

    /// Turning the feature off removes imported activity so totals go back to logged workouts only.
    func clearActivity(context: ModelContext) {
        try? context.delete(model: ActivityDay.self)
    }

    private func dailySums(_ id: HKQuantityTypeIdentifier, unit: HKUnit, since: Date) async throws -> [Date: Double] {
        let type = HKQuantityType(id)
        let descriptor = HKStatisticsCollectionQueryDescriptor(
            predicate: .quantitySample(type: type, predicate: HKQuery.predicateForSamples(withStart: since, end: nil)),
            options: .cumulativeSum,
            anchorDate: since,
            intervalComponents: DateComponents(day: 1))
        let collection = try await descriptor.result(for: store)
        var result: [Date: Double] = [:]
        collection.enumerateStatistics(from: since, to: .now) { statistics, _ in
            if let sum = statistics.sumQuantity() {
                result[statistics.startDate.startOfDay] = sum.doubleValue(for: unit)
            }
        }
        return result
    }

    private func importWorkouts(context: ModelContext) async throws {
        let since = Date.now.startOfDay.adding(days: -7)
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.workout(HKQuery.predicateForSamples(withStart: since, end: nil))],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let workouts = try await descriptor.result(for: store)
        let existing = Set(((try? context.fetch(FetchDescriptor<ExerciseEntry>())) ?? []).compactMap(\.healthID))

        for workout in workouts where !existing.contains(workout.uuid.uuidString) {
            let calories = workout.statistics(for: HKQuantityType(.activeEnergyBurned))?
                .sumQuantity()?.doubleValue(for: .kilocalorie()) ?? 0
            let entry = ExerciseEntry(date: workout.startDate,
                                      name: Self.name(for: workout.workoutActivityType),
                                      minutes: Int((workout.duration / 60).rounded()),
                                      caloriesBurned: calories)
            entry.healthID = workout.uuid.uuidString
            context.insert(entry)
        }
    }

    private func importWeights(context: ModelContext) async throws {
        let since = Date.now.startOfDay.adding(days: -60)
        let notOurs = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: since, end: nil),
            NSCompoundPredicate(notPredicateWithSubpredicate: HKQuery.predicateForObjects(from: HKSource.default())),
        ])
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.quantitySample(type: HKQuantityType(.bodyMass), predicate: notOurs)],
            sortDescriptors: [SortDescriptor(\.startDate)])
        let samples = try await descriptor.result(for: store)
        let existing = Set(((try? context.fetch(FetchDescriptor<WeightEntry>())) ?? []).compactMap(\.healthID))

        for sample in samples where !existing.contains(sample.uuid.uuidString) {
            let entry = WeightEntry(date: sample.startDate, pounds: sample.quantity.doubleValue(for: .pound()))
            entry.healthID = sample.uuid.uuidString
            context.insert(entry)
        }
    }

    private static func name(for type: HKWorkoutActivityType) -> String {
        switch type {
        case .walking: "Walking"
        case .running: "Running"
        case .cycling: "Cycling"
        case .swimming: "Swimming"
        case .hiking: "Hiking"
        case .yoga: "Yoga"
        case .pilates: "Pilates"
        case .elliptical: "Elliptical"
        case .rowing: "Rowing"
        case .stairClimbing, .stairs: "Stair Climbing"
        case .traditionalStrengthTraining, .functionalStrengthTraining: "Strength Training"
        case .highIntensityIntervalTraining: "HIIT"
        case .dance, .cardioDance, .socialDance: "Dancing"
        case .basketball: "Basketball"
        case .soccer: "Soccer"
        case .tennis: "Tennis"
        case .golf: "Golf"
        case .coreTraining: "Core Training"
        case .mixedCardio: "Cardio"
        default: "Workout"
        }
    }
}
