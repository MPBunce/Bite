import Testing
import Foundation
@testable import Bite

struct DietTests {
    private let day = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 14))! // a Monday
    private func at(_ hour: Double, dayOffset: Int = 0) -> Date {
        day.addingTimeInterval(Double(dayOffset) * 86400 + hour * 3600)
    }

    // MARK: Presets

    @Test func presetsFillMacrosAndKetoCountsNetCarbs() {
        let profile = UserProfile()
        profile.apply(.keto)
        #expect((profile.carbsPercent, profile.proteinPercent, profile.fatPercent) == (5, 20, 75))
        #expect(profile.useNetCarbs)
        #expect(profile.diet == .keto)

        profile.apply(.highProtein)
        #expect(!profile.useNetCarbs)
        #expect(profile.diet == .highProtein)

        profile.proteinPercent += 5
        #expect(profile.diet == .custom)
        for plan in DietPlan.allCases { if let s = plan.split { #expect(s.carbs + s.protein + s.fat == 100) } }
    }

    @Test func netCarbsSubtractFiber() {
        #expect(Nutrients(calories: 0, protein: 0, carbs: 20, fat: 0, fiber: 8).netCarbs == 12)
        #expect(Nutrients(calories: 0, protein: 0, carbs: 3, fat: 0, fiber: 8).netCarbs == 0)
    }

    @Test func fiveTwoLowDaysUseTheLowGoal() {
        let profile = UserProfile()
        profile.sex = .female
        profile.fasting = .fiveTwo
        profile.fastingLowDays = [1, 4] // Monday, Thursday
        #expect(profile.calorieGoal(on: day) == 500)
        #expect(profile.calorieGoal(on: day.addingTimeInterval(86400)) == profile.baseCalorieGoal)
        profile.fasting = .sixteenEight
        #expect(profile.calorieGoal(on: day) == profile.baseCalorieGoal)
    }

    // MARK: Fasting clock

    @Test func eatingWindowOpensWithTheFirstMealAfterAFast() {
        // Dinner 7 pm Sunday, breakfast 11 am Monday: an 8-hour window from 11 am.
        let clock = FastingClock(fastHours: 16, meals: [at(19, dayOffset: -1), at(11), at(14)])
        #expect(clock.state(at: at(15)) == .eating(opened: at(11), closes: at(19)))
    }

    @Test func afterTheWindowTheFastRunsFromTheLastMeal() {
        let clock = FastingClock(fastHours: 16, meals: [at(19, dayOffset: -1), at(11), at(18.5)])
        #expect(clock.state(at: at(20)) == .fasting(start: at(18.5), goal: at(34.5)))
    }

    @Test func startingAFastByHandEndsTheWindow() {
        let clock = FastingClock(fastHours: 16, meals: [at(19, dayOffset: -1), at(11)], startedAt: at(15))
        #expect(clock.state(at: at(16)) == .fasting(start: at(15), goal: at(31)))
        // Logging food afterwards takes over again.
        let later = FastingClock(fastHours: 16, meals: [at(19, dayOffset: -1), at(11), at(17)], startedAt: at(15))
        #expect(later.state(at: at(17.5)) == .eating(opened: at(11), closes: at(19)))
    }

    @Test func nothingLoggedMeansNotStarted() {
        #expect(FastingClock(fastHours: 16, meals: []).state(at: at(9)) == .notStarted)
    }

    @Test func fastsAndStreakComeFromGaps() {
        // Three nights: 16h, 17h, then a short 13h fast. Daytime gaps (even 9h) aren't fasts.
        let meals = [at(18, dayOffset: -3), at(10, dayOffset: -2), at(12, dayOffset: -2),
                     at(17, dayOffset: -2), at(10, dayOffset: -1), at(19, dayOffset: -1), at(8)]
        let clock = FastingClock(fastHours: 16, meals: meals)
        #expect(clock.fasts.map(\.hours) == [13, 17, 16])
        #expect(clock.streak(at: at(9)) == 0) // the newest fast fell short
        let good = FastingClock(fastHours: 16, meals: Array(meals.dropLast()))
        // The fast running since 7 pm reached 16h at 11 am.
        #expect(good.streak(at: at(11.5)) == 3)
    }

    // MARK: Whole foods

    @Test func wholeFoodRuleFlagsTheRightFoods() {
        for name in ["Grilled chicken breast", "Salmon fillet", "Eggs, scrambled", "Banana", "Broccoli",
                     "Cauliflower Rice", "Unsweetened almond milk", "Steak", "Sweet potato",
                     "2% Milk", "Latte, 2% milk", "Greek yogurt", "Cheddar cheese"] {
            #expect(WholeFoods.verdict(for: name) == .whole, "\(name)")
        }
        let off: [(String, String)] = [("Whole wheat bread", "Bread"), ("Spaghetti", "Pasta"),
                                       ("Brown rice", "Rice"), ("Flour tortilla", "Tortillas"),
                                       ("IPA beer", "Alcohol"), ("Chocolate milk", "Processed"), ("Milkshake", "Processed"),
                                       ("Potato chips", "Processed"), ("Protein bar", "Processed")]
        for (name, reason) in off { #expect(WholeFoods.verdict(for: name) == .off(reason: reason), "\(name)") }
    }

    @Test func wholeFoodPlanTurnsOnAllThree() {
        let profile = UserProfile()
        profile.weeklyGoal = 0
        WholeFoodPlan.apply(to: profile)
        #expect(profile.wholeFoodsOnly && profile.fasting == .sixteenEight && profile.weeklyGoal < 0)
        #expect(WholeFoodPlan.isOn(profile))
    }
}
