package com.mpbunce.bite.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import com.mpbunce.bite.core.AppAppearance

object BiteColors {
    val accentLight = Color(0xFF22B875)
    val accentDark = Color(0xFF42D188)
    val protein = Color(0xFFE5484D)
    val carbs = Color(0xFFF5A524)
    val fat = Color(0xFF3E8EED)
    val water = Color(0xFF38B6E8)
    val exercise = Color(0xFFFF7A45)
    val weight = Color(0xFF8E6BE8)
    val fiber = Color(0xFF7DBB45)
    val sugar = Color(0xFFE86BB0)
    val sodium = Color(0xFF8A9BB0)
}

@Composable
fun BiteTheme(appearance: AppAppearance, content: @Composable () -> Unit) {
    val dark = when (appearance) {
        AppAppearance.System -> isSystemInDarkTheme()
        AppAppearance.Light -> false
        AppAppearance.Dark -> true
    }
    val scheme = if (dark) {
        darkColorScheme(
            primary = BiteColors.accentDark, onPrimary = Color(0xFF05301C),
            background = Color(0xFF0E1110), surface = Color(0xFF161A18),
            surfaceVariant = Color(0xFF222826), onSurfaceVariant = Color(0xFFB4BCB8),
            primaryContainer = Color(0xFF1E4A35), onPrimaryContainer = Color(0xFFD5F5E3),
            secondaryContainer = Color(0xFF1E4A35), onSecondaryContainer = Color(0xFFD5F5E3),
        )
    } else {
        lightColorScheme(
            primary = BiteColors.accentLight, onPrimary = Color.White,
            background = Color(0xFFF4F6F5), surface = Color.White,
            surfaceVariant = Color(0xFFE9EEEB), onSurfaceVariant = Color(0xFF55605B),
            primaryContainer = Color(0xFFD5F5E3), onPrimaryContainer = Color(0xFF0B3D25),
            secondaryContainer = Color(0xFFD5F5E3), onSecondaryContainer = Color(0xFF0B3D25),
        )
    }
    MaterialTheme(colorScheme = scheme, content = content)
}
