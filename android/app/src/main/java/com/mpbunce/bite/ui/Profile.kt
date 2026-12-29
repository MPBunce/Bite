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
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.mpbunce.bite.AppViewModel
import com.mpbunce.bite.Overlay
import com.mpbunce.bite.core.ActivityLevel
import com.mpbunce.bite.core.AppAppearance
import com.mpbunce.bite.core.DietPlan
import com.mpbunce.bite.core.ExportRange
import com.mpbunce.bite.core.FastingPlan
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WaterUnit
import com.mpbunce.bite.core.WeeklyGoal
import com.mpbunce.bite.core.WeightUnit
import com.mpbunce.bite.core.WholeFoodPlan
import com.mpbunce.bite.core.clean
import com.mpbunce.bite.core.kcal

@Composable
private fun SwitchRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit, detail: String? = null) {
    Column {
        LabeledRow(label) { Switch(checked, onChange) }
        if (detail != null) Caption(detail)
    }
}

@Composable
fun ProfileScreen(vm: AppViewModel, p: UserProfile) {
    val unit = p.weightUnit
    val waterUnit = p.waterUnit
    var exportRange by remember { mutableStateOf(ExportRange.Last30) }
    val weekdays = listOf("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat")

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        Text("Me", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)

        Card {
            SectionTitle("Calorie goal")
            Text("${p.baseCalorieGoal.toDouble().kcal} kcal / day", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Caption("Recommended for you: ${p.recommendedCalories.toDouble().kcal} kcal (maintenance ${p.maintenanceCalories.kcal})")
            SwitchRow("Set my own goal", p.useCustomCalories, { v -> vm.editProfile { it.useCustomCalories = v } })
            if (p.useCustomCalories) {
                var text by remember { mutableStateOf(p.customCalories.toString()) }
                NumberField(text, { text = it; text.num().toInt().takeIf { n -> n > 0 }?.let { n -> vm.editProfile { x -> x.customCalories = n } } },
                    "Calories per day", Modifier.fillMaxWidth(), integer = true)
            }
            Caption("Weekly goal")
            ChipRow(WeeklyGoal.all, p.weeklyGoal, { v -> if (v == 0.0) "Maintain" else WeeklyGoal.label(v, unit).replace(" per week", "").replace("Lose ", "−").replace("Gain ", "+") },
                { v -> vm.editProfile { it.weeklyGoal = v } })
            Caption(WeeklyGoal.label(p.weeklyGoal, unit))
            Caption("Activity level")
            ChipRow(ActivityLevel.values().toList(), p.activity, { it.title }, { v -> vm.editProfile { it.activity = v } })
            Caption(p.activity.detail)
        }

        Card {
            SectionTitle("Body")
            var weight by remember(unit) { mutableStateOf(unit.fromPounds(p.goalWeight).clean) }
            NumberField(weight, { weight = it; weight.num().takeIf { n -> n > 0 }?.let { n -> vm.editProfile { x -> x.goalWeight = unit.toPounds(n) } } },
                "Goal weight", Modifier.fillMaxWidth(), suffix = unit.symbol)
            LabeledRow("Current weight") { Text(unit.format(p.currentWeight), fontWeight = FontWeight.SemiBold) }
            OutlinedButton(onClick = { vm.open(Overlay.LogWeight) }) { Text("Log weight") }
            LabeledRow("Age") { Stepper(p.age, { v -> vm.editProfile { it.age = v } }, 13..100) }
        }

        Card {
            SectionTitle("Units")
            Caption("Weight")
            ChipRow(WeightUnit.values().toList(), unit, { it.title }, { v -> vm.editProfile { it.weightUnit = v } })
            Caption("Water")
            ChipRow(WaterUnit.values().toList(), waterUnit, { it.title }, { v ->
                vm.editProfile { x ->
                    val cups = x.waterGoal
                    x.waterUnit = v
                    x.waterGoal = cups
                }
            })
            var water by remember(waterUnit) { mutableStateOf(waterUnit.fromCups(p.waterGoal).let { Math.round(it).toDouble().clean }) }
            NumberField(water, { water = it; water.num().takeIf { n -> n > 0 }?.let { n -> vm.editProfile { x -> x.waterGoal = waterUnit.toCups(n) } } },
                "Daily water goal", Modifier.fillMaxWidth(), suffix = waterUnit.title.lowercase())
        }

        Card {
            SectionTitle("Diet")
            ChipRow(DietPlan.values().toList(), p.diet, { it.title }, { v -> if (v == DietPlan.Custom) Unit else vm.editProfile { it.apply(v) } })
            Caption(p.diet.detail)
            LabeledRow("Carbs ${p.carbsPercent}%") { Stepper(p.carbsPercent, { v -> vm.editProfile { it.carbsPercent = v } }, 0..100, 5) }
            LabeledRow("Protein ${p.proteinPercent}%") { Stepper(p.proteinPercent, { v -> vm.editProfile { it.proteinPercent = v } }, 0..100, 5) }
            LabeledRow("Fat ${p.fatPercent}%") { Stepper(p.fatPercent, { v -> vm.editProfile { it.fatPercent = v } }, 0..100, 5) }
            if (p.macroPercentTotal != 100) Text("Percentages add up to ${p.macroPercentTotal}%, not 100%.", color = MaterialTheme.colorScheme.error)
            Caption("= ${p.carbsGoal.kcal} g carbs, ${p.proteinGoal.kcal} g protein, ${p.fatGoal.kcal} g fat")
            SwitchRow("Count net carbs", p.useNetCarbs, { v -> vm.editProfile { it.useNetCarbs = v } }, "Carbs minus fiber.")
            SwitchRow("Whole foods only", p.wholeFoodsOnly, { v -> vm.editProfile { it.wholeFoodsOnly = v } }, "Flags processed foods, refined grains, dairy and alcohol in your diary.")
            if (!WholeFoodPlan.isOn(p)) OutlinedButton(onClick = { vm.editProfile { WholeFoodPlan.apply(it) } }) { Text("Use the whole-food plan") }
        }

        Card {
            SectionTitle("Fasting")
            ChipRow(FastingPlan.values().toList(), p.fasting, { it.title }, { v -> vm.editProfile { it.fasting = v } })
            if (p.fasting != FastingPlan.Off) Caption(p.fasting.detail)
            if (p.fasting == FastingPlan.FiveTwo) {
                Caption("Low-calorie days (${p.lowDayCalories} kcal)")
                ChipRow(weekdays.indices.toList(), -1, { weekdays[it] + if (it in p.fastingLowDays) " ✓" else "" }, { d ->
                    vm.editProfile { x -> x.fastingLowDays = if (d in x.fastingLowDays) x.fastingLowDays - d else x.fastingLowDays + d }
                })
            }
        }

        Card {
            SectionTitle("Nutrient goals")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                GoalField("Fiber (g)", p.fiberGoal, Modifier.weight(1f)) { v -> vm.editProfile { it.fiberGoal = v } }
                GoalField("Sugar (g)", p.sugarGoal, Modifier.weight(1f)) { v -> vm.editProfile { it.sugarGoal = v } }
                GoalField("Sodium (mg)", p.sodiumGoal, Modifier.weight(1f)) { v -> vm.editProfile { it.sodiumGoal = v } }
            }
        }

        Card {
            SectionTitle("Meal & weekday targets")
            SwitchRow("Per-meal calorie targets", p.mealTargetsEnabled, { v -> vm.editProfile { it.mealTargetsEnabled = v } })
            if (p.mealTargetsEnabled) {
                Meal.values().forEach { m ->
                    LabeledRow("${m.title} ${p.mealPercent(m)}%") {
                        Stepper(p.mealPercent(m), { v -> vm.editProfile { x -> x.mealTargetPercents = x.mealTargetPercents.toMutableList().also { l -> l[m.ordinal] = v } } }, 0..100, 5)
                    }
                }
            }
            SwitchRow("Different goal per weekday", p.weekdayGoalsEnabled, { v -> vm.editProfile { it.weekdayGoalsEnabled = v } })
            if (p.weekdayGoalsEnabled) {
                weekdays.forEachIndexed { i, name ->
                    val adj = p.weekdayAdjustments[i]
                    LabeledRow("$name ${if (adj > 0) "+" else ""}$adj") {
                        Stepper(adj, { v -> vm.editProfile { x -> x.weekdayAdjustments = x.weekdayAdjustments.toMutableList().also { l -> l[i] = v } } }, -1000..1000, 50)
                    }
                }
            }
        }

        Card {
            SectionTitle("App")
            Caption("Appearance")
            ChipRow(AppAppearance.values().toList(), vm.appearance, { it.title }, { vm.chooseAppearance(it) })
            OutlinedButton(onClick = { vm.open(Overlay.MyFoods) }, modifier = Modifier.fillMaxWidth()) { Text("My foods") }
        }

        Card {
            SectionTitle("Export your data")
            Caption("Creates 5 CSV files you can open in a spreadsheet.")
            ChipRow(ExportRange.values().toList(), exportRange, { it.title }, { exportRange = it })
            Button(onClick = { vm.exportCsv(exportRange) }, modifier = Modifier.fillMaxWidth()) { Text("Export CSV") }
        }

        Caption("Apple Health, Bite Plus, iCloud sync, reminders, widgets and camera barcode scanning from the iOS app aren't in the Android version yet.")
    }
}

@Composable
private fun GoalField(label: String, value: Double, modifier: Modifier, onChange: (Double) -> Unit) {
    var text by remember { mutableStateOf(value.clean) }
    NumberField(text, { text = it; text.num().takeIf { n -> n > 0 }?.let(onChange) }, label, modifier)
}
