package com.mpbunce.bite.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.mpbunce.bite.AppViewModel
import com.mpbunce.bite.core.Days
import com.mpbunce.bite.core.UserProfile
import com.mpbunce.bite.core.WeightTrend
import com.mpbunce.bite.core.fraction
import com.mpbunce.bite.core.kcal
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

private enum class Span(val title: String, val days: Int) { Month("1 month", 30), Quarter("3 months", 90), Year("1 year", 365), All("All", 100000) }

@Composable
fun ProgressScreen(vm: AppViewModel, profile: UserProfile) {
    val weights by vm.weights.collectAsState()
    val today = Days.startOfDay(Days.now())
    val weekStart = Days.addDays(today, -6)
    val entries by remember(weekStart) { vm.foodsSince(weekStart) }.collectAsState(emptyList())
    var span by remember { mutableStateOf(Span.Quarter) }
    val unit = profile.weightUnit

    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        Text("Progress", style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.Bold)

        Card {
            SectionTitle("Weight")
            val trend = WeightTrend.smoothed(weights.map { it.pounds })
            if (weights.size < 2) Caption("Log at least two weigh-ins to see your trend.")
            else {
                val cutoff = Days.addDays(today, -span.days)
                val idx = weights.indices.filter { weights[it].date >= cutoff }
                if (idx.size >= 2) {
                    LineChart(
                        idx.map { unit.fromPounds(weights[it].pounds) },
                        idx.map { unit.fromPounds(trend[it]) },
                        BiteColors.weight, profile.goalWeight.let { unit.fromPounds(it) },
                    )
                } else Caption("Not enough weigh-ins in this range.")
                ChipRow(Span.values().toList(), span, { it.title }, { span = it })
                val now = trend.lastOrNull()
                val week = WeightTrend.value(7, weights.map { it.date }, trend)
                if (now != null) {
                    Text("Trend: ${unit.format(now)}", fontWeight = FontWeight.SemiBold)
                    if (week != null) {
                        val diff = unit.fromPounds(now) - unit.fromPounds(week)
                        Caption("${if (diff >= 0) "+" else "−"}${Math.abs(diff).fraction(0, 1)} ${unit.symbol} over the last 7 days")
                    }
                }
                Caption("Goal: ${unit.format(profile.goalWeight)}")
            }
        }

        Card {
            SectionTitle("Calories, last 7 days")
            val perDay = (0..6).map { i ->
                val d = Days.addDays(weekStart, i)
                d to entries.filter { Days.sameDay(it.date, d) }.sumOf { it.nutrients.calories }
            }
            val goalFor = perDay.map { (d, _) -> profile.calorieGoal(d).toDouble() }
            BarChart(perDay.map { it.second }, goalFor, perDay.map { weekdayLetter(it.first) }, MaterialTheme.colorScheme.primary)
            val logged = perDay.filter { it.second > 0 }
            if (logged.isNotEmpty()) Caption("Average on logged days: ${(logged.sumOf { it.second } / logged.size).kcal} kcal")
        }

        Card {
            SectionTitle("Macro split, last 7 days")
            val total = entries.map { it.nutrients }.fold(com.mpbunce.bite.core.Nutrients.ZERO) { a, b -> a + b }
            val p = total.protein * 4; val c = total.carbs * 4; val f = total.fat * 9
            val sum = p + c + f
            if (sum <= 0) Caption("Log some food to see your split.")
            else {
                Split("Carbs", c / sum, BiteColors.carbs, profile.carbsPercent)
                Split("Protein", p / sum, BiteColors.protein, profile.proteinPercent)
                Split("Fat", f / sum, BiteColors.fat, profile.fatPercent)
            }
        }

        Card {
            SectionTitle("Weigh-ins")
            if (weights.isEmpty()) Caption("No weigh-ins yet.")
            weights.reversed().take(30).forEach { w ->
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
                    Text(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).format(Instant.ofEpochMilli(w.date).atZone(Days.zone)))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(unit.format(w.pounds), fontWeight = FontWeight.SemiBold)
                        IconButton(onClick = { vm.deleteWeight(w) }) { Icon(Icons.Default.Delete, "Delete") }
                    }
                }
            }
        }
    }
}

private fun weekdayLetter(ms: Long): String =
    Instant.ofEpochMilli(ms).atZone(Days.zone).dayOfWeek.getDisplayName(java.time.format.TextStyle.NARROW, java.util.Locale.getDefault())

@Composable
private fun Split(label: String, fraction: Double, color: Color, goalPercent: Int) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(label, fontWeight = FontWeight.Medium)
            Caption("${Math.round(fraction * 100)}% (goal $goalPercent%)")
        }
        ProgressBar(fraction, 1.0, color)
    }
}

/** Raw points as dots, smoothed trend as the line, goal as a dashed line. */
@Composable
private fun LineChart(raw: List<Double>, trend: List<Double>, color: Color, goal: Double) {
    val grid = MaterialTheme.colorScheme.surfaceVariant
    val lo = minOf(raw.min(), trend.min(), goal) - 1
    val hi = maxOf(raw.max(), trend.max(), goal) + 1
    Canvas(Modifier.fillMaxWidth().height(180.dp)) {
        fun x(i: Int) = size.width * i / (raw.size - 1).coerceAtLeast(1)
        fun y(v: Double) = (size.height * (1 - (v - lo) / (hi - lo))).toFloat()
        for (g in 0..3) drawLine(grid, Offset(0f, size.height * g / 3), Offset(size.width, size.height * g / 3), 1.dp.toPx())
        drawLine(
            color.copy(alpha = 0.5f), Offset(0f, y(goal)), Offset(size.width, y(goal)), 2.dp.toPx(),
            pathEffect = PathEffect.dashPathEffect(floatArrayOf(14f, 10f)),
        )
        raw.forEachIndexed { i, v -> drawCircle(color.copy(alpha = 0.35f), 4.dp.toPx(), Offset(x(i), y(v))) }
        val path = Path()
        trend.forEachIndexed { i, v -> if (i == 0) path.moveTo(x(i), y(v)) else path.lineTo(x(i), y(v)) }
        drawPath(path, color, style = Stroke(3.dp.toPx()))
    }
}

@Composable
private fun BarChart(values: List<Double>, goals: List<Double>, labels: List<String>, color: Color) {
    val goalColor = MaterialTheme.colorScheme.onSurfaceVariant
    val max = maxOf(values.max(), goals.max(), 1.0) * 1.1
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Canvas(Modifier.fillMaxWidth().height(140.dp)) {
            val slot = size.width / values.size
            val bar = slot * 0.55f
            values.forEachIndexed { i, v ->
                val h = (size.height * v / max).toFloat()
                drawRoundRect(
                    color, Offset(slot * i + (slot - bar) / 2, size.height - h), androidx.compose.ui.geometry.Size(bar, h),
                    androidx.compose.ui.geometry.CornerRadius(6.dp.toPx()),
                )
                val gy = (size.height * (1 - goals[i] / max)).toFloat()
                drawLine(goalColor, Offset(slot * i + 2.dp.toPx(), gy), Offset(slot * (i + 1) - 2.dp.toPx(), gy), 2.dp.toPx())
            }
        }
        Row(Modifier.fillMaxWidth()) {
            labels.forEach { Text(it, Modifier.weight(1f), fontSize = 12.sp, textAlign = androidx.compose.ui.text.style.TextAlign.Center, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        }
        Caption("Lines show your daily goal.")
    }
}
