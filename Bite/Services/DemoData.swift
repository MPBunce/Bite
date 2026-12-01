#if DEBUG
import Foundation
import SwiftData

/// Fills the app with two weeks of realistic data for App Store screenshots.
/// Debug builds only. Launch with:  xcrun simctl launch <device> com.mpbunce.Bite -demoData
enum DemoData {
    private typealias Plan = [(String, Double)]

    private static let breakfasts: [Plan] = [
        [("Greek yogurt, plain nonfat", 1), ("Blueberries", 0.75), ("Rolled oats, dry", 1), ("Latte, 2% milk", 1)],
        [("Egg, large", 2), ("Whole wheat bread", 2), ("Avocado", 1), ("Coffee, black", 1)],
    ]
    private static let lunches: [Plan] = [
        [("Chicken breast, grilled", 1), ("Mixed salad greens", 1), ("Olive oil", 0.5), ("Hummus", 1)],
        [("Turkey sandwich", 1), ("Apple", 1)],
    ]
    private static let dinners: [Plan] = [
        [("Salmon, baked", 1.5), ("Sweet potato, baked", 1), ("Green beans", 1)],
        [("Chicken breast, grilled", 1.5), ("Brown rice, cooked", 1), ("Broccoli", 1.5)],
        [("Pasta, cooked", 1.5), ("Ground beef 85/15, cooked", 1), ("Tomato", 1)],
    ]
    private static let snacks: [Plan] = [
        [("Almonds", 1)],
        [("Protein bar", 1)],
        [("Dark chocolate", 0.5), ("Apple", 1)],
    ]

    @MainActor
    static func seedIfRequested(_ context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains("-demoData") else { return }

        // Start clean.
        try? context.delete(model: FoodEntry.self)
        try? context.delete(model: ExerciseEntry.self)
        try? context.delete(model: WaterEntry.self)
        try? context.delete(model: WeightEntry.self)
        try? context.delete(model: SavedMeal.self)

        let profile = (try? context.fetch(FetchDescriptor<UserProfile>()).first) ?? {
            let p = UserProfile(); context.insert(p); return p
        }()
        profile.hasOnboarded = true
        profile.sex = .male; profile.age = 32; profile.heightInches = 70
        profile.startWeight = 186; profile.currentWeight = 178.4; profile.goalWeight = 170
        profile.weeklyGoal = -1; profile.activity = .light
        profile.weightUnit = .lb; profile.waterUnit = .cups; profile.waterGoal = 8
        profile.useCustomCalories = false

        let foods = (try? context.fetch(FetchDescriptor<Food>())) ?? []
        let byName = Dictionary(foods.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

        func log(_ plan: Plan, _ meal: Meal, _ day: Date) {
            for (name, servings) in plan {
                guard let food = byName[name] else { continue }
                let entry = FoodEntry(food: food, servings: servings, meal: meal, date: day)
                entry.createdAt = day.addingTimeInterval(TimeInterval(meal == .breakfast ? 8 : meal == .lunch ? 12 : meal == .dinner ? 18 : 15) * 3600)
                context.insert(entry)
                food.lastUsed = entry.createdAt
                food.useCount += 1
            }
        }

        let today = Date.now.startOfDay
        for back in (1...29).reversed() {
            let day = today.adding(days: -back)
            log(breakfasts[back % breakfasts.count], .breakfast, day)
            log(lunches[back % lunches.count], .lunch, day)
            log(dinners[back % dinners.count], .dinner, day)
            log(snacks[back % snacks.count], .snacks, day)
            for _ in 0..<(5 + back % 4) { context.insert(WaterEntry(date: day)) }
            if back % 2 == 0 {
                context.insert(ExerciseEntry(date: day, name: back % 4 == 0 ? "Running (6 mph)" : "Weight lifting",
                                             minutes: back % 4 == 0 ? 30 : 45,
                                             caloriesBurned: back % 4 == 0 ? 334 : 214))
            }
        }

        // Today: a realistic midday snapshot.
        log(breakfasts[0], .breakfast, today)
        log(lunches[0], .lunch, today)
        log(snacks[0], .snacks, today)
        for _ in 0..<5 { context.insert(WaterEntry(date: today)) }
        context.insert(ExerciseEntry(date: today, name: "Running (6 mph)", minutes: 30, caloriesBurned: 334))

        // A gently falling weight trend.
        let weights: [Double] = [186, 185.2, 184.6, 184.8, 183.4, 182.6, 182.9, 181.5, 180.8, 180.2, 179.6, 178.9, 178.4]
        for (i, pounds) in weights.enumerated() {
            let day = today.adding(days: -(weights.count - 1 - i) * 3).addingTimeInterval(7 * 3600)
            context.insert(WeightEntry(date: day, pounds: pounds))
        }

        // Saved meals and a favorite or two.
        context.insert(SavedMeal(name: "Usual Breakfast", items: breakfasts[0].compactMap { name, s in
            byName[name].map { MealItem(food: $0, servings: s) } }))
        context.insert(SavedMeal(name: "Post-Workout", items: [("Whey protein powder", 1.0), ("Banana", 1.0)].compactMap { name, s in
            byName[name].map { MealItem(food: $0, servings: s) } }))
        byName["Salmon, baked"]?.isFavorite = true
        byName["Greek yogurt, plain nonfat"]?.isFavorite = true

        UserDefaults.standard.set(true, forKey: "debugPlusUnlocked")
        try? context.save()
    }
}
#endif
