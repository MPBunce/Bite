package com.mpbunce.bite

import com.mpbunce.bite.core.DietPlan
import com.mpbunce.bite.core.Days
import com.mpbunce.bite.core.FastingClock
import com.mpbunce.bite.core.FastingClock.State
import com.mpbunce.bite.core.FastingPlan
import com.mpbunce.bite.core.Nutrients
import com.mpbunce.bite.core.Sex
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WholeFoodPlan
import com.mpbunce.bite.core.WholeFoods
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate

class DietTests : LocaleTest() {
    private val day: Long = LocalDate.of(2026, 12, 14).atStartOfDay(Days.zone).toInstant().toEpochMilli() // a Monday

    private fun at(hour: Double, dayOffset: Int = 0): Long =
        day + dayOffset * 86_400_000L + (hour * 3_600_000).toLong()

    // region Presets

    @Test
    fun presetsFillMacrosAndKetoCountsNetCarbs() {
        val profile = UserProfile.create(false)
        profile.apply(DietPlan.Keto)
        assertEquals(Triple(5, 20, 75), Triple(profile.carbsPercent, profile.proteinPercent, profile.fatPercent))
        assertTrue(profile.useNetCarbs)
        assertEquals(DietPlan.Keto, profile.diet)

        profile.apply(DietPlan.HighProtein)
        assertFalse(profile.useNetCarbs)
        assertEquals(DietPlan.HighProtein, profile.diet)

        profile.proteinPercent += 5
        assertEquals(DietPlan.Custom, profile.diet)
        for (plan in DietPlan.values()) plan.split?.let { assertEquals(100, it.carbs + it.protein + it.fat) }
    }

    @Test
    fun netCarbsSubtractFiber() {
        assertEquals(12.0, Nutrients(0.0, 0.0, 20.0, 0.0, fiber = 8.0).netCarbs, 0.0)
        assertEquals(0.0, Nutrients(0.0, 0.0, 3.0, 0.0, fiber = 8.0).netCarbs, 0.0)
    }

    @Test
    fun fiveTwoLowDaysUseTheLowGoal() {
        val profile = UserProfile.create(false).apply {
            sex = Sex.Female
            fasting = FastingPlan.FiveTwo
            fastingLowDays = setOf(1, 4) // Monday, Thursday
        }
        assertEquals(500, profile.calorieGoal(day))
        assertEquals(profile.baseCalorieGoal, profile.calorieGoal(day + 86_400_000L))
        profile.fasting = FastingPlan.SixteenEight
        assertEquals(profile.baseCalorieGoal, profile.calorieGoal(day))
    }

    // endregion

    // region Fasting clock

    @Test
    fun eatingWindowOpensWithTheFirstMealAfterAFast() {
        // Dinner 7 pm Sunday, breakfast 11 am Monday: an 8-hour window from 11 am.
        val clock = FastingClock(16.0, listOf(at(19.0, -1), at(11.0), at(14.0)))
        assertEquals(State.Eating(at(11.0), at(19.0)), clock.state(at(15.0)))
    }

    @Test
    fun afterTheWindowTheFastRunsFromTheLastMeal() {
        val clock = FastingClock(16.0, listOf(at(19.0, -1), at(11.0), at(18.5)))
        assertEquals(State.Fasting(at(18.5), at(34.5)), clock.state(at(20.0)))
    }

    @Test
    fun startingAFastByHandEndsTheWindow() {
        val clock = FastingClock(16.0, listOf(at(19.0, -1), at(11.0)), startedAt = at(15.0))
        assertEquals(State.Fasting(at(15.0), at(31.0)), clock.state(at(16.0)))
        // Logging food afterwards takes over again.
        val later = FastingClock(16.0, listOf(at(19.0, -1), at(11.0), at(17.0)), startedAt = at(15.0))
        assertEquals(State.Eating(at(11.0), at(19.0)), later.state(at(17.5)))
    }

    @Test
    fun nothingLoggedMeansNotStarted() {
        assertEquals(State.NotStarted, FastingClock(16.0, emptyList()).state(at(9.0)))
    }

    @Test
    fun fastsAndStreakComeFromGaps() {
        // Three nights: 16h, 17h, then a short 13h fast. Daytime gaps (even 9h) aren't fasts.
        val meals = listOf(
            at(18.0, -3), at(10.0, -2), at(12.0, -2), at(17.0, -2), at(10.0, -1), at(19.0, -1), at(8.0),
        )
        val clock = FastingClock(16.0, meals)
        assertEquals(listOf(13.0, 17.0, 16.0), clock.fasts.map { it.hours })
        assertEquals(0, clock.streak(at(9.0))) // the newest fast fell short
        val good = FastingClock(16.0, meals.dropLast(1))
        // The fast running since 7 pm reached 16h at 11 am.
        assertEquals(3, good.streak(at(11.5)))
    }

    // endregion

    // region Whole foods

    @Test
    fun wholeFoodRuleFlagsTheRightFoods() {
        for (name in listOf(
            "Grilled chicken breast", "Salmon fillet", "Eggs, scrambled", "Banana", "Broccoli",
            "Cauliflower Rice", "Unsweetened almond milk", "Steak", "Sweet potato",
        )) {
            assertEquals(name, WholeFoods.Verdict.Whole, WholeFoods.verdict(name))
        }
        val off = listOf(
            "Whole wheat bread" to "Bread", "Spaghetti" to "Pasta", "Brown rice" to "Rice",
            "Flour tortilla" to "Tortillas", "IPA beer" to "Alcohol", "2% Milk" to "Milk",
            "Oat latte" to "Milk", "Potato chips" to "Processed", "Protein bar" to "Processed",
        )
        for ((name, reason) in off) {
            assertEquals(name, WholeFoods.Verdict.Off(reason), WholeFoods.verdict(name))
        }
    }

    @Test
    fun wholeFoodPlanTurnsOnAllThree() {
        val profile = UserProfile.create(false).apply { weeklyGoal = 0.0 }
        WholeFoodPlan.apply(profile)
        assertTrue(profile.wholeFoodsOnly && profile.fasting == FastingPlan.SixteenEight && profile.weeklyGoal < 0)
        assertTrue(WholeFoodPlan.isOn(profile))
    }

    // endregion
}
