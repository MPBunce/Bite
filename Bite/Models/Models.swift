import Foundation
import SwiftData

// MARK: - Nutrients

struct Nutrients: Hashable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double

    static let zero = Nutrients(calories: 0, protein: 0, carbs: 0, fat: 0)

    static func + (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
        Nutrients(calories: lhs.calories + rhs.calories,
                  protein: lhs.protein + rhs.protein,
                  carbs: lhs.carbs + rhs.carbs,
                  fat: lhs.fat + rhs.fat)
    }

    static func * (lhs: Nutrients, factor: Double) -> Nutrients {
        Nutrients(calories: lhs.calories * factor,
                  protein: lhs.protein * factor,
                  carbs: lhs.carbs * factor,
                  fat: lhs.fat * factor)
    }
}

// MARK: - Meal

enum Meal: String, CaseIterable, Identifiable, Codable {
    case breakfast, lunch, dinner, snacks

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .breakfast: "sunrise.fill"
        case .lunch: "sun.max.fill"
        case .dinner: "moon.stars.fill"
        case .snacks: "carrot.fill"
        }
    }

    /// Best guess at which meal the user is logging, based on the time of day.
    static func suggested(for date: Date = .now) -> Meal {
        switch Calendar.current.component(.hour, from: date) {
        case 4..<11: .breakfast
        case 11..<15: .lunch
        case 17..<21: .dinner
        default: .snacks
        }
    }
}

// MARK: - Food (the database / library)

@Model
final class Food {
    var name: String
    var brand: String
    var servingSize: Double
    var servingUnit: String
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    var isCustom: Bool
    var isFavorite: Bool = false
    var lastUsed: Date?
    var useCount: Int = 0
    /// UPC / EAN code for packaged foods, so a re-scan finds it locally.
    var barcode: String?
    /// USDA FoodData Central ID for generic foods saved from USDA search.
    var usdaID: Int?

    init(name: String, brand: String = "", servingSize: Double, servingUnit: String,
         calories: Double, protein: Double, carbs: Double, fat: Double, isCustom: Bool) {
        self.name = name
        self.brand = brand
        self.servingSize = servingSize
        self.servingUnit = servingUnit
        self.calories = calories
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
        self.isCustom = isCustom
    }

    var servingDescription: String { "\(servingSize.clean) \(servingUnit)" }
    var nutrients: Nutrients { Nutrients(calories: calories, protein: protein, carbs: carbs, fat: fat) }

    func markUsed() {
        lastUsed = .now
        useCount += 1
    }
}

// MARK: - Diary entries

/// A logged food. Nutrition is snapshotted so editing or deleting the
/// source food never changes past diary days.
@Model
final class FoodEntry {
    var date: Date
    var mealRaw: String
    var servings: Double
    var name: String
    var brand: String
    var servingDescription: String
    var caloriesPerServing: Double
    var proteinPerServing: Double
    var carbsPerServing: Double
    var fatPerServing: Double
    var createdAt: Date

    init(date: Date, meal: Meal, servings: Double, name: String, brand: String,
         servingDescription: String, perServing: Nutrients) {
        self.date = date.startOfDay
        self.mealRaw = meal.rawValue
        self.servings = servings
        self.name = name
        self.brand = brand
        self.servingDescription = servingDescription
        self.caloriesPerServing = perServing.calories
        self.proteinPerServing = perServing.protein
        self.carbsPerServing = perServing.carbs
        self.fatPerServing = perServing.fat
        self.createdAt = .now
    }

    convenience init(food: Food, servings: Double, meal: Meal, date: Date) {
        self.init(date: date, meal: meal, servings: servings, name: food.name, brand: food.brand,
                  servingDescription: food.servingDescription, perServing: food.nutrients)
    }

    var meal: Meal {
        get { Meal(rawValue: mealRaw) ?? .snacks }
        set { mealRaw = newValue.rawValue }
    }

    var perServing: Nutrients {
        Nutrients(calories: caloriesPerServing, protein: proteinPerServing,
                  carbs: carbsPerServing, fat: fatPerServing)
    }

    var nutrients: Nutrients { perServing * servings }
}

@Model
final class ExerciseEntry {
    var date: Date
    var name: String
    var minutes: Int
    var caloriesBurned: Double
    var createdAt: Date

    init(date: Date, name: String, minutes: Int, caloriesBurned: Double) {
        self.date = date.startOfDay
        self.name = name
        self.minutes = minutes
        self.caloriesBurned = caloriesBurned
        self.createdAt = .now
    }
}

@Model
final class WaterEntry {
    var date: Date
    var cups: Double
    var createdAt: Date

    init(date: Date, cups: Double = 1) {
        self.date = date.startOfDay
        self.cups = cups
        self.createdAt = .now
    }
}

@Model
final class WeightEntry {
    var date: Date
    var pounds: Double

    init(date: Date, pounds: Double) {
        self.date = date
        self.pounds = pounds
    }
}
