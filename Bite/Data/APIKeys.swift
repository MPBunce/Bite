import Foundation

enum APIKeys {
    /// USDA FoodData Central key. Get a free one (1,000 requests/hour) at
    /// https://fdc.nal.usda.gov/api-key-signup and paste it here.
    /// "DEMO_KEY" works for trying things out but only allows a handful of searches per hour.
    /// (api.data.gov keys are for rate limiting, not secrets, so shipping one in the app is normal.)
    static let usda = "DEMO_KEY"
}
