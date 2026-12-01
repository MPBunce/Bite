import AppIntents

/// Phrases Siri understands without any setup, also listed in the Shortcuts app.
struct BiteShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogWaterIntent(),
            phrases: [
                "Log water in \(.applicationName)",
                "Add a glass of water to \(.applicationName)",
                "I drank water \(.applicationName)",
            ],
            shortTitle: "Log Water",
            systemImageName: "drop.fill")
        AppShortcut(
            intent: CaloriesLeftIntent(),
            phrases: [
                "How many calories do I have left in \(.applicationName)",
                "Calories left in \(.applicationName)",
                "Check my calories in \(.applicationName)",
            ],
            shortTitle: "Calories Left",
            systemImageName: "flame.fill")
        AppShortcut(
            intent: LogSavedMealIntent(),
            phrases: [
                "Log \(\.$meal) in \(.applicationName)",
                "Log a saved meal in \(.applicationName)",
            ],
            shortTitle: "Log Saved Meal",
            systemImageName: "takeoutbag.and.cup.and.straw")
    }
}
