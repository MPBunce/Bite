import SwiftUI
import SwiftData
import Charts

struct ProgressScreen: View {
    let profile: UserProfile

    @Environment(\.modelContext) private var context
    @Query(sort: \WeightEntry.date) private var weights: [WeightEntry]
    @Query private var weekFoods: [FoodEntry]
    @State private var showingLogWeight = false

    private let weekStart: Date

    init(profile: UserProfile) {
        self.profile = profile
        let start = Date.now.startOfDay.adding(days: -6)
        weekStart = start
        _weekFoods = Query(filter: #Predicate<FoodEntry> { $0.date >= start })
    }

    private struct DayTotal: Identifiable {
        let date: Date
        let nutrients: Nutrients
        var id: Date { date }
    }

    private var week: [DayTotal] {
        let byDay = Dictionary(grouping: weekFoods, by: \.date.startOfDay)
        return (0..<7).map { offset in
            let day = weekStart.adding(days: offset)
            let total = (byDay[day] ?? []).reduce(Nutrients.zero) { $0 + $1.nutrients }
            return DayTotal(date: day, nutrients: total)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    weightSummary
                    weightChart
                    caloriesChart
                    macroSplit
                    weighIns
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Progress")
            .toolbar {
                Button("Log Weight", systemImage: "plus.circle.fill") { showingLogWeight = true }
            }
            .sheet(isPresented: $showingLogWeight) { LogWeightView(profile: profile) }
        }
    }

    // MARK: Weight

    private var weightSummary: some View {
        let total = profile.startWeight - profile.goalWeight
        let done = profile.startWeight - profile.currentWeight
        let fraction = total != 0 ? done / total : 1
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                summaryStat("Start", profile.startWeight)
                Spacer()
                summaryStat("Current", profile.currentWeight)
                Spacer()
                summaryStat("Goal", profile.goalWeight)
            }
            ProgressView(value: min(max(fraction, 0), 1))
                .tint(.accentColor)
            Text(changeText(done))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .card()
    }

    private func changeText(_ done: Double) -> String {
        if abs(done) < 0.1 { return "No change yet — every entry counts." }
        return "\(done > 0 ? "Lost" : "Gained") \(profile.weightUnit.format(abs(done))) since you started"
    }

    private func summaryStat(_ label: String, _ value: Double) -> some View {
        VStack(alignment: .leading) {
            Text(label).font(.caption).foregroundStyle(.secondary)
            Text(profile.weightUnit.format(value)).font(.headline).monospacedDigit()
        }
    }

