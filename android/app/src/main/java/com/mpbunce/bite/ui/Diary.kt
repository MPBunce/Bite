package com.mpbunce.bite.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.ChevronLeft
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mpbunce.bite.AppViewModel
import com.mpbunce.bite.Overlay
import com.mpbunce.bite.core.Days
import com.mpbunce.bite.core.FoodEntry
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WholeFoods
import com.mpbunce.bite.core.clean
import com.mpbunce.bite.core.kcal
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

fun dayTitle(date: Long): String = when {
    Days.isToday(date) -> "Today"
    Days.sameDay(date, Days.addDays(Days.now(), -1)) -> "Yesterday"
    Days.sameDay(date, Days.addDays(Days.now(), 1)) -> "Tomorrow"
    else -> DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).format(Instant.ofEpochMilli(date).atZone(Days.zone))
}

@Composable
fun DiaryScreen(vm: AppViewModel, profile: UserProfile) {
    val date = vm.selectedDate
    val day by remember(date) { vm.day(date) }.collectAsState(emptyDay)
    val goal = profile.calorieGoal(date)

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            IconButton(onClick = { vm.selectedDate = Days.addDays(date, -1) }) { Icon(Icons.Default.ChevronLeft, "Previous day") }
            Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable { vm.selectedDate = Days.now() }) {
                Text(dayTitle(date), style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                if (!Days.isToday(date)) Caption("Tap for today")
            }
            IconButton(onClick = { vm.selectedDate = Days.addDays(date, 1) }) { Icon(Icons.Default.ChevronRight, "Next day") }
        }

        Card {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                Summary("Goal", goal.toDouble().kcal)
                Summary("Food", day.food.calories.kcal)
                Summary("Exercise", day.exerciseCalories.kcal)
                Summary("Left", day.remaining(goal).kcal)
            }
            ProgressBar(day.food.calories, goal + day.exerciseCalories, MaterialTheme.colorScheme.primary)
        }

        var copyMenu by remember { mutableStateOf(false) }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.End) {
            Box {
                TextButton(onClick = { copyMenu = true }) { Text("Copy from yesterday") }
                DropdownMenu(copyMenu, { copyMenu = false }) {
                    DropdownMenuItem(text = { Text("Whole day") }, onClick = { copyMenu = false; vm.copyFromPreviousDay(date) })
                    Meal.values().forEach { m ->
                        DropdownMenuItem(text = { Text(m.title) }, onClick = { copyMenu = false; vm.copyFromPreviousDay(date, m) })
                    }
                }
            }
        }

        Meal.values().forEach { meal -> MealSection(vm, profile, day.entries(meal), meal, date) }

        Card {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                SectionTitle("Exercise")
                IconButton(onClick = { vm.open(Overlay.AddExercise(date)) }) { Icon(Icons.Default.Add, "Add exercise") }
            }
            if (day.exercises.isEmpty()) Caption("Nothing logged.")
            day.exercises.forEach { e ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Column(Modifier.weight(1f)) {
                        Text(e.name, fontWeight = FontWeight.Medium)
                        Caption("${e.minutes} min")
                    }
                    Text("${e.caloriesBurned.kcal} kcal", color = BiteColors.exercise, fontWeight = FontWeight.SemiBold)
                    IconButton(onClick = { vm.deleteExercise(e) }) { Icon(Icons.Default.Delete, "Delete") }
                }
            }
        }
    }
}

@Composable
private fun Summary(label: String, value: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, fontSize = 18.sp, fontWeight = FontWeight.Bold)
        Caption(label)
    }
}

@Composable
private fun MealSection(vm: AppViewModel, profile: UserProfile, entries: List<FoodEntry>, meal: Meal, date: Long) {
    val total = entries.sumOf { it.nutrients.calories }
    var menu by remember { mutableStateOf(false) }
    Card {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
            Column {
                SectionTitle(meal.title)
                val target = if (profile.mealTargetsEnabled) " / ${profile.mealTarget(meal, date).toDouble().kcal}" else ""
                Caption("${total.kcal}$target kcal")
            }
            Row {
                Box {
                    IconButton(onClick = { menu = true }) { Icon(Icons.Default.MoreVert, "More") }
                    DropdownMenu(menu, { menu = false }) {
                        DropdownMenuItem(text = { Text("Quick add calories") }, onClick = { menu = false; vm.open(Overlay.QuickAdd(date, meal)) })
                        if (entries.isNotEmpty() && !Days.isToday(date)) {
                            DropdownMenuItem(
                                text = { Text("Copy to today") },
                                onClick = { menu = false; vm.copyEntriesToToday(entries, meal) },
                            )
                        }
                    }
                }
                IconButton(onClick = { vm.open(Overlay.AddFood(date, meal)) }) { Icon(Icons.Default.Add, "Add food") }
            }
        }
        if (entries.isEmpty()) Caption("Nothing logged.")
        entries.forEach { e ->
            val verdict = if (profile.wholeFoodsOnly) WholeFoods.verdict(e.name) else WholeFoods.Verdict.Whole
            Row(
                Modifier.fillMaxWidth().clickable { vm.open(Overlay.EditEntry(e.id)) }.padding(vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(Modifier.weight(1f)) {
                    Text(e.name, fontWeight = FontWeight.Medium)
                    Caption(
                        listOf(e.brand.takeIf { it.isNotEmpty() }, "${e.servings.clean} × ${e.servingDescription}")
                            .filterNotNull().joinToString(" · "),
                    )
                    if (verdict is WholeFoods.Verdict.Off) {
                        Text("Off plan: ${verdict.reason}", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.error)
                    }
                }
                Text(e.nutrients.calories.kcal, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
