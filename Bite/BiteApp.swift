import SwiftUI
import SwiftData

@main
struct BiteApp: App {
    @State private var appState = AppState()
    @State private var plus = PlusStore()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
                .environment(plus)
                .task { await plus.start() }
        }
        .modelContainer(for: [
            Food.self,
            FoodEntry.self,
            ExerciseEntry.self,
            WaterEntry.self,
            WeightEntry.self,
            UserProfile.self,
            SavedMeal.self,
        ])
    }
}

/// Shared UI state: the day the diary is looking at.
@Observable
final class AppState {
    var selectedDate: Date = .now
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
        .task { FoodSeeder.seedIfNeeded(context) }
    }
}

struct MainTabView: View {
    @Bindable var profile: UserProfile

    var body: some View {
        TabView {
            Tab("Dashboard", systemImage: "chart.pie.fill") {
                DashboardView(profile: profile)
            }
            Tab("Diary", systemImage: "book.closed.fill") {
                DiaryView(profile: profile)
            }
            Tab("Progress", systemImage: "chart.line.uptrend.xyaxis") {
                ProgressScreen(profile: profile)
            }
            Tab("Me", systemImage: "person.crop.circle.fill") {
                ProfileView(profile: profile)
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { !profile.hasOnboarded },
            set: { _ in }
        )) {
            OnboardingView(profile: profile)
        }
    }
}