    private var weightChart: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Weight").font(.title3.bold())
            if weights.isEmpty {
                ContentUnavailableView("No weigh-ins yet", systemImage: "scalemass",
                                       description: Text("Log your weight to see your trend."))
                    .frame(height: 200)
            } else {
                let unit = profile.weightUnit
                let values = (weights.map(\.pounds) + [profile.goalWeight]).map(unit.fromPounds)
                let pad = unit == .kg ? 1.5 : 3
                let lo = (values.min() ?? 0) - pad
                let hi = (values.max() ?? 0) + pad
                let trend = WeightTrend.smoothed(weights.map(\.pounds))
                Chart {
                    // Raw weigh-ins: light dots and a thin line.
                    ForEach(weights) { entry in
                        LineMark(x: .value("Date", entry.date), y: .value("Weight", unit.fromPounds(entry.pounds)),
                                 series: .value("Series", "Weigh-ins"))
                            .foregroundStyle(Color.secondary.opacity(0.35))
                            .lineStyle(StrokeStyle(lineWidth: 1))
                        PointMark(x: .value("Date", entry.date), y: .value("Weight", unit.fromPounds(entry.pounds)))
                            .foregroundStyle(Color.secondary.opacity(0.6))
                            .symbolSize(22)
                    }
                    // Smoothed trend: the real direction, without day-to-day water swings.
                    ForEach(Array(zip(weights, trend)), id: \.0.id) { entry, value in
                        LineMark(x: .value("Date", entry.date), y: .value("Weight", unit.fromPounds(value)),
                                 series: .value("Series", "Trend"))
                            .foregroundStyle(Color.accentColor)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                    }
                    RuleMark(y: .value("Goal", unit.fromPounds(profile.goalWeight)))
                        .foregroundStyle(.green)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [5]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Goal").font(.caption2).foregroundStyle(.green)
                        }
                }
                .chartYScale(domain: lo...hi)
                .frame(height: 220)
                if let last = trend.last, weights.count >= 3 {
                    let weekAgo = WeightTrend.value(daysAgo: 7, weights: weights, trend: trend)
                    HStack(spacing: 6) {
                        Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                        Text("Trend \(unit.format(last))").font(.subheadline.weight(.semibold))
                        if let weekAgo {
                            let change = last - weekAgo
                            Text("· \(change <= 0 ? "down" : "up") \(unit.format(abs(change))) this week")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .card()
    }

    // MARK: Calories

    private var caloriesChart: some View {
        let goal = Double(profile.calorieGoal)
        let logged = week.filter { $0.nutrients.calories > 0 }
        let average = logged.isEmpty ? 0 : logged.reduce(0) { $0 + $1.nutrients.calories } / Double(logged.count)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Calories").font(.title3.bold())
                Spacer()
                Text("Avg \(average.kcal) / day").font(.subheadline).foregroundStyle(.secondary)
            }
            Chart {
                ForEach(week) { day in
                    BarMark(x: .value("Day", day.date, unit: .day),
                            y: .value("Calories", day.nutrients.calories))
                        .foregroundStyle(day.nutrients.calories > goal ? Color.red.gradient : Color.accentColor.gradient)
                        .cornerRadius(5)
                }
                RuleMark(y: .value("Goal", goal))
                    .foregroundStyle(.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4]))
                    .annotation(position: .top, alignment: .trailing) {
                        Text("Goal \(goal.kcal)").font(.caption2).foregroundStyle(.secondary)
                    }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                }
            }
            .frame(height: 200)
        }
        .card()
    }

    private var macroSplit: some View {
        let total = week.reduce(Nutrients.zero) { $0 + $1.nutrients }
        let c = total.carbs * 4, f = total.fat * 9, p = total.protein * 4
        let sum = max(c + f + p, 1)
        return VStack(alignment: .leading, spacing: 12) {
            Text("Macro Split · 7 days").font(.title3.bold())
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Theme.carbs.frame(width: geo.size.width * c / sum)
                    Theme.fat.frame(width: geo.size.width * f / sum)
                    Theme.protein.frame(width: geo.size.width * p / sum)
                }
                .clipShape(Capsule())
                .background(Capsule().fill(Color.secondary.opacity(0.15)))
            }
            .frame(height: 14)
            HStack {
                pct("Carbs", c / sum, goal: profile.carbsPercent, Theme.carbs)
                Spacer()
                pct("Fat", f / sum, goal: profile.fatPercent, Theme.fat)
                Spacer()
                pct("Protein", p / sum, goal: profile.proteinPercent, Theme.protein)
            }
        }
        .card()
    }

    private func pct(_ name: String, _ value: Double, goal: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(name, systemImage: "circle.fill").labelStyle(.titleAndIcon)
                .font(.caption).foregroundStyle(color)
            Text("\(Int((value * 100).rounded()))%").font(.headline).monospacedDigit()
            Text("goal \(goal)%").font(.caption2).foregroundStyle(.secondary)
        }
    }

    // MARK: History

    @ViewBuilder
    private var weighIns: some View {
        if !weights.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Weigh-ins").font(.title3.bold())
                ForEach(weights.reversed().prefix(10)) { entry in
                    HStack {
                        Text(entry.date.formatted(date: .abbreviated, time: .omitted))
                        Spacer()
                        Text(profile.weightUnit.format(entry.pounds)).monospacedDigit().bold()
                    }
                    .padding(.vertical, 4)
                    .contextMenu {
                        Button("Delete", systemImage: "trash", role: .destructive) {
                            context.delete(entry)
                            syncCurrentWeight(profile: profile, context: context)
                        }
                    }
                    Divider()
                }
            }
            .card()
        }
    }
}

struct LogWeightView: View {
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var weightText: String
    @State private var date = Date.now

    init(profile: UserProfile) {
        self.profile = profile
        _weightText = State(initialValue: profile.weightUnit.number(profile.currentWeight))
    }

    var body: some View {
        NavigationStack {
            Form {
                NumberField(title: "Weight", text: $weightText, unit: profile.weightUnit.symbol)
                DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
            }
            .navigationTitle("Log Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        context.insert(WeightEntry(date: date, pounds: profile.weightUnit.toPounds(weightText.doubleValue ?? 0)))
                        syncCurrentWeight(profile: profile, context: context)
                        dismiss()
                    }
                    .bold()
                    .disabled((weightText.doubleValue ?? 0) <= 0)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

/// Current weight always mirrors the most recent weigh-in.
@MainActor
func syncCurrentWeight(profile: UserProfile, context: ModelContext) {
    var descriptor = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])
    descriptor.fetchLimit = 1
    if let latest = try? context.fetch(descriptor).first {
        profile.currentWeight = latest.pounds
    }
}

/// Exponentially smoothed weight trend (the "moving average" many trackers show).
/// Each new weigh-in moves the trend 25% of the way toward it, so single-day
/// water swings barely register but real change shows up within a week or two.
enum WeightTrend {
    static func smoothed(_ values: [Double], alpha: Double = 0.25) -> [Double] {
        var result: [Double] = []
        for value in values {
            result.append(result.last.map { $0 + alpha * (value - $0) } ?? value)
        }
        return result
    }

    /// Trend value at the last weigh-in on or before `daysAgo` days ago.
    static func value(daysAgo: Int, weights: [WeightEntry], trend: [Double]) -> Double? {
        let cutoff = Date.now.adding(days: -daysAgo)
        guard let index = weights.lastIndex(where: { $0.date <= cutoff }) else { return nil }
        return trend[index]
    }
}
