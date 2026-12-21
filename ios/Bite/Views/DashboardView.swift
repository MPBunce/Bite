import SwiftUI
import SwiftData

struct DashboardView: View {
    let profile: UserProfile
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var context
    @State private var showingAddFood = false
    @State private var showingQuickAdd = false
    @State private var showingScanner = false
    @State private var showingAddExercise = false
    @State private var showingLogWeight = false

    var body: some View {
        NavigationStack {
            ScrollView {
                DayQuery(date: .now) { day in
                    VStack(spacing: 16) {
                        StreakBanner()
                        if profile.fasting != .off { FastingCard(profile: profile) }
                        CaloriesCard(goal: profile.calorieGoal,
                                     food: day.food.calories,
                                     exercise: day.exerciseCalories)
                        MacrosCard(consumed: day.food, profile: profile)
                        if profile.wholeFoodsOnly { WholeFoodsCard(foods: day.foods) }
                        HStack(alignment: .top, spacing: 16) {
                            ExerciseTile(minutes: day.exerciseMinutes, calories: day.exerciseCalories,
                                         steps: day.steps) {
                                showingAddExercise = true
                            }
                            WeightTile(profile: profile) { showingLogWeight = true }
                        }
                        WaterTracker(date: .now, entries: day.water, goal: profile.waterGoal, unit: profile.waterUnit)
                            .card()
                    }
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Today")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Button("Log Food", systemImage: "fork.knife") { showingAddFood = true }
                        Button("Scan Barcode", systemImage: "barcode.viewfinder") { showingScanner = true }
                        Button("Log Exercise", systemImage: "flame.fill") { showingAddExercise = true }
                        Button("Log Weight", systemImage: "scalemass.fill") { showingLogWeight = true }
                    } label: {
                        Image(systemName: "plus.circle.fill").font(.title2)
                    }
                }
            }
            .sheet(isPresented: $showingQuickAdd) {
                QuickAddView(date: .now, meal: .suggested())
            }
            .sheet(isPresented: $showingAddFood) {
                AddFoodView(date: .now, meal: .suggested())
            }
            .sheet(isPresented: $showingScanner) {
                AddFoodView(date: .now, meal: .suggested(), startScanning: true)
            }
            .sheet(isPresented: $showingAddExercise) {
                AddExerciseView(date: .now, weightLbs: profile.currentWeight)
            }
            .sheet(isPresented: $showingLogWeight) {
                LogWeightView(profile: profile)
            }
            // Widget buttons (bite://log-food, bite://scan, bite://add-water, bite://quick-add).
            .onChange(of: appState.pendingLink, initial: true) { _, link in
                guard let link else { return }
                appState.pendingLink = nil
                switch link {
                case .logFood: showingAddFood = true
                case .scan: showingScanner = true
                case .addWater: context.insert(WaterEntry(date: .now, cups: profile.waterUnit.glassInCups))
                case .diary: break
                case .quickAdd: showingQuickAdd = true
                }
            }
        }
    }
}

// MARK: - Cards

struct CaloriesCard: View {
    let goal: Int
    let food: Double
    let exercise: Double

    private var remaining: Double { Double(goal) - food + exercise }
    private var progress: Double {
        let budget = Double(goal) + exercise
        return budget > 0 ? food / budget : 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Calories").font(.title3.bold())
                Spacer()
                SourcesButton()
            }
            Text("Remaining = Goal − Food + Exercise")
                .font(.caption).foregroundStyle(.secondary)

            HStack(spacing: 28) {
                ZStack {
                    RingView(progress: progress, color: remaining < 0 ? .red : .accentColor, lineWidth: 14)
                    VStack(spacing: 0) {
                        Text(abs(remaining).kcal)
                            .font(.title.bold())
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text(remaining < 0 ? "Over" : "Remaining")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 140, height: 140)

                VStack(alignment: .leading, spacing: 16) {
                    stat("Base Goal", Double(goal), icon: "flag.fill", color: .gray)
                    stat("Food", food, icon: "fork.knife", color: .accentColor)
                    stat("Exercise", exercise, icon: "flame.fill", color: Theme.exercise)
                }
            }
            .padding(.top, 12)
        }
        .card()
    }

    private func stat(_ title: String, _ value: Double, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(color).frame(width: 20)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value.kcal).font(.headline).monospacedDigit()
            }
        }
    }
}

