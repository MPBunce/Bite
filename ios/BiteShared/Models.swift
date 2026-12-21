import Foundation
import SwiftData

// MARK: - Nutrients

struct Nutrients: Hashable, Codable {
    var calories: Double
    var protein: Double
    var carbs: Double
    var fat: Double
    /// Grams. 0 means "unknown" for foods whose source didn't list it.
    var fiber: Double = 0
    var sugar: Double = 0
    /// Milligrams.
    var sodium: Double = 0

    static let zero = Nutrients(calories: 0, protein: 0, carbs: 0, fat: 0)

    static func + (lhs: Nutrients, rhs: Nutrients) -> Nutrients {
        Nutrients(calories: lhs.calories + rhs.calories,
                  protein: lhs.protein + rhs.protein,
                  carbs: lhs.carbs + rhs.carbs,
                  fat: lhs.fat + rhs.fat,
                  fiber: lhs.fiber + rhs.fiber,
                  sugar: lhs.sugar + rhs.sugar,
                  sodium: lhs.sodium + rhs.sodium)
    }

    static func * (lhs: Nutrients, factor: Double) -> Nutrients {
        Nutrients(calories: lhs.calories * factor,
                  protein: lhs.protein * factor,
                  carbs: lhs.carbs * factor,
                  fat: lhs.fat * factor,
                  fiber: lhs.fiber * factor,
                  sugar: lhs.sugar * factor,
                  sodium: lhs.sodium * factor)
    }

    static func / (lhs: Nutrients, divisor: Double) -> Nutrients { lhs * (1 / divisor) }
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
    var name: String = ""
    var brand: String = ""
    var servingSize: Double = 0
    var servingUnit: String = ""
    var calories: Double = 0
    var protein: Double = 0
    var carbs: Double = 0
    var fat: Double = 0
    var isCustom: Bool = false
    var isFavorite: Bool = false
    var lastUsed: Date?
    var useCount: Int = 0
    /// UPC / EAN code for packaged foods, so a re-scan finds it locally.
    var barcode: String?
    /// USDA FoodData Central ID for generic foods saved from USDA search.
    var usdaID: Int?
    var fiber: Double = 0
    var sugar: Double = 0
    var sodium: Double = 0
    /// JSON-encoded `[MealItem]` when this food is a recipe built from ingredients.
    var recipeData: Data?
    /// How many servings the recipe makes.
    var recipeServings: Double = 1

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

    var nutrients: Nutrients {
        get {
            Nutrients(calories: calories, protein: protein, carbs: carbs, fat: fat,
                      fiber: fiber, sugar: sugar, sodium: sodium)
        }
        set {
            calories = newValue.calories; protein = newValue.protein
            carbs = newValue.carbs; fat = newValue.fat
            fiber = newValue.fiber; sugar = newValue.sugar; sodium = newValue.sodium
        }
    }

    var isRecipe: Bool { recipeData != nil }

    var recipeIngredients: [MealItem] {
        get { recipeData.flatMap { try? JSONDecoder().decode([MealItem].self, from: $0) } ?? [] }
        set { recipeData = try? JSONEncoder().encode(newValue) }
    }

    /// Grams in one serving, when we can tell ("100 g", "1 cup (250 g)", "4 oz").
    var gramsPerServing: Double? { Food.grams(servingSize: servingSize, unit: servingUnit) }

    static func grams(servingSize: Double, unit: String) -> Double? {
        let u = unit.trimmed.lowercased()
        if u == "g" || u == "grams" || u == "gram" { return servingSize }
        if u == "oz" { return servingSize * 28.3495 }
        if let match = u.firstMatch(of: /\((\d+(?:\.\d+)?)\s*g\)/), let g = Double(String(match.1)) { return g }
        return nil
    }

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
    var date: Date = Date.now
    var mealRaw: String = ""
    var servings: Double = 0
    var name: String = ""
    var brand: String = ""
    var servingDescription: String = ""
    var caloriesPerServing: Double = 0
    var proteinPerServing: Double = 0
    var carbsPerServing: Double = 0
    var fatPerServing: Double = 0
    var fiberPerServing: Double = 0
    var sugarPerServing: Double = 0
    var sodiumPerServing: Double = 0
    var createdAt: Date = Date.now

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
        self.fiberPerServing = perServing.fiber
        self.sugarPerServing = perServing.sugar
        self.sodiumPerServing = perServing.sodium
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
                  carbs: carbsPerServing, fat: fatPerServing,
                  fiber: fiberPerServing, sugar: sugarPerServing, sodium: sodiumPerServing)
    }

    var nutrients: Nutrients { perServing * servings }
}

