import Foundation
import SwiftData

/// Built-in starter foods (USDA-style approximations). Seeded once on first launch.
enum FoodDatabase {
    struct Item {
        let name: String
        let size: Double
        let unit: String
        let cal: Double, protein: Double, carbs: Double, fat: Double
    }

    private static func i(_ name: String, _ size: Double, _ unit: String,
                          _ cal: Double, _ p: Double, _ c: Double, _ f: Double) -> Item {
        Item(name: name, size: size, unit: unit, cal: cal, protein: p, carbs: c, fat: f)
    }

    static let items: [Item] = [
        // Breakfast & dairy
        i("Egg, large", 1, "egg", 72, 6.3, 0.4, 4.8),
        i("Egg white, large", 1, "egg", 17, 3.6, 0.2, 0.1),
        i("Oatmeal, cooked", 1, "cup", 166, 5.9, 28, 3.6),
        i("Rolled oats, dry", 0.5, "cup", 150, 5, 27, 3),
        i("Greek yogurt, plain nonfat", 170, "g", 100, 17, 6, 0.7),
        i("Cottage cheese, low fat", 0.5, "cup", 90, 12, 5, 2.5),
        i("Bacon", 1, "slice", 43, 3, 0.1, 3.3),
        i("Pancake", 1, "medium (4\")", 86, 2.4, 11, 3.7),
        i("Bagel, plain", 1, "medium", 277, 11, 55, 1.4),
        i("Whole wheat bread", 1, "slice", 81, 4, 13.8, 1.1),
        i("White bread", 1, "slice", 67, 1.9, 12.7, 0.8),
        i("Peanut butter", 2, "tbsp", 190, 7, 8, 16),
        i("Butter", 1, "tbsp", 102, 0.1, 0, 11.5),
        i("Cheddar cheese", 1, "oz", 114, 7, 0.4, 9.4),
        i("String cheese", 1, "stick", 80, 7, 1, 6),
        i("Milk, 2%", 1, "cup", 122, 8, 12, 4.8),
        i("Milk, whole", 1, "cup", 149, 7.7, 11.7, 7.9),
        i("Almond milk, unsweetened", 1, "cup", 30, 1, 1, 2.5),

        // Fruit
        i("Banana", 1, "medium", 105, 1.3, 27, 0.4),
        i("Apple", 1, "medium", 95, 0.5, 25, 0.3),
        i("Orange", 1, "medium", 62, 1.2, 15.4, 0.2),
        i("Blueberries", 1, "cup", 84, 1.1, 21, 0.5),
        i("Strawberries", 1, "cup", 49, 1, 12, 0.5),
        i("Grapes", 1, "cup", 104, 1.1, 27, 0.2),
        i("Avocado", 0.5, "avocado", 120, 1.5, 6.4, 11),

        // Protein
        i("Chicken breast, grilled", 4, "oz", 187, 35, 0, 4),
        i("Chicken thigh, roasted", 4, "oz", 236, 28, 0, 13),
        i("Ground beef 85/15, cooked", 4, "oz", 280, 28, 0, 18),
        i("Sirloin steak, cooked", 4, "oz", 230, 34, 0, 9),
        i("Pork chop, cooked", 4, "oz", 230, 32, 0, 10),
        i("Salmon, baked", 4, "oz", 236, 25, 0, 14),
        i("Tuna, canned in water", 3, "oz", 99, 22, 0, 0.7),
        i("Shrimp, cooked", 4, "oz", 112, 27, 0, 0.3),
        i("Turkey breast, deli", 2, "oz", 60, 12, 1, 0.5),
        i("Tofu, firm", 3, "oz", 70, 8, 2, 4),
        i("Whey protein powder", 1, "scoop", 120, 24, 3, 1.5),
        i("Protein bar", 1, "bar", 200, 20, 22, 7),
        i("Black beans, cooked", 0.5, "cup", 114, 7.6, 20, 0.5),
        i("Lentils, cooked", 0.5, "cup", 115, 9, 20, 0.4),

        // Grains & starches
        i("White rice, cooked", 1, "cup", 205, 4.3, 45, 0.4),
        i("Brown rice, cooked", 1, "cup", 216, 5, 45, 1.8),
        i("Pasta, cooked", 1, "cup", 221, 8, 43, 1.3),
        i("Quinoa, cooked", 1, "cup", 222, 8, 39, 3.6),
        i("Potato, baked", 1, "medium", 161, 4.3, 37, 0.2),
        i("Sweet potato, baked", 1, "medium", 112, 2, 26, 0.1),
        i("Flour tortilla", 1, "8\" tortilla", 146, 3.8, 24.6, 3.6),
        i("Corn tortilla", 1, "tortilla", 52, 1.4, 10.7, 0.7),

        // Vegetables
        i("Broccoli", 1, "cup", 31, 2.5, 6, 0.3),
        i("Spinach, raw", 1, "cup", 7, 0.9, 1.1, 0.1),
        i("Mixed salad greens", 2, "cups", 15, 1, 3, 0),
        i("Carrot", 1, "medium", 25, 0.6, 6, 0.1),
        i("Green beans", 1, "cup", 31, 1.8, 7, 0.2),
        i("Tomato", 1, "medium", 22, 1.1, 4.8, 0.2),
        i("Cucumber", 1, "cup", 16, 0.7, 3.8, 0.1),
        i("Bell pepper", 1, "medium", 24, 1, 6, 0.2),

        // Fats & snacks
        i("Almonds", 1, "oz", 164, 6, 6, 14),
        i("Olive oil", 1, "tbsp", 119, 0, 0, 13.5),
        i("Hummus", 2, "tbsp", 70, 2, 4, 5),
        i("Dark chocolate", 1, "oz", 170, 2.2, 13, 12),
        i("Potato chips", 1, "oz", 152, 2, 15, 10),
        i("Popcorn, air-popped", 3, "cups", 93, 3, 19, 1),
        i("Granola bar", 1, "bar", 120, 2, 20, 4),

        // Meals & restaurant
        i("Cheese pizza", 1, "slice", 285, 12, 36, 10),
        i("Cheeseburger", 1, "burger", 535, 30, 40, 28),
        i("French fries", 1, "medium order", 365, 4, 48, 17),
        i("Chicken burrito", 1, "burrito", 650, 35, 70, 22),
        i("Chicken Caesar salad", 1, "bowl", 450, 35, 15, 28),
        i("Turkey sandwich", 1, "sandwich", 350, 25, 38, 10),
        i("Chicken noodle soup", 1, "cup", 62, 3.2, 7.3, 2.4),
        i("California roll", 8, "pieces", 255, 9, 38, 7),

        // Drinks
        i("Coffee, black", 1, "cup", 2, 0.3, 0, 0),
        i("Latte, 2% milk", 16, "fl oz", 190, 13, 18, 7),
        i("Orange juice", 1, "cup", 112, 1.7, 26, 0.5),
        i("Cola", 12, "fl oz", 140, 0, 39, 0),
        i("Beer", 12, "fl oz", 153, 1.6, 12.6, 0),
        i("Red wine", 5, "fl oz", 125, 0.1, 3.8, 0),

        // Desserts
        i("Vanilla ice cream", 0.5, "cup", 137, 2.3, 16, 7.3),
        i("Chocolate chip cookie", 1, "medium", 78, 1, 9.3, 4.5),
        i("Glazed donut", 1, "donut", 260, 3, 31, 14),
    ]

