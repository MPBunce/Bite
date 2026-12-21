package com.mpbunce.bite.data

import android.content.Context
import androidx.room.Dao
import androidx.room.Database
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.Query
import androidx.room.Room
import androidx.room.RoomDatabase
import androidx.room.Update
import com.mpbunce.bite.core.ActivityDay
import com.mpbunce.bite.core.ExerciseEntry
import com.mpbunce.bite.core.Food
import com.mpbunce.bite.core.FoodEntry
import com.mpbunce.bite.core.SavedMeal
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WaterEntry
import com.mpbunce.bite.core.WeightEntry
import kotlinx.coroutines.flow.Flow

@Dao
interface FoodDao {
    @Query("SELECT * FROM food ORDER BY name COLLATE NOCASE")
    fun observeAll(): Flow<List<Food>>

    @Query("SELECT * FROM food WHERE isCustom = 1 ORDER BY name COLLATE NOCASE")
    fun observeCustom(): Flow<List<Food>>

    @Query("SELECT COUNT(*) FROM food WHERE isCustom = 0")
    suspend fun countBuiltIn(): Int

    @Query("SELECT * FROM food WHERE barcode = :barcode LIMIT 1")
    suspend fun byBarcode(barcode: String): Food?

    @Query("SELECT * FROM food WHERE usdaID = :id LIMIT 1")
    suspend fun byUsdaId(id: Int): Food?

    @Query("SELECT * FROM food WHERE id = :id")
    suspend fun byId(id: Long): Food?

    @Insert
    suspend fun insert(food: Food): Long

    @Insert
    suspend fun insertAll(foods: List<Food>)

    @Update
    suspend fun update(food: Food)

    @Delete
    suspend fun delete(food: Food)
}

@Dao
interface FoodEntryDao {
    @Query("SELECT * FROM food_entry WHERE date >= :start AND date < :end ORDER BY createdAt")
    fun observeRange(start: Long, end: Long): Flow<List<FoodEntry>>

    @Query("SELECT * FROM food_entry WHERE date >= :start ORDER BY date, createdAt")
    fun observeSince(start: Long): Flow<List<FoodEntry>>

    @Query("SELECT date FROM food_entry GROUP BY date ORDER BY date DESC")
    fun observeLoggedDays(): Flow<List<Long>>

    @Query("SELECT * FROM food_entry WHERE date >= :start ORDER BY date, createdAt")
    suspend fun since(start: Long): List<FoodEntry>

    @Query("SELECT * FROM food_entry WHERE date = :day ORDER BY createdAt")
    suspend fun onDay(day: Long): List<FoodEntry>

    @Query("SELECT createdAt FROM food_entry WHERE date >= :start")
    fun observeMealTimes(start: Long): Flow<List<Long>>

    @Insert
    suspend fun insert(entry: FoodEntry): Long

    @Insert
    suspend fun insertAll(entries: List<FoodEntry>)

    @Update
    suspend fun update(entry: FoodEntry)

    @Delete
    suspend fun delete(entry: FoodEntry)
}

@Dao
interface ExerciseDao {
    @Query("SELECT * FROM exercise_entry WHERE date >= :start AND date < :end ORDER BY createdAt")
    fun observeRange(start: Long, end: Long): Flow<List<ExerciseEntry>>

    @Query("SELECT * FROM exercise_entry WHERE date >= :start ORDER BY date, createdAt")
    suspend fun since(start: Long): List<ExerciseEntry>

    @Insert
    suspend fun insert(entry: ExerciseEntry): Long

    @Delete
    suspend fun delete(entry: ExerciseEntry)
}

@Dao
interface WaterDao {
    @Query("SELECT * FROM water_entry WHERE date >= :start AND date < :end ORDER BY createdAt")
    fun observeRange(start: Long, end: Long): Flow<List<WaterEntry>>

    @Query("SELECT * FROM water_entry WHERE date >= :start ORDER BY date")
    suspend fun since(start: Long): List<WaterEntry>

    @Insert
    suspend fun insert(entry: WaterEntry): Long

    @Delete
    suspend fun delete(entry: WaterEntry)
}

@Dao
interface WeightDao {
    @Query("SELECT * FROM weight_entry ORDER BY date")
    fun observeAll(): Flow<List<WeightEntry>>

    @Query("SELECT * FROM weight_entry WHERE date >= :start ORDER BY date")
    suspend fun since(start: Long): List<WeightEntry>

    @Query("SELECT * FROM weight_entry ORDER BY date DESC LIMIT 1")
    suspend fun latest(): WeightEntry?

    @Insert
    suspend fun insert(entry: WeightEntry): Long

    @Delete
    suspend fun delete(entry: WeightEntry)
}

@Dao
interface ProfileDao {
    @Query("SELECT * FROM user_profile ORDER BY createdAt LIMIT 1")
    fun observe(): Flow<UserProfile?>

    @Query("SELECT COUNT(*) FROM user_profile")
    suspend fun count(): Int

    @Insert
    suspend fun insert(profile: UserProfile): Long

    @Update
    suspend fun update(profile: UserProfile)
}

@Dao
interface ActivityDao {
    @Query("SELECT * FROM activity_day WHERE date >= :start AND date < :end")
    fun observeRange(start: Long, end: Long): Flow<List<ActivityDay>>

    @Query("SELECT * FROM activity_day WHERE date >= :start")
    suspend fun since(start: Long): List<ActivityDay>
}

@Dao
interface SavedMealDao {
    @Query("SELECT * FROM saved_meal ORDER BY name COLLATE NOCASE")
    fun observeAll(): Flow<List<SavedMeal>>

    @Insert
    suspend fun insert(meal: SavedMeal): Long

    @Update
    suspend fun update(meal: SavedMeal)

    @Delete
    suspend fun delete(meal: SavedMeal)
}

@Database(
    entities = [
        Food::class, FoodEntry::class, ExerciseEntry::class, WaterEntry::class,
        WeightEntry::class, UserProfile::class, SavedMeal::class, ActivityDay::class,
    ],
    version = 1,
    exportSchema = true,
)
abstract class BiteDatabase : RoomDatabase() {
    abstract fun foods(): FoodDao
    abstract fun foodEntries(): FoodEntryDao
    abstract fun exercise(): ExerciseDao
    abstract fun water(): WaterDao
    abstract fun weights(): WeightDao
    abstract fun profiles(): ProfileDao
    abstract fun activity(): ActivityDao
    abstract fun savedMeals(): SavedMealDao

    companion object {
        @Volatile private var instance: BiteDatabase? = null

        fun get(context: Context): BiteDatabase = instance ?: synchronized(this) {
            instance ?: Room.databaseBuilder(context.applicationContext, BiteDatabase::class.java, "bite.db")
                .build().also { instance = it }
        }
    }
}
