import Foundation
import SwiftData

enum Sex: String, CaseIterable, Identifiable {
    case male, female
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum ActivityLevel: String, CaseIterable, Identifiable {
    case sedentary, light, active, veryActive

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sedentary: "Not Very Active"
        case .light: "Lightly Active"
        case .active: "Active"
        case .veryActive: "Very Active"
        }
    }

    var detail: String {
        switch self {
        case .sedentary: "Mostly sitting (desk job, little walking)"
        case .light: "On your feet part of the day (teacher, retail)"
        case .active: "Physically active most of the day (server, nurse)"
        case .veryActive: "Heavy physical work (construction, trainer)"
        }
    }

    var icon: String {
        switch self {
        case .sedentary: "chair.lounge.fill"
        case .light: "figure.walk"
        case .active: "figure.run"
        case .veryActive: "figure.strengthtraining.traditional"
        }
    }

    /// TDEE multiplier applied to BMR.
    var multiplier: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .active: 1.55
        case .veryActive: 1.725
        }
    }
}

enum WeeklyGoal {
    static let loseOptions: [Double] = [-0.5, -1, -1.5, -2]
    static let gainOptions: [Double] = [0.5, 1]
    static let all: [Double] = [-2, -1.5, -1, -0.5, 0, 0.5, 1]

    static func label(_ value: Double, unit: WeightUnit = .lb) -> String {
        if value == 0 { return "Maintain weight" }
        // 2 decimals so kg shows the real rate (1 lb = 0.45 kg, not "0.5 kg").
        let amount = unit.fromPounds(abs(value)).formatted(.number.precision(.fractionLength(0...2)))
        return "\(value < 0 ? "Lose" : "Gain") \(amount) \(unit.symbol) per week"
    }
}

/// Single-row model holding the user's body stats and goals.
@Model
final class UserProfile {
    var hasOnboarded: Bool = false
    var createdAt: Date = Date.now
    var sexRaw: String = Sex.male.rawValue
    var age: Int = 30
    var heightInches: Double = 70
    var startWeight: Double = 180
    var currentWeight: Double = 180
    var goalWeight: Double = 170
    /// Pounds per week; negative = lose.
    var weeklyGoal: Double = -1
    var activityRaw: String = ActivityLevel.light.rawValue
    var carbsPercent: Int = 50
    var proteinPercent: Int = 20
    var fatPercent: Int = 30
    /// Daily water goal, stored in US cups.
    var waterGoal: Double = 8
    var useCustomCalories: Bool = false
    /// Earn calories from Apple Health steps/activity. The goal then starts from a
    /// resting baseline instead of the activity-level multiplier.
    var useActivityCalories: Bool = false
    /// Daily minimum (fiber) and limits (sugar, sodium).
    var fiberGoal: Double = 30
    var sugarGoal: Double = 50
    var sodiumGoal: Double = 2300
    /// Per-meal calorie targets as % of the daily goal (Breakfast, Lunch, Dinner, Snacks).
    var mealTargetsEnabled: Bool = false
    var mealTargetsRaw: String = "25,35,30,10"
    var customCalories: Int = 2000
    /// Plus: different calorie targets per weekday (e.g. more on training days).
    var weekdayGoalsEnabled: Bool = false
    /// Calorie offsets Sunday…Saturday, comma-separated (SwiftData-friendly).
    var weekdayAdjustmentsRaw: String = "0,0,0,0,0,0,0"
    /// Count carbs minus fiber (keto turns this on).
    var useNetCarbs: Bool = false
    /// Flag foods outside the whole-food rule (see `WholeFoods`).
    var wholeFoodsOnly: Bool = false
    var fastingRaw: String = FastingPlan.off.rawValue
    /// 5:2 low-calorie days, as `Calendar` weekday - 1 (0 = Sunday), comma-separated.
    var fastingLowDaysRaw: String = "1,4"
    /// "Start fast now", for food that wasn't logged.
    var fastStartedAt: Date?
    var weightUnitRaw: String = WeightUnit.lb.rawValue
    var waterUnitRaw: String = WaterUnit.cups.rawValue

    init() {
        // Sensible defaults for people outside the US.
        if Locale.current.prefersMetric {
            weightUnitRaw = WeightUnit.kg.rawValue
            waterUnitRaw = WaterUnit.ml.rawValue
            waterGoal = WaterUnit.ml.toCups(2000)
        }
    }

    var weightUnit: WeightUnit {
        get { WeightUnit(rawValue: weightUnitRaw) ?? .lb }
        set { weightUnitRaw = newValue.rawValue }
    }

