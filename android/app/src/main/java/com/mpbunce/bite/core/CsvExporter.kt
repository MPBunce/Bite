package com.mpbunce.bite.core

import java.time.Instant
import java.util.Locale

enum class ExportRange(val title: String) {
    Last30("Last 30 Days"), Last90("Last 90 Days"), LastYear("Last Year"), All("All Time");

    fun startDate(now: Long = Days.now()): Long {
        val today = Days.startOfDay(now)
        return when (this) {
            Last30 -> Days.addDays(today, -29)
            Last90 -> Days.addDays(today, -89)
            LastYear -> Days.addDays(today, -364)
            All -> 0L
        }
    }
}

/** Builds the user's data as spreadsheet-friendly CSV files. */
object CsvExporter {
    val fileDescriptions = listOf(
        "daily_summary.csv" to "One row per day: calories, macros, exercise, water",
        "food_diary.csv" to "Every food you logged, by meal",
        "exercise.csv" to "Every workout and calories burned",
        "water.csv" to "Daily water totals",
        "weight.csv" to "Every weigh-in",
    )

    /** Returns (file name, contents) pairs. */
    fun build(
        profile: UserProfile,
        foods: List<FoodEntry>,
        exercises: List<ExerciseEntry>,
        water: List<WaterEntry>,
        weights: List<WeightEntry>,
        activity: List<ActivityDay>,
    ): List<Pair<String, String>> {
        val weightUnit = profile.weightUnit
        val waterUnit = profile.waterUnit
        val waterColumn = "water_${if (waterUnit == WaterUnit.FlOz) "fl_oz" else waterUnit.raw}"
        val activeByDay = activity.groupBy { Days.startOfDay(it.date) }.mapValues { (_, v) -> v.maxOf { it.activeCalories } }

        val waterByDay = water.groupBy { Days.startOfDay(it.date) }.mapValues { (_, v) -> v.sumOf { it.cups } }
        val foodByDay = foods.groupBy { Days.startOfDay(it.date) }
        val exerciseByDay = exercises.groupBy { Days.startOfDay(it.date) }
        val days = (foodByDay.keys + exerciseByDay.keys + waterByDay.keys + activeByDay.keys).toSortedSet()

        fun waterText(cups: Double) = waterUnit.number(cups).replace(",", "")

        val summaryRows = days.map { day ->
            val n = (foodByDay[day] ?: emptyList()).map { it.nutrients }.sum()
            val burned = ActivityDay.burned(
                (exerciseByDay[day] ?: emptyList()).sumOf { it.caloriesBurned },
                activeByDay[day] ?: 0.0,
            )
            listOf(
                day(day), num(n.calories, 0), num(burned, 0), num(n.calories - burned, 0),
                num(n.carbs), num(n.fat), num(n.protein), num(n.fiber), num(n.sugar), num(n.sodium, 0),
                waterText(waterByDay[day] ?: 0.0),
            )
        }

        return listOf(
            "daily_summary.csv" to csv(
                listOf(
                    "date", "food_calories", "exercise_calories", "net_calories",
                    "carbs_g", "fat_g", "protein_g", "fiber_g", "sugar_g", "sodium_mg", waterColumn,
                ),
                summaryRows,
            ),
            "food_diary.csv" to csv(
                listOf(
                    "date", "meal", "food", "brand", "servings", "serving_size",
                    "calories", "carbs_g", "fat_g", "protein_g", "fiber_g", "sugar_g", "sodium_mg",
                ),
                foods.map { e ->
                    val n = e.nutrients
                    listOf(
                        day(e.date), e.meal.title, e.name, e.brand, num(e.servings, 2), e.servingDescription,
                        num(n.calories, 0), num(n.carbs), num(n.fat), num(n.protein),
                        num(n.fiber), num(n.sugar), num(n.sodium, 0),
                    )
                },
            ),
            "exercise.csv" to csv(
                listOf("date", "exercise", "minutes", "calories_burned"),
                exercises.map { listOf(day(it.date), it.name, it.minutes.toString(), num(it.caloriesBurned, 0)) },
            ),
            "water.csv" to csv(
                listOf("date", waterColumn),
                waterByDay.keys.sorted().map { listOf(day(it), waterText(waterByDay[it] ?: 0.0)) },
            ),
            "weight.csv" to csv(
                listOf("date", "weight_${weightUnit.symbol}"),
                weights.map { listOf(day(it.date), num(weightUnit.fromPounds(it.pounds))) },
            ),
        )
    }

    fun csv(header: List<String>, rows: List<List<String>>): String =
        (listOf(header) + rows).joinToString("\n") { row -> row.joinToString(",") { escape(it) } } + "\n"

    /**
     * RFC 4180 quoting, plus a guard against spreadsheet formula injection
     * (food names come from a public database).
     */
    fun escape(field: String): String {
        var value = field
        if (value.isNotEmpty() && value[0] in "=+-@" && value.toDoubleOrNull() == null) {
            value = "'$value"
        }
        if (value.any { it == ',' || it == '"' || it == '\n' || it == '\r' }) {
            return "\"" + value.replace("\"", "\"\"") + "\""
        }
        return value
    }

    /** Locale-independent number (always "." decimals, no grouping). */
    fun num(value: Double, digits: Int = 1): String = String.format(Locale.US, "%.${digits}f", value)

    fun day(ms: Long): String = Instant.ofEpochMilli(ms).atZone(Days.zone).toLocalDate().toString()
}
