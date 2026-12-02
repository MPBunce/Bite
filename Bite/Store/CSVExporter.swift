import Foundation
import SwiftData

enum ExportRange: String, CaseIterable, Identifiable {
    case last30 = "Last 30 Days"
    case last90 = "Last 90 Days"
    case lastYear = "Last Year"
    case all = "All Time"

    var id: String { rawValue }

    var startDate: Date {
        let today = Date.now.startOfDay
        switch self {
        case .last30: return today.adding(days: -29)
        case .last90: return today.adding(days: -89)
        case .lastYear: return today.adding(days: -364)
        case .all: return .distantPast
        }
    }
}

/// Writes the user's data as spreadsheet-friendly CSV files in a temp folder.
@MainActor
struct CSVExporter {
    let context: ModelContext
    let profile: UserProfile

    static let fileDescriptions: [(name: String, detail: String)] = [
        ("daily_summary.csv", "One row per day: calories, macros, exercise, water"),
        ("food_diary.csv", "Every food you logged, by meal"),
        ("exercise.csv", "Every workout and calories burned"),
        ("water.csv", "Daily water totals"),
        ("weight.csv", "Every weigh-in"),
    ]

    func export(_ range: ExportRange) throws -> [URL] {
        let start = range.startDate
        let foods = try context.fetch(FetchDescriptor<FoodEntry>(
            predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]))
        let exercises = try context.fetch(FetchDescriptor<ExerciseEntry>(
            predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date), SortDescriptor(\.createdAt)]))
        let water = try context.fetch(FetchDescriptor<WaterEntry>(
            predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date)]))
        let weights = try context.fetch(FetchDescriptor<WeightEntry>(
            predicate: #Predicate { $0.date >= start }, sortBy: [SortDescriptor(\.date)]))
        let activity = try context.fetch(FetchDescriptor<ActivityDay>(predicate: #Predicate { $0.date >= start }))
        let activeByDay = Dictionary(activity.map { ($0.date.startOfDay, $0.activeCalories) }, uniquingKeysWith: max)

        let weightUnit = profile.weightUnit
        let waterUnit = profile.waterUnit
        let waterColumn = "water_\(waterUnit == .flOz ? "fl_oz" : waterUnit.rawValue)"

        // Per-day water totals.
        var waterByDay: [Date: Double] = [:]
        for entry in water { waterByDay[entry.date.startOfDay, default: 0] += entry.cups }

        // daily_summary.csv
        let foodByDay = Dictionary(grouping: foods, by: \.date.startOfDay)
        let exerciseByDay = Dictionary(grouping: exercises, by: \.date.startOfDay)
        let days = Set(foodByDay.keys).union(exerciseByDay.keys).union(waterByDay.keys).union(activeByDay.keys).sorted()
        let summaryRows: [[String]] = days.map { day in
            let n = (foodByDay[day] ?? []).reduce(Nutrients.zero) { $0 + $1.nutrients }
            let burned = ActivityDay.burned(logged: (exerciseByDay[day] ?? []).reduce(0) { $0 + $1.caloriesBurned },
                                            active: activeByDay[day] ?? 0)
            return [Self.day(day), Self.num(n.calories, 0), Self.num(burned, 0),
                    Self.num(n.calories - burned, 0), Self.num(n.carbs), Self.num(n.fat), Self.num(n.protein),
                    Self.num(n.fiber), Self.num(n.sugar), Self.num(n.sodium, 0),
                    waterUnit.number(waterByDay[day] ?? 0).replacingOccurrences(of: ",", with: "")]
        }

        let files: [(String, String)] = [
            ("daily_summary.csv", Self.csv(
                ["date", "food_calories", "exercise_calories", "net_calories",
                 "carbs_g", "fat_g", "protein_g", "fiber_g", "sugar_g", "sodium_mg", waterColumn],
                summaryRows)),
            ("food_diary.csv", Self.csv(
                ["date", "meal", "food", "brand", "servings", "serving_size",
                 "calories", "carbs_g", "fat_g", "protein_g", "fiber_g", "sugar_g", "sodium_mg"],
                foods.map { e in
                    let n = e.nutrients
                    return [Self.day(e.date), e.meal.title, e.name, e.brand, Self.num(e.servings, 2),
                            e.servingDescription, Self.num(n.calories, 0),
                            Self.num(n.carbs), Self.num(n.fat), Self.num(n.protein),
                            Self.num(n.fiber), Self.num(n.sugar), Self.num(n.sodium, 0)]
                })),
            ("exercise.csv", Self.csv(
                ["date", "exercise", "minutes", "calories_burned"],
                exercises.map { [Self.day($0.date), $0.name, String($0.minutes), Self.num($0.caloriesBurned, 0)] })),
            ("water.csv", Self.csv(
                ["date", waterColumn],
                waterByDay.keys.sorted().map {
                    [Self.day($0), waterUnit.number(waterByDay[$0] ?? 0).replacingOccurrences(of: ",", with: "")]
                })),
            ("weight.csv", Self.csv(
                ["date", "weight_\(weightUnit.symbol)"],
                weights.map { [Self.day($0.date), Self.num(weightUnit.fromPounds($0.pounds))] })),
        ]

        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Bite Export \(stamp)", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        return try files.map { name, contents in
            let url = folder.appendingPathComponent(name)
            try contents.write(to: url, atomically: true, encoding: .utf8)
            return url
        }
    }

    // MARK: - CSV helpers

    static func csv(_ header: [String], _ rows: [[String]]) -> String {
        ([header] + rows).map { $0.map(escape).joined(separator: ",") }.joined(separator: "\n") + "\n"
    }

    /// RFC 4180 quoting, plus a guard against spreadsheet formula injection
    /// (food names come from a public database).
    static func escape(_ field: String) -> String {
        var value = field
        if let first = value.first, "=+-@".contains(first), Double(value) == nil {
            value = "'" + value
        }
        if value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    /// Locale-independent number (always "." decimals, no grouping).
    static func num(_ value: Double, _ digits: Int = 1) -> String {
        String(format: "%.\(digits)f", value)
    }

    private static let dayFormat = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
    static func day(_ date: Date) -> String { date.formatted(dayFormat) }
}
