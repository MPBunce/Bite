import Foundation
import SwiftData

/// One SwiftData store shared by the app, its widgets and App Intents (via the App Group),
/// optionally synced through iCloud.
enum SharedStore {
    static let schema = Schema([
        Food.self, FoodEntry.self, ExerciseEntry.self, WaterEntry.self,
        WeightEntry.self, UserProfile.self, SavedMeal.self, ActivityDay.self,
    ])

    private static let iCloudKey = "iCloudSyncEnabled"
    private static var groupDefaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.appGroup) }

    /// Read at launch; changing it takes effect the next time the app starts.
    static var iCloudEnabled: Bool {
        get { groupDefaults?.object(forKey: iCloudKey) as? Bool ?? true }
        set { groupDefaults?.set(newValue, forKey: iCloudKey) }
    }

    /// Widgets don't have the iCloud entitlement; only the app talks to CloudKit.
    private static var isExtension: Bool { Bundle.main.bundlePath.hasSuffix(".appex") }

    static var storeURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: WidgetSnapshot.appGroup)?
            .appendingPathComponent("Bite.store")
    }

    /// The container for this process (app or widget extension).
    static let shared: ModelContainer = makeContainer(cloud: iCloudEnabled && !isExtension)

    /// Whether the running container actually connected to iCloud.
    private(set) static var isUsingICloud = false

    private static func makeContainer(cloud: Bool) -> ModelContainer {
        migrateLegacyStoreIfNeeded()

        func configuration(cloud: Bool) -> ModelConfiguration {
            let database: ModelConfiguration.CloudKitDatabase = cloud ? .automatic : .none
            if let url = storeURL {
                return ModelConfiguration(schema: schema, url: url, cloudKitDatabase: database)
            }
            return ModelConfiguration(schema: schema, cloudKitDatabase: database)
        }

        if cloud, let container = try? ModelContainer(for: schema, configurations: configuration(cloud: true)) {
            isUsingICloud = true
            return container
        }
        if let container = try? ModelContainer(for: schema, configurations: configuration(cloud: false)) {
            return container
        }
        // Never crash on launch: fall back to memory so the app still opens.
        return try! ModelContainer(for: schema,
                                   configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
    }

    /// Earlier builds kept the store in the app's own Application Support folder.
    /// Copy it into the shared App Group location once so no history is lost.
    private static func migrateLegacyStoreIfNeeded() {
        guard !isExtension, let newURL = storeURL,
              !FileManager.default.fileExists(atPath: newURL.path) else { return }
        let oldURL = URL.applicationSupportDirectory.appendingPathComponent("default.store")
        guard FileManager.default.fileExists(atPath: oldURL.path) else { return }
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.copyItem(atPath: oldURL.path + suffix, toPath: newURL.path + suffix)
        }
    }
}

/// iCloud gives every device its own copy of the starter foods and a profile before sync
/// catches up. This merges those duplicates.
enum DuplicateCleaner {
    @MainActor
    static func run(_ context: ModelContext) {
        // Built-in foods: keep one per name, carrying over favorites and usage.
        let builtIns = (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == false }))) ?? []
        for (_, copies) in Dictionary(grouping: builtIns, by: \.name) where copies.count > 1 {
            let keep = copies.max { ($0.lastUsed ?? .distantPast) < ($1.lastUsed ?? .distantPast) }!
            for extra in copies where extra !== keep {
                keep.isFavorite = keep.isFavorite || extra.isFavorite
                keep.useCount += extra.useCount
                context.delete(extra)
            }
        }

        // Saved online/scanned foods: one per barcode and one per USDA ID.
        let custom = (try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.isCustom == true }))) ?? []
        let groups: [[Food]] =
            Array(Dictionary(grouping: custom.filter { $0.barcode != nil }, by: { $0.barcode! }).values) +
            Array(Dictionary(grouping: custom.filter { $0.usdaID != nil }, by: { $0.usdaID! }).values)
        var deleted = Set<PersistentIdentifier>()
        for copies in groups where copies.count > 1 {
            for extra in copies.dropFirst() where !deleted.contains(extra.persistentModelID) {
                deleted.insert(extra.persistentModelID)
                context.delete(extra)
            }
        }

        // Profile: keep the oldest one that finished setup.
        let profiles = (try? context.fetch(FetchDescriptor<UserProfile>(sortBy: [SortDescriptor(\.createdAt)]))) ?? []
        if profiles.count > 1 {
            let keep = profiles.first(where: \.hasOnboarded) ?? profiles[0]
            for extra in profiles where extra !== keep { context.delete(extra) }
        }
        try? context.save()
    }
}