@Model
final class ExerciseEntry {
    var date: Date = Date.now
    var name: String = ""
    var minutes: Int = 0
    var caloriesBurned: Double = 0
    var createdAt: Date = Date.now
    /// Set when imported from an Apple Health workout, so re-imports don't duplicate it.
    var healthID: String?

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
    var date: Date = Date.now
    var cups: Double = 0
    var createdAt: Date = Date.now

    init(date: Date, cups: Double = 1) {
        self.date = date.startOfDay
        self.cups = cups
        self.createdAt = .now
    }
}

@Model
final class WeightEntry {
    var date: Date = Date.now
    var pounds: Double = 0
    /// Set when imported from Apple Health (e.g. a smart scale).
    var healthID: String?

    init(date: Date, pounds: Double) {
        self.date = date
        self.pounds = pounds
    }
}

// MARK: - Saved meals & recipe ingredients

/// One food inside a saved meal or recipe (a snapshot, like a diary entry).
struct MealItem: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var brand: String
    var servingDescription: String
    var servings: Double
    var perServing: Nutrients

    var nutrients: Nutrients { perServing * servings }

    init(name: String, brand: String, servingDescription: String, servings: Double, perServing: Nutrients) {
        self.name = name
        self.brand = brand
        self.servingDescription = servingDescription
        self.servings = servings
        self.perServing = perServing
    }

    init(entry: FoodEntry) {
        self.init(name: entry.name, brand: entry.brand, servingDescription: entry.servingDescription,
                  servings: entry.servings, perServing: entry.perServing)
    }

    init(food: Food, servings: Double) {
        self.init(name: food.name, brand: food.brand, servingDescription: food.servingDescription,
                  servings: servings, perServing: food.nutrients)
    }

    func makeEntry(meal: Meal, date: Date) -> FoodEntry {
        FoodEntry(date: date, meal: meal, servings: servings, name: name, brand: brand,
                  servingDescription: servingDescription, perServing: perServing)
    }
}

/// A named group of foods logged together ("My usual breakfast").
@Model
final class SavedMeal {
    /// Stable identifier for Siri / Shortcuts.
    var uuid: UUID = UUID()
    var name: String = ""
    var itemsData: Data = Data()
    var createdAt: Date = Date.now
    var lastUsed: Date?

    init(name: String, items: [MealItem]) {
        self.name = name
        self.itemsData = (try? JSONEncoder().encode(items)) ?? Data()
        self.createdAt = .now
    }

    var items: [MealItem] {
        get { (try? JSONDecoder().decode([MealItem].self, from: itemsData)) ?? [] }
        set { itemsData = (try? JSONEncoder().encode(newValue)) ?? Data() }
    }

    var nutrients: Nutrients { items.reduce(.zero) { $0 + $1.nutrients } }
}

// MARK: - Daily activity from Apple Health

/// Steps and active calories for one day, imported from Apple Health
/// (only when "Count Steps & Activity" is on).
@Model
final class ActivityDay {
    var date: Date = Date.now
    var steps: Double = 0
    var activeCalories: Double = 0
    var updatedAt: Date = Date.now

    init(date: Date) { self.date = date.startOfDay }

    /// Calories burned for a day: logged workouts, or Health's active calories if higher.
    /// Workouts recorded by a Watch are already part of active calories, so taking the
    /// larger value (rather than adding) avoids counting them twice.
    static func burned(logged: Double, active: Double) -> Double { max(logged, active) }
}
