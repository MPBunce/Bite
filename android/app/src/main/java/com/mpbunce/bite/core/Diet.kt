package com.mpbunce.bite.core

// region Diet presets

/**
 * Ready-made macro splits. Picking one fills in the carb / protein / fat percentages, which
 * can still be adjusted afterwards; the plan shown is whichever preset the numbers match.
 */
enum class DietPlan(val raw: String, val title: String, val split: Split?, val detail: String) {
    Balanced("balanced", "Balanced", Split(40, 30, 30), "An even mix, easy to stick with."),
    HighProtein(
        "highProtein", "High Protein", Split(30, 40, 30),
        "More protein to keep you full and protect muscle while you lose weight.",
    ),
    LowCarb("lowCarb", "Low Carb", Split(20, 30, 50), "Fewer carbs, more fat. A gentler step toward keto."),
    Keto(
        "keto", "Keto", Split(5, 20, 75),
        "Very low carb, high fat. Counts net carbs (carbs minus fiber); most people aim for 20–25 g a day.",
    ),
    Custom("custom", "Custom", null, "Your own percentages.");

    /** Carbs, protein, fat as % of calories. */
    data class Split(val carbs: Int, val protein: Int, val fat: Int)

    companion object {
        /** The preset these percentages match, or custom. */
        fun matching(carbs: Int, protein: Int, fat: Int): DietPlan =
            values().firstOrNull { it.split == Split(carbs, protein, fat) } ?: Custom
    }
}

// endregion

// region Intermittent fasting

enum class FastingPlan(val raw: String, val title: String, val detail: String, val fastHours: Double?) {
    Off("off", "Off", "", null),
    SixteenEight("sixteenEight", "16:8", "Fast 16 hours, eat within 8. The most popular way to start.", 16.0),
    EighteenSix("eighteenSix", "18:6", "Fast 18 hours, eat within 6.", 18.0),
    TwentyFour("twentyFour", "20:4", "Fast 20 hours, eat within 4.", 20.0),
    Omad("omad", "One meal a day", "Fast 23 hours and eat one meal within an hour.", 23.0),

    /** Limits calories on two days instead of fasting by the clock. */
    FiveTwo("fiveTwo", "5:2", "Eat normally 5 days a week and about 500–600 calories on 2 days.", null);

    val eatingHours: Double? get() = fastHours?.let { 24 - it }

    companion object {
        fun fromRaw(raw: String) = values().firstOrNull { it.raw == raw } ?: Off
    }
}

/**
 * Works out fasts from when food was logged. A gap of at least [MINIMUM_FAST_MS] between two
 * meals is a fast; the meal after a fast opens the eating window. Times are epoch milliseconds.
 */
class FastingClock(
    private val fastHours: Double,
    /** When food was eaten. */
    meals: List<Long>,
    /** "Start fast now": a fast started by hand, for food that wasn't logged. */
    private val startedAt: Long? = null,
) {
    data class Fast(val start: Long, val end: Long) {
        val hours: Double get() = (end - start).toDouble() / Days.HOUR_MS
    }

    sealed interface State {
        /** Nothing logged yet to count from. */
        object NotStarted : State

        /** Fasting since [start]; the goal is reached at [goal]. */
        data class Fasting(val start: Long, val goal: Long) : State

        /** The eating window opened at [opened] and closes at [closes]. */
        data class Eating(val opened: Long, val closes: Long) : State
    }

    private val meals = meals.sorted()

    private fun hoursMs(h: Double) = (h * Days.HOUR_MS).toLong()

    fun state(now: Long = Days.now()): State {
        val past = meals.filter { it <= now }
        val manual = startedAt?.takeIf { it <= now }
        // A fast started by hand after the last meal wins.
        if (manual != null && manual >= (past.lastOrNull() ?: Long.MIN_VALUE)) {
            return State.Fasting(manual, manual + hoursMs(fastHours))
        }
        val last = past.lastOrNull() ?: return State.NotStarted
        // The first meal after the most recent fast opens the eating window.
        var opened = past[0]
        for (i in 1 until past.size) {
            if (past[i] - past[i - 1] >= MINIMUM_FAST_MS) opened = past[i]
        }
        val closes = opened + hoursMs(24 - fastHours)
        if (now < closes) return State.Eating(opened, closes)
        return State.Fasting(last, last + hoursMs(fastHours))
    }

    /** Finished fasts, newest first. */
    val fasts: List<Fast>
        get() = (1 until meals.size)
            .filter { meals[it] - meals[it - 1] >= MINIMUM_FAST_MS }
            .map { Fast(meals[it - 1], meals[it]) }
            .reversed()

    fun reachedGoal(fast: Fast): Boolean = fast.hours >= fastHours

    /** Fasts in a row that reached the goal, newest back, counting one in progress that already has. */
    fun streak(now: Long = Days.now()): Int {
        var count = 0
        (state(now) as? State.Fasting)?.let { if (now >= it.goal) count += 1 }
        for (fast in fasts) {
            if (fast.end > now) continue
            if (!reachedGoal(fast)) break
            count += 1
        }
        return count
    }

    companion object {
        /** Shorter gaps are just time between meals (even a skipped lunch), not a fast. */
        const val MINIMUM_FAST_MS = 12 * Days.HOUR_MS
    }
}

