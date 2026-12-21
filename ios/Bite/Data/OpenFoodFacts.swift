import Foundation
import SwiftData

/// Minimal client for the free Open Food Facts product API (no key required).
/// https://openfoodfacts.github.io/openfoodfacts-server/api/
enum OpenFoodFacts {
    struct Product {
        var name: String
        var brand: String
        /// nil when the product exists but has no usable calorie data.
        var serving: (size: Double, unit: String, nutrients: Nutrients)?
    }

    struct SearchHit: Identifiable, Hashable {
        let code: String
        let name: String
        let brand: String
        let servingText: String
        var id: String { code }
    }

    /// Full-text search via search.openfoodfacts.org. Fast, but returns no
    /// nutrition — call `lookup(_:)` per hit (see `cachedLookup`).
    static func search(_ query: String) async throws -> [SearchHit] {
        var components = URLComponents(string: "https://search.openfoodfacts.org/search")!
        components.queryItems = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "page_size", value: "25"),
            URLQueryItem(name: "fields", value: "code,product_name,brands,serving_size"),
        ]
        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(SearchResponse.self, from: data)
        return response.hits.compactMap { hit in
            guard let code = hit.code, let name = hit.product_name?.trimmed, !name.isEmpty else { return nil }
            return SearchHit(code: code, name: name,
                             brand: prettyBrand(hit.brands?.first),
                             servingText: hit.serving_size?.trimmed ?? "")
        }
    }

    /// Lookup with an in-memory cache so scrolling back doesn't refetch.
    @MainActor private static var cache: [String: Product?] = [:]

    @MainActor
    static func cachedLookup(_ barcode: String) async throws -> Product? {
        if let cached = cache[barcode] { return cached }
        let product = try await lookup(barcode)
        cache[barcode] = product
        return product
    }

    /// "xx:butcher-s-speciality" → "Butcher S Speciality"; "xx:Chobani" → "Chobani".
    private static func prettyBrand(_ raw: String?) -> String {
        guard var brand = raw?.trimmed, !brand.isEmpty else { return "" }
        if let colon = brand.firstIndex(of: ":"), brand.distance(from: brand.startIndex, to: colon) == 2 {
            brand = String(brand[brand.index(after: colon)...])
        }
        if brand == brand.lowercased() {
            brand = brand.replacingOccurrences(of: "-", with: " ").capitalized
        }
        return brand
    }

    private static let userAgent = "Bite/1.0 (iOS calorie counter)"

    private struct SearchResponse: Decodable {
        let hits: [Hit]
        struct Hit: Decodable {
            let code: String?
            let product_name: String?
            let brands: [String]?
            let serving_size: String?
        }
    }

    /// Returns nil when the barcode isn't in the database.
    static func lookup(_ barcode: String) async throws -> Product? {
        var components = URLComponents(string: "https://world.openfoodfacts.org/api/v2/product/\(barcode).json")!
        components.queryItems = [URLQueryItem(name: "fields", value: "product_name,brands,serving_size,nutriments")]

        var request = URLRequest(url: components.url!, timeoutInterval: 15)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")

        let (data, _) = try await URLSession.shared.data(for: request)
        let response = try JSONDecoder().decode(Response.self, from: data)
        guard response.status == 1, let raw = response.product else { return nil }

        let name = raw.product_name?.trimmed ?? ""
        let brand = raw.brands?.split(separator: ",").first.map { String($0).trimmed } ?? ""
        return Product(name: name.isEmpty ? "Scanned food" : name,
                       brand: brand,
                       serving: parseServing(raw))
    }

    /// Prefer per-serving values (matches the label); fall back to per-100g.
    private static func parseServing(_ raw: RawProduct) -> (Double, String, Nutrients)? {
        let n = raw.nutriments ?? [:]
        func value(_ key: String) -> Double? { n[key]?.value }

        if let kcal = value("energy-kcal_serving"),
           let servingText = raw.serving_size?.trimmed, !servingText.isEmpty {
            let (size, unit) = splitServing(servingText)
            return (size, unit, Nutrients(calories: kcal,
                                          protein: value("proteins_serving") ?? 0,
                                          carbs: value("carbohydrates_serving") ?? 0,
                                          fat: value("fat_serving") ?? 0,
                                          fiber: value("fiber_serving") ?? 0,
                                          sugar: value("sugars_serving") ?? 0,
                                          sodium: (value("sodium_serving") ?? 0) * 1000))
        }

        let kcal100 = value("energy-kcal_100g") ?? value("energy_100g").map { $0 / 4.184 }
        if let kcal100 {
            return (100, "g", Nutrients(calories: kcal100,
                                        protein: value("proteins_100g") ?? 0,
                                        carbs: value("carbohydrates_100g") ?? 0,
                                        fat: value("fat_100g") ?? 0,
                                        fiber: value("fiber_100g") ?? 0,
                                        sugar: value("sugars_100g") ?? 0,
                                        sodium: (value("sodium_100g") ?? 0) * 1000))
        }
        return nil
    }

    /// "1 portion (330 ml)" → (1, "portion (330 ml)"); "2 cookies" → (2, "cookies"); "bar" → (1, "bar").
    private static func splitServing(_ text: String) -> (Double, String) {
        guard let match = text.firstMatch(of: /^(\d+(?:[.,]\d+)?)\s*(.+)$/),
              let size = String(match.1).doubleValue, size > 0 else {
            return (1, text)
        }
        return (size, String(match.2))
    }

    private struct Response: Decodable {
        let status: Int
        let product: RawProduct?
    }

    private struct RawProduct: Decodable {
        let product_name: String?
        let brands: String?
        let serving_size: String?
        let nutriments: [String: LooseNumber]?
    }

    /// Nutriment values arrive as numbers, numeric strings, or unrelated strings ("kcal").
    private struct LooseNumber: Decodable {
        let value: Double?
        init(from decoder: Decoder) throws {
            let c = try decoder.singleValueContainer()
            if let d = try? c.decode(Double.self) { value = d }
            else if let s = try? c.decode(String.self) { value = Double(s) }
            else { value = nil }
        }
    }
}

extension OpenFoodFacts {
    /// Saves a looked-up product as a Food (or returns the one already saved for that barcode).
    /// Returns nil if the product has no usable nutrition.
    @MainActor
    static func saveFood(_ product: Product, barcode: String, context: ModelContext) -> Food? {
        guard let serving = product.serving else { return nil }
        let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.barcode == barcode })
        if let existing = try? context.fetch(descriptor).first { return existing }

        let food = Food(name: product.name, brand: product.brand,
                        servingSize: serving.size, servingUnit: serving.unit,
                        calories: 0, protein: 0, carbs: 0, fat: 0, isCustom: true)
        food.nutrients = serving.nutrients
        food.barcode = barcode
        context.insert(food)
        return food
    }
}
