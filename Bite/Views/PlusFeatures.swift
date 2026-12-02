import SwiftUI
import SwiftData
import Charts

// MARK: - Reports (Plus)

struct ReportsView: View {
    let profile: UserProfile

    enum Range: Int, CaseIterable, Identifiable {
        case month = 30, quarter = 90, year = 365
        var id: Int { rawValue }
        var title: String {
            switch self { case .month: "30 Days"; case .quarter: "90 Days"; case .year: "1 Year" }
        }
    }

    @State private var range: Range = .month

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("Range", selection: $range) {
                    ForEach(Range.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                ReportContent(profile: profile, days: range.rawValue)
                    .id(range)
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Reports")
    }
}

private struct ReportContent: View {
    let profile: UserProfile
    let days: Int
    private let start: Date

    @Query private var foods: [FoodEntry]
    @Query private var exercises: [ExerciseEntry]
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query private var activity: [ActivityDay]

    init(profile: UserProfile, days: Int) {
        self.profile = profile
        self.days = days
        let start = Date.now.startOfDay.adding(days: -(days - 1))
        self.start = start
        _foods = Query(filter: #Predicate<FoodEntry> { $0.date >= start })
        _exercises = Query(filter: #Predicate<ExerciseEntry> { $0.date >= start })
        _weights = Query(filter: #Predicate<WeightEntry> { $0.date >= start }, sort: \.date)
        _activity = Query(filter: #Predicate<ActivityDay> { $0.date >= start })
    }

    private struct DayStat: Identifiable {
        let date: Date
        let food: Nutrients
        let burned: Double
        let goal: Int
        var id: Date { date }
        var net: Double { food.calories - burned }
        var underGoal: Bool { food.calories <= Double(goal) + burned }
    }

    private var dayStats: [DayStat] {
        let foodByDay = Dictionary(grouping: foods, by: \.date.startOfDay)
        let burnedByDay = Dictionary(grouping: exercises, by: \.date.startOfDay)
        let activeByDay = Dictionary(activity.map { ($0.date.startOfDay, $0.activeCalories) }, uniquingKeysWith: max)
        return foodByDay.keys.sorted().map { day in
            DayStat(date: day,
                    food: (foodByDay[day] ?? []).reduce(.zero) { $0 + $1.nutrients },
                    burned: ActivityDay.burned(
                        logged: (burnedByDay[day] ?? []).reduce(0) { $0 + $1.caloriesBurned },
                        active: activeByDay[day] ?? 0),
                    goal: profile.calorieGoal(on: day))
        }
    }

    var body: some View {
        let stats = dayStats
        if stats.isEmpty {
            ContentUnavailableView("Not enough data yet", systemImage: "chart.bar.xaxis",
                                   description: Text("Log a few days of meals to see your reports."))
                .padding(.top, 60)
        } else {
            summary(stats)
            caloriesChart(stats)
            macros(stats)
            topFoods
            weightChange
        }
    }

    // MARK: Cards

    private func summary(_ stats: [DayStat]) -> some View {
        let avg = stats.reduce(0) { $0 + $1.food.calories } / Double(stats.count)
        let onTarget = stats.filter(\.underGoal).count
        return VStack(alignment: .leading, spacing: 12) {
            Text("Summary").font(.title3.bold())
            Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 12) {
                GridRow {
                    stat("Days logged", "\(stats.count) of \(days)")
                    stat("Avg calories", avg.kcal)
                }
                GridRow {
                    stat("At or under goal", "\(Int((Double(onTarget) / Double(stats.count) * 100).rounded()))%")
                    let streak = bestStreak(stats.map(\.date))
                    stat("Best streak", "\(streak) \(streak == 1 ? "day" : "days")")
                }
            }
        }
        .card()
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title3.bold()).monospacedDigit()
        }
    }

    private func caloriesChart(_ stats: [DayStat]) -> some View {
        let weekly = days > 30
        return VStack(alignment: .leading, spacing: 12) {
            Text(weekly ? "Calories · weekly average" : "Calories · daily").font(.title3.bold())
            Chart {
                if weekly {
                    ForEach(weeklyAverages(stats), id: \.0) { week, avg in
                        BarMark(x: .value("Week", week, unit: .weekOfYear), y: .value("Calories", avg))
                            .foregroundStyle(Color.accentColor.gradient)
                    }
                } else {
                    ForEach(stats) { day in
                        BarMark(x: .value("Day", day.date, unit: .day), y: .value("Calories", day.food.calories))
                            .foregroundStyle(day.underGoal ? Color.accentColor.gradient : Color.red.gradient)
                    }
                }
                RuleMark(y: .value("Goal", profile.baseCalorieGoal))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
            }
            // Always show the whole range, even with only a day or two logged.
            .chartXScale(domain: start...Date.now.startOfDay.adding(days: 1))
            .frame(height: 200)
            if !weekly {
                Text("Red bars are days over your goal (after exercise).")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func weeklyAverages(_ stats: [DayStat]) -> [(Date, Double)] {
        let cal = Calendar.current
        let groups = Dictionary(grouping: stats) { cal.dateInterval(of: .weekOfYear, for: $0.date)?.start ?? $0.date }
        return groups.keys.sorted().map { week in
            let days = groups[week] ?? []
            return (week, days.reduce(0) { $0 + $1.food.calories } / Double(max(days.count, 1)))
        }
    }

    private func macros(_ stats: [DayStat]) -> some View {
        let total = stats.reduce(Nutrients.zero) { $0 + $1.food }
        let c = total.carbs * 4, f = total.fat * 9, p = total.protein * 4
        let sum = max(c + f + p, 1)
        let n = Double(stats.count)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Average Day").font(.title3.bold())
            row("Carbs", total.carbs / n, c / sum, profile.carbsPercent, Theme.carbs)
            row("Fat", total.fat / n, f / sum, profile.fatPercent, Theme.fat)
            row("Protein", total.protein / n, p / sum, profile.proteinPercent, Theme.protein)
            if total.fiber > 0 {
                Divider()
                HStack {
                    Text("Fiber \((total.fiber / n).grams)")
                    Spacer()
                    Text("Sugar \((total.sugar / n).grams)")
                    Spacer()
                    Text("Sodium \((total.sodium / n).kcal) mg")
                }
                .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    private func row(_ name: String, _ grams: Double, _ share: Double, _ goal: Int, _ color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 10, height: 10)
            Text(name)
            Spacer()
            Text("\(grams.grams) · \(Int((share * 100).rounded()))%")
                .monospacedDigit()
            Text("goal \(goal)%").font(.caption).foregroundStyle(.secondary).frame(width: 64, alignment: .trailing)
        }
    }

    private var topFoods: some View {
        let byName = Dictionary(grouping: foods, by: \.name)
        let ranked = byName.map { (name: $0.key, calories: $0.value.reduce(0) { $0 + $1.nutrients.calories }, count: $0.value.count) }
            .sorted { $0.calories > $1.calories }
            .prefix(8)
        let totalCalories = max(foods.reduce(0) { $0 + $1.nutrients.calories }, 1)
        return VStack(alignment: .leading, spacing: 10) {
            Text("Top Calorie Sources").font(.title3.bold())
            ForEach(Array(ranked.enumerated()), id: \.offset) { index, item in
                HStack {
                    Text("\(index + 1).").foregroundStyle(.secondary).monospacedDigit().frame(width: 24, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.name).lineLimit(1)
                        Text("logged \(item.count)×").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text("\(Int((item.calories / totalCalories * 100).rounded()))%")
                        .font(.subheadline.bold()).monospacedDigit()
                }
            }
        }
        .card()
    }

    @ViewBuilder
    private var weightChange: some View {
        if let first = weights.first, let last = weights.last, weights.count > 1 {
            let change = last.pounds - first.pounds
            let unit = profile.weightUnit
            VStack(alignment: .leading, spacing: 6) {
                Text("Weight").font(.title3.bold())
                Text("\(change < 0 ? "Down" : "Up") \(unit.format(abs(change))) over this period")
                    .font(.headline)
                    .foregroundStyle(change <= 0 ? Color.accentColor : .orange)
                Text("\(unit.format(first.pounds)) → \(unit.format(last.pounds)) across \(weights.count) weigh-ins")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            .card()
        }
    }

    private func bestStreak(_ days: [Date]) -> Int {
        let sorted = Set(days).sorted()
        var best = 0, current = 0
        var previous: Date?
        for day in sorted {
            current = (previous.map { $0.adding(days: 1) == day } ?? false) ? current + 1 : 1
            best = max(best, current)
            previous = day
        }
        return best
    }
}

// MARK: - Weekday goals (Plus)

struct WeekdayGoalsView: View {
    @Bindable var profile: UserProfile

    private var symbols: [String] { Calendar.current.weekdaySymbols }

    var body: some View {
        Form {
            Section {
                Toggle("Different goal by weekday", isOn: $profile.weekdayGoalsEnabled)
            } footer: {
                Text("Eat more on training days and less on rest days. Your base goal is \(profile.baseCalorieGoal.formatted()) cal.")
            }
            if profile.weekdayGoalsEnabled {
                Section {
                    ForEach(0..<7, id: \.self) { index in
                        Stepper(value: adjustment(index), in: -1000...1500, step: 50) {
                            HStack {
                                Text(symbols[index])
                                Spacer()
                                VStack(alignment: .trailing, spacing: 0) {
                                    Text(max(1000, profile.baseCalorieGoal + profile.weekdayAdjustments[index]).formatted())
                                        .monospacedDigit().bold()
                                    let adj = profile.weekdayAdjustments[index]
                                    if adj != 0 {
                                        Text("\(adj > 0 ? "+" : "")\(adj)")
                                            .font(.caption).foregroundStyle(adj > 0 ? .orange : Color.accentColor)
                                    }
                                }
                            }
                        }
                    }
                } footer: {
                    let weekly = (0..<7).reduce(0) { $0 + profile.weekdayAdjustments[$1] }
                    Text(weekly == 0
                         ? "Your weekly total matches your base goal."
                         : "That's \(abs(weekly).formatted()) cal \(weekly > 0 ? "more" : "less") per week than your base goal.")
                }
                Section {
                    Button("Reset All Days", role: .destructive) {
                        profile.weekdayAdjustments = Array(repeating: 0, count: 7)
                    }
                }
            }
        }
        .navigationTitle("Weekday Goals")
    }

    private func adjustment(_ index: Int) -> Binding<Int> {
        Binding(get: { profile.weekdayAdjustments[index] },
                set: { value in
                    var all = profile.weekdayAdjustments
                    all[index] = value
                    profile.weekdayAdjustments = all
                })
    }
}
