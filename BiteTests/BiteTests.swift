import Testing
import Foundation
import SwiftData
@testable import Bite

@MainActor
private func makeContext() throws -> ModelContext {
    let container = try ModelContainer(
        for: UserProfile.self, Food.self, FoodEntry.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true))
    return ModelContext(container)
}

@MainActor
struct CalorieGoalTests {
    @Test func mifflinStJeorMatchesHandCalculation() throws {
        let context = try makeContext()
        let p = UserProfile()
        context.insert(p)
        p.sex = .male; p.age = 30; p.heightInches = 70; p.currentWeight = 180
        p.activity = .light; p.weeklyGoal = -1; p.weightUnit = .lb
        // BMR = 10·81.65 + 6.25·177.8 − 5·30 + 5 ≈ 1,782.7; × 1.375 ≈ 2,451; − 500 ≈ 1,951 → 1,950.
        #expect(Int(p.bmr.rounded()) == 1783)
        #expect(p.recommendedCalories == 1950)
    }

    @Test func goalNeverDropsBelowSafeFloor() throws {
        let context = try makeContext()
        let p = UserProfile()
        context.insert(p)
        p.sex = .female; p.age = 60; p.heightInches = 60; p.currentWeight = 110
        p.activity = .sedentary; p.weeklyGoal = -2
        #expect(p.recommendedCalories == 1200)
    }

    @Test func weekdayAdjustmentsApplyOnlyWhenEnabled() throws {
        let context = try makeContext()
        let p = UserProfile()
        context.insert(p)
        p.useCustomCalories = true; p.customCalories = 2000
        p.weekdayAdjustments = [0, 300, 0, 0, 0, 0, -200] // Sun…Sat
        let monday = Calendar.current.date(from: DateComponents(year: 2026, month: 11, day: 30))! // a Monday
        #expect(p.calorieGoal(on: monday) == 2000)
        p.weekdayGoalsEnabled = true
        #expect(p.calorieGoal(on: monday) == 2300)
        #expect(p.calorieGoal(on: monday.adding(days: 5)) == 1800) // Saturday
    }

    @Test func macroGramsFollowPercentages() throws {
        let context = try makeContext()
        let p = UserProfile()
        context.insert(p)
        p.useCustomCalories = true; p.customCalories = 2000
        p.carbsPercent = 50; p.proteinPercent = 20; p.fatPercent = 30
        #expect(p.carbsGoal == 250)
        #expect(p.proteinGoal == 100)
        #expect(abs(p.fatGoal - 66.67) < 0.01)
    }
}

struct UnitTests {
    @Test func poundsAndKilograms() {
        #expect(abs(WeightUnit.kg.fromPounds(180) - 81.65) < 0.01)
        #expect(abs(WeightUnit.kg.toPounds(81.6466) - 180) < 0.01)
        #expect(WeightUnit.kg.format(180) == "81.6 kg")
        #expect(WeightUnit.lb.format(180) == "180 lb")
    }

    @Test func waterFormatting() {
        #expect(WaterUnit.cups.format(1) == "1 cup")
        #expect(WaterUnit.cups.format(8) == "8 cups")
        #expect(WaterUnit.flOz.format(8) == "64 fl oz")
        #expect(abs(WaterUnit.ml.glassInCups * WaterUnit.ml.perCup - 250) < 0.001)
    }

    @Test func weeklyGoalLabelUsesRealKilograms() {
        #expect(WeeklyGoal.label(-1, unit: .kg) == "Lose 0.45 kg per week")
        #expect(WeeklyGoal.label(0) == "Maintain weight")
    }
}

@MainActor
struct NutritionTests {
    @Test func nutrientsAddAndScale() {
        let a = Nutrients(calories: 100, protein: 10, carbs: 5, fat: 2, fiber: 1, sugar: 2, sodium: 50)
        let sum = a + a * 2
        #expect(sum.calories == 300)
        #expect(sum.sodium == 150)
        #expect((sum / 3).protein == 10)
    }

    @Test func gramsPerServingParsing() {
        #expect(Food.grams(servingSize: 100, unit: "g") == 100)
        #expect(Food.grams(servingSize: 1, unit: "cup (250 g)") == 250)
        #expect(abs((Food.grams(servingSize: 4, unit: "oz") ?? 0) - 113.4) < 0.1)
        #expect(Food.grams(servingSize: 1, unit: "medium") == nil)
        #expect(FoodDetailView.grams(fromDescription: "1 cup (250 g)") == 250)
        #expect(FoodDetailView.grams(fromDescription: "2 slices") == nil)
    }
}

@MainActor
struct CSVTests {
    @Test func quotesCommasAndQuotes() {
        #expect(CSVExporter.escape("Egg, large") == "\"Egg, large\"")
        #expect(CSVExporter.escape("6\" tortilla") == "\"6\"\" tortilla\"")
        #expect(CSVExporter.escape("Banana") == "Banana")
    }

    @Test func neutralizesSpreadsheetFormulas() {
        #expect(CSVExporter.escape("=HYPERLINK(\"x\")").hasPrefix("\"'="))
        #expect(CSVExporter.escape("-12.5") == "-12.5") // real negative numbers stay numbers
    }

    @Test func numbersAreLocaleIndependent() {
        #expect(CSVExporter.num(1234.56) == "1234.6")
        #expect(CSVExporter.num(0.5, 0) == "0" || CSVExporter.num(0.5, 0) == "1")
    }
}
