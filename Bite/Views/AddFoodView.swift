import SwiftUI
import SwiftData

enum FoodFilter: String, CaseIterable, Identifiable {
    case all = "All", recent = "Recent", favorites = "Favs", mine = "Mine", meals = "Meals"
    var id: String { rawValue }
}

struct AddFoodView: View {
    let date: Date
    @State var meal: Meal
    /// Open straight into the barcode scanner.
    var startScanning = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Food.name) private var foods: [Food]

    @State private var search = ""
    @State private var filter: FoodFilter = .all
    @State private var showingCreate = false
    @State private var showingQuickAdd = false
    @State private var showingScanner = false
    @State private var path: [Food] = []
    @State private var onlineHits: [OpenFoodFacts.SearchHit] = []
    @State private var onlineState: OnlineState = .idle

    @State private var usdaHits: [USDAFoods.Hit] = []
    @State private var usdaState: OnlineState = .idle
    @State private var usdaError: String?

    private enum OnlineState { case idle, loading, loaded, failed }

    /// Hide USDA hits we already saved locally (they show in the list above).
    private var visibleUSDAHits: [USDAFoods.Hit] {
        let saved = Set(foods.compactMap(\.usdaID))
        return usdaHits.filter { !saved.contains($0.fdcID) }
    }

    /// Online search only runs on the "All" tab.
    private var onlineQuery: String { filter == .all ? search.trimmed : "" }

    /// Hide online hits we already have saved locally (they show in the list above).
    private var visibleHits: [OpenFoodFacts.SearchHit] {
        let saved = Set(foods.compactMap(\.barcode))
        return onlineHits.filter { !saved.contains($0.code) }
    }
    @State private var justAdded: Set<PersistentIdentifier> = []
    @State private var loggedMealName: String?
    @State private var selecting = false
    @State private var selected: Set<PersistentIdentifier> = []

    private var results: [Food] {
        let base: [Food] = switch filter {
        case .all: foods
        case .recent: foods.filter { $0.lastUsed != nil }
            .sorted { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        case .favorites: foods.filter(\.isFavorite)
        case .mine: foods.filter(\.isCustom)
        case .meals: []
        }
        let terms = search.trimmed.lowercased().split(separator: " ")
        guard !terms.isEmpty else { return base }
        return base.filter { food in
            let haystack = (food.name + " " + food.brand).lowercased()
            return terms.allSatisfy { haystack.contains($0) }
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Picker("Meal", selection: $meal) {
                        ForEach(Meal.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                    HStack {
                        quickAction("Scan", icon: "barcode.viewfinder") { showingScanner = true }
                        quickAction("Quick Add", icon: "bolt.fill") { showingQuickAdd = true }
                        quickAction("Create", icon: "square.and.pencil") { showingCreate = true }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
                }

                Section {
                    if filter == .meals {
                        SavedMealsList(date: date, meal: meal, search: search) { name in
                            loggedMealName = name
                        }
                    }
                    if results.isEmpty && onlineQuery.isEmpty && filter != .meals {
                        ContentUnavailableView(emptyTitle, systemImage: "fork.knife",
                                               description: Text(emptyMessage))
                    }
                    ForEach(results) { food in
                        if selecting {
                            // Multi-add: tap rows to tick them, then add them all at once.
                            Button { toggleSelection(food) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: selected.contains(food.id) ? "checkmark.circle.fill" : "circle")
                                        .font(.title2)
                                        .foregroundStyle(selected.contains(food.id) ? Color.accentColor : .secondary)
                                    FoodRow(food: food)
                                }
                                .contentShape(Rectangle())
                            }
                            .tint(.primary)
                        } else {
                            NavigationLink(value: food) {
                                HStack {
                                    FoodRow(food: food)
                                    Button { quickLog(food) } label: {
                                        Image(systemName: justAdded.contains(food.id)
                                              ? "checkmark.circle.fill" : "plus.circle.fill")
                                            .font(.title2)
                                            .contentTransition(.symbolEffect(.replace))
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                } header: {
                    Picker("Filter", selection: $filter) {
                        ForEach(FoodFilter.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .textCase(nil)
                    .padding(.bottom, 4)
                }

                if !onlineQuery.isEmpty {
                    usdaSection
                    onlineSection
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: "Search foods")
            .scrollDismissesKeyboard(.immediately)
            .navigationTitle("Add Food")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Food.self) { food in
                FoodDetailView(mode: .add(food, date: date), meal: meal) { dismiss() }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(justAdded.isEmpty ? "Cancel" : "Done") { dismiss() }
                }
                if filter != .meals {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(selecting ? "Cancel Select" : "Select") {
                            withAnimation {
                                selecting.toggle()
                                selected.removeAll()
                            }
                        }
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                if selecting && !selected.isEmpty {
                    Button(action: addSelected) {
                        Text("Add \(selected.count) \(selected.count == 1 ? "Food" : "Foods") to \(meal.title)")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding()
                    .background(.bar)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showingCreate) {
                CreateFoodView { food in
                    filter = .mine
                    search = food.name
                }
            }
            .sheet(isPresented: $showingQuickAdd) {
                QuickAddView(date: date, meal: meal) { dismiss() }
            }
            .fullScreenCover(isPresented: $showingScanner) {
                ScanFoodView { food in
                    showingScanner = false
                    path = [food]
                }
            }
            .task(id: onlineQuery) { await searchOnline(onlineQuery) }
            .onChange(of: search) { old, new in
                // Typing a search means "find anything", not "filter my recents".
                if old.isEmpty && !new.isEmpty && filter == .recent { filter = .all }
            }
            .sensoryFeedback(.success, trigger: justAdded.count)
            .sensoryFeedback(.success, trigger: loggedMealName)
            .alert("Logged \(loggedMealName ?? "")", isPresented: Binding(
                get: { loggedMealName != nil }, set: { if !$0 { loggedMealName = nil } }
            )) {
                Button("Done") { dismiss() }
                Button("Keep Adding", role: .cancel) {}
            } message: {
                Text("Added to \(meal.title).")
            }
            .onAppear {
                if foods.contains(where: { $0.lastUsed != nil }) { filter = .recent }
                if startScanning { showingScanner = true }
            }
        }
    }

    @ViewBuilder
    private var onlineSection: some View {
        Section {
            switch onlineState {
            case .idle where onlineQuery.count < 3:
                Text("Keep typing to search online…").foregroundStyle(.secondary)
            case .loading where visibleHits.isEmpty, .idle:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Searching Open Food Facts…").foregroundStyle(.secondary)
                }
            case .failed:
                Label("Couldn't reach Open Food Facts", systemImage: "wifi.exclamationmark")
                    .foregroundStyle(.secondary)
            case .loaded where visibleHits.isEmpty:
                Text("No online matches for “\(onlineQuery)”").foregroundStyle(.secondary)
            default:
                EmptyView()
            }
            ForEach(visibleHits) { hit in
                OnlineFoodRow(hit: hit) { food in path.append(food) }
            }
        } header: {
            Label("Packaged · Open Food Facts", systemImage: "barcode")
        }
    }

    @ViewBuilder
    private var usdaSection: some View {
        Section {
            switch usdaState {
            case .idle where onlineQuery.count < 3:
                Text("Keep typing to search online…").foregroundStyle(.secondary)
            case .loading where visibleUSDAHits.isEmpty, .idle:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Searching USDA…").foregroundStyle(.secondary)
                }
            case .failed:
                Label(usdaError ?? "Couldn't reach USDA", systemImage: "exclamationmark.triangle")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            case .loaded where visibleUSDAHits.isEmpty:
                Text("No generic matches for “\(onlineQuery)”").foregroundStyle(.secondary)
            default:
                EmptyView()
            }
            ForEach(visibleUSDAHits) { hit in
                Button {
                    path.append(USDAFoods.saveFood(hit, context: context))
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(hit.name).lineLimit(2)
                            Text("USDA, \(hit.servingDescription)")
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer()
                        Text(hit.perServing.calories.kcal).monospacedDigit().foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .tint(.primary)
            }
        } header: {
            Label("Generic · USDA", systemImage: "leaf")
        }
    }

    /// Debounced so we stay well under both services' rate limits. USDA and
    /// Open Food Facts are queried in parallel and fill in independently.
    private func searchOnline(_ query: String) async {
        guard query.count >= 3 else {
            onlineHits = []
            onlineState = .idle
            usdaHits = []
            usdaState = .idle
            return
        }
        onlineState = .idle
        usdaState = .idle
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled else { return }
        async let usda: Void = searchUSDA(query)
        async let packaged: Void = searchOpenFoodFacts(query)
        _ = await (usda, packaged)
    }

    private func searchUSDA(_ query: String) async {
        usdaState = .loading
        do {
            let hits = try await USDAFoods.search(query)
            guard !Task.isCancelled else { return }
            usdaHits = hits
            usdaState = .loaded
        } catch {
            guard !Task.isCancelled else { return }
            usdaError = (error as? USDAFoods.SearchError)?.errorDescription
            usdaState = .failed
        }
    }

    private func searchOpenFoodFacts(_ query: String) async {
        onlineState = .loading
        do {
            let hits = try await OpenFoodFacts.search(query)
            guard !Task.isCancelled else { return }
            onlineHits = hits
            onlineState = .loaded
        } catch {
            if !Task.isCancelled { onlineState = .failed }
        }
    }

    private var emptyTitle: String {
        search.isEmpty ? "Nothing here yet" : "No results"
    }

    private var emptyMessage: String {
        switch filter {
        case .recent where search.isEmpty: "Foods you log will show up here."
        case .favorites where search.isEmpty: "Tap the star on a food to favorite it."
        case .mine where search.isEmpty: "Create your own foods and recipes."
        default: "Try another search, or create a custom food."
        }
    }

    private func quickAction(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3)
                Text(title).font(.caption.weight(.semibold))
            }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.borderless)
    }

    private func toggleSelection(_ food: Food) {
        if selected.contains(food.id) { selected.remove(food.id) } else { selected.insert(food.id) }
    }

    /// Log one serving of every ticked food, in list order.
    private func addSelected() {
        let foodsToAdd = results.filter { selected.contains($0.id) }
        for food in foodsToAdd {
            context.insert(FoodEntry(food: food, servings: 1, meal: meal, date: date))
            food.markUsed()
        }
        loggedMealName = "\(foodsToAdd.count) \(foodsToAdd.count == 1 ? "food" : "foods")"
        selecting = false
        selected.removeAll()
    }

    /// Log one serving straight from the list.
    private func quickLog(_ food: Food) {
        context.insert(FoodEntry(food: food, servings: 1, meal: meal, date: date))
        food.markUsed()
        justAdded.insert(food.id)
    }
}

struct FoodRow: View {
    let food: Food

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(food.name)
                    if food.isFavorite {
                        Image(systemName: "star.fill").font(.caption2).foregroundStyle(.yellow)
                    }
                }
                Text(food.brand.isEmpty ? food.servingDescription : "\(food.brand), \(food.servingDescription)")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Text(food.calories.kcal).monospacedDigit().foregroundStyle(.secondary)
        }
    }
}

/// One Open Food Facts search hit. Loads its nutrition when it scrolls into view.
struct OnlineFoodRow: View {
    let hit: OpenFoodFacts.SearchHit
    let onSelect: (Food) -> Void

    @Environment(\.modelContext) private var context
    @State private var product: OpenFoodFacts.Product?
    @State private var loaded = false

    private var hasNutrition: Bool { product?.serving != nil }

    private var subtitle: String {
        var serving = hit.servingText
        if let s = product?.serving { serving = "\(s.size.clean) \(s.unit)" }
        return [hit.brand, serving].filter { !$0.isEmpty }.joined(separator: ", ")
    }

    var body: some View {
        Button(action: select) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hit.name).lineLimit(2)
                    if !subtitle.isEmpty {
                        Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                if let serving = product?.serving {
                    Text(serving.nutrients.calories.kcal).monospacedDigit().foregroundStyle(.secondary)
                } else if !loaded {
                    ProgressView()
                } else {
                    Text("No nutrition info").font(.caption).foregroundStyle(.tertiary)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .tint(.primary)
        .disabled(loaded && !hasNutrition)
        .opacity(loaded && !hasNutrition ? 0.5 : 1)
        .task {
            guard !loaded else { return }
            do {
                product = try await OpenFoodFacts.cachedLookup(hit.code)
                loaded = true
            } catch {
                // Scrolled away (cancelled) → try again next time it appears.
                if !Task.isCancelled { loaded = true }
            }
        }
    }

    private func select() {
        guard let product,
              let food = OpenFoodFacts.saveFood(product, barcode: hit.code, context: context) else { return }
        onSelect(food)
    }
}
