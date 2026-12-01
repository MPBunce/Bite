import Foundation

// MARK: - Formatting (shared by the app, widgets and App Intents)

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

