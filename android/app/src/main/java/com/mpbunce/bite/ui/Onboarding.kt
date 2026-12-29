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
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mpbunce.bite.AppViewModel
import com.mpbunce.bite.core.ActivityLevel
import com.mpbunce.bite.core.Sex
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WeeklyGoal
import com.mpbunce.bite.core.WeightUnit
import com.mpbunce.bite.core.clean
import com.mpbunce.bite.core.kcal

/** First-run setup: a few questions, then a calorie goal the user can change later. */
@Composable
fun OnboardingScreen(vm: AppViewModel, profile: UserProfile) {
    var step by remember { mutableStateOf(0) }
    val steps = 6
    // Draft values live here so Back never loses what was typed.
    var sex by remember { mutableStateOf(profile.sex) }
    var unit by remember { mutableStateOf(profile.weightUnit) }
    var age by remember { mutableStateOf(profile.age.toString()) }
    var feet by remember { mutableStateOf("5") }
    var inches by remember { mutableStateOf("10") }
    var cm by remember { mutableStateOf("178") }
    var current by remember { mutableStateOf("") }
    var goalWeight by remember { mutableStateOf("") }
    var activity by remember { mutableStateOf(profile.activity) }
    var pace by remember { mutableStateOf(-1.0) }

    fun heightInches(): Double =
        if (unit == WeightUnit.Lb) feet.num(5.0) * 12 + inches.num() else cm.num(178.0) / 2.54

    fun draft(): UserProfile = UserProfile().apply {
        this.sex = sex; this.age = age.num(30.0).toInt().coerceIn(13, 100); heightInches = heightInches()
        currentWeight = unit.toPounds(current.num(unit.fromPounds(180.0)))
        this.activity = activity; weeklyGoal = pace
    }

    Column(Modifier.fillMaxSize().padding(24.dp), verticalArrangement = Arrangement.SpaceBetween) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Caption("Step ${step + 1} of $steps")
            when (step) {
                0 -> {
                    Text("Welcome to Bite", fontSize = 34.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                    Text("A calorie counter that stays out of your way. A few quick questions and we'll work out a daily goal for you.", fontSize = 18.sp)
                    Caption("Your data stays on this phone.")
                }
                1 -> {
                    Title("About you")
                    ChipRow(Sex.values().toList(), sex, { it.title }, { sex = it })
                    NumberField(age, { age = it }, "Age", Modifier.fillMaxWidth(), integer = true)
                    Caption("Units")
                    ChipRow(WeightUnit.values().toList(), unit, { it.title }, { unit = it })
                }
                2 -> {
                    Title("Your height")
                    if (unit == WeightUnit.Lb) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        NumberField(feet, { feet = it }, "Feet", Modifier.weight(1f), integer = true)
                        NumberField(inches, { inches = it }, "Inches", Modifier.weight(1f))
                    } else NumberField(cm, { cm = it }, "Centimeters", Modifier.fillMaxWidth())
                }
                3 -> {
                    Title("Your weight")
                    NumberField(current, { current = it }, "Current weight", Modifier.fillMaxWidth(), suffix = unit.symbol)
                    NumberField(goalWeight, { goalWeight = it }, "Goal weight", Modifier.fillMaxWidth(), suffix = unit.symbol)
                }
                4 -> {
                    Title("How active are you?")
                    ActivityLevel.values().forEach { a ->
                        Card(onClick = { activity = a }) {
                            Text(a.title + if (a == activity) "  ✓" else "", fontWeight = FontWeight.SemiBold)
                            Caption(a.detail)
                        }
                    }
                }
                else -> {
                    Title("Your pace")
                    WeeklyGoal.all.forEach { g ->
                        Card(onClick = { pace = g }) {
                            Text(WeeklyGoal.label(g, unit) + if (g == pace) "  ✓" else "", fontWeight = FontWeight.Medium)
                        }
                    }
                    val d = draft()
                    Card {
                        SectionTitle("Your daily goal")
                        Text("${d.recommendedCalories.toDouble().kcal} calories", fontSize = 28.sp, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                        Caption("You can change this any time in Me.")
                    }
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            if (step > 0) OutlinedButton(onClick = { step-- }, modifier = Modifier.weight(1f)) { Text("Back") }
            val canNext = when (step) {
                1 -> age.num() in 13.0..100.0
                3 -> current.num() > 0 && goalWeight.num() > 0
                else -> true
            }
            Button(
                onClick = {
                    if (step < steps - 1) step++ else {
                        val d = draft()
                        vm.finishOnboarding { p ->
                            p.sex = d.sex; p.age = d.age; p.heightInches = d.heightInches
                            p.currentWeight = d.currentWeight; p.startWeight = d.currentWeight
                            p.goalWeight = unit.toPounds(goalWeight.num(unit.fromPounds(d.currentWeight)))
                            p.activity = d.activity; p.weeklyGoal = d.weeklyGoal; p.weightUnit = unit
                        }
                    }
                },
                enabled = canNext, modifier = Modifier.weight(1f),
            ) { Text(if (step < steps - 1) "Next" else "Start") }
        }
    }
}

@Composable
private fun Title(text: String) = Text(text, style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)

@Suppress("unused")
private fun unusedClean(d: Double) = d.clean
