package com.mpbunce.bite.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import com.mpbunce.bite.core.ExerciseCatalog
import com.mpbunce.bite.core.ExerciseEntry
import com.mpbunce.bite.core.Food
import com.mpbunce.bite.core.FoodEntry
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.Nutrients
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.clean
import com.mpbunce.bite.core.fraction
import com.mpbunce.bite.core.kcal

@Composable
private fun FormPage(title: String, onBack: () -> Unit, actions: @Composable androidx.compose.foundation.layout.RowScope.() -> Unit = {}, content: @Composable () -> Unit) {
    Scaffold(topBar = { BiteTopBar(title, onBack, actions) }) { pad ->
        Column(
            Modifier.fillMaxSize().padding(pad).verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) { content() }
    }
}

@Composable
private fun NutritionFacts(n: Nutrients, useNet: Boolean) {
    Card {
        SectionTitle("Nutrition")
        Text("${n.calories.kcal} kcal", fontSize = 28.sp, fontWeight = FontWeight.Bold)
        MacroLine("Protein", "${n.protein.fmt()} g", BiteColors.protein)
        MacroLine(if (useNet) "Net carbs" else "Carbs", "${(if (useNet) n.netCarbs else n.carbs).fmt()} g", BiteColors.carbs)
        MacroLine("Fat", "${n.fat.fmt()} g", BiteColors.fat)
        MacroLine("Fiber", "${n.fiber.fmt()} g", BiteColors.fiber)
        MacroLine("Sugar", "${n.sugar.fmt()} g", BiteColors.sugar)
        MacroLine("Sodium", "${Math.round(n.sodium)} mg", BiteColors.sodium)
    }
}

private fun Double.fmt() = fraction(0, 1)

@Composable
private fun MacroLine(label: String, value: String, color: androidx.compose.ui.graphics.Color) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = color, fontWeight = FontWeight.Medium)
        Text(value)
    }
}

// region Food detail

@Composable
fun FoodDetailScreen(vm: AppViewModel, o: Overlay.AddFoodDetail, profile: UserProfile) {
    var food by remember { mutableStateOf<Food?>(null) }
    var reload by remember { mutableStateOf(0) }
    LaunchedEffect(o.foodId, reload) { food = vm.foodById(o.foodId) }
    val f = food
    var meal by remember { mutableStateOf(o.meal) }
    var amount by remember { mutableStateOf("1") }
    var byGrams by remember { mutableStateOf(false) }

    FormPage(f?.name ?: "Food", onBack = vm::back) {
        if (f == null) return@FormPage
        val grams = f.gramsPerServing
        val servings = if (byGrams && grams != null && grams > 0) amount.num() / grams else amount.num()
        Card {
            Text(f.name, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            if (f.brand.isNotEmpty()) Caption(f.brand)
            Caption("Serving: ${f.servingDescription}")
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                NumberField(amount, { amount = it }, if (byGrams) "Grams" else "Servings", Modifier.weight(1f))
                if (grams != null) OutlinedButton(onClick = {
                    byGrams = !byGrams
                    amount = if (byGrams) (amount.num(1.0) * grams).clean else (amount.num(grams) / grams).clean
                }) { Text(if (byGrams) "Use servings" else "Use grams") }
            }
            ChipRow(Meal.values().toList(), meal, { it.title }, { meal = it })
        }
        NutritionFacts(f.nutrients * servings, profile.useNetCarbs)
        Button(
            onClick = {
                vm.logFood(f, servings, meal, o.date)
                vm.message = "Added ${f.name}"
                vm.closeAll()
            },
            enabled = servings > 0, modifier = Modifier.fillMaxWidth(),
        ) { Text("Add to ${meal.title}") }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            OutlinedButton(onClick = { vm.toggleFavorite(f); reload++; vm.message = if (f.isFavorite) "Added to favorites" else "Removed from favorites" }) {
                Text(if (f.isFavorite) "Unfavorite" else "Favorite")
            }
            if (f.isCustom) OutlinedButton(onClick = { vm.open(Overlay.CreateFood(editFoodId = f.id)) }) { Text("Edit food") }
        }
    }
}

// endregion

// region Edit a diary entry

