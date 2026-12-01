import Foundation

/// Weights are always *stored* in pounds; this only changes display and input.
enum WeightUnit: String, CaseIterable, Identifiable {
    case lb, kg

    static let kgPerLb = 0.45359237

    var id: String { rawValue }
    var symbol: String { rawValue }
    var title: String { self == .lb ? "lb · ft/in" : "kg · cm" }

    func fromPounds(_ pounds: Double) -> Double { self == .lb ? pounds : pounds * Self.kgPerLb }
    func toPounds(_ value: Double) -> Double { self == .lb ? value : value / Self.kgPerLb }

    /// Bare number in this unit, e.g. "81.6" — suitable for a text field.
    func number(_ pounds: Double) -> String {
        fromPounds(pounds).formatted(.number.precision(.fractionLength(0...1)).grouping(.never))
    }

    /// "81.6 kg"
    func format(_ pounds: Double) -> String { "\(number(pounds)) \(symbol)" }
}

/// Water is always *stored* in US cups (8 fl oz); this only changes display and input.
enum WaterUnit: String, CaseIterable, Identifiable {
    case cups, flOz, ml

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cups: "Cups"
        case .flOz: "fl oz"
        case .ml: "ml"
        }
    }

    var perCup: Double {
        switch self {
        case .cups: 1
        case .flOz: 8
        case .ml: 236.588
        }
    }

    /// How much one tap of the + button adds, in this unit.
    var glass: Double {
        switch self {
        case .cups: 1
        case .flOz: 8
        case .ml: 250
        }
    }

    var glassInCups: Double { glass / perCup }

    func fromCups(_ cups: Double) -> Double { cups * perCup }
    func toCups(_ value: Double) -> Double { value / perCup }

    func number(_ cups: Double) -> String {
        let value = fromCups(cups)
        switch self {
        case .cups: return value.formatted(.number.precision(.fractionLength(0...1)))
        case .flOz: return Int(value.rounded()).formatted()
        case .ml: return Int((value / 10).rounded() * 10).formatted()
        }
    }

    func symbol(for cups: Double) -> String {
        switch self {
        case .cups: abs(fromCups(cups) - 1) < 0.05 ? "cup" : "cups"
        case .flOz: "fl oz"
        case .ml: "ml"
        }
    }

    /// "64 fl oz", "1 cup", "1,890 ml"
    func format(_ cups: Double) -> String { "\(number(cups)) \(symbol(for: cups))" }
}

/// In-app light/dark override. Stored with @AppStorage("appearance").
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }
    var title: String { rawValue.capitalized }

    var icon: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
}

extension Locale {
    var prefersMetric: Bool { measurementSystem == .metric }
}
