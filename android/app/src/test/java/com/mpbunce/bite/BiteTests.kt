package com.mpbunce.bite

import com.mpbunce.bite.core.ActivityDay
import com.mpbunce.bite.core.ActivityLevel
import com.mpbunce.bite.core.CsvExporter
import com.mpbunce.bite.core.DaySummary
import com.mpbunce.bite.core.Days
import com.mpbunce.bite.core.ExerciseEntry
import com.mpbunce.bite.core.Food
import com.mpbunce.bite.core.FoodDatabase
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.Nutrients
import com.mpbunce.bite.core.Sex
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WaterUnit
import com.mpbunce.bite.core.WeeklyGoal
import com.mpbunce.bite.core.WeightTrend
import com.mpbunce.bite.core.WeightUnit
import com.mpbunce.bite.core.clean
import com.mpbunce.bite.core.kcal
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.util.Locale

private fun midnight(y: Int, m: Int, d: Int): Long =
    LocalDate.of(y, m, d).atStartOfDay(Days.zone).toInstant().toEpochMilli()

abstract class LocaleTest {
    @Before
    fun usEnglish() {
        Locale.setDefault(Locale.US)
        Days.zone = ZoneId.of("UTC")
    }
}

class CalorieGoalTests : LocaleTest() {
    @Test
    fun mifflinStJeorMatchesHandCalculation() {
        val p = UserProfile.create(metric = false).apply {
            sex = Sex.Male; age = 30; heightInches = 70.0; currentWeight = 180.0
            activity = ActivityLevel.Light; weeklyGoal = -1.0; weightUnit = WeightUnit.Lb
        }
        // BMR = 10·81.65 + 6.25·177.8 − 5·30 + 5 ≈ 1,782.7; × 1.375 ≈ 2,451; − 500 ≈ 1,951 → 1,950.
        assertEquals(1783, Math.round(p.bmr).toInt())
        assertEquals(1950, p.recommendedCalories)
    }

    @Test
    fun goalNeverDropsBelowSafeFloor() {
        val p = UserProfile.create(false).apply {
            sex = Sex.Female; age = 60; heightInches = 60.0; currentWeight = 110.0
            activity = ActivityLevel.Sedentary; weeklyGoal = -2.0
        }
        assertEquals(1200, p.recommendedCalories)
    }

    @Test
    fun weekdayAdjustmentsApplyOnlyWhenEnabled() {
        val p = UserProfile.create(false).apply {
            useCustomCalories = true; customCalories = 2000
            weekdayAdjustments = listOf(0, 300, 0, 0, 0, 0, -200) // Sun…Sat
        }
        val monday = midnight(2026, 11, 30) // a Monday
        assertEquals(2000, p.calorieGoal(monday))
        p.weekdayGoalsEnabled = true
        assertEquals(2300, p.calorieGoal(monday))
        assertEquals(1800, p.calorieGoal(Days.addDays(monday, 5))) // Saturday
    }

    @Test
    fun macroGramsFollowPercentages() {
        val p = UserProfile.create(false).apply {
            useCustomCalories = true; customCalories = 2000
            carbsPercent = 50; proteinPercent = 20; fatPercent = 30
        }
        assertEquals(250.0, p.carbsGoal, 0.0)
        assertEquals(100.0, p.proteinGoal, 0.0)
        assertEquals(66.67, p.fatGoal, 0.01)
    }
}

class UnitTests : LocaleTest() {
    @Test
    fun poundsAndKilograms() {
        assertEquals(81.65, WeightUnit.Kg.fromPounds(180.0), 0.01)
        assertEquals(180.0, WeightUnit.Kg.toPounds(81.6466), 0.01)
        assertEquals("81.6 kg", WeightUnit.Kg.format(180.0))
        assertEquals("180 lb", WeightUnit.Lb.format(180.0))
    }

    @Test
    fun waterFormatting() {
        assertEquals("1 cup", WaterUnit.Cups.format(1.0))
        assertEquals("8 cups", WaterUnit.Cups.format(8.0))
        assertEquals("64 fl oz", WaterUnit.FlOz.format(8.0))
        assertEquals(250.0, WaterUnit.Ml.glassInCups * WaterUnit.Ml.perCup, 0.001)
    }

    @Test
    fun weeklyGoalLabelUsesRealKilograms() {
        assertEquals("Lose 0.45 kg per week", WeeklyGoal.label(-1.0, WeightUnit.Kg))
        assertEquals("Maintain weight", WeeklyGoal.label(0.0))
    }

    @Test
    fun newProfilesFollowTheRegion() {
        val metric = UserProfile.create(metric = true)
        assertEquals(WeightUnit.Kg, metric.weightUnit)
        assertEquals(WaterUnit.Ml, metric.waterUnit)
        assertEquals(2000.0, WaterUnit.Ml.fromCups(metric.waterGoal), 0.001)
        assertEquals(WeightUnit.Lb, UserProfile.create(metric = false).weightUnit)
    }
}

class NutritionTests : LocaleTest() {
    @Test
    fun nutrientsAddAndScale() {
        val a = Nutrients(100.0, 10.0, 5.0, 2.0, 1.0, 2.0, 50.0)
        val sum = a + a * 2.0
        assertEquals(300.0, sum.calories, 0.0)
        assertEquals(150.0, sum.sodium, 0.0)
        assertEquals(10.0, (sum / 3.0).protein, 1e-9)
    }