@Composable
fun EditEntryScreen(vm: AppViewModel, o: Overlay.EditEntry, profile: UserProfile) {
    var entry by remember { mutableStateOf<FoodEntry?>(null) }
    var servings by remember { mutableStateOf("") }
    var meal by remember { mutableStateOf(Meal.Breakfast) }
    LaunchedEffect(o.entryId) {
        vm.entryById(o.entryId)?.let { entry = it; servings = it.servings.clean; meal = it.meal }
    }
    val e = entry
    FormPage("Edit entry", onBack = vm::back, actions = {
        IconButton(onClick = { e?.let { vm.deleteEntry(it) }; vm.back() }) { Icon(Icons.Default.Delete, "Delete") }
    }) {
        if (e == null) return@FormPage
        Card {
            Text(e.name, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
            Caption("Serving: ${e.servingDescription}")
            NumberField(servings, { servings = it }, "Servings", Modifier.fillMaxWidth())
            ChipRow(Meal.values().toList(), meal, { it.title }, { meal = it })
        }
        val s = servings.num()
        NutritionFacts(e.perServing * s, profile.useNetCarbs)
        Button(
            onClick = { e.servings = s; e.meal = meal; vm.updateEntry(e); vm.back() },
            enabled = s > 0, modifier = Modifier.fillMaxWidth(),
        ) { Text("Save") }
    }
}

// endregion

// region Create / edit a food

@Composable
fun CreateFoodScreen(vm: AppViewModel, o: Overlay.CreateFood) {
    var loaded by remember { mutableStateOf(o.editFoodId == null) }
    var name by remember { mutableStateOf("") }
    var brand by remember { mutableStateOf("") }
    var size by remember { mutableStateOf("1") }
    var unit by remember { mutableStateOf("serving") }
    var cal by remember { mutableStateOf("") }
    var protein by remember { mutableStateOf("") }
    var carbs by remember { mutableStateOf("") }
    var fat by remember { mutableStateOf("") }
    var fiber by remember { mutableStateOf("") }
    var sugar by remember { mutableStateOf("") }
    var sodium by remember { mutableStateOf("") }
    var existing by remember { mutableStateOf<Food?>(null) }
    LaunchedEffect(o.editFoodId) {
        o.editFoodId?.let { id ->
            vm.foodById(id)?.let { f ->
                existing = f; name = f.name; brand = f.brand; size = f.servingSize.clean; unit = f.servingUnit
                cal = f.calories.field(); protein = f.protein.field(); carbs = f.carbs.field(); fat = f.fat.field()
                fiber = f.fiber.field(); sugar = f.sugar.field(); sodium = f.sodium.field()
            }
            loaded = true
        }
    }
    FormPage(if (o.editFoodId == null) "Create food" else "Edit food", onBack = vm::back) {
        if (!loaded) return@FormPage
        TextInput(name, { name = it }, "Name", Modifier.fillMaxWidth())
        TextInput(brand, { brand = it }, "Brand (optional)", Modifier.fillMaxWidth())
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NumberField(size, { size = it }, "Serving size", Modifier.weight(1f))
            TextInput(unit, { unit = it }, "Unit (g, cup…)", Modifier.weight(1f))
        }
        Caption("Per serving")
        NumberField(cal, { cal = it }, "Calories", Modifier.fillMaxWidth(), suffix = "kcal")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NumberField(protein, { protein = it }, "Protein", Modifier.weight(1f), "g")
            NumberField(carbs, { carbs = it }, "Carbs", Modifier.weight(1f), "g")
            NumberField(fat, { fat = it }, "Fat", Modifier.weight(1f), "g")
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NumberField(fiber, { fiber = it }, "Fiber", Modifier.weight(1f), "g")
            NumberField(sugar, { sugar = it }, "Sugar", Modifier.weight(1f), "g")
            NumberField(sodium, { sodium = it }, "Sodium", Modifier.weight(1f), "mg")
        }
        Button(
            onClick = {
                val f = existing ?: Food().also { it.isCustom = true; it.barcode = o.barcode }
                f.name = name.trim(); f.brand = brand.trim()
                f.servingSize = size.num(1.0).takeIf { it > 0 } ?: 1.0
                f.servingUnit = unit.trim().ifEmpty { "serving" }
                f.nutrients = Nutrients(cal.num(), protein.num(), carbs.num(), fat.num(), fiber.num(), sugar.num(), sodium.num())
                vm.saveFood(f)
                vm.message = "Saved ${f.name}"
                vm.back()
            },
            enabled = name.isNotBlank() && cal.isNotBlank(), modifier = Modifier.fillMaxWidth(),
        ) { Text("Save food") }
    }
}

// endregion

// region Quick add

