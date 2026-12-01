import SwiftUI
import SwiftData

// MARK: - Diary helpers

enum DiaryActions {
    /// Every food entry logged on `date` (optionally only one meal).
    @MainActor
    static func entries(on date: Date, meal: Meal? = nil, context: ModelContext) -> [FoodEntry] {
        let start = date.startOfDay, end = start.adding(days: 1)
        let descriptor = FetchDescriptor<FoodEntry>(
            predicate: #Predicate { $0.date >= start && $0.date < end },
            sortBy: [SortDescriptor(\.createdAt)])
        let all = (try? context.fetch(descriptor)) ?? []
        return meal.map { m in all.filter { $0.meal == m } } ?? all
    }

    /// Copies entries onto another day, keeping each entry's meal unless `meal` is given.
    @MainActor
    @discardableResult
    static func copy(_ entries: [FoodEntry], to date: Date, meal: Meal? = nil, context: ModelContext) -> Int {
        for entry in entries {
            context.insert(MealItem(entry: entry).makeEntry(meal: meal ?? entry.meal, date: date))
        }
        return entries.count
    }

    @MainActor
    static func log(_ saved: SavedMeal, meal: Meal, date: Date, context: ModelContext) {
        for item in saved.items { context.insert(item.makeEntry(meal: meal, date: date)) }
        saved.lastUsed = .now
    }
}

// MARK: - Save a meal

struct SaveMealSheet: View {
    let entries: [FoodEntry]
    @State var name: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Meal name", text: $name)
                }
                Section("\(entries.count) \(entries.count == 1 ? "food" : "foods") ·\(entries.reduce(0) { $0 + $1.nutrients.calories }.kcal) cal") {
                    ForEach(entries) { FoodEntryRow(entry: $0) }
                }
            }
            .navigationTitle("Save Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        context.insert(SavedMeal(name: name.trimmed, items: entries.map(MealItem.init(entry:))))
                        dismiss()
                    }
                    .bold()
                    .disabled(name.trimmed.isEmpty || entries.isEmpty)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Saved meals list shown under the "Meals" tab of Add Food.
struct SavedMealsList: View {
    let date: Date
    let meal: Meal
    var search: String
    var onLogged: (String) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \SavedMeal.name) private var meals: [SavedMeal]

    private var filtered: [SavedMeal] {
        let q = search.trimmed.lowercased()
        return q.isEmpty ? meals : meals.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        if filtered.isEmpty {
            ContentUnavailableView("No saved meals", systemImage: "takeoutbag.and.cup.and.straw",
                                   description: Text("In your Diary, open a meal's ••• menu and choose Save as Meal."))
        }
        ForEach(filtered) { saved in
            Button {
                DiaryActions.log(saved, meal: meal, date: date, context: context)
                onLogged(saved.name)
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(saved.name)
                        Text(saved.items.map(\.name).joined(separator: ", "))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Text(saved.nutrients.calories.kcal).monospacedDigit().foregroundStyle(.secondary)
                    Image(systemName: "plus.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
                }
            }
            .tint(.primary)
        }
        .onDelete { offsets in offsets.map { filtered[$0] }.forEach(context.delete) }
    }
}

// MARK: - Recipes

struct RecipeEditorView: View {
    var editing: Food?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name: String
    @State private var servingsText: String
    @State private var ingredients: [MealItem]
    @State private var showingPicker = false

    init(editing: Food? = nil) {
        self.editing = editing
        _name = State(initialValue: editing?.name ?? "")
        _servingsText = State(initialValue: editing.map { $0.recipeServings.clean } ?? "4")
        _ingredients = State(initialValue: editing?.recipeIngredients ?? [])
    }

    private var servings: Double { max(servingsText.doubleValue ?? 1, 0.1) }
    private var total: Nutrients { ingredients.reduce(.zero) { $0 + $1.nutrients } }
    private var perServing: Nutrients { total / servings }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Recipe name (e.g. Turkey Chili)", text: $name)
                    NumberField(title: "Makes", text: $servingsText, unit: "servings")
                }
                Section {
                    ForEach(ingredients) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                Text("\(item.servings.clean) × \(item.servingDescription)")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(item.nutrients.calories.kcal).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }
                    .onDelete { ingredients.remove(atOffsets: $0) }
                    Button("Add Ingredient", systemImage: "plus") { showingPicker = true }
                } header: {
                    Text("Ingredients")
                }
                if !ingredients.isEmpty {
                    Section("Per Serving") {
                        LabeledContent("Calories", value: perServing.calories.kcal)
                        MacroLegendRow(nutrients: perServing)
                    }
                }
                if let editing {
                    Section {
                        Button("Delete Recipe", role: .destructive) {
                            context.delete(editing)
                            dismiss()
                        }
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing == nil ? "New Recipe" : "Edit Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).bold()
                        .disabled(name.trimmed.isEmpty || ingredients.isEmpty)
                }
            }
            .sheet(isPresented: $showingPicker) {
                IngredientPickerView { ingredients.append($0) }
            }
        }
    }

    private func save() {
        let food = editing ?? Food(name: "", brand: "Recipe", servingSize: 1, servingUnit: "serving",
                                   calories: 0, protein: 0, carbs: 0, fat: 0, isCustom: true)
        food.name = name.trimmed
        food.brand = "Recipe"
        food.servingSize = 1
        food.servingUnit = "serving"
        food.recipeServings = servings
        food.recipeIngredients = ingredients
        food.nutrients = perServing
        if editing == nil { context.insert(food) }
        dismiss()
    }
}

/// Pick a saved food and an amount to use as a recipe ingredient.
struct IngredientPickerView: View {
    var onPick: (MealItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Food.name) private var foods: [Food]
    @State private var search = ""

    private var results: [Food] {
        let terms = search.trimmed.lowercased().split(separator: " ")
        let candidates = foods.filter { !$0.isRecipe }
        guard !terms.isEmpty else { return candidates }
        return candidates.filter { f in terms.allSatisfy { (f.name + " " + f.brand).lowercased().contains($0) } }
    }

    var body: some View {
        NavigationStack {
            List(results) { food in
                NavigationLink {
                    IngredientAmountView(food: food) { item in
                        onPick(item)
                        dismiss()
                    }
                } label: {
                    FoodRow(food: food)
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search your foods")
            .navigationTitle("Add Ingredient")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                Text("Tip: find new foods with Add Food search or Scan first; they'll show up here.")
                    .font(.caption).foregroundStyle(.secondary)
                    .padding(.horizontal).padding(.bottom, 8)
            }
        }
    }
}

private struct IngredientAmountView: View {
    let food: Food
    var onAdd: (MealItem) -> Void
    @State private var amountText = "1"
    @State private var useGrams = false

    private var servings: Double {
        let amount = amountText.doubleValue ?? 0
        if useGrams, let g = food.gramsPerServing, g > 0 { return amount / g }
        return amount
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Serving Size", value: food.servingDescription)
                if food.gramsPerServing != nil {
                    Toggle("Enter in grams", isOn: $useGrams)
                }
                NumberField(title: useGrams ? "Grams" : "Servings", text: $amountText, unit: useGrams ? "g" : nil)
            }
            Section {
                LabeledContent("Calories", value: (food.nutrients * servings).calories.kcal)
                MacroLegendRow(nutrients: food.nutrients * servings)
            }
        }
        .navigationTitle(food.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Add") { onAdd(MealItem(food: food, servings: servings)) }
                .bold()
                .disabled(servings <= 0)
        }
    }
}
