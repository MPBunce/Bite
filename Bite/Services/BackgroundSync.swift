import SwiftUI
import SwiftData
import WidgetKit

/// Invisible view that keeps Apple Health and the widgets in step with the diary.
/// It watches the last week of data and only re-syncs days that actually changed.
struct BackgroundSync: View {
    let profile: UserProfile

    @Environment(HealthManager.self) private var health
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Query private var recentFoods: [FoodEntry]
    @Query private var recentWater: [WaterEntry]
    @Query private var recentExercise: [ExerciseEntry]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @State private var syncedSignatures: [Date: String] = [:]

    init(profile: UserProfile) {
        self.profile = profile
        let since = Date.now.startOfDay.adding(days: -7)
        _recentFoods = Query(filter: #Predicate<FoodEntry> { $0.date >= since })
        _recentWater = Query(filter: #Predicate<WaterEntry> { $0.date >= since })
        _recentExercise = Query(filter: #Predicate<ExerciseEntry> { $0.date >= since })
    }

    private struct SyncKey: Equatable {
        let enabled: Bool
        let signatures: [Date: String]
    }

    /// A cheap fingerprint per day; when it changes, that day is re-written to Health.
    private var signatures: [Date: String] {
        var result: [Date: String] = [:]
        for (day, foods) in Dictionary(grouping: recentFoods, by: \.date.startOfDay) {
            let n = foods.reduce(Nutrients.zero) { $0 + $1.nutrients }
            result[day] = "f\(foods.count)-\(Int(n.calories))-\(Int(n.protein))-\(Int(n.carbs))-\(Int(n.fat))"
        }
        for (day, water) in Dictionary(grouping: recentWater, by: \.date.startOfDay) {
            result[day, default: ""] += "|w\(Int(water.reduce(0) { $0 + $1.cups } * 100))"
        }
        return result
    }

    private var weightSignature: String {
        "\(weights.count)-\(weights.last?.pounds ?? 0)-\(weights.last?.date.timeIntervalSince1970 ?? 0)"
    }

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Import workouts + outside weigh-ins when Health is turned on and each time the app opens.
            .task(id: health.isEnabled) {
                syncedSignatures = [:]
                await health.importFromHealth(context: context, profile: profile)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await health.importFromHealth(context: context, profile: profile) }
                }
                if phase == .background { writeWidgetSnapshot() }
            }
            // Debounced diary → Health sync for changed days only.
            .task(id: SyncKey(enabled: health.isEnabled, signatures: signatures)) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                let current = signatures
                let changedDays = Set(current.keys).union(syncedSignatures.keys)
                    .filter { current[$0] != syncedSignatures[$0] }
                for day in changedDays.sorted() {
                    await health.syncDay(day,
                                         foods: recentFoods.filter { $0.date.startOfDay == day },
                                         water: recentWater.filter { $0.date.startOfDay == day })
                }
                syncedSignatures = current
                writeWidgetSnapshot()
            }
            .task(id: weightSignature) {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                await health.syncWeights(weights)
                writeWidgetSnapshot()
            }
            .task(id: recentExercise.count) { writeWidgetSnapshot() }
    }

    /// Today's numbers for the Home/Lock Screen widgets.
    private func writeWidgetSnapshot() {
        let today = Date.now.startOfDay
        let foods = recentFoods.filter { $0.date >= today }.reduce(Nutrients.zero) { $0 + $1.nutrients }
        let burned = recentExercise.filter { $0.date >= today }.reduce(0) { $0 + $1.caloriesBurned }
        let water = recentWater.filter { $0.date >= today }.reduce(0) { $0 + $1.cups }
        let snapshot = WidgetSnapshot(
            date: .now,
            calorieGoal: profile.calorieGoal,
            foodCalories: foods.calories,
            exerciseCalories: burned,
            carbs: foods.carbs, carbsGoal: profile.carbsGoal,
            fat: foods.fat, fatGoal: profile.fatGoal,
            protein: foods.protein, proteinGoal: profile.proteinGoal,
            waterText: "\(profile.waterUnit.number(water)) / \(profile.waterUnit.format(profile.waterGoal))",
            waterProgress: profile.waterGoal > 0 ? water / profile.waterGoal : 0)
        snapshot.save()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
