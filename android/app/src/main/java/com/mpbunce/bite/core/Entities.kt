package com.mpbunce.bite.core

import androidx.room.Entity
import androidx.room.Ignore
import androidx.room.PrimaryKey
import java.util.Locale

// region Food (the database / library)

@Entity(tableName = "food")
class Food {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var name: String = ""
    var brand: String = ""
    var servingSize: Double = 0.0
    var servingUnit: String = ""
    var calories: Double = 0.0
    var protein: Double = 0.0
    var carbs: Double = 0.0
    var fat: Double = 0.0
    var isCustom: Boolean = false
    var isFavorite: Boolean = false
    var lastUsed: Long? = null
    var useCount: Int = 0

    /** UPC / EAN code for packaged foods, so a re-scan finds it locally. */
    var barcode: String? = null

    /** USDA FoodData Central ID for generic foods saved from USDA search. */
    var usdaID: Int? = null
    var fiber: Double = 0.0
    var sugar: Double = 0.0
    var sodium: Double = 0.0

    /** JSON-encoded list of ingredients when this food is a recipe. */
    var recipeData: String? = null

    /** How many servings the recipe makes. */
    var recipeServings: Double = 1.0

    constructor()

    @Ignore
    constructor(
        name: String, brand: String = "", servingSize: Double, servingUnit: String,
        calories: Double, protein: Double, carbs: Double, fat: Double, isCustom: Boolean,
    ) {
        this.name = name
        this.brand = brand
        this.servingSize = servingSize
        this.servingUnit = servingUnit
        this.calories = calories
        this.protein = protein
        this.carbs = carbs
        this.fat = fat
        this.isCustom = isCustom
    }

    val servingDescription: String get() = "${servingSize.clean} $servingUnit"

    var nutrients: Nutrients
        get() = Nutrients(calories, protein, carbs, fat, fiber, sugar, sodium)
        set(v) {
            calories = v.calories; protein = v.protein; carbs = v.carbs; fat = v.fat
            fiber = v.fiber; sugar = v.sugar; sodium = v.sodium
        }

    val isRecipe: Boolean get() = recipeData != null

    /** Grams in one serving, when we can tell ("100 g", "1 cup (250 g)", "4 oz"). */
    val gramsPerServing: Double? get() = grams(servingSize, servingUnit)

    fun markUsed() {
        lastUsed = Days.now()
        useCount += 1
    }

    companion object {
        private val PAREN_GRAMS = Regex("""\((\d+(?:\.\d+)?)\s*g\)""")
        private val SERVING_TEXT = Regex("""^(\d+(?:\.\d+)?)\s+(.+)$""")

        fun grams(servingSize: Double, unit: String): Double? {
            val u = unit.trim().lowercase()
            if (u == "g" || u == "grams" || u == "gram") return servingSize
            if (u == "oz") return servingSize * 28.3495
            PAREN_GRAMS.find(u)?.let { return it.groupValues[1].toDoubleOrNull() }
            return null
        }

        /** Grams for a serving description like "1 cup (250 g)" or "4 oz". */
        fun gramsFromDescription(text: String): Double? {
            val m = SERVING_TEXT.find(text) ?: return null
            val size = m.groupValues[1].toDoubleOrNull() ?: return null
            return grams(size, m.groupValues[2])
        }
    }
}

// endregion

// region Diary entries

/**
 * A logged food. Nutrition is snapshotted so editing or deleting the
 * source food never changes past diary days.
 */
@Entity(tableName = "food_entry")
class FoodEntry {
    @PrimaryKey(autoGenerate = true) var id: Long = 0

    /** Start of the day this was eaten, epoch ms. */
    var date: Long = 0
    var mealRaw: String = ""
    var servings: Double = 0.0
    var name: String = ""
    var brand: String = ""
    var servingDescription: String = ""
    var caloriesPerServing: Double = 0.0
    var proteinPerServing: Double = 0.0
    var carbsPerServing: Double = 0.0
    var fatPerServing: Double = 0.0
    var fiberPerServing: Double = 0.0
    var sugarPerServing: Double = 0.0
    var sodiumPerServing: Double = 0.0
    var createdAt: Long = 0

    constructor()

    @Ignore
    constructor(
        date: Long, meal: Meal, servings: Double, name: String, brand: String,
        servingDescription: String, perServing: Nutrients,
    ) {
        this.date = Days.startOfDay(date)
        this.mealRaw = meal.raw
        this.servings = servings
        this.name = name
        this.brand = brand
        this.servingDescription = servingDescription
        caloriesPerServing = perServing.calories
        proteinPerServing = perServing.protein
        carbsPerServing = perServing.carbs
        fatPerServing = perServing.fat
        fiberPerServing = perServing.fiber
        sugarPerServing = perServing.sugar
        sodiumPerServing = perServing.sodium
        createdAt = Days.now()
    }

