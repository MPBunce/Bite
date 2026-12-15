import SwiftUI
import SwiftData

@main
struct BiteApp: App {
    @State private var appState = AppState()
    @State private var plus = PlusStore()
    @State private var health = HealthManager()
    @AppStorage("appearance") private var appearance: AppAppearance = .system

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(plus)
                .environment(health)
                .task { await plus.start() }
                // nil = follow the iPhone's setting.
                .preferredColorScheme(appearance == .light ? .light : appearance == .dark ? .dark : nil)
                .onOpenURL { url in
                    if let link = BiteLink(url: url) { appState.open(link) }
                }
        }
        .modelContainer(SharedStore.shared)
    }
}

enum AppTab: Hashable {
    case dashboard, diary, progress, me
}

/// Shared UI state: selected tab, the day the diary is looking at, and widget deep links.
@Observable
final class AppState {
    var selectedTab: AppTab = .dashboard
    var selectedDate: Date = .now
    /// A widget action waiting for the Dashboard to handle it.
    var pendingLink: BiteLink?

    func open(_ link: BiteLink) {
        switch link {
        case .diary:
            selectedDate = .now
            selectedTab = .diary
        case .logFood, .scan, .addWater, .quickAdd:
            selectedTab = .dashboard
            pendingLink = link
        }
    }
}

struct RootView: View {
    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]

    var body: some View {
        Group {
            if let profile = profiles.first {
                MainTabView(profile: profile)
            } else {
                Color(.systemGroupedBackground)
                    .onAppear { context.insert(UserProfile()) }
            }
        }
        .task {
            FoodSeeder.seedIfNeeded(context)
            FoodSeeder.addMissingNutrients(context)
            DuplicateCleaner.run(context)
            #if DEBUG
            DemoData.seedIfRequested(context)
            #endif
            BiteShortcuts.updateAppShortcutParameters()
        }
    }
}

struct MainTabView: View {
    @Bindable var profile: UserProfile
    @Environment(AppState.self) private var appState

    var body: some View {
        @Bindable var appState = appState
        TabView(selection: $appState.selectedTab) {
            Tab("Dashboard", systemImage: "chart.pie.fill", value: AppTab.dashboard) {
                DashboardView(profile: profile)
            }
            Tab("Diary", systemImage: "book.closed.fill", value: AppTab.diary) {
                DiaryView(profile: profile)
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ProgressScreen(profile: profile)
            }
            Tab("Me", systemImage: "person.crop.circle.fill", value: AppTab.me) {
                ProfileView(profile: profile)
            }
        }
        .background { BackgroundSync(profile: profile) }
        .fullScreenCover(isPresented: Binding(
            get: { !profile.hasOnboarded },
            set: { _ in }
        )) {
            OnboardingView(profile: profile)
        }
    }
}