    var waterUnit: WaterUnit {
        get { WaterUnit(rawValue: waterUnitRaw) ?? .cups }
        set { waterUnitRaw = newValue.rawValue }
    }

    var sex: Sex {
        get { Sex(rawValue: sexRaw) ?? .male }
        set { sexRaw = newValue.rawValue }
    }

    var activity: ActivityLevel {
        get { ActivityLevel(rawValue: activityRaw) ?? .light }
        set { activityRaw = newValue.rawValue }
    }

    /// Mifflin-St Jeor basal metabolic rate.
    var bmr: Double {
        let kg = currentWeight * 0.453592
        let cm = heightInches * 2.54
        return 10 * kg + 6.25 * cm - 5 * Double(age) + (sex == .male ? 5 : -161)
    }

    var maintenanceCalories: Double {
        bmr * (useActivityCalories ? ActivityLevel.sedentary.multiplier : activity.multiplier)
    }

    /// 1 lb of fat ≈ 3,500 kcal, so 1 lb/week ≈ 500 kcal/day.
    var recommendedCalories: Int {
        let raw = maintenanceCalories + weeklyGoal * 500
        let floor = sex == .male ? 1500 : 1200
        return max(floor, Int((raw / 10).rounded()) * 10)
    }

    /// Goal before any per-weekday adjustment.
    var baseCalorieGoal: Int { useCustomCalories ? customCalories : recommendedCalories }

    /// Offsets indexed by `Calendar` weekday - 1 (0 = Sunday).
    var weekdayAdjustments: [Int] {
        get {
            let values = weekdayAdjustmentsRaw.split(separator: ",").map { Int($0) ?? 0 }
            return values.count == 7 ? values : Array(repeating: 0, count: 7)
        }
        set { weekdayAdjustmentsRaw = newValue.map(String.init).joined(separator: ",") }
    }

    func calorieGoal(on date: Date) -> Int {
        if isLowCalorieDay(date) { return lowDayCalories }
        guard weekdayGoalsEnabled else { return baseCalorieGoal }
        let index = Calendar.current.component(.weekday, from: date) - 1
        return max(1000, baseCalorieGoal + weekdayAdjustments[index])
    }

    /// Today's goal.
    var calorieGoal: Int { calorieGoal(on: .now) }

    var carbsGoal: Double { Double(calorieGoal) * Double(carbsPercent) / 100 / 4 }
    var proteinGoal: Double { Double(calorieGoal) * Double(proteinPercent) / 100 / 4 }
    var fatGoal: Double { Double(calorieGoal) * Double(fatPercent) / 100 / 9 }
    var macroPercentTotal: Int { carbsPercent + proteinPercent + fatPercent }

    // MARK: Diet and fasting

    var diet: DietPlan { DietPlan.matching(carbs: carbsPercent, protein: proteinPercent, fat: fatPercent) }

    /// Fills in the preset's macros. Keto counts net carbs; the others don't.
    func apply(_ plan: DietPlan) {
        guard let split = plan.split else { return }
        carbsPercent = split.carbs; proteinPercent = split.protein; fatPercent = split.fat
        useNetCarbs = plan == .keto
    }

    var fasting: FastingPlan {
        get { FastingPlan(rawValue: fastingRaw) ?? .off }
        set { fastingRaw = newValue.rawValue }
    }

    var fastingLowDays: Set<Int> {
        get { Set(fastingLowDaysRaw.split(separator: ",").compactMap { Int($0) }.filter { (0..<7).contains($0) }) }
        set { fastingLowDaysRaw = newValue.sorted().map(String.init).joined(separator: ",") }
    }

    /// The 5:2 low-day target: about a quarter of maintenance, commonly 500 for women and 600 for men.
    var lowDayCalories: Int { sex == .male ? 600 : 500 }

    func isLowCalorieDay(_ date: Date) -> Bool {
        fasting == .fiveTwo && fastingLowDays.contains(Calendar.current.component(.weekday, from: date) - 1)
    }

    // MARK: Nutrient goals

    var mealTargetPercents: [Int] {
        get {
            let values = mealTargetsRaw.split(separator: ",").map { Int($0) ?? 0 }
            return values.count == Meal.allCases.count ? values : [25, 35, 30, 10]
        }
        set { mealTargetsRaw = newValue.map(String.init).joined(separator: ",") }
    }

    func mealPercent(_ meal: Meal) -> Int {
        mealTargetPercents[Meal.allCases.firstIndex(of: meal) ?? 0]
    }

    /// Calorie target for one meal on a given day (respects weekday goals).
    func mealTarget(_ meal: Meal, on date: Date) -> Int {
        Int((Double(calorieGoal(on: date)) * Double(mealPercent(meal)) / 100).rounded())
    }
}
