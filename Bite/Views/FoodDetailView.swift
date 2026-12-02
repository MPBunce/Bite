import SwiftUI
import SwiftData
import Charts

/// Shows a food's nutrition and lets you pick an amount + meal.
/// Used both for adding a new entry and editing an existing one.
struct FoodDetailView: View {
    enum Mode {
        case add(Food, date: Date)
        case edit(FoodEntry)
    }

    private enum AmountMode: String, CaseIterable, Identifiable {
        case servings = "Servings", grams = "Grams"
        var id: String { rawValue }
    }

    let mode: Mode
    var onComplete: () -> Void = {}

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var amountText: String
    @State private var amountMode: AmountMode = .servings
    @State private var meal: Meal
    @State private var entryDate: Date = .now

    init(mode: Mode, meal: Meal = .suggested(), onComplete: @escaping () -> Void = {}) {
        self.mode = mode
        self.onComplete = onComplete
        switch mode {
        case .add:
            _amountText = State(initialValue: "1")
            _meal = State(initialValue: meal)
        case .edit(let entry):
            _amountText = State(initialValue: entry.servings.clean)
            _meal = State(initialValue: entry.meal)
            _entryDate = State(initialValue: entry.date)
        }
    }

    private var info: (name: String, brand: String, serving: String, perServing: Nutrients) {
        switch mode {
        case .add(let food, _): (food.name, food.brand, food.servingDescription, food.nutrients)
        case .edit(let entry): (entry.name, entry.brand, entry.servingDescription, entry.perServing)
        }
    }

    /// Grams in one serving, if the serving size tells us ("100 g", "1 cup (250 g)", "4 oz").
    private var gramsPerServing: Double? {
        switch mode {
        case .add(let food, _): return food.gramsPerServing
        case .edit(let entry): return Self.grams(fromDescription: entry.servingDescription)
        }
    }

    static func grams(fromDescription text: String) -> Double? {
        guard let match = text.firstMatch(of: /^(\d+(?:\.\d+)?)\s+(.+)$/),
              let size = Double(String(match.1)) else { return nil }
        return Food.grams(servingSize: size, unit: String(match.2))
    }

    private var servings: Double {
        let amount = amountText.doubleValue ?? 0
        if amountMode == .grams, let gramsPerServing, gramsPerServing > 0 { return amount / gramsPerServing }
        return amount
    }

    private var total: Nutrients { info.perServing * servings }
    private var isEditing: Bool { if case .edit = mode { true } else { false } }

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.name).font(.title2.bold())
                    if !info.brand.isEmpty {
                        Text(info.brand).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                Picker("Meal", selection: $meal) {
                    ForEach(Meal.allCases) { Text($0.title).tag($0) }
                }
                if isEditing {
                    // Move an entry to another day (e.g. logged on the wrong date).
                    DatePicker("Day", selection: $entryDate, displayedComponents: .date)
                }
                LabeledContent("Serving Size", value: info.serving)
                if gramsPerServing != nil {
                    Picker("Amount in", selection: amountModeBinding) {
                        ForEach(AmountMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                NumberField(title: amountMode == .grams ? "Grams" : "Number of Servings",
                            text: $amountText, unit: amountMode == .grams ? "g" : nil)
                if amountMode == .servings {
                    HStack(spacing: 8) {
                        ForEach([0.5, 1, 1.5, 2], id: \.self) { preset in
                            Button(preset.clean) { amountText = preset.clean }
                                .buttonStyle(.bordered)
                                .tint(servings == preset ? .accentColor : .secondary)
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }

            Section {
                MacroDonut(nutrients: total)
                    .frame(height: 180)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                MacroLegendRow(nutrients: total)
            }

            Section("Nutrition Facts") {
                LabeledContent("Calories", value: total.calories.kcal)
                LabeledContent("Carbohydrates", value: total.carbs.grams)
                if total.fiber > 0 { LabeledContent("   Fiber", value: total.fiber.grams) }
                if total.sugar > 0 { LabeledContent("   Sugar", value: total.sugar.grams) }
                LabeledContent("Fat", value: total.fat.grams)
                LabeledContent("Protein", value: total.protein.grams)
                if total.sodium > 0 { LabeledContent("Sodium", value: "\(total.sodium.kcal) mg") }
            }

            if case .edit(let entry) = mode {
                Section {
                    Button("Remove from Diary", role: .destructive) {
                        context.delete(entry)
                        dismiss()
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(isEditing ? "Edit Entry" : "Add Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isEditing {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            if case .add(let food, _) = mode {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        food.isFavorite.toggle()
                    } label: {
                        Image(systemName: food.isFavorite ? "star.fill" : "star")
                    }
                    .tint(.yellow)
                    .accessibilityLabel(food.isFavorite ? "Remove from favorites" : "Add to favorites")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(isEditing ? "Save" : "Add", action: save)
                    .bold()
                    .disabled(servings <= 0)
            }
        }
    }

    /// Switching servings ↔ grams converts the number already typed.
    private var amountModeBinding: Binding<AmountMode> {
        Binding(get: { amountMode }, set: { newMode in
            guard newMode != amountMode, let gramsPerServing else { return }
            let current = servings
            amountMode = newMode
            amountText = newMode == .grams
                ? (current * gramsPerServing).rounded().clean
                : current.clean
        })
    }

    private func save() {
        switch mode {
        case .add(let food, let date):
            context.insert(FoodEntry(food: food, servings: servings, meal: meal, date: date))
            food.markUsed()
            onComplete()
        case .edit(let entry):
            entry.servings = servings
            entry.meal = meal
            entry.date = entryDate.startOfDay
            dismiss()
        }
    }
}

struct MacroDonut: View {
    let nutrients: Nutrients

    private struct Slice: Identifiable {
        let name: String
        let calories: Double
        let color: Color
        var id: String { name }
    }

    private var slices: [Slice] {
        [
            Slice(name: "Carbs", calories: nutrients.carbs * 4, color: Theme.carbs),
            Slice(name: "Fat", calories: nutrients.fat * 9, color: Theme.fat),
            Slice(name: "Protein", calories: nutrients.protein * 4, color: Theme.protein),
        ]
    }

    var body: some View {
        let total = slices.reduce(0) { $0 + $1.calories }
        ZStack {
            if total > 0 {
                Chart(slices) { slice in
                    SectorMark(angle: .value("Calories", slice.calories),
                               innerRadius: .ratio(0.72),
                               angularInset: 2)
                        .foregroundStyle(slice.color)
                        .cornerRadius(4)
                }
            } else {
                Circle().stroke(Color.secondary.opacity(0.2), lineWidth: 24).padding(12)
            }
            VStack(spacing: 0) {
                Text(nutrients.calories.kcal).font(.title.bold()).monospacedDigit()
                Text("cal").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nutrients.calories.kcal) calories: \(nutrients.carbs.grams) carbs, \(nutrients.fat.grams) fat, \(nutrients.protein.grams) protein")
    }
}
