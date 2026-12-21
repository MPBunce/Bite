package com.mpbunce.bite.net

import com.mpbunce.bite.BuildConfig
import com.mpbunce.bite.core.Nutrients
import com.mpbunce.bite.core.clean
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject

/**
 * Generic (unbranded) foods from USDA FoodData Central.
 * https://fdc.nal.usda.gov/api-guide
 */
object USDAFoods {
    class Hit(
        val fdcID: Int,
        val name: String,
        val servingSize: Double,
        val servingUnit: String,
        val perServing: Nutrients,
    ) {
        val servingDescription: String get() = "${servingSize.clean} $servingUnit"
    }

    class SearchError(message: String, val rejected: Boolean = false) : Exception(message)

    /** Foundation + SR Legacy = whole/raw ingredients; Survey (FNDDS) = everyday dishes with portion sizes. */
    private const val DATA_TYPES = "Foundation,SR Legacy,Survey (FNDDS)"

    suspend fun search(query: String): List<Hit> = try {
        search(query, filtered = true)
    } catch (e: SearchError) {
        // The data-type filter has occasionally been rejected (HTTP 400); retry without it.
        if (e.rejected) search(query, filtered = false) else throw e
    }

    private suspend fun search(query: String, filtered: Boolean): List<Hit> = withContext(Dispatchers.IO) {
        var url = "https://api.nal.usda.gov/fdc/v1/foods/search?api_key=${enc(BuildConfig.USDA_API_KEY)}" +
            "&query=${enc(query)}&pageSize=15"
        if (filtered) url += "&dataType=${enc(DATA_TYPES)}"
        val (code, body) = httpGet(url)
        when (code) {
            429 -> throw SearchError("USDA search limit reached. Add your own free API key to search more.")
            401, 403 -> throw SearchError("The USDA API key isn't valid.")
            400 -> throw SearchError("USDA search is temporarily unavailable. Try again later.", rejected = true)
        }
        parse(body)
    }

    fun parse(json: String): List<Hit> {
        val foods = JSONObject(json).optJSONArray("foods") ?: return emptyList()
        return (0 until foods.length()).mapNotNull { makeHit(foods.getJSONObject(it)) }
    }

    private fun makeHit(food: JSONObject): Hit? {
        val per100g = HashMap<Int, Double>()
        food.optJSONArray("foodNutrients")?.let { arr ->
            for (i in 0 until arr.length()) {
                val n = arr.getJSONObject(i)
                if (n.has("nutrientId") && n.has("value") && !n.isNull("value")) {
                    per100g[n.getInt("nutrientId")] = n.getDouble("value")
                }
            }
        }
        // Energy: 1008 (classic kcal); newer Foundation foods only have Atwater 2048/2047.
        val kcal = per100g[1008] ?: per100g[2048] ?: per100g[2047] ?: return null
        val n100 = Nutrients(
            calories = kcal,
            protein = per100g[1003] ?: 0.0,
            carbs = per100g[1005] ?: 0.0,
            fat = per100g[1004] ?: 0.0,
            fiber = per100g[1079] ?: 0.0,
            sugar = per100g[2000] ?: per100g[1063] ?: 0.0,
            sodium = per100g[1093] ?: 0.0,
        )
        val id = food.getInt("fdcId")
        val name = food.optString("description")

        // Prefer a household portion ("1 cup (250 g)") when USDA provides one; otherwise 100 g.
        val measures = food.optJSONArray("foodMeasures")?.let { arr ->
            (0 until arr.length()).map { arr.getJSONObject(it) }
        } ?: emptyList()
        val measure = preferredMeasure(measures)
        val grams = measure?.takeIf { it.has("gramWeight") && !it.isNull("gramWeight") }?.getDouble("gramWeight")
        val text = measure?.optString("disseminationText")?.trim().orEmpty()
        if (measure != null && grams != null && text.isNotEmpty()) {
            val (size, unit) = splitPortion(text)
            return Hit(id, name, size, "$unit (${grams.clean} g)", n100 * (grams / 100))
        }
        return Hit(id, name, 100.0, "g", n100)
    }

    /**
     * Picks a sensible everyday portion: skips "Quantity not specified", "1 surface inch"
     * and whole-tray sizes; prefers cups, then normal single servings.
     */
    private fun preferredMeasure(measures: List<JSONObject>): JSONObject? {
        val usable = measures.filter { m ->
            val text = m.optString("disseminationText").lowercase()
            val grams = m.optDouble("gramWeight", 0.0)
            grams in 5.0..600.0 && !text.contains("not specified") && !text.contains("surface inch")
        }
        val preferred = listOf("1 cup", "1 serving", "1 medium", "1 piece", "1 slice", "1 sandwich", "1 item")
        for (prefix in preferred) {
            usable.firstOrNull { it.optString("disseminationText").lowercase().startsWith(prefix) }?.let { return it }
        }
        return usable.firstOrNull()
    }

    private val PORTION = Regex("""^(\d+(?:\.\d+)?)\s+(.+)$""")

    /** "1 cup" → (1, "cup"); "1 piece (1/6 of …)" → (1, "piece (1/6 of …)"). */
    fun splitPortion(text: String): Pair<Double, String> {
        val m = PORTION.find(text) ?: return 1.0 to text
        val size = m.groupValues[1].toDoubleOrNull() ?: return 1.0 to text
        if (size <= 0) return 1.0 to text
        return size to m.groupValues[2]
    }
}
