package com.mpbunce.bite.net

import com.mpbunce.bite.core.Nutrients
import com.mpbunce.bite.core.doubleValue
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder

internal fun httpGet(url: String, userAgent: String? = null): Pair<Int, String> {
    val conn = URL(url).openConnection() as HttpURLConnection
    try {
        conn.connectTimeout = 15_000
        conn.readTimeout = 15_000
        userAgent?.let { conn.setRequestProperty("User-Agent", it) }
        val code = conn.responseCode
        val stream = if (code in 200..299) conn.inputStream else conn.errorStream
        return code to (stream?.bufferedReader()?.use { it.readText() } ?: "")
    } finally {
        conn.disconnect()
    }
}

internal fun enc(s: String): String = URLEncoder.encode(s, "UTF-8")

/**
 * Minimal client for the free Open Food Facts product API (no key required).
 * https://openfoodfacts.github.io/openfoodfacts-server/api/
 */
object OpenFoodFacts {
    class Serving(val size: Double, val unit: String, val nutrients: Nutrients)

    class Product(
        val name: String,
        val brand: String,
        /** null when the product exists but has no usable calorie data. */
        val serving: Serving?,
    )

    class SearchHit(val code: String, val name: String, val brand: String, val servingText: String)

    private const val USER_AGENT = "Bite/1.0 (Android calorie counter)"

    /** Full-text search. Fast, but returns no nutrition: call [lookup] per hit. */
    suspend fun search(query: String): List<SearchHit> = withContext(Dispatchers.IO) {
        val url = "https://search.openfoodfacts.org/search?q=${enc(query)}&page_size=25" +
            "&fields=${enc("code,product_name,brands,serving_size")}"
        parseSearch(httpGet(url, USER_AGENT).second)
    }

    fun parseSearch(json: String): List<SearchHit> {
        val hits = JSONObject(json).optJSONArray("hits") ?: return emptyList()
        val out = ArrayList<SearchHit>()
        for (i in 0 until hits.length()) {
            val hit = hits.getJSONObject(i)
            val code = hit.optString("code").takeIf { it.isNotEmpty() } ?: continue
            val name = hit.optString("product_name").trim().takeIf { it.isNotEmpty() } ?: continue
            val brands = hit.optJSONArray("brands")
            out.add(
                SearchHit(
                    code, name,
                    prettyBrand(brands?.optString(0)),
                    hit.optString("serving_size").trim(),
                ),
            )
        }
        return out
    }

    private val cache = HashMap<String, Product?>()

    /** Lookup with an in-memory cache so scrolling back doesn't refetch. */
    suspend fun cachedLookup(barcode: String): Product? {
        synchronized(cache) { if (cache.containsKey(barcode)) return cache[barcode] }
        val product = lookup(barcode)
        synchronized(cache) { cache[barcode] = product }
        return product
    }

    /** "xx:butcher-s-speciality" → "Butcher S Speciality"; "xx:Chobani" → "Chobani". */
    fun prettyBrand(raw: String?): String {
        var brand = raw?.trim().orEmpty()
        if (brand.isEmpty()) return ""
        if (brand.length > 2 && brand[2] == ':') brand = brand.substring(3)
        if (brand == brand.lowercase()) {
            brand = brand.replace('-', ' ').split(' ').joinToString(" ") { w ->
                w.replaceFirstChar { it.uppercase() }
            }
        }
        return brand
    }

    /** Returns null when the barcode isn't in the database. */
    suspend fun lookup(barcode: String): Product? = withContext(Dispatchers.IO) {
        val url = "https://world.openfoodfacts.org/api/v2/product/${enc(barcode)}.json" +
            "?fields=${enc("product_name,brands,serving_size,nutriments")}"
        parseProduct(httpGet(url, USER_AGENT).second)
    }

    fun parseProduct(json: String): Product? {
        val root = JSONObject(json)
        if (root.optInt("status") != 1) return null
        val raw = root.optJSONObject("product") ?: return null
        val name = raw.optString("product_name").trim()
        val brand = raw.optString("brands").split(",").firstOrNull()?.trim().orEmpty()
        return Product(name.ifEmpty { "Scanned food" }, brand, parseServing(raw))
    }

    /** Nutriment values arrive as numbers, numeric strings, or unrelated strings ("kcal"). */
    private fun JSONObject.loose(key: String): Double? {
        if (!has(key) || isNull(key)) return null
        return when (val v = get(key)) {
            is Number -> v.toDouble()
            is String -> v.toDoubleOrNull()
            else -> null
        }
    }

    /** Prefer per-serving values (matches the label); fall back to per-100g. */
    private fun parseServing(raw: JSONObject): Serving? {
        val n = raw.optJSONObject("nutriments") ?: JSONObject()
        val servingText = raw.optString("serving_size").trim()

        val kcalServing = n.loose("energy-kcal_serving")
        if (kcalServing != null && servingText.isNotEmpty()) {
            val (size, unit) = splitServing(servingText)
            return Serving(
                size, unit,
                Nutrients(
                    calories = kcalServing,
                    protein = n.loose("proteins_serving") ?: 0.0,
                    carbs = n.loose("carbohydrates_serving") ?: 0.0,
                    fat = n.loose("fat_serving") ?: 0.0,
                    fiber = n.loose("fiber_serving") ?: 0.0,
                    sugar = n.loose("sugars_serving") ?: 0.0,
                    sodium = (n.loose("sodium_serving") ?: 0.0) * 1000,
                ),
            )
        }

        val kcal100 = n.loose("energy-kcal_100g") ?: n.loose("energy_100g")?.let { it / 4.184 }
        if (kcal100 != null) {
            return Serving(
                100.0, "g",
                Nutrients(
                    calories = kcal100,
                    protein = n.loose("proteins_100g") ?: 0.0,
                    carbs = n.loose("carbohydrates_100g") ?: 0.0,
                    fat = n.loose("fat_100g") ?: 0.0,
                    fiber = n.loose("fiber_100g") ?: 0.0,
                    sugar = n.loose("sugars_100g") ?: 0.0,
                    sodium = (n.loose("sodium_100g") ?: 0.0) * 1000,
                ),
            )
        }
        return null
    }

    private val SERVING = Regex("""^(\d+(?:[.,]\d+)?)\s*(.+)$""")

    /** "1 portion (330 ml)" → (1, "portion (330 ml)"); "2 cookies" → (2, "cookies"); "bar" → (1, "bar"). */
    fun splitServing(text: String): Pair<Double, String> {
        val m = SERVING.find(text) ?: return 1.0 to text
        val size = m.groupValues[1].doubleValue ?: return 1.0 to text
        if (size <= 0) return 1.0 to text
        return size to m.groupValues[2]
    }
}

@Suppress("unused")
private fun JSONArray.strings(): List<String> = (0 until length()).map { optString(it) }
