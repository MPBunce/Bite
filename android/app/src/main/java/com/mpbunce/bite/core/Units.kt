package com.mpbunce.bite.core

import java.util.Locale

/** Weights are always *stored* in pounds; this only changes display and input. */
enum class WeightUnit(val raw: String, val title: String) {
    Lb("lb", "lb · ft/in"), Kg("kg", "kg · cm");

    val symbol: String get() = raw

    fun fromPounds(pounds: Double): Double = if (this == Lb) pounds else pounds * KG_PER_LB
    fun toPounds(value: Double): Double = if (this == Lb) value else value / KG_PER_LB

    /** Bare number in this unit, e.g. "81.6", suitable for a text field. */
    fun number(pounds: Double): String = fromPounds(pounds).fraction(0, 1, grouping = false)

    /** "81.6 kg" */
    fun format(pounds: Double): String = "${number(pounds)} $symbol"

    companion object {
        const val KG_PER_LB = 0.45359237
        fun fromRaw(raw: String) = values().firstOrNull { it.raw == raw } ?: Lb
    }
}

/** Water is always *stored* in US cups (8 fl oz); this only changes display and input. */
enum class WaterUnit(val raw: String, val title: String, val perCup: Double, val glass: Double) {
    Cups("cups", "Cups", 1.0, 1.0),
    FlOz("flOz", "fl oz", 8.0, 8.0),
    Ml("ml", "ml", 236.588, 250.0);

    val glassInCups: Double get() = glass / perCup

    fun fromCups(cups: Double): Double = cups * perCup
    fun toCups(value: Double): Double = value / perCup

    fun number(cups: Double): String {
        val value = fromCups(cups)
        return when (this) {
            Cups -> value.fraction(0, 1)
            FlOz -> Math.round(value).toInt().grouped
            Ml -> (Math.round(value / 10) * 10).toInt().grouped
        }
    }

    fun symbol(cups: Double): String = when (this) {
        Cups -> if (Math.abs(fromCups(cups) - 1) < 0.05) "cup" else "cups"
        FlOz -> "fl oz"
        Ml -> "ml"
    }

    /** "64 fl oz", "1 cup", "1,890 ml" */
    fun format(cups: Double): String = "${number(cups)} ${symbol(cups)}"

    companion object {
        fun fromRaw(raw: String) = values().firstOrNull { it.raw == raw } ?: Cups
    }
}

/** In-app light/dark override. */
enum class AppAppearance(val raw: String, val title: String) {
    System("system", "System"), Light("light", "Light"), Dark("dark", "Dark");

    companion object {
        fun fromRaw(raw: String?) = values().firstOrNull { it.raw == raw } ?: System
    }
}

fun Locale.prefersMetric(): Boolean = country !in setOf("US", "LR", "MM")
