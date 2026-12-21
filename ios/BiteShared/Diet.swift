import Foundation

// MARK: - Diet presets

/// Ready-made macro splits. Picking one fills in the carb / protein / fat percentages, which
/// can still be adjusted afterwards; the plan shown is whichever preset the numbers match.
enum DietPlan: String, CaseIterable, Identifiable {
    case balanced, highProtein, lowCarb, keto, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .balanced: "Balanced"
        case .highProtein: "High Protein"
        case .lowCarb: "Low Carb"
        case .keto: "Keto"
        case .custom: "Custom"
        }
    }

    /// Carbs, protein, fat as % of calories. Nil for custom.
    var split: (carbs: Int, protein: Int, fat: Int)? {
        switch self {
        case .balanced: (40, 30, 30)
        case .highProtein: (30, 40, 30)
        case .lowCarb: (20, 30, 50)
        case .keto: (5, 20, 75)
        case .custom: nil
        }
    }

    var detail: String {
        switch self {
        case .balanced: "An even mix, easy to stick with."
        case .highProtein: "More protein to keep you full and protect muscle while you lose weight."
        case .lowCarb: "Fewer carbs, more fat. A gentler step toward keto."
        case .keto: "Very low carb, high fat. Counts net carbs (carbs minus fiber); most people aim for 20–25 g a day."
        case .custom: "Your own percentages."
        }
    }

    /// The preset these percentages match, or custom.
    static func matching(carbs: Int, protein: Int, fat: Int) -> DietPlan {
        allCases.first { plan in
            guard let s = plan.split else { return false }
            return s.carbs == carbs && s.protein == protein && s.fat == fat
        } ?? .custom
    }
}

extension Nutrients {
    /// Carbs minus fiber, the number keto diets count.
    var netCarbs: Double { max(0, carbs - fiber) }
}

// MARK: - Intermittent fasting

enum FastingPlan: String, CaseIterable, Identifiable {
    case off, sixteenEight, eighteenSix, twentyFour, omad, fiveTwo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .off: "Off"
        case .sixteenEight: "16:8"
        case .eighteenSix: "18:6"
        case .twentyFour: "20:4"
        case .omad: "One meal a day"
        case .fiveTwo: "5:2"
        }
    }

    var detail: String {
        switch self {
        case .off: ""
        case .sixteenEight: "Fast 16 hours, eat within 8. The most popular way to start."
        case .eighteenSix: "Fast 18 hours, eat within 6."
        case .twentyFour: "Fast 20 hours, eat within 4."
        case .omad: "Fast 23 hours and eat one meal within an hour."
        case .fiveTwo: "Eat normally 5 days a week and about 500–600 calories on 2 days."
        }
    }

    /// Hours to fast each day; nil for 5:2, which limits calories instead.
    var fastHours: Double? {
        switch self {
        case .off, .fiveTwo: nil
        case .sixteenEight: 16
        case .eighteenSix: 18
        case .twentyFour: 20
        case .omad: 23
        }
    }

    var eatingHours: Double? { fastHours.map { 24 - $0 } }
}

/// Works out fasts from when food was logged. A gap of at least `minimumFast` between two
/// meals is a fast; the meal after a fast opens the eating window.
struct FastingClock {
    /// Shorter gaps are just time between meals (even a skipped lunch), not a fast.
    static let minimumFast: TimeInterval = 12 * 3600

    struct Fast: Hashable {
        let start: Date
        let end: Date
        var hours: Double { end.timeIntervalSince(start) / 3600 }
    }

    enum State: Equatable {
        /// Nothing logged yet to count from.
        case notStarted
        /// Fasting since `start`; the goal is reached at `goal`.
        case fasting(start: Date, goal: Date)
        /// The eating window opened at `opened` and closes at `closes`.
        case eating(opened: Date, closes: Date)
    }

    let fastHours: Double
    /// When food was eaten, oldest first.
    let meals: [Date]
    /// "Start fast now": a fast started by hand, for food that wasn't logged.
    let startedAt: Date?

    init(fastHours: Double, meals: [Date], startedAt: Date? = nil) {
        self.fastHours = fastHours
        self.meals = meals.sorted()
        self.startedAt = startedAt
    }

