import SwiftUI
import SwiftData

struct DiaryView: View {
    let profile: UserProfile
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @State private var addFoodMeal: Meal?
    @State private var editingEntry: FoodEntry?
    @State private var showingAddExercise = false
    @State private var savingMeal: SaveMealRequest?
    @State private var copyMessage: String?

    private struct SaveMealRequest: Identifiable {
        let meal: Meal
        let entries: [FoodEntry]
        var id: String { meal.rawValue }
    }

    var body: some View {
        @Bindable var appState = appState
        NavigationStack {
            DayQuery(date: appState.selectedDate) { day in
                List {
                    // Day at a glance: calories, nutrients and water first, then the meals.
                    Section {
                        RemainingEquation(goal: profile.calorieGoal(on: appState.selectedDate),
                                          food: day.food.calories,
                                          exercise: day.exerciseCalories)
                        NutrientBars(nutrients: day.food, profile: profile)
                        MicroBars(nutrients: day.food, profile: profile)
                    }

                    Section {
                        WaterTracker(date: appState.selectedDate, entries: day.water,
                                     goal: profile.waterGoal, unit: profile.waterUnit)
                    }

                    ForEach(Meal.allCases) { meal in
                        mealSection(meal, day: day)
                    }

                    Section {
                        ForEach(day.exercises) { exercise in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(exercise.name)
                                    Text("\(exercise.minutes) min").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(exercise.caloriesBurned.kcal).monospacedDigit()
                            }
                        }
                        .onDelete { offsets in
                            offsets.map { day.exercises[$0] }.forEach(context.delete)
                        }
                        if let steps = day.steps {
                            HStack {
                                VStack(alignment: .leading) {
                                    Label("Apple Health Activity", systemImage: "figure.walk")
                                    Text("\(Int(steps).formatted()) steps · \(day.activeCalories.kcal) active cal")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(day.activityAdjustment > 0 ? "+\(day.activityAdjustment.kcal)" : "included")
                                    .monospacedDigit()
                                    .foregroundStyle(day.activityAdjustment > 0 ? .primary : .secondary)
                            }
                        }
                        Button("Add Exercise", systemImage: "plus") { showingAddExercise = true }
                    } header: {
                        sectionHeader("Exercise", icon: "flame.fill", calories: day.exerciseCalories)
                    }

                }
                .contentMargins(.top, 8, for: .scrollContent)
            }
            .navigationTitle("Diary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    DateNavigator(date: $appState.selectedDate)
                }
                if !Calendar.current.isDateInToday(appState.selectedDate) {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Today") { appState.selectedDate = .now }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Copy All from Previous Day", systemImage: "doc.on.doc") {
                            let source = DiaryActions.entries(on: appState.selectedDate.adding(days: -1), context: context)
                            let n = DiaryActions.copy(source, to: appState.selectedDate, context: context)
                            copyMessage = n == 0 ? "Nothing was logged the previous day." : "Copied \(n) foods."
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("Diary options")
                }
            }
            .sheet(item: $savingMeal) { request in
                SaveMealSheet(entries: request.entries, name: "My \(request.meal.title)")
            }
            .alert(copyMessage ?? "", isPresented: Binding(
                get: { copyMessage != nil }, set: { if !$0 { copyMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            }
            .sensoryFeedback(.success, trigger: copyMessage)
            .sheet(item: $addFoodMeal) { meal in
                AddFoodView(date: appState.selectedDate, meal: meal)
            }
            .sheet(item: $editingEntry) { entry in
                NavigationStack {
                    FoodDetailView(mode: .edit(entry))
                }
            }
            .sheet(isPresented: $showingAddExercise) {
                AddExerciseView(date: appState.selectedDate, weightLbs: profile.currentWeight)
            }
        }
    }

    private func mealSection(_ meal: Meal, day: DaySummary) -> some View {
        let entries = day.entries(for: meal)
        return Section {
            ForEach(entries) { entry in
                Button { editingEntry = entry } label: {
                    FoodEntryRow(entry: entry)
                }
                .tint(.primary)
            }
            .onDelete { offsets in
                offsets.map { entries[$0] }.forEach(context.delete)
            }
            Button("Add Food", systemImage: "plus") { addFoodMeal = meal }
        } header: {
            HStack {
                sectionHeader(meal.title, icon: meal.icon, calories: day.calories(for: meal),
                              target: profile.mealTargetsEnabled
                                  ? profile.mealTarget(meal, on: appState.selectedDate) : nil)
                mealMenu(meal, entries: entries)
            }
        }
    }

    private func mealMenu(_ meal: Meal, entries: [FoodEntry]) -> some View {
        let isToday = Calendar.current.isDateInToday(appState.selectedDate)
        return Menu {
            Button("Copy from Previous Day", systemImage: "arrow.uturn.backward") {
                let source = DiaryActions.entries(on: appState.selectedDate.adding(days: -1), meal: meal, context: context)
                let n = DiaryActions.copy(source, to: appState.selectedDate, context: context)
                copyMessage = n == 0 ? "No \(meal.title.lowercased()) logged the previous day." : "Copied \(n) foods to \(meal.title)."
            }
            if !entries.isEmpty {
                if !isToday {
                    Button("Copy to Today", systemImage: "calendar") {
                        let n = DiaryActions.copy(entries, to: .now, context: context)
                        copyMessage = "Copied \(n) foods to today's \(meal.title)."
                    }
                }
                Button("Save as Meal…", systemImage: "takeoutbag.and.cup.and.straw") {
                    savingMeal = SaveMealRequest(meal: meal, entries: entries)
                }
            }
        } label: {
            Image(systemName: "ellipsis")
                .frame(width: 28, height: 22)
                .contentShape(Rectangle())
        }
        .textCase(nil)
        .accessibilityLabel("\(meal.title) options")
    }

    private func sectionHeader(_ title: String, icon: String, calories: Double, target: Int? = nil) -> some View {
        HStack {
            Label(title, systemImage: icon)
            Spacer()
            if let target {
                (Text(calories.kcal).foregroundColor(calories > Double(target) * 1.05 ? .red : .primary)
                 + Text(" / \(target.formatted())").foregroundColor(.secondary))
                    .monospacedDigit()
            } else {
                Text(calories.kcal).monospacedDigit()
            }
        }
        .font(.subheadline.weight(.semibold))
    }
}

struct FoodEntryRow: View {
    let entry: FoodEntry

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(entry.nutrients.calories.kcal).monospacedDigit()
        }
        .contentShape(Rectangle())
    }

