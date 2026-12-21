import Foundation
import SwiftData

/// Generic (unbranded) foods from USDA FoodData Central.
/// https://fdc.nal.usda.gov/api-guide
enum USDAFoods {
    struct Hit: Identifiable, Hashable {
        let fdcID: Int
        let name: String
        let servingSize: Double
        let servingUnit: String
        let perServing: Nutrients
        var id: Int { fdcID }
        var servingDescription: String { "\(servingSize.clean) \(servingUnit)" }
    }

    enum SearchError: LocalizedError {
        case rateLimited, badKey, rejected
        var errorDescription: String? {
            switch self {
            case .rateLimited: "USDA search limit reached. Add your own free API key to search more."
            case .badKey: "The USDA API key isn't valid."
            case .rejected: "USDA couldn't run that search."
            }
        }
    }

    /// Foundation + SR Legacy = whole/raw ingredients; Survey (FNDDS) = everyday dishes with portion sizes.
    private static let dataTypes = "Foundation,SR Legacy,Survey (FNDDS)"

    static func search(_ query: String) async throws -> [Hit] {
        do {
            return try await search(query, filtered: true)
        } catch SearchError.rejected {
            // The data-type filter has occasionally been rejected (HTTP 400); retry without it.
            return try await search(query, filtered: false)
        }
    }

    private static func search(_ query: String, filtered: Bool) async throws -> [Hit] {
        var components = URLComponents(string: "https://api.nal.usda.gov/fdc/v1/foods/search")!
        components.queryItems = [
            URLQueryItem(name: "api_key", value: APIKeys.usda),
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "pageSize", value: "15"),
        ]
        if filtered { components.queryItems?.append(URLQueryItem(name: "dataType", value: dataTypes)) }
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        switch (response as? HTTPURLResponse)?.statusCode ?? 200 {
        case 429: throw SearchError.rateLimited
        case 401, 403: throw SearchError.badKey
        case 400: throw SearchError.rejected
        default: break
        }
        return try JSONDecoder().decode(Response.self, from: data).foods.compactMap(makeHit)
    }

    private static func makeHit(_ food: Response.Food) -> Hit? {
        var per100g: [Int: Double] = [:]
        for n in food.foodNutrients ?? [] {
            if let id = n.nutrientId, let value = n.value { per100g[id] = value }
        }
        // Energy: 1008 (classic kcal); newer Foundation foods only have Atwater 2048/2047.
        guard let kcal = per100g[1008] ?? per100g[2048] ?? per100g[2047] else { return nil }
        let nutrients100 = Nutrients(calories: kcal,
                                     protein: per100g[1003] ?? 0,
                                     carbs: per100g[1005] ?? 0,
                                     fat: per100g[1004] ?? 0,
                                     fiber: per100g[1079] ?? 0,
                                     sugar: per100g[2000] ?? per100g[1063] ?? 0,
                                     sodium: per100g[1093] ?? 0)

        // Prefer a household portion ("1 cup (250 g)") when USDA provides one; otherwise 100 g.
        let measure = preferredMeasure(food.foodMeasures ?? [])
        if let measure, let grams = measure.gramWeight, let text = measure.disseminationText?.trimmed {
            let (size, unit) = splitPortion(text)
            return Hit(fdcID: food.fdcId, name: food.description,
                       servingSize: size, servingUnit: "\(unit) (\(grams.clean) g)",
                       perServing: nutrients100 * (grams / 100))
        }
        return Hit(fdcID: food.fdcId, name: food.description,
                   servingSize: 100, servingUnit: "g", perServing: nutrients100)
    }

    /// Picks a sensible everyday portion: skips "Quantity not specified", "1 surface inch"
    /// and whole-tray sizes; prefers cups, then normal single servings.
    private static func preferredMeasure(_ measures: [Response.Measure]) -> Response.Measure? {
        let usable = measures.filter { m in
            let text = (m.disseminationText ?? "").lowercased()
            let grams = m.gramWeight ?? 0
            return grams >= 5 && grams <= 600
                && !text.contains("not specified") && !text.contains("surface inch")
        }
        let preferred = ["1 cup", "1 serving", "1 medium", "1 piece", "1 slice", "1 sandwich", "1 item"]
        for prefix in preferred {
            if let match = usable.first(where: { ($0.disseminationText ?? "").lowercased().hasPrefix(prefix) }) {
                return match
            }
        }
        return usable.first
    }

    /// "1 cup" → (1, "cup"); "1 piece (1/6 of …)" → (1, "piece (1/6 of …)").
    private static func splitPortion(_ text: String) -> (Double, String) {
        guard let match = text.firstMatch(of: /^(\d+(?:\.\d+)?)\s+(.+)$/),
              let size = Double(String(match.1)), size > 0 else { return (1, text) }
        return (size, String(match.2))
    }

    private struct Response: Decodable {
        let foods: [Food]
        struct Food: Decodable {
            let fdcId: Int
            let description: String
            let foodNutrients: [Nutrient]?
            let foodMeasures: [Measure]?
        }
        struct Nutrient: Decodable {
            let nutrientId: Int?
            let value: Double?
        }
        struct Measure: Decodable {
            let disseminationText: String?
            let gramWeight: Double?
        }
    }
}

extension USDAFoods {
    /// Saves a hit as a Food (or returns the one already saved for that USDA ID).
    @MainActor
    static func saveFood(_ hit: Hit, context: ModelContext) -> Food {
        let id = hit.fdcID
        let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.usdaID == id })
        if let existing = try? context.fetch(descriptor).first { return existing }

        let food = Food(name: hit.name, brand: "USDA",
                        servingSize: hit.servingSize, servingUnit: hit.servingUnit,
                        calories: 0, protein: 0, carbs: 0, fat: 0, isCustom: true)
        food.nutrients = hit.perServing
        food.usdaID = id
        context.insert(food)
        return food
    }
}
