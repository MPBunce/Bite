# Bite

This folder holds both native builds of Bite:

| Folder | Platform | Language / UI | Status |
|---|---|---|---|
| [`ios/`](ios) | iOS | Swift / SwiftUI | Source of truth (clone of github.com/MPBunce/Bite) |
| [`android/`](android) | Android | Kotlin / Jetpack Compose | Ported (core). Builds, 33 unit tests pass, runs on the Pixel 5 emulator. Deferred: Health Connect, Plus, camera scan, widgets, reminders, recipes UI |

The Android build is a port of the iOS app: same features, same rules, same look, rebuilt with
Android-native tools. When the two disagree, the iOS app is the reference.

`ios/` is its own git checkout. Commit and push iOS changes from inside it.