    @Ignore
    constructor(food: Food, servings: Double, meal: Meal, date: Long) :
        this(date, meal, servings, food.name, food.brand, food.servingDescription, food.nutrients)

    var meal: Meal
        get() = Meal.fromRaw(mealRaw)
        set(v) {
            mealRaw = v.raw
        }

    val perServing: Nutrients
        get() = Nutrients(
            caloriesPerServing, proteinPerServing, carbsPerServing, fatPerServing,
            fiberPerServing, sugarPerServing, sodiumPerServing,
        )

    val nutrients: Nutrients get() = perServing * servings
}

@Entity(tableName = "exercise_entry")
class ExerciseEntry {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var date: Long = 0
    var name: String = ""
    var minutes: Int = 0
    var caloriesBurned: Double = 0.0
    var createdAt: Long = 0

    /** Set when imported from a health platform, so re-imports don't duplicate it. */
    var healthID: String? = null

    constructor()

    @Ignore
    constructor(date: Long, name: String, minutes: Int, caloriesBurned: Double) {
        this.date = Days.startOfDay(date)
        this.name = name
        this.minutes = minutes
        this.caloriesBurned = caloriesBurned
        this.createdAt = Days.now()
    }
}

@Entity(tableName = "water_entry")
class WaterEntry {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var date: Long = 0
    var cups: Double = 0.0
    var createdAt: Long = 0

    constructor()

    @Ignore
    constructor(date: Long, cups: Double = 1.0) {
        this.date = Days.startOfDay(date)
        this.cups = cups
        this.createdAt = Days.now()
    }
}

@Entity(tableName = "weight_entry")
class WeightEntry {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var date: Long = 0
    var pounds: Double = 0.0
    var healthID: String? = null

    constructor()

    @Ignore
    constructor(date: Long, pounds: Double) {
        this.date = date
        this.pounds = pounds
    }
}

// endregion

// region Saved meals

/** A named group of foods logged together ("My usual breakfast"). Items are stored as JSON. */
@Entity(tableName = "saved_meal")
class SavedMeal {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var name: String = ""
    var itemsJson: String = "[]"
    var createdAt: Long = 0
    var lastUsed: Long? = null

    constructor()

    @Ignore
    constructor(name: String, itemsJson: String) {
        this.name = name
        this.itemsJson = itemsJson
        this.createdAt = Days.now()
    }
}

/** Steps and active calories for one day, imported from a health platform. */
@Entity(tableName = "activity_day")
class ActivityDay {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var date: Long = 0
    var steps: Double = 0.0
    var activeCalories: Double = 0.0
    var updatedAt: Long = 0

    constructor()

    @Ignore
    constructor(date: Long) {
        this.date = Days.startOfDay(date)
    }

    companion object {
        /**
         * Calories burned for a day: logged workouts, or the platform's active calories if higher.
         * Workouts recorded by a watch are already part of active calories, so taking the
         * larger value (rather than adding) avoids counting them twice.
         */
        fun burned(logged: Double, active: Double): Double = maxOf(logged, active)
    }
}

// endregion

// region Profile

enum class Sex(val raw: String, val title: String) {
    Male("male", "Male"), Female("female", "Female");

    companion object {
        fun fromRaw(raw: String) = values().firstOrNull { it.raw == raw } ?: Male
    }
}

enum class ActivityLevel(val raw: String, val title: String, val detail: String, val multiplier: Double) {
    Sedentary("sedentary", "Not Very Active", "Mostly sitting (desk job, little walking)", 1.2),
    Light("light", "Lightly Active", "On your feet part of the day (teacher, retail)", 1.375),
    Active("active", "Active", "Physically active most of the day (server, nurse)", 1.55),
    VeryActive("veryActive", "Very Active", "Heavy physical work (construction, trainer)", 1.725);

    companion object {
        fun fromRaw(raw: String) = values().firstOrNull { it.raw == raw } ?: Light
    }
}

object WeeklyGoal {
    val loseOptions = listOf(-0.5, -1.0, -1.5, -2.0)
    val gainOptions = listOf(0.5, 1.0)
    val all = listOf(-2.0, -1.5, -1.0, -0.5, 0.0, 0.5, 1.0)

    fun label(value: Double, unit: WeightUnit = WeightUnit.Lb): String {
        if (value == 0.0) return "Maintain weight"
        // 2 decimals so kg shows the real rate (1 lb = 0.45 kg, not "0.5 kg").
        val amount = unit.fromPounds(Math.abs(value)).fraction(0, 2)
        return "${if (value < 0) "Lose" else "Gain"} $amount ${unit.symbol} per week"
    }
}

