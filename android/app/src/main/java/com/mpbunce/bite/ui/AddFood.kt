package com.mpbunce.bite.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.FavoriteBorder
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.mpbunce.bite.AppViewModel
import com.mpbunce.bite.Overlay
import com.mpbunce.bite.core.Food
import com.mpbunce.bite.core.Meal
import com.mpbunce.bite.core.kcal
import com.mpbunce.bite.net.OpenFoodFacts
import com.mpbunce.bite.net.USDAFoods
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private enum class FoodFilter(val title: String) { All("All"), Recent("Recent"), Favorites("Favorites"), Mine("Mine") }

private sealed interface Online<out T> {
    object Idle : Online<Nothing>
    object Loading : Online<Nothing>
    data class Done<T>(val items: List<T>) : Online<T>
    data class Failed(val reason: String) : Online<Nothing>
}

@Composable
fun AddFoodScreen(vm: AppViewModel, o: Overlay.AddFood) {
    val foods by vm.foods.collectAsState()
    var meal by remember { mutableStateOf(o.meal) }
    var query by remember { mutableStateOf("") }
    var filter by remember { mutableStateOf(FoodFilter.All) }
    var usda by remember { mutableStateOf<Online<USDAFoods.Hit>>(Online.Idle) }
    var off by remember { mutableStateOf<Online<OpenFoodFacts.SearchHit>>(Online.Idle) }
    var barcodeDialog by remember { mutableStateOf(false) }
    var working by remember { mutableStateOf(false) }
    val scope = rememberCoroutineScope()

    // Debounced online search once the query is long enough.
    LaunchedEffect(query) {
        val q = query.trim()
        if (q.length < 3) {
            usda = Online.Idle; off = Online.Idle
            return@LaunchedEffect
        }
        delay(600)
        usda = Online.Loading; off = Online.Loading
        launch {
            usda = try { Online.Done(USDAFoods.search(q)) } catch (e: Exception) {
                Online.Failed(if (e is USDAFoods.SearchError) e.message ?: "USDA search failed." else "Couldn't reach USDA. Check your connection.")
            }
        }
        launch {
            off = try { Online.Done(OpenFoodFacts.search(q)) } catch (e: Exception) {
                Online.Failed("Couldn't reach Open Food Facts.")
            }
        }
    }

    val q = query.trim().lowercase()
    val local = foods.filter { f ->
        (q.isEmpty() || f.name.lowercase().contains(q) || f.brand.lowercase().contains(q)) && when (filter) {
            FoodFilter.All -> true
            FoodFilter.Recent -> f.lastUsed != null
            FoodFilter.Favorites -> f.isFavorite
            FoodFilter.Mine -> f.isCustom
        }
    }.let { list ->
        if (filter == FoodFilter.Recent) list.sortedByDescending { it.lastUsed }
        else list.sortedWith(compareByDescending<Food> { it.isFavorite }.thenByDescending { it.useCount }.thenBy { it.name.lowercase() })
    }

    Scaffold(topBar = { BiteTopBar("Add to ${meal.title}", onBack = vm::back) }) { pad ->
        LazyColumn(
            Modifier.fillMaxSize().padding(pad),
            contentPadding = PaddingValues(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = query, onValueChange = { query = it }, singleLine = true,
                        label = { Text("Search foods") }, modifier = Modifier.fillMaxWidth(),
                    )
                    ChipRow(Meal.values().toList(), meal, { it.title }, { meal = it })
                    ChipRow(FoodFilter.values().toList(), filter, { it.title }, { filter = it })
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedButton(onClick = { vm.open(Overlay.QuickAdd(o.date, meal)) }) { Text("Quick add") }
                        OutlinedButton(onClick = { vm.open(Overlay.CreateFood()) }) { Text("Create food") }
                        OutlinedButton(onClick = { barcodeDialog = true }) { Text("Barcode") }
                    }
                    if (working) Row(verticalAlignment = Alignment.CenterVertically) {
                        CircularProgressIndicator(Modifier.padding(end = 8.dp), strokeWidth = 2.dp)
                        Caption("Saving…")
                    }
                }
            }
            if (local.isEmpty()) item { Caption("No matching foods on this device yet.") }
            items(local, key = { it.id }) { food ->
                FoodRow(
                    food,
                    onOpen = { vm.open(Overlay.AddFoodDetail(food.id, o.date, meal)) },
                    onQuickLog = { vm.logFood(food, 1.0, meal, o.date); vm.message = "Added ${food.name}" },
                    onFavorite = { vm.toggleFavorite(food) },
                )
            }

            if (query.trim().length >= 3) {
                item { SectionTitle("USDA generic foods", Modifier.padding(top = 12.dp)) }
                when (val r = usda) {
                    Online.Idle, Online.Loading -> item { Caption("Searching…") }
                    is Online.Failed -> item { Caption(r.reason) }
                    is Online.Done -> {
                        if (r.items.isEmpty()) item { Caption("No USDA results.") }
                        items(r.items, key = { "u${it.fdcID}" }) { hit ->
                            OnlineRow(hit.name, "USDA · ${hit.servingDescription}", hit.perServing.calories.kcal) {
                                scope.launch {
                                    working = true
                                    val food = vm.saveUsda(hit)
                                    working = false
                                    vm.open(Overlay.AddFoodDetail(food.id, o.date, meal))
                                }
                            }
                        }
                    }
                }
                item { SectionTitle("Packaged foods (Open Food Facts)", Modifier.padding(top = 12.dp)) }
                when (val r = off) {
                    Online.Idle, Online.Loading -> item { Caption("Searching…") }
                    is Online.Failed -> item { Caption(r.reason) }
                    is Online.Done -> {
                        if (r.items.isEmpty()) item { Caption("No packaged results.") }
                        items(r.items, key = { "o${it.code}" }) { hit ->
                            OnlineRow(hit.name, listOf(hit.brand, hit.servingText).filter { it.isNotEmpty() }.joinToString(" · "), "") {
                                scope.launch {
                                    working = true
                                    val food = openProduct(vm, hit.code)
                                    working = false
                                    if (food == null) vm.message = "That product has no calorie data."
                                    else vm.open(Overlay.AddFoodDetail(food.id, o.date, meal))
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (barcodeDialog) BarcodeDialog(
        onDismiss = { barcodeDialog = false },
        onLookup = { code ->
            barcodeDialog = false
            scope.launch {
                working = true
                val food = try { openProduct(vm, code) } catch (e: Exception) { vm.message = "Couldn't reach Open Food Facts."; null }
                working = false
                if (food != null) vm.open(Overlay.AddFoodDetail(food.id, o.date, meal))
                else if (vm.message == null) vm.message = "No product found for $code."
            }
        },
    )
}

/** Looks up a barcode online and saves it to the library (or returns the saved copy). */
private suspend fun openProduct(vm: AppViewModel, code: String): Food? {
    val product = OpenFoodFacts.cachedLookup(code) ?: return null
    return vm.saveProduct(product, code)
}

@Composable
private fun BarcodeDialog(onDismiss: () -> Unit, onLookup: (String) -> Unit) {
    var code by remember { mutableStateOf("") }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Look up a barcode") },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Caption("Type the number printed under the barcode. Camera scanning isn't in this version yet.")
                NumberField(code, { code = it }, "Barcode number", integer = true, modifier = Modifier.fillMaxWidth())
            }
        },
        confirmButton = { TextButton(onClick = { onLookup(code.trim()) }, enabled = code.trim().length >= 6) { Text("Look up") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@Composable
private fun FoodRow(food: Food, onOpen: () -> Unit, onQuickLog: () -> Unit, onFavorite: () -> Unit) {
    Card(onClick = onOpen) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(food.name, fontWeight = FontWeight.Medium)
                Caption(listOf(food.brand.takeIf { it.isNotEmpty() }, food.servingDescription, "${food.calories.kcal} kcal").filterNotNull().joinToString(" · "))
            }
            IconButton(onClick = onFavorite) {
                Icon(
                    if (food.isFavorite) Icons.Default.Favorite else Icons.Default.FavoriteBorder, "Favorite",
                    tint = if (food.isFavorite) BiteColors.protein else MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            IconButton(onClick = onQuickLog) { Icon(Icons.Default.Add, "Log one serving", tint = MaterialTheme.colorScheme.primary) }
        }
    }
}

@Composable
private fun OnlineRow(title: String, subtitle: String, trailing: String, onClick: () -> Unit) {
    Card(onClick = onClick) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(title, fontWeight = FontWeight.Medium)
                if (subtitle.isNotEmpty()) Caption(subtitle)
            }
            if (trailing.isNotEmpty()) Text("$trailing kcal", fontWeight = FontWeight.SemiBold)
        }
    }
}
