# Bite for Android

Kotlin / Jetpack Compose port of the iOS app in `../ios`.

Build: open this folder in Android Studio (Flamingo or newer, JDK 17), or run `gradle assembleDebug testDebugUnitTest`.

USDA search needs a free key from https://fdc.nal.usda.gov/api-key-signup. Set `USDA_API_KEY` in `local.properties` or as an environment variable. Without one it falls back to the rate-limited `DEMO_KEY`.

Not yet ported: Health Connect, Bite Plus purchase, camera barcode scanning (type the number instead), widgets, reminders, iCloud sync, saved meals / recipes UI, Sources screen.
