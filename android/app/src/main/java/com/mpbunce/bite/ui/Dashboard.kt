package com.mpbunce.bite.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mpbunce.bite.AppViewModel
import com.mpbunce.bite.Overlay
import com.mpbunce.bite.core.DaySummary
import com.mpbunce.bite.core.Days
import com.mpbunce.bite.core.FastingClock
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.kcal
import java.text.DateFormat
import java.util.Date

val emptyDay = DaySummary(emptyList(), emptyList(), emptyList())

@Composable
fun DashboardScreen(vm: AppViewModel, profile: UserProfile) {
    val today = Days.startOfDay(Days.now())
    val day by remember(today) { vm.day(today) }.collectAsState(emptyDay)
    val goal = profile.calorieGoal(today)
    val food = day.food
    val remaining = day.remaining(goal)
    val progress = if (goal > 0) (food.calories / (goal + day.exerciseCalories)).toFloat() else 0f
    val streak = rememberStreak(vm)

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("Today", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)
        if (profile.isLowCalorieDay(today)) {
            Card { Text("Low-calorie day (5:2). Your goal is ${goal.kcalInt()} calories today.") }
        }
        if (streak >= 2) {
            Card { Text("$streak days logged in a row. Keep it going!", fontWeight = FontWeight.Medium) }
        }

        Card {
            SectionTitle("Calories")
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceEvenly) {
                Ring(progress, if (remaining < 0) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary, 150.dp) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(Math.abs(remaining).kcal, fontSize = 30.sp, fontWeight = FontWeight.Bold)
                        Caption(if (remaining < 0) "over" else "remaining")
                    }
                }
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Stat("Goal", goal.kcalInt(), MaterialTheme.colorScheme.onSurface)
                    Stat("Food", food.calories.kcal, MaterialTheme.colorScheme.primary)
                    Stat("Exercise", day.exerciseCalories.kcal, BiteColors.exercise)
                }
            }
        }

        Card {
            SectionTitle("Macros")
            val carbs = if (profile.useNetCarbs) food.netCarbs else food.carbs
            NutrientBar(if (profile.useNetCarbs) "Net carbs" else "Carbs", carbs, profile.carbsGoal, "g", BiteColors.carbs)
            NutrientBar("Protein", food.protein, profile.proteinGoal, "g", BiteColors.protein)
            NutrientBar("Fat", food.fat, profile.fatGoal, "g", BiteColors.fat)
            Caption("Also today")
            NutrientBar("Fiber", food.fiber, profile.fiberGoal, "g", BiteColors.fiber)
            NutrientBar("Sugar", food.sugar, profile.sugarGoal, "g", BiteColors.sugar)
            NutrientBar("Sodium", food.sodium, profile.sodiumGoal, "mg", BiteColors.sodium)
        }

        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Card(Modifier.weight(1f), onClick = { vm.open(Overlay.AddExercise(today)) }) {
                Caption("Exercise")
                Text("${day.exerciseMinutes} min", fontSize = 22.sp, fontWeight = FontWeight.Bold)
                Caption("${day.exerciseCalories.kcal} kcal burned", color = BiteColors.exercise)
            }
            Card(Modifier.weight(1f), onClick = { vm.open(Overlay.LogWeight) }) {
                Caption("Weight")
                Text(profile.weightUnit.format(profile.currentWeight), fontSize = 22.sp, fontWeight = FontWeight.Bold)
                Caption("Tap to log", color = BiteColors.weight)
            }
        }

        WaterCard(vm, profile, day, today)
        if (profile.fasting.fastHours != null) FastingCard(vm, profile)

        Button(onClick = { vm.open(Overlay.AddFood(today, Meal.suggested())) }, modifier = Modifier.fillMaxWidth()) {
            Text("Log food")
        }
    }
}

private fun Int.kcalInt() = toDouble().kcal

@Composable
private fun Stat(label: String, value: String, color: androidx.compose.ui.graphics.Color) {
    Column {
        Caption(label)
        Text(value, fontSize = 20.sp, fontWeight = FontWeight.Bold, color = color)
    }
}

/** Consecutive days with at least one food logged, counting back from today (or yesterday). */
@Composable
fun rememberStreak(vm: AppViewModel): Int {
    val days by vm.loggedDays.collectAsState()
    val set = days.map { Days.startOfDay(it) }.toSet()
    var cursor = Days.startOfDay(Days.now())
    if (cursor !in set) cursor = Days.addDays(cursor, -1)
    var count = 0
    while (cursor in set) {
        count++
        cursor = Days.addDays(cursor, -1)
    }
    return count
}

@Composable
private fun WaterCard(vm: AppViewModel, profile: UserProfile, day: DaySummary, today: Long) {
    val unit = profile.waterUnit
    Card {
        SectionTitle("Water")
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            Column {
                Text(unit.format(day.waterCups), fontSize = 22.sp, fontWeight = FontWeight.Bold, color = BiteColors.water)
                Caption("of ${unit.format(profile.waterGoal)}")
            }
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedButton(
                    onClick = { day.water.lastOrNull()?.let { vm.removeWater(it) } },
                    enabled = day.water.isNotEmpty(),
                ) { Text("Undo") }
                Button(onClick = { vm.addWater(today, unit.glassInCups) }) { Text("+ ${unit.glass.clean0()} ${unit.title.lowercase()}") }
            }
        }
        ProgressBar(day.waterCups, profile.waterGoal, BiteColors.water)
    }
}

private fun Double.clean0(): String = if (this == Math.floor(this)) toLong().toString() else toString()

@Composable
private fun FastingCard(vm: AppViewModel, profile: UserProfile) {
    val hours = profile.fasting.fastHours ?: return
    val since = Days.addDays(Days.startOfDay(Days.now()), -14)
    val entries by remember(since) { vm.foodsSince(since) }.collectAsState(emptyList())
    val clock = FastingClock(hours, entries.map { it.createdAt }.sorted(), profile.fastStartedAt)
    val state = clock.state()
    val time = DateFormat.getTimeInstance(DateFormat.SHORT)
    fun t(ms: Long) = time.format(Date(ms))
    Card {
        SectionTitle("Fasting · ${profile.fasting.title}")
        when (state) {
            FastingClock.State.NotStarted -> Text("Log your first meal to start the clock.")
            is FastingClock.State.Fasting -> {
                val left = state.goal - Days.now()
                Text(
                    if (left > 0) "Fasting. ${hm(left)} left, until ${t(state.goal)}" else "Fast complete. Eat whenever you're ready.",
                    fontWeight = FontWeight.Medium,
                )
            }
            is FastingClock.State.Eating -> {
                val left = state.closes - Days.now()
                Text(
                    if (left > 0) "Eating window open. Closes ${t(state.closes)} (${hm(left)} left)" else "Eating window closed.",
                    fontWeight = FontWeight.Medium,
                )
            }
        }
        val streak = clock.streak()
        if (streak > 0) Caption("$streak fast${if (streak == 1) "" else "s"} in a row that reached the goal")
        Row {
            TextButton(onClick = { vm.editProfile { it.fastStartedAt = Days.now() } }) { Text("Start fast now") }
            if (profile.fastStartedAt != null) TextButton(onClick = { vm.editProfile { it.fastStartedAt = null } }) { Text("Clear") }
        }
    }
}

private fun hm(ms: Long): String {
    val minutes = ms / 60_000
    return "${minutes / 60}h ${minutes % 60}m"
}