    /// Fiber (g), sugar (g) and sodium (mg) per serving for the starter foods, by name.
    /// Approximations from USDA FoodData Central (unsalted where USDA lists both).
    static let extras: [String: (fiber: Double, sugar: Double, sodium: Double)] = [
        "Egg, large": (0, 0.2, 71), "Egg white, large": (0, 0.2, 55),
        "Oatmeal, cooked": (4, 0.6, 9), "Rolled oats, dry": (4, 1, 0),
        "Greek yogurt, plain nonfat": (0, 5.5, 61), "Cottage cheese, low fat": (0, 4, 410),
        "Bacon": (0, 0, 137), "Pancake": (0.5, 2, 220), "Bagel, plain": (2.4, 5, 443),
        "Whole wheat bread": (1.9, 1.4, 146), "White bread": (0.6, 1.4, 127),
        "Peanut butter": (1.9, 3, 136), "Butter": (0, 0, 91), "Cheddar cheese": (0, 0.1, 185),
        "String cheese": (0, 0, 200), "Milk, 2%": (0, 12, 115), "Milk, whole": (0, 12, 105),
        "Almond milk, unsweetened": (0.5, 0, 170),
        "Banana": (3.1, 14.4, 1), "Apple": (4.4, 19, 2), "Orange": (3.1, 12.2, 0),
        "Blueberries": (3.6, 14.7, 1), "Strawberries": (3, 7.4, 2), "Grapes": (1.4, 23, 3),
        "Avocado": (5, 0.3, 5),
        "Chicken breast, grilled": (0, 0, 84), "Chicken thigh, roasted": (0, 0, 100),
        "Ground beef 85/15, cooked": (0, 0, 85), "Sirloin steak, cooked": (0, 0, 65),
        "Pork chop, cooked": (0, 0, 70), "Salmon, baked": (0, 0, 70),
        "Tuna, canned in water": (0, 0, 210), "Shrimp, cooked": (0, 0, 125),
        "Turkey breast, deli": (0, 1, 500), "Tofu, firm": (1, 0.5, 10),
        "Whey protein powder": (0, 2, 60), "Protein bar": (3, 6, 200),
        "Black beans, cooked": (7.5, 0.3, 1), "Lentils, cooked": (7.8, 1.8, 2),
        "White rice, cooked": (0.6, 0.1, 2), "Brown rice, cooked": (3.5, 0.7, 10),
        "Pasta, cooked": (2.5, 0.8, 1), "Quinoa, cooked": (5.2, 1.6, 13),
        "Potato, baked": (3.8, 2, 17), "Sweet potato, baked": (3.8, 7.4, 41),
        "Flour tortilla": (1.7, 1, 350), "Corn tortilla": (1.5, 0.2, 11),
        "Broccoli": (2.4, 1.5, 30), "Spinach, raw": (0.7, 0.1, 24),
        "Mixed salad greens": (2, 1, 30), "Carrot": (1.7, 2.9, 42), "Green beans": (2.7, 3.3, 6),
        "Tomato": (1.5, 3.2, 6), "Cucumber": (0.5, 1.7, 2), "Bell pepper": (2.5, 5, 5),
        "Almonds": (3.5, 1.2, 0), "Olive oil": (0, 0, 0), "Hummus": (1.8, 0.1, 130),
        "Dark chocolate": (3.1, 6.8, 6), "Potato chips": (1.3, 0.1, 148),
        "Popcorn, air-popped": (3.6, 0.2, 2), "Granola bar": (1.5, 8, 80),
        "Cheese pizza": (2.5, 3.8, 640), "Cheeseburger": (2, 9, 1000),
        "French fries": (4.4, 0.3, 260), "Chicken burrito": (8, 4, 1500),
        "Chicken Caesar salad": (3, 4, 1000), "Turkey sandwich": (4, 6, 1100),
        "Chicken noodle soup": (0.5, 0.7, 800), "California roll": (3, 7, 460),
        "Coffee, black": (0, 0, 5), "Latte, 2% milk": (0, 17, 170), "Orange juice": (0.5, 21, 2),
        "Cola": (0, 39, 45), "Beer": (0, 0, 14), "Red wine": (0, 0.9, 6),
        "Vanilla ice cream": (0.5, 14, 53), "Chocolate chip cookie": (0.4, 5, 60),
        "Glazed donut": (1, 14, 200),
    ]
}

