import SwiftUI
import SwiftData

// MARK: - Theme

enum Theme {
    static let carbs = Color.cyan
    static let fat = Color.purple
    static let protein = Color.orange
    static let exercise = Color.pink
    static let water = Color.blue
}

extension View {
    func card() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

// MARK: - Formatting

extension Double {
    /// "1", "1.5", "0.25" — no trailing zeros.
    var clean: String { formatted(.number.precision(.fractionLength(0...2))) }
    var kcal: String { Int(rounded()).formatted() }
    var grams: String { "\(Int(rounded()))g" }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var doubleValue: Double? { Double(trimmed.replacingOccurrences(of: ",", with: ".")) }
}

extension Date {
    var startOfDay: Date { Calendar.current.startOfDay(for: self) }
    func adding(days: Int) -> Date { Calendar.current.date(byAdding: .day, value: days, to: self)! }

    var relativeDayLabel: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return "Today" }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        if cal.isDateInTomorrow(self) { return "Tomorrow" }
        return formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }
}

// MARK: - Day data

struct DaySummary {
    let foods: [FoodEntry]
    let exercises: [ExerciseEntry]
    let water: [WaterEntry]

    var food: Nutrients { foods.reduce(.zero) { $0 + $1.nutrients } }
    var exerciseCalories: Double { exercises.reduce(0) { $0 + $1.caloriesBurned } }
    var exerciseMinutes: Int { exercises.reduce(0) { $0 + $1.minutes } }
    var waterCups: Double { water.reduce(0) { $0 + $1.cups } }

    func entries(for meal: Meal) -> [FoodEntry] { foods.filter { $0.meal == meal } }
    func calories(for meal: Meal) -> Double { entries(for: meal).reduce(0) { $0 + $1.nutrients.calories } }
    func remaining(goal: Int) -> Double { Double(goal) - food.calories + exerciseCalories }
}

/// Fetches everything logged on one day and hands it to `content`.
struct DayQuery<Content: View>: View {
    @Query private var foods: [FoodEntry]
    @Query private var exercises: [ExerciseEntry]
    @Query private var water: [WaterEntry]
    private let content: (DaySummary) -> Content

    init(date: Date, @ViewBuilder content: @escaping (DaySummary) -> Content) {
        let start = date.startOfDay
        let end = start.adding(days: 1)
        _foods = Query(filter: #Predicate<FoodEntry> { $0.date >= start && $0.date < end },
                       sort: \.createdAt)
        _exercises = Query(filter: #Predicate<ExerciseEntry> { $0.date >= start && $0.date < end },
                           sort: \.createdAt)
        _water = Query(filter: #Predicate<WaterEntry> { $0.date >= start && $0.date < end },
                       sort: \.createdAt)
        self.content = content
    }

    var body: some View {
        content(DaySummary(foods: foods, exercises: exercises, water: water))
    }
}

// MARK: - Reusable controls

struct RingView: View {
    var progress: Double
    var color: Color
    var lineWidth: CGFloat = 12

    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.15), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .animation(.spring(duration: 0.6), value: progress)
    }
}

/// A text field for numbers that updates live as you type (unlike `TextField(value:)`).
struct NumberField: View {
    let title: String
    @Binding var text: String
    var unit: String? = nil
    var placeholder = "0"

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField(placeholder, text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
            if let unit {
                Text(unit).foregroundStyle(.secondary)
            }
        }
    }
}

struct MacroLegendRow: View {
    let nutrients: Nutrients

    var body: some View {
        HStack {
            macro("Carbs", nutrients.carbs, Theme.carbs)
            Spacer()
            macro("Fat", nutrients.fat, Theme.fat)
            Spacer()
            macro("Protein", nutrients.protein, Theme.protein)
        }
    }

    private func macro(_ title: String, _ grams: Double, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(title).foregroundStyle(.secondary)
            Text(grams.grams).bold().monospacedDigit()
        }
        .font(.footnote)
    }
}
