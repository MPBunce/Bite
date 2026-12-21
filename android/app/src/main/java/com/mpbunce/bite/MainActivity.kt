package com.mpbunce.bite

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Home
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.ShowChart
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SnackbarHost
import androidx.compose.material3.SnackbarHostState
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.unit.dp
import com.mpbunce.bite.ui.AddExerciseScreen
import com.mpbunce.bite.ui.AddFoodScreen
import com.mpbunce.bite.ui.BiteTheme
import com.mpbunce.bite.ui.CreateFoodScreen
import com.mpbunce.bite.ui.DashboardScreen
import com.mpbunce.bite.ui.DiaryScreen
import com.mpbunce.bite.ui.EditEntryScreen
import com.mpbunce.bite.ui.FoodDetailScreen
import com.mpbunce.bite.ui.LogWeightScreen
import com.mpbunce.bite.ui.MyFoodsScreen
import com.mpbunce.bite.ui.OnboardingScreen
import com.mpbunce.bite.ui.ProfileScreen
import com.mpbunce.bite.ui.ProgressScreen
import com.mpbunce.bite.ui.QuickAddScreen

class MainActivity : ComponentActivity() {
    private val vm: AppViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            BiteTheme(vm.appearance) {
                Surface(Modifier.fillMaxSize(), color = androidx.compose.material3.MaterialTheme.colorScheme.background) {
                    BiteRoot(vm)
                }
            }
        }
    }
}

private fun AppTab.icon(): ImageVector = when (this) {
    AppTab.Dashboard -> Icons.Default.Home
    AppTab.Diary -> Icons.Default.MenuBook
    AppTab.Progress -> Icons.Default.ShowChart
    AppTab.Me -> Icons.Default.Person
}

@Composable
fun BiteRoot(vm: AppViewModel) {
    val profile by vm.profile.collectAsState()
    val p = profile ?: return // still loading
    if (!p.hasOnboarded) {
        OnboardingScreen(vm, p)
        return
    }

    val snackbar = remember { SnackbarHostState() }
    LaunchedEffect(vm.message) {
        vm.message?.let {
            snackbar.showSnackbar(it)
            vm.message = null
        }
    }
    BackHandler(enabled = vm.overlays.isNotEmpty()) { vm.back() }

    Box(Modifier.fillMaxSize()) {
        Scaffold(
            bottomBar = {
                NavigationBar {
                    AppTab.values().forEach { tab ->
                        NavigationBarItem(
                            selected = vm.tab == tab, onClick = { vm.tab = tab },
                            icon = { Icon(tab.icon(), tab.title) }, label = { Text(tab.title) },
                        )
                    }
                }
            },
        ) { pad ->
            Box(Modifier.padding(pad).fillMaxSize()) {
                when (vm.tab) {
                    AppTab.Dashboard -> DashboardScreen(vm, p)
                    AppTab.Diary -> DiaryScreen(vm, p)
                    AppTab.Progress -> ProgressScreen(vm, p)
                    AppTab.Me -> ProfileScreen(vm, p)
                }
            }
        }

        // Pages above the tabs, newest on top. Earlier ones stay composed underneath.
        vm.overlays.forEachIndexed { index, overlay ->
            androidx.compose.runtime.key(index) {
                Surface(Modifier.fillMaxSize(), color = androidx.compose.material3.MaterialTheme.colorScheme.background) {
                    when (overlay) {
                        is Overlay.AddFood -> AddFoodScreen(vm, overlay)
                        is Overlay.AddFoodDetail -> FoodDetailScreen(vm, overlay, p)
                        is Overlay.EditEntry -> EditEntryScreen(vm, overlay, p)
                        is Overlay.CreateFood -> CreateFoodScreen(vm, overlay)
                        is Overlay.QuickAdd -> QuickAddScreen(vm, overlay)
                        is Overlay.AddExercise -> AddExerciseScreen(vm, overlay, p)
                        Overlay.LogWeight -> LogWeightScreen(vm, p)
                        Overlay.MyFoods -> MyFoodsScreen(vm)
                    }
                }
            }
        }
        SnackbarHost(snackbar, Modifier.align(androidx.compose.ui.Alignment.BottomCenter).padding(bottom = 24.dp))
    }
}
