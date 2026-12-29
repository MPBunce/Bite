package com.mpbunce.bite

import android.app.Application
import android.content.Context
import android.content.Intent
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.FileProvider
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.mpbunce.bite.core.AppAppearance
import com.mpbunce.bite.core.CsvExporter
import com.mpbunce.bite.core.DaySummary
import com.mpbunce.bite.core.Days
import com.mpbunce.bite.core.ExerciseEntry
import com.mpbunce.bite.core.ExportRange
import com.mpbunce.bite.core.Food
import com.mpbunce.bite.core.FoodDatabase
import com.mpbunce.bite.core.FoodEntry
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.Nutrients
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WaterEntry
import com.mpbunce.bite.core.WeightEntry
import com.mpbunce.bite.net.OpenFoodFacts
import com.mpbunce.bite.net.USDAFoods
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.io.File

enum class AppTab(val title: String) { Dashboard("Dashboard"), Diary("Diary"), Progress("Progress"), Me("Me") }

/** Full-screen pages that sit above the tabs. */
sealed interface Overlay {
    data class AddFood(val date: Long, val meal: Meal) : Overlay
    data class AddFoodDetail(val foodId: Long, val date: Long, val meal: Meal) : Overlay
    data class EditEntry(val entryId: Long) : Overlay
    data class CreateFood(val editFoodId: Long? = null, val barcode: String? = null) : Overlay
    data class QuickAdd(val date: Long, val meal: Meal) : Overlay
    data class AddExercise(val date: Long) : Overlay
    object LogWeight : Overlay
    object MyFoods : Overlay
}

@OptIn(ExperimentalCoroutinesApi::class)
class AppViewModel(app: Application) : AndroidViewModel(app) {
    private val db = (app as BiteApp).database
    private val prefs = app.getSharedPreferences("bite", Context.MODE_PRIVATE)

    // region UI state

    var tab by mutableStateOf(AppTab.Dashboard)
    var selectedDate by mutableStateOf(Days.now())
    var overlays by mutableStateOf(listOf<Overlay>())
        private set
    var appearance by mutableStateOf(AppAppearance.fromRaw(prefs.getString("appearance", null)))
        private set
    var message by mutableStateOf<String?>(null)

    fun open(overlay: Overlay) {
        overlays = overlays + overlay
    }

    fun back() {
        overlays = overlays.dropLast(1)
    }

    fun closeAll() {
        overlays = emptyList()
    }

    fun chooseAppearance(value: AppAppearance) {
        appearance = value
        prefs.edit().putString("appearance", value.raw).apply()
    }

    // endregion

    // region Data

    val profile: StateFlow<UserProfile?> = db.profiles().observe()
        .stateIn(viewModelScope, SharingStarted.Eagerly, null)

    /** False until the first database read finishes, so onboarding doesn't flash. */
    val foods: StateFlow<List<Food>> = db.foods().observeAll()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    val customFoods: StateFlow<List<Food>> = db.foods().observeCustom()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    val weights: StateFlow<List<WeightEntry>> = db.weights().observeAll()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    val loggedDays: StateFlow<List<Long>> = db.foodEntries().observeLoggedDays()
        .stateIn(viewModelScope, SharingStarted.Eagerly, emptyList())

    fun day(date: Long): Flow<DaySummary> {
        val start = Days.startOfDay(date)
        val end = Days.addDays(start, 1)
        return combine(
            db.foodEntries().observeRange(start, end),
            db.exercise().observeRange(start, end),
            db.water().observeRange(start, end),
            db.activity().observeRange(start, end),
        ) { f, e, w, a -> DaySummary(f, e, w, a) }
    }

    fun foodsSince(start: Long): Flow<List<FoodEntry>> = db.foodEntries().observeSince(start)

    suspend fun foodById(id: Long): Food? = db.foods().byId(id)

    suspend fun entryById(id: Long): FoodEntry? = db.foodEntries().since(0).firstOrNull { it.id == id }

    init {
        viewModelScope.launch {
            if (db.profiles().count() == 0) db.profiles().insert(UserProfile.create())
            if (db.foods().countBuiltIn() == 0) seedFoods()
        }
    }

    private suspend fun seedFoods() {
        db.foods().insertAll(
            FoodDatabase.items.map { item ->
                Food(item.name, "", item.size, item.unit, item.cal, item.protein, item.carbs, item.fat, isCustom = false)
                    .also { food ->
                        FoodDatabase.extras[item.name]?.let {
                            food.fiber = it.fiber; food.sugar = it.sugar; food.sodium = it.sodium
                        }
                    }
            },
        )
    }

    // endregion

    // region Profile

    /** Applies [change] to the profile and saves it. */
    fun editProfile(change: (UserProfile) -> Unit) {
        val p = profile.value ?: return
        change(p)
        viewModelScope.launch { db.profiles().update(p) }
    }

    // endregion

    // region Food log

    fun logFood(food: Food, servings: Double, meal: Meal, date: Long) {
        viewModelScope.launch {
            db.foodEntries().insert(FoodEntry(food, servings, meal, date))
            food.markUsed()
            db.foods().update(food)
        }
    }

    fun updateEntry(entry: FoodEntry) {
        viewModelScope.launch { db.foodEntries().update(entry) }
    }

    fun deleteEntry(entry: FoodEntry) {
        viewModelScope.launch { db.foodEntries().delete(entry) }
    }

    fun quickAdd(date: Long, meal: Meal, name: String, nutrients: Nutrients) {
        viewModelScope.launch {
            db.foodEntries().insert(
                FoodEntry(date, meal, 1.0, name.ifBlank { "Quick Add" }, "", "1 entry", nutrients),
            )
        }
    }