    func state(at now: Date = .now) -> State {
        let past = meals.filter { $0 <= now }
        let manual = startedAt.flatMap { $0 <= now ? $0 : nil }
        // A fast started by hand after the last meal wins.
        if let manual, manual >= (past.last ?? .distantPast) {
            return .fasting(start: manual, goal: manual.addingTimeInterval(fastHours * 3600))
        }
        guard let last = past.last else { return .notStarted }
        // The first meal after the most recent fast opens the eating window.
        var opened = past[0]
        for (before, after) in zip(past, past.dropFirst()) where after.timeIntervalSince(before) >= Self.minimumFast {
            opened = after
        }
        let closes = opened.addingTimeInterval((24 - fastHours) * 3600)
        if now < closes { return .eating(opened: opened, closes: closes) }
        return .fasting(start: last, goal: last.addingTimeInterval(fastHours * 3600))
    }

    /// Finished fasts, newest first.
    var fasts: [Fast] {
        zip(meals, meals.dropFirst())
            .filter { $1.timeIntervalSince($0) >= Self.minimumFast }
            .map { Fast(start: $0, end: $1) }
            .reversed()
    }

    func reachedGoal(_ fast: Fast) -> Bool { fast.hours >= fastHours }

    /// Fasts in a row that reached the goal, newest back, counting one in progress that already has.
    func streak(at now: Date = .now) -> Int {
        var count = 0
        if case .fasting(_, let goal) = state(at: now), now >= goal { count += 1 }
        for fast in fasts where fast.end <= now {
            guard reachedGoal(fast) else { break }
            count += 1
        }
        return count
    }
}

// MARK: - Whole foods only

/// The whole-food rule: meat, fish, eggs, fruit and vegetables are in; bread, pasta, rice,
/// tortillas, processed foods, alcohol and milk are out. Logged foods carry only a name, so this
/// goes by words in the name, and errs toward letting a food through when it can't tell.
enum WholeFoods {
    enum Verdict: Equatable { case whole, off(reason: String) }

    /// Words that put a food outside the rule, with why. Checked as whole words.
    static let excluded: [(reason: String, words: [String])] = [
        ("Bread", ["bread", "toast", "bagel", "bun", "buns", "roll", "rolls", "croissant", "muffin", "pita",
                   "naan", "baguette", "brioche", "sandwich", "burger", "sub", "wrap", "pancake", "pancakes",
                   "waffle", "waffles", "biscuit", "biscuits", "crackers", "cracker", "pretzel", "pretzels"]),
        ("Pasta", ["pasta", "spaghetti", "macaroni", "noodle", "noodles", "penne", "lasagna", "linguine",
                   "fettuccine", "ramen", "ravioli", "gnocchi", "couscous"]),
        ("Rice", ["rice", "risotto", "sushi", "paella"]),
        ("Tortillas", ["tortilla", "tortillas", "taco", "tacos", "burrito", "quesadilla", "nachos", "enchilada"]),
        ("Alcohol", ["beer", "wine", "vodka", "whiskey", "whisky", "rum", "gin", "tequila", "cocktail",
                     "margarita", "cider", "lager", "ale", "ipa", "seltzer", "sake", "champagne", "prosecco"]),
        ("Milk", ["milk", "latte", "cappuccino", "milkshake", "frappuccino"]),
        ("Processed", ["chips", "crisps", "soda", "cola", "candy", "chocolate", "cookie", "cookies", "cake",
                       "donut", "doughnut", "pizza", "cereal", "granola", "bar", "fries", "hot dog", "sausage",
                       "bacon", "ham", "salami", "pepperoni", "jerky", "nuggets", "ice cream", "pastry",
                       "pie", "syrup", "sweetened", "frosted", "energy drink", "protein shake", "oreo"]),
    ]

    /// Words that keep a food in even when an excluded word appears ("coconut milk" isn't dairy,
    /// "cauliflower rice" isn't rice, "lettuce wrap" isn't bread).
    static let exceptions = ["coconut milk", "almond milk", "cauliflower rice", "lettuce wrap",
                             "collard wrap"]

    static func verdict(for name: String) -> Verdict {
        var text = " " + name.lowercased().map { $0.isLetter ? $0 : " " }.reduce(into: "") { $0.append($1) } + " "
        for exception in exceptions { text = text.replacingOccurrences(of: " \(exception) ", with: " ") }
        for group in excluded {
            if group.words.contains(where: { text.contains(" \($0) ") }) { return .off(reason: group.reason) }
        }
        return .whole
    }
}