// endregion

// region Whole foods only

/**
 * The whole-food rule: meat, fish, eggs, fruit and vegetables are in; bread, pasta, rice,
 * tortillas, processed foods, alcohol and milk are out. Logged foods carry only a name, so this
 * goes by words in the name, and errs toward letting a food through when it can't tell.
 */
object WholeFoods {
    sealed interface Verdict {
        object Whole : Verdict
        data class Off(val reason: String) : Verdict
    }

    /** Words that put a food outside the rule, with why. Checked as whole words. */
    val excluded: List<Pair<String, List<String>>> = listOf(
        "Bread" to listOf(
            "bread", "toast", "bagel", "bun", "buns", "roll", "rolls", "croissant", "muffin", "pita",
            "naan", "baguette", "brioche", "sandwich", "burger", "sub", "wrap", "pancake", "pancakes",
            "waffle", "waffles", "biscuit", "biscuits", "crackers", "cracker", "pretzel", "pretzels",
        ),
        "Pasta" to listOf(
            "pasta", "spaghetti", "macaroni", "noodle", "noodles", "penne", "lasagna", "linguine",
            "fettuccine", "ramen", "ravioli", "gnocchi", "couscous",
        ),
        "Rice" to listOf("rice", "risotto", "sushi", "paella"),
        "Tortillas" to listOf("tortilla", "tortillas", "taco", "tacos", "burrito", "quesadilla", "nachos", "enchilada"),
        "Alcohol" to listOf(
            "beer", "wine", "vodka", "whiskey", "whisky", "rum", "gin", "tequila", "cocktail",
            "margarita", "cider", "lager", "ale", "ipa", "seltzer", "sake", "champagne", "prosecco",
        ),
        "Milk" to listOf("milk", "latte", "cappuccino", "milkshake", "frappuccino"),
        "Processed" to listOf(
            "chips", "crisps", "soda", "cola", "candy", "chocolate", "cookie", "cookies", "cake",
            "donut", "doughnut", "pizza", "cereal", "granola", "bar", "fries", "hot dog", "sausage",
            "bacon", "ham", "salami", "pepperoni", "jerky", "nuggets", "ice cream", "pastry",
            "pie", "syrup", "sweetened", "frosted", "energy drink", "protein shake", "oreo",
        ),
    )

    /**
     * Words that keep a food in even when an excluded word appears ("coconut milk" isn't dairy,
     * "cauliflower rice" isn't rice, "lettuce wrap" isn't bread).
     */
    val exceptions = listOf("coconut milk", "almond milk", "cauliflower rice", "lettuce wrap", "collard wrap")

    fun verdict(name: String): Verdict {
        var text = " " + name.lowercase().map { if (it.isLetter()) it else ' ' }.joinToString("") + " "
        for (e in exceptions) text = text.replace(" $e ", " ")
        for ((reason, words) in excluded) {
            if (words.any { text.contains(" $it ") }) return Verdict.Off(reason)
        }
        return Verdict.Whole
    }
}

/** Whole foods only, a calorie deficit and an 8-hour eating window, in one tap. */
object WholeFoodPlan {
    fun apply(profile: UserProfile) {
        profile.wholeFoodsOnly = true
        if (profile.fasting == FastingPlan.Off) profile.fasting = FastingPlan.SixteenEight
        if (profile.weeklyGoal >= 0) profile.weeklyGoal = -1.0
        if (profile.diet == DietPlan.Keto || profile.diet == DietPlan.Custom) profile.apply(DietPlan.HighProtein)
    }

    fun isOn(profile: UserProfile): Boolean =
        profile.wholeFoodsOnly && profile.fasting != FastingPlan.Off && profile.weeklyGoal < 0
}

// endregion
