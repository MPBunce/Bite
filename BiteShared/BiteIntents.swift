import AppIntents
import SwiftData
import WidgetKit

/// Shared by the app (Siri, Shortcuts, Spotlight) and the widget's Water button.

struct LogWaterIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Glass of Water"
    static let description = IntentDescription("Adds one glass of water to today in Bite.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.shared.mainContext
        let profile = try? context.fetch(FetchDescriptor<UserProfile>(sortBy: [SortDescriptor(\.createdAt)])).first
        let unit = profile?.waterUnit ?? .cups
        context.insert(WaterEntry(date: .now, cups: unit.glassInCups))
        try context.save()
        let snapshot = WidgetSnapshot.refresh(from: context)
        let glass = "\(unit.number(unit.glassInCups)) \(unit.symbol(for: unit.glassInCups))"
        return .result(dialog: "Added \(glass) of water. You're at \(snapshot?.waterText ?? "") today.")
    }
}

struct CaloriesLeftIntent: AppIntent {
    static let title: LocalizedStringResource = "Calories Left Today"
    static let description = IntentDescription("Tells you how many calories you have left today.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<Int> {
        guard let s = WidgetSnapshot.refresh(from: SharedStore.shared.mainContext, reloadWidgets: false) else {
            return .result(value: 0, dialog: "Open Bite to finish setting up your goal first.")
        }
        let left = Int(s.remaining.rounded())
        let eaten = Int(s.foodCalories.rounded()).formatted()
        let message: IntentDialog = left >= 0
            ? "You have \(left.formatted()) calories left today. You've eaten \(eaten)."
            : "You're \(abs(left).formatted()) calories over today. You've eaten \(eaten)."
        return .result(value: left, dialog: message)
    }
}

struct LogSavedMealIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Saved Meal"
    static let description = IntentDescription("Logs one of your saved meals to today's diary.")

    @Parameter(title: "Meal")
    var meal: SavedMealEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = SharedStore.shared.mainContext
        let id = meal.id
        guard let saved = try context.fetch(FetchDescriptor<SavedMeal>(predicate: #Predicate { $0.uuid == id })).first else {
            return .result(dialog: "I couldn't find that meal in Bite.")
        }
        let slot = Meal.suggested()
        for item in saved.items { context.insert(item.makeEntry(meal: slot, date: .now)) }
        saved.lastUsed = .now
        try context.save()
        WidgetSnapshot.refresh(from: context)
        return .result(dialog: "Logged \(saved.name) to \(slot.title): \(saved.nutrients.calories.kcal) calories.")
    }
}

struct SavedMealEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Saved Meal"
    static let defaultQuery = SavedMealQuery()

    let id: UUID
    let name: String
    let calories: Double

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(calories.kcal) cal")
    }
}

struct SavedMealQuery: EntityQuery, EntityStringQuery {
    @MainActor
    private func all() -> [SavedMealEntity] {
        let meals = (try? SharedStore.shared.mainContext.fetch(
            FetchDescriptor<SavedMeal>(sortBy: [SortDescriptor(\.name)]))) ?? []
        return meals.map { SavedMealEntity(id: $0.uuid, name: $0.name, calories: $0.nutrients.calories) }
    }

    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [SavedMealEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [SavedMealEntity] {
        all().filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    @MainActor
    func suggestedEntities() async throws -> [SavedMealEntity] { all() }
}