enum FoodSeeder {
    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        var descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == false })
        descriptor.fetchLimit = 1
        guard (try? context.fetchCount(descriptor)) == 0 else { return }

        for item in FoodDatabase.items {
            let food = Food(name: item.name, servingSize: item.size, servingUnit: item.unit,
                            calories: item.cal, protein: item.protein, carbs: item.carbs,
                            fat: item.fat, isCustom: false)
            if let x = FoodDatabase.extras[item.name] {
                food.fiber = x.fiber; food.sugar = x.sugar; food.sodium = x.sodium
            }
            context.insert(food)
        }
        try? context.save()
    }

    /// Before 1.1 the starter foods had no fiber, sugar or sodium, so those bars read 0.
    /// Fill them in on starter foods, and on diary entries logged from them, where all
    /// three are still 0. Runs once; anything the user edited keeps their numbers.
    @MainActor
    static func addMissingNutrients(_ context: ModelContext, defaults: UserDefaults = .standard) {
        let flag = "starterNutrientsAdded"
        guard !defaults.bool(forKey: flag) else { return }
        let starters = Dictionary(FoodDatabase.items.map { ($0.name, $0) }, uniquingKeysWith: { a, _ in a })

        let foods = (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == false }))) ?? []
        for food in foods where food.barcode == nil && food.usdaID == nil && food.recipeData == nil
            && food.fiber == 0 && food.sugar == 0 && food.sodium == 0 {
            guard let item = starters[food.name], let x = FoodDatabase.extras[food.name],
                  food.servingSize == item.size, food.servingUnit == item.unit,
                  food.calories == item.cal else { continue }
            food.fiber = x.fiber; food.sugar = x.sugar; food.sodium = x.sodium
        }

        let entries = (try? context.fetch(FetchDescriptor<FoodEntry>())) ?? []
        for entry in entries where entry.brand.isEmpty
            && entry.fiberPerServing == 0 && entry.sugarPerServing == 0 && entry.sodiumPerServing == 0 {
            guard let item = starters[entry.name], let x = FoodDatabase.extras[entry.name],
                  entry.servingDescription == "\(item.size.clean) \(item.unit)",
                  entry.caloriesPerServing == item.cal else { continue }
            entry.fiberPerServing = x.fiber; entry.sugarPerServing = x.sugar; entry.sodiumPerServing = x.sodium
        }
        try? context.save()
        defaults.set(true, forKey: flag)
    }
}