    /** Copies entries to another day (keeping each one's meal). Returns how many were copied. */
    fun copyEntries(entries: List<FoodEntry>, to: Long) {
        viewModelScope.launch {
            db.foodEntries().insertAll(
                entries.map {
                    FoodEntry(to, it.meal, it.servings, it.name, it.brand, it.servingDescription, it.perServing)
                },
            )
        }
    }

    suspend fun entriesOn(date: Long, meal: Meal? = null): List<FoodEntry> =
        db.foodEntries().onDay(Days.startOfDay(date)).filter { meal == null || it.meal == meal }

    fun copyFromPreviousDay(date: Long, meal: Meal? = null) {
        viewModelScope.launch {
            val source = entriesOn(Days.addDays(date, -1), meal)
            if (source.isEmpty()) {
                message = if (meal == null) "Nothing was logged the previous day."
                else "No ${meal.title.lowercase()} logged the previous day."
            } else {
                db.foodEntries().insertAll(
                    source.map {
                        FoodEntry(date, it.meal, it.servings, it.name, it.brand, it.servingDescription, it.perServing)
                    },
                )
                message = if (meal == null) "Copied ${source.size} foods." else "Copied ${source.size} foods to ${meal.title}."
            }
        }
    }

    fun copyEntriesToToday(entries: List<FoodEntry>, meal: Meal) {
        copyEntries(entries, Days.now())
        message = "Copied ${entries.size} foods to today's ${meal.title}."
    }

    // endregion

    // region Foods

    fun saveFood(food: Food, onSaved: (Food) -> Unit = {}) {
        viewModelScope.launch {
            if (food.id == 0L) food.id = db.foods().insert(food) else db.foods().update(food)
            onSaved(food)
        }
    }

    fun deleteFood(food: Food) {
        viewModelScope.launch { db.foods().delete(food) }
    }

    fun toggleFavorite(food: Food) {
        food.isFavorite = !food.isFavorite
        viewModelScope.launch { db.foods().update(food) }
    }

    /** Saves a USDA hit as a Food (or returns the one already saved for that USDA ID). */
    suspend fun saveUsda(hit: USDAFoods.Hit): Food {
        db.foods().byUsdaId(hit.fdcID)?.let { return it }
        val food = Food(hit.name, "USDA", hit.servingSize, hit.servingUnit, 0.0, 0.0, 0.0, 0.0, isCustom = true)
        food.nutrients = hit.perServing
        food.usdaID = hit.fdcID
        food.id = db.foods().insert(food)
        return food
    }

    /** Saves a looked-up product as a Food (or returns the one already saved for that barcode). */
    suspend fun saveProduct(product: OpenFoodFacts.Product, barcode: String): Food? {
        val serving = product.serving ?: return null
        db.foods().byBarcode(barcode)?.let { return it }
        val food = Food(product.name, product.brand, serving.size, serving.unit, 0.0, 0.0, 0.0, 0.0, isCustom = true)
        food.nutrients = serving.nutrients
        food.barcode = barcode
        food.id = db.foods().insert(food)
        return food
    }

    // endregion

    // region Water, exercise, weight

    fun addWater(date: Long, cups: Double) {
        viewModelScope.launch { db.water().insert(WaterEntry(date, cups)) }
    }

    fun removeWater(entry: WaterEntry) {
        viewModelScope.launch { db.water().delete(entry) }
    }

    fun addExercise(entry: ExerciseEntry) {
        viewModelScope.launch { db.exercise().insert(entry) }
    }

    fun deleteExercise(entry: ExerciseEntry) {
        viewModelScope.launch { db.exercise().delete(entry) }
    }

    fun logWeight(date: Long, pounds: Double) {
        viewModelScope.launch {
            db.weights().insert(WeightEntry(date, pounds))
            syncCurrentWeight()
        }
    }

    fun deleteWeight(entry: WeightEntry) {
        viewModelScope.launch {
            db.weights().delete(entry)
            syncCurrentWeight()
        }
    }

    /** Current weight always mirrors the most recent weigh-in. */
    private suspend fun syncCurrentWeight() {
        val latest = db.weights().latest() ?: return
        val p = profile.value ?: return
        p.currentWeight = latest.pounds
        db.profiles().update(p)
    }

    /** Finishes onboarding: records the first weigh-in and opens the app. */
    fun finishOnboarding(change: (UserProfile) -> Unit) {
        val p = profile.value ?: return
        change(p)
        p.hasOnboarded = true
        viewModelScope.launch {
            db.weights().insert(WeightEntry(Days.now(), p.currentWeight))
            db.profiles().update(p)
        }
    }

    // endregion

    // region CSV export

    fun exportCsv(range: ExportRange) {
        val p = profile.value ?: return
        viewModelScope.launch {
            val start = range.startDate()
            val files = CsvExporter.build(
                p,
                db.foodEntries().since(start),
                db.exercise().since(start),
                db.water().since(start),
                db.weights().since(start),
                db.activity().since(start),
            )
            val context = getApplication<Application>()
            val dir = File(context.cacheDir, "exports").apply { deleteRecursively(); mkdirs() }
            val uris = files.map { (name, text) ->
                val f = File(dir, name).apply { writeText(text) }
                FileProvider.getUriForFile(context, "${context.packageName}.files", f)
            }
            val send = Intent(Intent.ACTION_SEND_MULTIPLE).apply {
                type = "text/csv"
                putParcelableArrayListExtra(Intent.EXTRA_STREAM, ArrayList(uris))
                putExtra(Intent.EXTRA_SUBJECT, "Bite export")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            context.startActivity(
                Intent.createChooser(send, "Export Bite data").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }

    // endregion
}