@Composable
fun QuickAddScreen(vm: AppViewModel, o: Overlay.QuickAdd) {
    var meal by remember { mutableStateOf(o.meal) }
    var name by remember { mutableStateOf("") }
    var cal by remember { mutableStateOf("") }
    var protein by remember { mutableStateOf("") }
    var carbs by remember { mutableStateOf("") }
    var fat by remember { mutableStateOf("") }
    FormPage("Quick add", onBack = vm::back) {
        Caption("Log calories without picking a food.")
        ChipRow(Meal.values().toList(), meal, { it.title }, { meal = it })
        TextInput(name, { name = it }, "Name (optional)", Modifier.fillMaxWidth())
        NumberField(cal, { cal = it }, "Calories", Modifier.fillMaxWidth(), suffix = "kcal")
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            NumberField(protein, { protein = it }, "Protein", Modifier.weight(1f), "g")
            NumberField(carbs, { carbs = it }, "Carbs", Modifier.weight(1f), "g")
            NumberField(fat, { fat = it }, "Fat", Modifier.weight(1f), "g")
        }
        Button(
            onClick = {
                vm.quickAdd(o.date, meal, name.trim(), Nutrients(cal.num(), protein.num(), carbs.num(), fat.num()))
                vm.message = "Added to ${meal.title}"
                vm.closeAll()
            },
            enabled = cal.num() > 0, modifier = Modifier.fillMaxWidth(),
        ) { Text("Add") }
    }
}

// endregion

// region Exercise

@Composable
fun AddExerciseScreen(vm: AppViewModel, o: Overlay.AddExercise, profile: UserProfile) {
    var selected by remember { mutableStateOf(ExerciseCatalog.activities.first()) }
    var custom by remember { mutableStateOf("") }
    var minutes by remember { mutableStateOf("30") }
    var manual by remember { mutableStateOf("") }
    val estimate = ExerciseCatalog.calories(selected.met, minutes.num().toInt(), profile.currentWeight)
    val calories = if (manual.isNotBlank()) manual.num() else estimate
    FormPage("Log exercise", onBack = vm::back) {
        Card {
            SectionTitle("Activity")
            ExerciseCatalog.activities.forEach { a ->
                Row(
                    Modifier.fillMaxWidth().padding(vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    TextButton(onClick = { selected = a; custom = "" }) {
                        Text(a.name, fontWeight = if (a == selected && custom.isEmpty()) FontWeight.Bold else FontWeight.Normal)
                    }
                    if (a == selected && custom.isEmpty()) Text("✓", color = MaterialTheme.colorScheme.primary)
                }
            }
        }
        TextInput(custom, { custom = it }, "Or name your own", Modifier.fillMaxWidth())
        NumberField(minutes, { minutes = it }, "Minutes", Modifier.fillMaxWidth(), integer = true)
        NumberField(manual, { manual = it }, "Calories burned (blank = estimate)", Modifier.fillMaxWidth())
        Caption("Estimate: ${estimate.kcal} kcal at ${profile.weightUnit.format(profile.currentWeight)}")
        Button(
            onClick = {
                val name = custom.trim().ifEmpty { selected.name }
                vm.addExercise(ExerciseEntry(o.date, name, minutes.num().toInt(), calories))
                vm.back()
            },
            enabled = minutes.num() > 0 && calories >= 0, modifier = Modifier.fillMaxWidth(),
        ) { Text("Log ${calories.kcal} kcal") }
    }
}

// endregion

// region Weight

@Composable
fun LogWeightScreen(vm: AppViewModel, profile: UserProfile) {
    val unit = profile.weightUnit
    var text by remember { mutableStateOf(unit.fromPounds(profile.currentWeight).clean) }
    FormPage("Log weight", onBack = vm::back) {
        NumberField(text, { text = it }, "Weight", Modifier.fillMaxWidth(), suffix = unit.symbol)
        Button(
            onClick = { vm.logWeight(Days.now(), unit.toPounds(text.num())); vm.message = "Weight logged"; vm.back() },
            enabled = text.num() > 0, modifier = Modifier.fillMaxWidth(),
        ) { Text("Save") }
    }
}

// endregion

// region My foods

@Composable
fun MyFoodsScreen(vm: AppViewModel) {
    val mine by vm.customFoods.collectAsState()
    FormPage("My foods", onBack = vm::back) {
        Button(onClick = { vm.open(Overlay.CreateFood()) }, modifier = Modifier.fillMaxWidth()) { Text("Create food") }
        if (mine.isEmpty()) Caption("Foods you create or save from search appear here.")
        mine.forEach { f ->
            Card(onClick = { vm.open(Overlay.CreateFood(editFoodId = f.id)) }) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text(f.name, fontWeight = FontWeight.Medium)
                        Caption("${f.servingDescription} · ${f.calories.kcal} kcal")
                    }
                    IconButton(onClick = { vm.deleteFood(f) }) { Icon(Icons.Default.Delete, "Delete") }
                }
            }
        }
    }
}

// endregion
