import SwiftUI
import SwiftData

struct CreateFoodView: View {
    var barcode: String?
    var onCreate: (Food) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context

    @State private var name: String
    @State private var brand: String

    init(barcode: String? = nil, name: String = "", brand: String = "",
         onCreate: @escaping (Food) -> Void = { _ in }) {
        self.barcode = barcode
        self.onCreate = onCreate
        _name = State(initialValue: name)
        _brand = State(initialValue: brand)
    }
    @State private var servingSize = "1"
    @State private var servingUnit = "serving"
    @State private var calories = ""
    @State private var carbs = ""
    @State private var fat = ""
    @State private var protein = ""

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
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Create Food")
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
        let food = Food(name: name.trimmed, brand: brand.trimmed,
                        servingSize: servingSize.doubleValue ?? 1,
                        servingUnit: servingUnit.trimmed.isEmpty ? "serving" : servingUnit.trimmed,
                        calories: resolvedCalories ?? 0,
                        protein: protein.doubleValue ?? 0,
                        carbs: carbs.doubleValue ?? 0,
                        fat: fat.doubleValue ?? 0,
                        isCustom: true)
        food.barcode = barcode
        context.insert(food)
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

    var body: some View {
        List {
            if foods.isEmpty {
                ContentUnavailableView("No custom foods", systemImage: "square.and.pencil",
                                       description: Text("Foods you create will appear here."))
            }
            ForEach(foods) { FoodRow(food: $0) }
                .onDelete { offsets in offsets.map { foods[$0] }.forEach(context.delete) }
        }
        .navigationTitle("My Foods")
        .toolbar {
            Button("Create", systemImage: "plus") { showingCreate = true }
        }
        .sheet(isPresented: $showingCreate) { CreateFoodView() }
    }
}
