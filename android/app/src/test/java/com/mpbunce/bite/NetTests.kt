package com.mpbunce.bite

import com.mpbunce.bite.net.OpenFoodFacts
import com.mpbunce.bite.net.USDAFoods
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class NetTests : LocaleTest() {
    @Test
    fun brandsAreTidied() {
        assertEquals("Butcher S Speciality", OpenFoodFacts.prettyBrand("xx:butcher-s-speciality"))
        assertEquals("Chobani", OpenFoodFacts.prettyBrand("xx:Chobani"))
        assertEquals("", OpenFoodFacts.prettyBrand(null))
    }

    @Test
    fun servingTextSplitsIntoSizeAndUnit() {
        assertEquals(1.0 to "portion (330 ml)", OpenFoodFacts.splitServing("1 portion (330 ml)"))
        assertEquals(2.0 to "cookies", OpenFoodFacts.splitServing("2 cookies"))
        assertEquals(1.0 to "bar", OpenFoodFacts.splitServing("bar"))
        assertEquals(1.5 to "cups", OpenFoodFacts.splitServing("1,5 cups"))
    }

    @Test
    fun productUsesPerServingValuesWhenPresent() {
        val json = """{"status":1,"product":{"product_name":"Yogurt","brands":"Chobani, Other",
            "serving_size":"150 g","nutriments":{"energy-kcal_serving":"120","proteins_serving":12,
            "carbohydrates_serving":9,"fat_serving":3,"sodium_serving":0.05}}}"""
        val p = OpenFoodFacts.parseProduct(json)!!
        assertEquals("Yogurt", p.name)
        assertEquals("Chobani", p.brand)
        val s = p.serving!!
        assertEquals(150.0, s.size, 0.0)
        assertEquals("g", s.unit)
        assertEquals(120.0, s.nutrients.calories, 0.0)
        assertEquals(50.0, s.nutrients.sodium, 1e-9) // g → mg
    }

    @Test
    fun productFallsBackToPer100g() {
        val json = """{"status":1,"product":{"product_name":"Oats","nutriments":{"energy_100g":1674,
            "proteins_100g":13,"carbohydrates_100g":60,"fat_100g":7}}}"""
        val s = OpenFoodFacts.parseProduct(json)!!.serving!!
        assertEquals(100.0, s.size, 0.0)
        assertEquals(400.0, s.nutrients.calories, 0.5) // kJ → kcal
    }

    @Test
    fun unknownBarcodeIsNull() {
        assertNull(OpenFoodFacts.parseProduct("""{"status":0}"""))
        assertNull(OpenFoodFacts.parseProduct("""{"status":1,"product":{"product_name":"X"}}""")!!.serving)
    }

    @Test
    fun searchHitsSkipNamelessProducts() {
        val json = """{"hits":[{"code":"1","product_name":"Apple","brands":["xx:fruit-co"],"serving_size":"1 apple"},
            {"code":"2","product_name":""},{"product_name":"No code"}]}"""
        val hits = OpenFoodFacts.parseSearch(json)
        assertEquals(1, hits.size)
        assertEquals("Fruit Co", hits[0].brand)
    }

    @Test
    fun usdaPrefersAHouseholdPortion() {
        val json = """{"foods":[{"fdcId":1,"description":"Rice, cooked","foodNutrients":[
            {"nutrientId":1008,"value":130},{"nutrientId":1003,"value":2.7},{"nutrientId":1005,"value":28}],
            "foodMeasures":[{"disseminationText":"Quantity not specified","gramWeight":100},
            {"disseminationText":"1 cup","gramWeight":158}]},
            {"fdcId":2,"description":"No energy","foodNutrients":[{"nutrientId":1003,"value":1}]}]}"""
        val hits = USDAFoods.parse(json)
        assertEquals(1, hits.size)
        val h = hits[0]
        assertEquals("1 cup (158 g)", h.servingDescription)
        assertEquals(130 * 1.58, h.perServing.calories, 1e-6)
    }

    @Test
    fun usdaFallsBackTo100Grams() {
        val json = """{"foods":[{"fdcId":3,"description":"Kale","foodNutrients":[{"nutrientId":2048,"value":35}]}]}"""
        val h = USDAFoods.parse(json).single()
        assertEquals("100 g", h.servingDescription)
        assertNotNull(h.perServing)
    }
}
