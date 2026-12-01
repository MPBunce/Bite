import Foundation

/// Today's numbers, written by the app and read by the widgets through the shared App Group.
struct WidgetSnapshot: Codable {
    static let appGroup = "group.com.mpbunce.Bite"
    private static let key = "widgetSnapshot"

    var date: Date
    var calorieGoal: Int
    var foodCalories: Double
    var exerciseCalories: Double
    var carbs: Double
    var carbsGoal: Double
    var fat: Double
    var fatGoal: Double
    var protein: Double
    var proteinGoal: Double
    var waterText: String
    var waterProgress: Double

    var remaining: Double { Double(calorieGoal) - foodCalories + exerciseCalories }

    /// Share of today's budget eaten so far (0…1+).
    var progress: Double {
        let budget = Double(calorieGoal) + exerciseCalories
        return budget > 0 ? foodCalories / budget : 0
    }

    /// After midnight the old totals no longer apply: start the day fresh.
    func current(at now: Date = .now) -> WidgetSnapshot {
        guard !Calendar.current.isDate(date, inSameDayAs: now) else { return self }
        var fresh = self
        fresh.date = now
        fresh.foodCalories = 0; fresh.exerciseCalories = 0
        fresh.carbs = 0; fresh.fat = 0; fresh.protein = 0
        fresh.waterProgress = 0
        fresh.waterText = "0"
        return fresh
    }

    func save() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Self.appGroup)?.set(data, forKey: Self.key)
    }

    static func load() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: appGroup)?.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static let placeholder = WidgetSnapshot(
        date: .now, calorieGoal: 2000, foodCalories: 1240, exerciseCalories: 210,
        carbs: 140, carbsGoal: 250, fat: 42, fatGoal: 67, protein: 88, proteinGoal: 100,
        waterText: "5 / 8 cups", waterProgress: 0.62)
}

/// Deep links shared by the app and its widgets.
enum BiteLink: String {
    case logFood = "log-food"
    case scan
    case addWater = "add-water"
    case diary

    var url: URL { URL(string: "bite://\(rawValue)")! }

    init?(url: URL) {
        guard url.scheme == "bite", let host = url.host() else { return nil }
        self.init(rawValue: host)
    }
}
