package com.mpbunce.bite.core

import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.text.NumberFormat
import java.time.Instant
import java.time.ZoneId
import java.util.Locale

// region Nutrients

data class Nutrients(
    val calories: Double,
    val protein: Double,
    val carbs: Double,
    val fat: Double,
    /** Grams. 0 means "unknown" for foods whose source didn't list it. */
    val fiber: Double = 0.0,
    val sugar: Double = 0.0,
    /** Milligrams. */
    val sodium: Double = 0.0,
) {
    operator fun plus(o: Nutrients) = Nutrients(
        calories + o.calories, protein + o.protein, carbs + o.carbs, fat + o.fat,
        fiber + o.fiber, sugar + o.sugar, sodium + o.sodium,
    )

    operator fun times(f: Double) = Nutrients(
        calories * f, protein * f, carbs * f, fat * f, fiber * f, sugar * f, sodium * f,
    )

    operator fun div(d: Double) = this * (1 / d)

    /** Carbs minus fiber, the number keto diets count. */
    val netCarbs: Double get() = maxOf(0.0, carbs - fiber)

    companion object {
        val ZERO = Nutrients(0.0, 0.0, 0.0, 0.0)
    }
}

fun Iterable<Nutrients>.sum(): Nutrients = fold(Nutrients.ZERO) { a, b -> a + b }

// endregion

// region Meal

enum class Meal(val title: String) {
    Breakfast("Breakfast"), Lunch("Lunch"), Dinner("Dinner"), Snacks("Snacks");

    val raw: String get() = name.lowercase()

    companion object {
        fun fromRaw(raw: String): Meal = values().firstOrNull { it.raw == raw } ?: Snacks

        /** Best guess at which meal the user is logging, based on the time of day. */
        fun suggested(hour: Int = Days.hourOfDay(System.currentTimeMillis())): Meal = when (hour) {
            in 4 until 11 -> Breakfast
            in 11 until 15 -> Lunch
            in 17 until 21 -> Dinner
            else -> Snacks
        }
    }
}

// endregion

// region Days (all dates are stored as epoch milliseconds)

object Days {
    var zone: ZoneId = ZoneId.systemDefault()

    fun now(): Long = System.currentTimeMillis()

    fun startOfDay(ms: Long): Long =
        Instant.ofEpochMilli(ms).atZone(zone).toLocalDate().atStartOfDay(zone).toInstant().toEpochMilli()

    fun addDays(ms: Long, days: Int): Long =
        Instant.ofEpochMilli(ms).atZone(zone).plusDays(days.toLong()).toInstant().toEpochMilli()

    /** Sunday = 0 … Saturday = 6, like `Calendar` weekday − 1. */
    fun weekdayIndex(ms: Long): Int = Instant.ofEpochMilli(ms).atZone(zone).dayOfWeek.value % 7

    fun hourOfDay(ms: Long): Int = Instant.ofEpochMilli(ms).atZone(zone).hour

    fun isToday(ms: Long): Boolean = startOfDay(ms) == startOfDay(now())

    fun sameDay(a: Long, b: Long): Boolean = startOfDay(a) == startOfDay(b)

    const val HOUR_MS = 3_600_000L
}

// endregion

// region Formatting (US-style digits in tests via Locale.setDefault)

private fun symbols() = DecimalFormatSymbols(Locale.getDefault())

/** "1", "1.5", "0.25": no trailing zeros. */
val Double.clean: String get() = DecimalFormat("0.##", symbols()).format(this)

/** Rounded to a whole number, with grouping. */
val Double.kcal: String get() = NumberFormat.getIntegerInstance(Locale.getDefault()).format(Math.round(this))

val Double.grams: String get() = "${Math.round(this)}g"

val Int.grouped: String get() = NumberFormat.getIntegerInstance(Locale.getDefault()).format(this)

fun Double.fraction(min: Int, max: Int, grouping: Boolean = true): String =
    NumberFormat.getNumberInstance(Locale.getDefault()).also {
        it.minimumFractionDigits = min
        it.maximumFractionDigits = max
        it.isGroupingUsed = grouping
    }.format(this)

val String.doubleValue: Double? get() = trim().replace(',', '.').toDoubleOrNull()

// endregion