struct MacrosCard: View {
    let consumed: Nutrients
    let profile: UserProfile

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Macros").font(.title3.bold())
                Spacer()
                SourcesButton()
            }
            HStack {
                if profile.useNetCarbs {
                    ring("Net Carbs", consumed.netCarbs, profile.carbsGoal, Theme.carbs)
                } else {
                    ring("Carbs", consumed.carbs, profile.carbsGoal, Theme.carbs)
                }
                Spacer()
                ring("Fat", consumed.fat, profile.fatGoal, Theme.fat)
                Spacer()
                ring("Protein", consumed.protein, profile.proteinGoal, Theme.protein)
            }
            .padding(.horizontal, 8)
            Divider()
            MicroBars(nutrients: consumed, profile: profile)
        }
        .card()
    }

    private func ring(_ title: String, _ value: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(spacing: 6) {
            ZStack {
                RingView(progress: goal > 0 ? value / goal : 0, color: color, lineWidth: 8)
                VStack(spacing: 0) {
                    Text("\(Int(value.rounded()))").font(.headline).monospacedDigit()
                    Text("/\(Int(goal.rounded()))g").font(.caption2).foregroundStyle(.secondary)
                }
            }
            .frame(width: 78, height: 78)
            Text(title).font(.subheadline.weight(.semibold))
            Text("\(max(goal - value, 0).grams) left").font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ExerciseTile: View {
    let minutes: Int
    let calories: Double
    var steps: Double? = nil
    let onAdd: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Exercise", systemImage: "flame.fill")
                    .font(.headline).foregroundStyle(Theme.exercise)
                Spacer()
                Button(action: onAdd) { Image(systemName: "plus.circle.fill") }
            }
            Text(calories.kcal).font(.title2.bold()).monospacedDigit()
            + Text(" cal").font(.subheadline).foregroundColor(.secondary)
            Text(steps.map { "\(Int($0).formatted()) steps" } ?? "\(minutes) min")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .card()
    }
}

struct WeightTile: View {
    let profile: UserProfile
    let onLog: () -> Void

    var body: some View {
        let toGo = profile.currentWeight - profile.goalWeight
        let unit = profile.weightUnit
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Weight", systemImage: "scalemass.fill")
                    .font(.headline).foregroundStyle(.indigo)
                Spacer()
                Button(action: onLog) { Image(systemName: "plus.circle.fill") }
            }
            Text(unit.number(profile.currentWeight)).font(.title2.bold()).monospacedDigit()
            + Text(" \(unit.symbol)").font(.subheadline).foregroundColor(.secondary)
            Text(abs(toGo) < 0.1 ? "At goal 🎉" : "\(unit.format(abs(toGo))) to go")
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .card()
    }
}

struct WaterTracker: View {
    let date: Date
    let entries: [WaterEntry]
    /// Goal in US cups.
    let goal: Double
    let unit: WaterUnit
    @Environment(\.modelContext) private var context

    private var totalCups: Double { entries.reduce(0) { $0 + $1.cups } }

    /// Drops are shown per "glass" of the current unit (1 cup / 8 fl oz / 250 ml).
    private var goalGlasses: Int { max(1, min(12, Int((goal / unit.glassInCups).rounded()))) }
    private var filledGlasses: Int { Int((totalCups / unit.glassInCups).rounded()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Water", systemImage: "drop.fill")
                    .font(.headline).foregroundStyle(Theme.water)
                Spacer()
                Text("\(unit.number(totalCups)) / \(unit.format(goal))")
                    .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
            }
            HStack {
                HStack(spacing: 4) {
                    ForEach(0..<goalGlasses, id: \.self) { i in
                        Image(systemName: i < filledGlasses ? "drop.fill" : "drop")
                            .foregroundStyle(Theme.water)
                    }
                    if filledGlasses > goalGlasses {
                        Text("+\(filledGlasses - goalGlasses)").font(.caption.bold()).foregroundStyle(Theme.water)
                    }
                }
                Spacer()
                Button {
                    if let last = entries.last { context.delete(last) }
                } label: {
                    Image(systemName: "minus.circle.fill").font(.title2)
                }
                .disabled(entries.isEmpty)
                .accessibilityLabel("Remove last glass")
                Button {
                    context.insert(WaterEntry(date: date, cups: unit.glassInCups))
                } label: {
                    Image(systemName: "plus.circle.fill").font(.title2)
                }
                .accessibilityLabel("Add \(unit.number(unit.glassInCups)) \(unit.symbol(for: unit.glassInCups))")
            }
            .buttonStyle(.borderless)
            .tint(Theme.water)
        }
        .sensoryFeedback(.increase, trigger: entries.count)
    }
}

/// Consecutive days with at least one food logged.
struct StreakBanner: View {
    @Query(sort: \FoodEntry.date, order: .reverse) private var entries: [FoodEntry]

    private var streak: Int {
        let days = Set(entries.map(\.date.startOfDay))
        var day = Date.now.startOfDay
        if !days.contains(day) { day = day.adding(days: -1) }
        var count = 0
        while days.contains(day) {
            count += 1
            day = day.adding(days: -1)
        }
        return count
    }

    var body: some View {
        if streak > 0 {
            HStack {
                Image(systemName: "flame.fill").foregroundStyle(.orange)
                Text("\(streak)-day logging streak").font(.subheadline.weight(.semibold))
                Spacer()
                Text("Keep it going!").font(.caption).foregroundStyle(.secondary)
            }
            .card()
        }
    }
}
