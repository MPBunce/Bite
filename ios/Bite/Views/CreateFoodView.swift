import SwiftUI
import SwiftData

struct CreateFoodView: View {
    var barcode: String?
    /// When set, the form edits this food instead of creating a new one.
    var editing: Food?
    var onCreate: (Food) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name: String
    @State private var brand: String
    @State private var servingSize: String
    @State private var servingUnit: String
    @State private var calories: String
    @State private var carbs: String
    @State private var fat: String
    @State private var protein: String
    @State private var fiber: String
    @State private var sugar: String
    @State private var sodium: String

    init(barcode: String? = nil, name: String = "", brand: String = "", editing: Food? = nil,
         onCreate: @escaping (Food) -> Void = { _ in }) {
        self.barcode = barcode ?? editing?.barcode
        self.editing = editing
        self.onCreate = onCreate
        func text(_ v: Double?) -> String { v.map { $0 == 0 ? "" : $0.clean } ?? "" }
        _name = State(initialValue: editing?.name ?? name)
        _brand = State(initialValue: editing?.brand ?? brand)
        _servingSize = State(initialValue: editing.map { $0.servingSize.clean } ?? "1")
        _servingUnit = State(initialValue: editing?.servingUnit ?? "serving")
        _calories = State(initialValue: editing.map { $0.calories.clean } ?? "")
        _carbs = State(initialValue: text(editing?.carbs))
        _fat = State(initialValue: text(editing?.fat))
        _protein = State(initialValue: text(editing?.protein))
        _fiber = State(initialValue: text(editing?.fiber))
        _sugar = State(initialValue: text(editing?.sugar))
        _sodium = State(initialValue: text(editing?.sodium))
    }

    private var macroCalories: Double {
        (carbs.doubleValue ?? 0) * 4 + (protein.doubleValue ?? 0) * 4 + (fat.doubleValue ?? 0) * 9
    }

    /// Falls back to calories estimated from macros if the user left calories blank.
    private var resolvedCalories: Double? {
        calories.doubleValue ?? (macroCalories > 0 ? macroCalories : nil)
    }

    private var isValid: Bool {
        !name.trimmed.isEmpty && resolvedCalories != nil && (servingSize.doubleValue ?? 0) > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Food") {
                    TextField("Name (required)", text: $name)
                    TextField("Brand (optional)", text: $brand)
                    if let barcode {
                        LabeledContent("Barcode", value: barcode)
                    }
                }
                Section("Serving") {
                    NumberField(title: "Serving Size", text: $servingSize)
                    HStack {
                        Text("Unit")
                        Spacer()
                        TextField("e.g. cup, g, slice", text: $servingUnit)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section {
                    NumberField(title: "Calories", text: $calories, unit: "cal",
                                placeholder: macroCalories > 0 ? macroCalories.kcal : "0")
                    NumberField(title: "Carbohydrates", text: $carbs, unit: "g")
                    NumberField(title: "Fat", text: $fat, unit: "g")
                    NumberField(title: "Protein", text: $protein, unit: "g")
                } header: {
                    Text("Nutrition per serving")
                } footer: {
                    if calories.trimmed.isEmpty && macroCalories > 0 {
                        Text("Calories will be estimated from macros (\(macroCalories.kcal) cal).")
                    }
                }
                Section("More Nutrients (optional)") {
                    NumberField(title: "Fiber", text: $fiber, unit: "g")
                    NumberField(title: "Sugar", text: $sugar, unit: "g")
                    NumberField(title: "Sodium", text: $sodium, unit: "mg")
                }
                if let editing {
                    Section {
                        Button("Delete Food", role: .destructive) {
                            context.delete(editing)
                            dismiss()
                        }
                    } footer: {
                        Text("Past diary entries keep their nutrition even if you delete or edit this food.")
                    }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(editing == nil ? "Create Food" : "Edit Food")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).bold().disabled(!isValid)
                }
            }
        }
    }

    private func save() {
        let food = editing ?? Food(name: "", servingSize: 1, servingUnit: "serving",
                                   calories: 0, protein: 0, carbs: 0, fat: 0, isCustom: true)
        food.name = name.trimmed
        food.brand = brand.trimmed
        food.servingSize = servingSize.doubleValue ?? 1
        food.servingUnit = servingUnit.trimmed.isEmpty ? "serving" : servingUnit.trimmed
        food.nutrients = Nutrients(calories: resolvedCalories ?? 0,
                                   protein: protein.doubleValue ?? 0,
                                   carbs: carbs.doubleValue ?? 0,
                                   fat: fat.doubleValue ?? 0,
                                   fiber: fiber.doubleValue ?? 0,
                                   sugar: sugar.doubleValue ?? 0,
                                   sodium: sodium.doubleValue ?? 0)
        food.barcode = barcode
        if editing == nil { context.insert(food) }
        onCreate(food)
        dismiss()
    }
}

/// Log raw calories (and optional macros) without picking a food.
struct QuickAddView: View {
    let date: Date
    @State var meal: Meal
    var onComplete: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name = ""
    @State private var calories = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var protein = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("Description (optional)", text: $name)
                }
                Section("Nutrition") {
                    NumberField(title: "Calories", text: $calories, unit: "cal")
                    NumberField(title: "Carbohydrates", text: $carbs, unit: "g")
                    NumberField(title: "Fat", text: $fat, unit: "g")
                    NumberField(title: "Protein", text: $protein, unit: "g")
                }
            }
            .navigationTitle("Quick Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: save).bold()
                        .disabled((calories.doubleValue ?? 0) <= 0)
                }
            }
        }
    }

    private func save() {
        let nutrients = Nutrients(calories: calories.doubleValue ?? 0,
                                  protein: protein.doubleValue ?? 0,
                                  carbs: carbs.doubleValue ?? 0,
                                  fat: fat.doubleValue ?? 0)
        context.insert(FoodEntry(date: date, meal: meal, servings: 1,
                                 name: name.trimmed.isEmpty ? "Quick Add" : name.trimmed,
                                 brand: "", servingDescription: "1 entry", perServing: nutrients))
        dismiss()
        onComplete()
    }
}

struct MyFoodsView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Food> { $0.isCustom == true }, sort: \Food.name) private var foods: [Food]
    @State private var showingCreate = false
    @State private var showingRecipe = false
    @State private var editingFood: Food?

    var body: some View {
        List {
            if foods.isEmpty {
                ContentUnavailableView("No custom foods", systemImage: "square.and.pencil",
                                       description: Text("Foods you create, scan, find online or build as recipes appear here."))
            }
            ForEach(foods) { food in
                Button { editingFood = food } label: { FoodRow(food: food) }
                    .tint(.primary)
            }
            .onDelete { offsets in offsets.map { foods[$0] }.forEach(context.delete) }
        }
        .navigationTitle("My Foods")
        .toolbar {
            Menu {
                Button("New Food", systemImage: "square.and.pencil") { showingCreate = true }
                Button("New Recipe", systemImage: "frying.pan") { showingRecipe = true }
            } label: {
                Image(systemName: "plus")
            }
        }
        .sheet(isPresented: $showingCreate) { CreateFoodView() }
        .sheet(isPresented: $showingRecipe) { RecipeEditorView() }
        .sheet(item: $editingFood) { food in
            if food.isRecipe {
                RecipeEditorView(editing: food)
            } else {
                CreateFoodView(editing: food)
            }
        }
    }
}