/** Single-row table holding the user's body stats and goals. */
@Entity(tableName = "user_profile")
class UserProfile {
    @PrimaryKey(autoGenerate = true) var id: Long = 0
    var hasOnboarded: Boolean = false
    var createdAt: Long = 0
    var sexRaw: String = Sex.Male.raw
    var age: Int = 30
    var heightInches: Double = 70.0
    var startWeight: Double = 180.0
    var currentWeight: Double = 180.0
    var goalWeight: Double = 170.0

    /** Pounds per week; negative = lose. */
    var weeklyGoal: Double = -1.0
    var activityRaw: String = ActivityLevel.Light.raw
    var carbsPercent: Int = 50
    var proteinPercent: Int = 20
    var fatPercent: Int = 30

    /** Daily water goal, stored in US cups. */
    var waterGoal: Double = 8.0
    var useCustomCalories: Boolean = false

    /** Earn calories from steps/activity; the goal then starts from a resting baseline. */
    var useActivityCalories: Boolean = false

    /** Daily minimum (fiber) and limits (sugar, sodium). */
    var fiberGoal: Double = 30.0
    var sugarGoal: Double = 50.0
    var sodiumGoal: Double = 2300.0

    /** Per-meal calorie targets as % of the daily goal (Breakfast, Lunch, Dinner, Snacks). */
    var mealTargetsEnabled: Boolean = false
    var mealTargetsRaw: String = "25,35,30,10"
    var customCalories: Int = 2000

    /** Different calorie targets per weekday (e.g. more on training days). */
    var weekdayGoalsEnabled: Boolean = false

    /** Calorie offsets Sunday…Saturday, comma-separated. */
    var weekdayAdjustmentsRaw: String = "0,0,0,0,0,0,0"

    /** Count carbs minus fiber (keto turns this on). */
    var useNetCarbs: Boolean = false

    /** Flag foods outside the whole-food rule (see [WholeFoods]). */
    var wholeFoodsOnly: Boolean = false
    var fastingRaw: String = FastingPlan.Off.raw

    /** 5:2 low-calorie days, as weekday index (0 = Sunday), comma-separated. */
    var fastingLowDaysRaw: String = "1,4"

    /** "Start fast now", for food that wasn't logged. */
    var fastStartedAt: Long? = null
    var weightUnitRaw: String = WeightUnit.Lb.raw
    var waterUnitRaw: String = WaterUnit.Cups.raw

    var weightUnit: WeightUnit
        get() = WeightUnit.fromRaw(weightUnitRaw)
        set(v) {
            weightUnitRaw = v.raw
        }

    var waterUnit: WaterUnit
        get() = WaterUnit.fromRaw(waterUnitRaw)
        set(v) {
            waterUnitRaw = v.raw
        }

    var sex: Sex
        get() = Sex.fromRaw(sexRaw)
        set(v) {
            sexRaw = v.raw
        }

    var activity: ActivityLevel
        get() = ActivityLevel.fromRaw(activityRaw)
        set(v) {
            activityRaw = v.raw
        }

    /** Mifflin-St Jeor basal metabolic rate. */
    val bmr: Double
        get() {
            val kg = currentWeight * 0.453592
            val cm = heightInches * 2.54
            return 10 * kg + 6.25 * cm - 5 * age + (if (sex == Sex.Male) 5 else -161)
        }

    val maintenanceCalories: Double
        get() = bmr * (if (useActivityCalories) ActivityLevel.Sedentary.multiplier else activity.multiplier)

    /** 1 lb of fat ≈ 3,500 kcal, so 1 lb/week ≈ 500 kcal/day. */
    val recommendedCalories: Int
        get() {
            val raw = maintenanceCalories + weeklyGoal * 500
            val floor = if (sex == Sex.Male) 1500 else 1200
            return maxOf(floor, (Math.round(raw / 10.0) * 10).toInt())
        }

    /** Goal before any per-weekday adjustment. */
    val baseCalorieGoal: Int get() = if (useCustomCalories) customCalories else recommendedCalories

    /** Offsets indexed by weekday (0 = Sunday). */
    var weekdayAdjustments: List<Int>
        get() {
            val values = weekdayAdjustmentsRaw.split(",").filter { it.isNotEmpty() }.map { it.toIntOrNull() ?: 0 }
            return if (values.size == 7) values else List(7) { 0 }
        }
        set(v) {
            weekdayAdjustmentsRaw = v.joinToString(",")
        }

    fun calorieGoal(on: Long): Int {
        if (isLowCalorieDay(on)) return lowDayCalories
        if (!weekdayGoalsEnabled) return baseCalorieGoal
        return maxOf(1000, baseCalorieGoal + weekdayAdjustments[Days.weekdayIndex(on)])
    }

    /** Today's goal. */
    val calorieGoal: Int get() = calorieGoal(Days.now())