    @Test
    fun gramsPerServingParsing() {
        assertEquals(100.0, Food.grams(100.0, "g")!!, 0.0)
        assertEquals(250.0, Food.grams(1.0, "cup (250 g)")!!, 0.0)
        assertEquals(113.4, Food.grams(4.0, "oz")!!, 0.1)
        assertNull(Food.grams(1.0, "medium"))
        assertEquals(250.0, Food.gramsFromDescription("1 cup (250 g)")!!, 0.0)
        assertNull(Food.gramsFromDescription("2 slices"))
    }

    @Test
    fun mealSuggestionFollowsTheClock() {
        assertEquals(Meal.Breakfast, Meal.suggested(8))
        assertEquals(Meal.Lunch, Meal.suggested(12))
        assertEquals(Meal.Snacks, Meal.suggested(16))
        assertEquals(Meal.Dinner, Meal.suggested(19))
        assertEquals(Meal.Snacks, Meal.suggested(23))
    }

    @Test
    fun formattingDropsTrailingZeros() {
        assertEquals("1.5", 1.5.clean)
        assertEquals("1", 1.0.clean)
        assertEquals("0.25", 0.25.clean)
        assertEquals("1,234", 1234.4.kcal)
    }
}

class CsvTests : LocaleTest() {
    @Test
    fun quotesCommasAndQuotes() {
        assertEquals("\"Egg, large\"", CsvExporter.escape("Egg, large"))
        assertEquals("\"6\"\" tortilla\"", CsvExporter.escape("6\" tortilla"))
        assertEquals("Banana", CsvExporter.escape("Banana"))
    }

    @Test
    fun neutralizesSpreadsheetFormulas() {
        assertTrue(CsvExporter.escape("=HYPERLINK(\"x\")").startsWith("\"'="))
        assertEquals("-12.5", CsvExporter.escape("-12.5")) // real negative numbers stay numbers
    }

    @Test
    fun numbersAreLocaleIndependent() {
        Locale.setDefault(Locale.GERMANY)
        assertEquals("1234.6", CsvExporter.num(1234.56))
    }
}

class WeightTrendTests : LocaleTest() {
    @Test
    fun smoothingDampsSpikes() {
        val trend = WeightTrend.smoothed(listOf(180.0, 184.0, 180.0))
        assertEquals(180.0, trend[0], 0.0)
        assertEquals(181.0, trend[1], 0.0) // a 4 lb spike moves the trend only 1 lb
        assertEquals(180.75, trend[2], 0.0001)
    }

    @Test
    fun emptyInputGivesEmptyTrend() {
        assertTrue(WeightTrend.smoothed(emptyList()).isEmpty())
    }
}

class ActivityTests : LocaleTest() {
    @Test
    fun burnedUsesHigherOfLoggedAndActive() {
        assertEquals(450.0, ActivityDay.burned(300.0, 450.0), 0.0)
        assertEquals(500.0, ActivityDay.burned(500.0, 200.0), 0.0)
        assertEquals(0.0, ActivityDay.burned(0.0, 0.0), 0.0)
    }

    @Test
    fun summaryAddsOnlyTheExtraActivity() {
        val day = ActivityDay(Days.now()).apply { activeCalories = 450.0; steps = 9000.0 }
        val summary = DaySummary(
            foods = emptyList(),
            exercises = listOf(ExerciseEntry(Days.now(), "Run", 30, 300.0)),
            water = emptyList(),
            activity = listOf(day),
        )
        assertEquals(450.0, summary.exerciseCalories, 0.0)
        assertEquals(150.0, summary.activityAdjustment, 0.0)
        assertEquals(9000.0, summary.steps!!, 0.0)
    }
}

class MealTargetTests : LocaleTest() {
    @Test
    fun targetsSplitTheDailyGoal() {
        val p = UserProfile.create(false).apply { useCustomCalories = true; customCalories = 2000 }
        val now = Days.now()
        assertEquals(500, p.mealTarget(Meal.Breakfast, now))
        assertEquals(700, p.mealTarget(Meal.Lunch, now))
        p.mealTargetPercents = listOf(30, 30, 30, 10)
        assertEquals(600, p.mealTarget(Meal.Dinner, now))
        assertEquals("30,30,30,10", p.mealTargetsRaw)
    }

    @Test
    fun badStoredValueFallsBackToDefaults() {
        val p = UserProfile.create(false).apply { mealTargetsRaw = "garbage" }
        assertEquals(listOf(25, 35, 30, 10), p.mealTargetPercents)
    }

    @Test
    fun activityModeUsesRestingBaseline() {
        val p = UserProfile.create(false).apply { activity = ActivityLevel.Active }
        val full = p.maintenanceCalories
        p.useActivityCalories = true
        assertTrue(p.maintenanceCalories < full)
        assertEquals(p.bmr * ActivityLevel.Sedentary.multiplier, p.maintenanceCalories, 0.001)
    }
}

class StarterFoodTests : LocaleTest() {
    @Test
    fun everyStarterFoodHasFiberSugarAndSodium() {
        val names = FoodDatabase.items.map { it.name }.toSet()
        assertEquals(names, FoodDatabase.extras.keys)
        assertEquals(79, FoodDatabase.items.size)
    }

    @Test
    fun entriesSnapshotNutritionFromTheFood() {
        val apple = Food("Apple", "", 1.0, "medium", 95.0, 0.5, 25.0, 0.3, isCustom = false)
        apple.fiber = 4.4
        val entry = com.mpbunce.bite.core.FoodEntry(apple, 2.0, Meal.Snacks, Days.now())
        apple.calories = 1.0 // editing the food later must not change the diary
        assertEquals(190.0, entry.nutrients.calories, 0.0)
        assertEquals(8.8, entry.nutrients.fiber, 1e-9)
        assertEquals("1 medium", entry.servingDescription)
    }
}