    private var subtitle: String {
        var parts: [String] = []
        if !entry.brand.isEmpty { parts.append(entry.brand) }
        let servings = entry.servings == 1 ? "" : "\(entry.servings.clean) × "
        parts.append(servings + entry.servingDescription)
        return parts.joined(separator: ", ")
    }
}

/// The classic "Goal − Food + Exercise = Remaining" strip.
struct RemainingEquation: View {
    let goal: Int
    let food: Double
    let exercise: Double

    var body: some View {
        let remaining = Double(goal) - food + exercise
        VStack(alignment: .leading, spacing: 6) {
            Text("Calories Remaining").font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .top) {
                term(Double(goal).kcal, "Goal")
                op("−")
                term(food.kcal, "Food")
                op("+")
                term(exercise.kcal, "Exercise")
                op("=")
                term(remaining.kcal, "Remaining", color: remaining < 0 ? .red : .accentColor)
            }
        }
    }

    private func term(_ value: String, _ label: String, color: Color = .primary) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline).monospacedDigit().foregroundStyle(color)
            Text(label).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func op(_ symbol: String) -> some View {
        Text(symbol).font(.headline).foregroundStyle(.secondary)
    }
}

struct DateNavigator: View {
    @Binding var date: Date
    @State private var showingPicker = false

    var body: some View {
        HStack(spacing: 4) {
            Button { date = date.adding(days: -1) } label: { Image(systemName: "chevron.left") }
            Button { showingPicker = true } label: {
                Text(date.relativeDayLabel).font(.headline).frame(minWidth: 120)
            }
            .tint(.primary)
            Button { date = date.adding(days: 1) } label: { Image(systemName: "chevron.right") }
        }
        .popover(isPresented: $showingPicker) {
            DatePicker("Date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding()
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.popover)
                .onChange(of: date) { showingPicker = false }
        }
    }
}

/// Carbs, fat and protein against today's goals.
struct NutrientBars: View {
    let nutrients: Nutrients
    let profile: UserProfile

    var body: some View {
        HStack(spacing: 14) {
            bar("Carbs", nutrients.carbs, profile.carbsGoal, Theme.carbs)
            bar("Fat", nutrients.fat, profile.fatGoal, Theme.fat)
            bar("Protein", nutrients.protein, profile.proteinGoal, Theme.protein)
        }
        .padding(.vertical, 4)
    }

    private func bar(_ name: String, _ value: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.caption.weight(.semibold)).foregroundStyle(color)
            Text("\(Int(value.rounded()))")
                .font(.headline).monospacedDigit()
            + Text(" / \(Int(goal.rounded()))g").font(.caption).foregroundColor(.secondary)
            ProgressView(value: min(goal > 0 ? value / goal : 0, 1))
                .tint(value > goal * 1.05 ? .red : color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(Int(value.rounded())) of \(Int(goal.rounded())) grams")
    }
}

/// Fiber (a minimum to reach) plus sugar and sodium (limits to stay under).
struct MicroBars: View {
    let nutrients: Nutrients
    let profile: UserProfile

    var body: some View {
        HStack(spacing: 14) {
            bar("Fiber", nutrients.fiber, profile.fiberGoal, unit: "g", isLimit: false)
            bar("Sugar", nutrients.sugar, profile.sugarGoal, unit: "g", isLimit: true)
            bar("Sodium", nutrients.sodium, profile.sodiumGoal, unit: "mg", isLimit: true)
        }
        .padding(.vertical, 2)
    }

    private func bar(_ name: String, _ value: Double, _ goal: Double, unit: String, isLimit: Bool) -> some View {
        let over = isLimit && value > goal
        let met = !isLimit && value >= goal
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 3) {
                Text(name).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                if met { Image(systemName: "checkmark.circle.fill").font(.caption2).foregroundStyle(.green) }
            }
            (Text("\(Int(value.rounded()))").font(.subheadline.weight(.semibold)).foregroundColor(over ? .red : .primary)
             + Text(" / \(Int(goal.rounded()))\(unit)").font(.caption2).foregroundColor(.secondary))
                .monospacedDigit()
            ProgressView(value: min(goal > 0 ? value / goal : 0, 1))
                .tint(over ? .red : met ? .green : .gray)
                .scaleEffect(x: 1, y: 0.6, anchor: .center)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name): \(Int(value.rounded())) of \(Int(goal.rounded())) \(unit == "g" ? "grams" : "milligrams")\(isLimit ? " limit" : " goal")")
    }
}