    val carbsGoal: Double get() = calorieGoal * carbsPercent / 100.0 / 4
    val proteinGoal: Double get() = calorieGoal * proteinPercent / 100.0 / 4
    val fatGoal: Double get() = calorieGoal * fatPercent / 100.0 / 9
    val macroPercentTotal: Int get() = carbsPercent + proteinPercent + fatPercent

    // region Diet and fasting

    val diet: DietPlan get() = DietPlan.matching(carbsPercent, proteinPercent, fatPercent)

    /** Fills in the preset's macros. Keto counts net carbs; the others don't. */
    fun apply(plan: DietPlan) {
        val split = plan.split ?: return
        carbsPercent = split.carbs; proteinPercent = split.protein; fatPercent = split.fat
        useNetCarbs = plan == DietPlan.Keto
    }

    var fasting: FastingPlan
        get() = FastingPlan.fromRaw(fastingRaw)
        set(v) {
            fastingRaw = v.raw
        }

    var fastingLowDays: Set<Int>
        get() = fastingLowDaysRaw.split(",").mapNotNull { it.toIntOrNull() }.filter { it in 0..6 }.toSet()
        set(v) {
            fastingLowDaysRaw = v.sorted().joinToString(",")
        }

    /** The 5:2 low-day target: about a quarter of maintenance, commonly 500 for women and 600 for men. */
    val lowDayCalories: Int get() = if (sex == Sex.Male) 600 else 500

    fun isLowCalorieDay(date: Long): Boolean =
        fasting == FastingPlan.FiveTwo && Days.weekdayIndex(date) in fastingLowDays

    // endregion

    // region Meal targets

    var mealTargetPercents: List<Int>
        get() {
            val values = mealTargetsRaw.split(",").filter { it.isNotEmpty() }.map { it.toIntOrNull() ?: 0 }
            return if (values.size == Meal.values().size) values
            else listOf(25, 35, 30, 10)
        }
        set(v) {
            mealTargetsRaw = v.joinToString(",")
        }

    fun mealPercent(meal: Meal): Int = mealTargetPercents[meal.ordinal]

    /** Calorie target for one meal on a given day (respects weekday goals). */
    fun mealTarget(meal: Meal, on: Long): Int =
        Math.round(calorieGoal(on) * mealPercent(meal) / 100.0).toInt()

    // endregion

    companion object {
        /** A new profile, with metric units for people outside the US. */
        fun create(metric: Boolean = Locale.getDefault().prefersMetric()): UserProfile = UserProfile().apply {
            createdAt = Days.now()
            if (metric) {
                weightUnit = WeightUnit.Kg
                waterUnit = WaterUnit.Ml
                waterGoal = WaterUnit.Ml.toCups(2000.0)
            }
        }
    }
}

// endregion

// region Day summary

/** Everything logged on one day. */
data class DaySummary(
    val foods: List<FoodEntry>,
    val exercises: List<ExerciseEntry>,
    val water: List<WaterEntry>,
    val activity: List<ActivityDay> = emptyList(),
) {
    val food: Nutrients get() = foods.map { it.nutrients }.sum()
    val loggedExerciseCalories: Double get() = exercises.sumOf { it.caloriesBurned }
    val activeCalories: Double get() = activity.firstOrNull()?.activeCalories ?: 0.0
    val steps: Double? get() = activity.firstOrNull()?.steps

    /** Total burned (logged workouts or platform activity, whichever is higher). */
    val exerciseCalories: Double get() = ActivityDay.burned(loggedExerciseCalories, activeCalories)

    /** Extra calories earned from platform activity beyond logged workouts. */
    val activityAdjustment: Double get() = maxOf(0.0, activeCalories - loggedExerciseCalories)
    val exerciseMinutes: Int get() = exercises.sumOf { it.minutes }
    val waterCups: Double get() = water.sumOf { it.cups }

    fun entries(meal: Meal): List<FoodEntry> = foods.filter { it.meal == meal }
    fun calories(meal: Meal): Double = entries(meal).sumOf { it.nutrients.calories }
    fun remaining(goal: Int): Double = goal - food.calories + exerciseCalories
}

// endregion

/** Exponentially smoothed weight trend. Each new weigh-in moves the trend 25% toward it. */
object WeightTrend {
    fun smoothed(values: List<Double>, alpha: Double = 0.25): List<Double> {
        val result = ArrayList<Double>()
        for (v in values) {
            val last = result.lastOrNull()
            result.add(if (last == null) v else last + alpha * (v - last))
        }
        return result
    }

    /** Trend value at the last weigh-in on or before [daysAgo] days ago. */
    fun value(daysAgo: Int, dates: List<Long>, trend: List<Double>, now: Long = Days.now()): Double? {
        val cutoff = Days.addDays(now, -daysAgo)
        val index = dates.indexOfLast { it <= cutoff }
        return if (index >= 0) trend[index] else null
    }
}