/// Activities with MET values. Calories = MET × kg × hours.
enum ExerciseCatalog {
    struct Activity: Identifiable, Hashable {
        let name: String
        let met: Double
        let icon: String
        var id: String { name }
    }

    static let activities: [Activity] = [
        .init(name: "Walking (3 mph)", met: 3.5, icon: "figure.walk"),
        .init(name: "Walking, brisk (4 mph)", met: 5.0, icon: "figure.walk"),
        .init(name: "Hiking", met: 6.0, icon: "figure.hiking"),
        .init(name: "Running (6 mph)", met: 9.8, icon: "figure.run"),
        .init(name: "Running (8 mph)", met: 11.8, icon: "figure.run"),
        .init(name: "Cycling, moderate", met: 8.0, icon: "figure.outdoor.cycle"),
        .init(name: "Stationary bike", met: 6.8, icon: "figure.indoor.cycle"),
        .init(name: "Elliptical", met: 5.0, icon: "figure.elliptical"),
        .init(name: "Rowing machine", met: 7.0, icon: "figure.rower"),
        .init(name: "Stair climber", met: 9.0, icon: "figure.stair.stepper"),
        .init(name: "Swimming laps", met: 7.0, icon: "figure.pool.swim"),
        .init(name: "Weight lifting", met: 3.5, icon: "figure.strengthtraining.traditional"),
        .init(name: "Weight lifting, vigorous", met: 6.0, icon: "figure.strengthtraining.traditional"),
        .init(name: "HIIT", met: 8.0, icon: "figure.highintensity.intervaltraining"),
        .init(name: "Jump rope", met: 11.0, icon: "figure.jumprope"),
        .init(name: "Yoga", met: 2.5, icon: "figure.yoga"),
        .init(name: "Pilates", met: 3.0, icon: "figure.pilates"),
        .init(name: "Dancing", met: 5.0, icon: "figure.dance"),
        .init(name: "Basketball", met: 6.5, icon: "figure.basketball"),
        .init(name: "Soccer", met: 7.0, icon: "figure.soccer"),
        .init(name: "Tennis", met: 7.3, icon: "figure.tennis"),
        .init(name: "Golf (walking)", met: 4.8, icon: "figure.golf"),
        .init(name: "Yard work", met: 4.0, icon: "leaf.fill"),
        .init(name: "Housecleaning", met: 3.3, icon: "house.fill"),
    ]

    static func calories(met: Double, minutes: Int, weightLbs: Double) -> Double {
        met * (weightLbs * 0.453592) * Double(minutes) / 60
    }
}
