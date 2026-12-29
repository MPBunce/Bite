import SwiftUI
import SwiftData
import UserNotifications

// MARK: - Meal times

extension FastingClock {
    /// When food was eaten, going by when it was logged. Entries logged for another day (filled in
    /// later or moved) say nothing about the time, and near-zero drinks like black coffee don't
    /// break a fast.
    static func mealTimes(_ entries: [FoodEntry]) -> [Date] {
        entries.filter { entry in
            Calendar.current.isDate(entry.createdAt, inSameDayAs: entry.date) && entry.nutrients.calories >= 10
        }
        .map(\.createdAt)
    }

    init?(profile: UserProfile, entries: [FoodEntry]) {
        guard let hours = profile.fasting.fastHours else { return nil }
        self.init(fastHours: hours, meals: Self.mealTimes(entries), startedAt: profile.fastStartedAt)
    }
}

/// Food entries from the last few weeks: enough for the timer, history and streak.
@MainActor
func recentFoodEntries(_ context: ModelContext, days: Int = 35) -> [FoodEntry] {
    let start = Date.now.startOfDay.adding(days: -days)
    return (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= start }))) ?? []
}

// MARK: - Profile settings

struct DietSection: View {
    @Bindable var profile: UserProfile

    var body: some View {
        Section {
            Picker("Diet", selection: Binding(get: { profile.diet }, set: { profile.apply($0) })) {
                ForEach(DietPlan.allCases) { plan in
                    // Custom is what you get by adjusting the numbers, not something to pick.
                    if plan != .custom || profile.diet == .custom { Text(plan.title).tag(plan) }
                }
            }
            Toggle("Count Net Carbs", isOn: $profile.useNetCarbs)
            Toggle("Whole Foods Only", isOn: $profile.wholeFoodsOnly)
            if !WholeFoodPlan.isOn(profile) {
                Button("Use the Whole-Food Plan") { WholeFoodPlan.apply(to: profile) }
            }
        } header: {
            Text("Diet")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text(profile.diet.detail)
                if profile.useNetCarbs { Text("Net carbs are carbs minus fiber.") }
                if profile.wholeFoodsOnly {
                    Text("Meat, fish, eggs, dairy, fruit and vegetables. Bread, pasta, rice, tortillas, processed foods and alcohol are flagged on your Today screen.")
                }
                if !WholeFoodPlan.isOn(profile) {
                    Text("The whole-food plan turns on Whole Foods Only and 16:8 fasting, and keeps you in a calorie deficit.")
                }
            }
        }
    }
}

/// Whole foods only, a calorie deficit and an 8-hour eating window, in one tap.
enum WholeFoodPlan {
    static func apply(to profile: UserProfile) {
        profile.wholeFoodsOnly = true
        if profile.fasting == .off { profile.fasting = .sixteenEight }
        if profile.weeklyGoal >= 0 { profile.weeklyGoal = -1 }
        if profile.diet == .keto || profile.diet == .custom { profile.apply(.highProtein) }
    }

    static func isOn(_ profile: UserProfile) -> Bool {
        profile.wholeFoodsOnly && profile.fasting != .off && profile.weeklyGoal < 0
    }
}

struct FastingSection: View {
    @Bindable var profile: UserProfile
    @AppStorage(FastingAlerts.enabledKey) private var alerts = false
    @State private var permissionDenied = false
    @Environment(\.modelContext) private var context

    var body: some View {
        Section {
            Picker("Fasting", selection: Binding(get: { profile.fasting }, set: {
                profile.fasting = $0
                FastingAlerts.update(profile: profile, context: context)
            })) {
                ForEach(FastingPlan.allCases) { Text($0.title).tag($0) }
            }
            if profile.fasting == .fiveTwo {
                ForEach(lowDayOrder, id: \.self) { day in
                    Toggle(Calendar.current.weekdaySymbols[day], isOn: lowDay(day))
                }
            } else if profile.fasting != .off {
                Toggle("Notify Me", isOn: Binding(get: { alerts }, set: { on in
                    alerts = on
                    Task {
                        if on, !(await Reminders.requestPermission()) {
                            permissionDenied = true
                            alerts = false
                        }
                        FastingAlerts.update(profile: profile, context: context)
                    }
                }))
            }
        } header: {
            Text("Intermittent Fasting")
        } footer: {
            if permissionDenied {
                Text("Notifications are turned off for Bite. Turn them on in Settings.")
            } else if profile.fasting == .fiveTwo {
                Text("\(profile.fasting.detail) Your goal on low days is \(profile.lowDayCalories) calories.")
            } else if profile.fasting != .off {
                Text("\(profile.fasting.detail) The timer starts from the last food you log\(alerts ? ", and Bite tells you when your fast is done and when your eating window is about to close" : "").")
            } else {
                Text("Time your meals with 16:8, 18:6, 20:4, one meal a day or 5:2.")
            }
        }
    }

    /// Monday first.
    private var lowDayOrder: [Int] { [1, 2, 3, 4, 5, 6, 0] }

    private func lowDay(_ day: Int) -> Binding<Bool> {
        Binding(get: { profile.fastingLowDays.contains(day) }, set: { on in
            var days = profile.fastingLowDays
            if on { days.insert(day) } else { days.remove(day) }
            profile.fastingLowDays = days
        })
    }
}

// MARK: - Today cards

struct FastingCard: View {
    let profile: UserProfile
    @Query private var entries: [FoodEntry]
    @Environment(PlusStore.self) private var plus
    @Environment(\.modelContext) private var context
    @State private var showingPaywall = false

    init(profile: UserProfile) {
        self.profile = profile
        let start = Date.now.startOfDay.adding(days: -35)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start })
    }

    var body: some View {
        if profile.fasting == .fiveTwo {
            fiveTwo
        } else if let clock = FastingClock(profile: profile, entries: entries) {
            TimelineView(.periodic(from: .now, by: 30)) { timeline in
                timer(clock, now: timeline.date)
            }
            .onChange(of: entries.count) { FastingAlerts.update(profile: profile, context: context) }
            .sheet(isPresented: $showingPaywall) { PlusPaywallView() }
        }
    }

    private func timer(_ clock: FastingClock, now: Date) -> some View {
        let state = clock.state(at: now)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Fasting · \(profile.fasting.title)", systemImage: "timer")
                    .font(.headline).foregroundStyle(.teal)
                Spacer()
                historyButton(streak: clock.streak(at: now))
            }
            HStack(spacing: 16) {
                ZStack {
                    RingView(progress: progress(state, now: now), color: .teal, lineWidth: 8)
                    Image(systemName: icon(state)).font(.title3).foregroundStyle(.teal)
                }
                .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text(headline(state, now: now)).font(.title3.bold()).monospacedDigit()
                    Text(subtitle(state, now: now)).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            if showsStartButton(state) {
                Button {
                    profile.fastStartedAt = .now
                    FastingAlerts.update(profile: profile, context: context)
                } label: {
                    Label("Start Fast Now", systemImage: "play.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).tint(.teal)
            }
        }
        .card()
    }

    private var fiveTwo: some View {
        let today = profile.isLowCalorieDay(.now)
        let next = (1...7).map { Date.now.startOfDay.adding(days: $0) }.first(where: profile.isLowCalorieDay)
        return HStack {
            Label("5:2", systemImage: "timer").font(.headline).foregroundStyle(.teal)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(today ? "Low-calorie day" : "Normal day").font(.subheadline.weight(.semibold))
                Text(today ? "Goal \(profile.lowDayCalories) cal"
                     : next.map { "Next low day: \($0.formatted(.dateTime.weekday(.wide)))" } ?? "Pick low days in Profile")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .card()
    }

    @ViewBuilder private func historyButton(streak: Int) -> some View {
        if plus.isPlus {
            NavigationLink { FastingHistoryView(profile: profile) } label: {
                Text(streak > 0 ? "🔥 \(streak)" : "History").font(.subheadline.weight(.semibold))
            }
        } else {
            Button { showingPaywall = true } label: {
                HStack(spacing: 4) { Text("History"); PlusBadge() }.font(.subheadline)
            }
        }
    }

    private func showsStartButton(_ state: FastingClock.State) -> Bool {
        switch state {
        case .notStarted, .eating: true
        case .fasting: false
        }
    }

    private func progress(_ state: FastingClock.State, now: Date) -> Double {
        switch state {
        case .notStarted: 0
        case .fasting(let start, let goal): now.timeIntervalSince(start) / goal.timeIntervalSince(start)
        case .eating(let opened, let closes): now.timeIntervalSince(opened) / closes.timeIntervalSince(opened)
        }
    }

    private func icon(_ state: FastingClock.State) -> String {
        switch state {
        case .notStarted: "moon.zzz"
        case .fasting: "moon.fill"
        case .eating: "fork.knife"
        }
    }

    private func headline(_ state: FastingClock.State, now: Date) -> String {
        switch state {
        case .notStarted: "Not fasting yet"
        case .fasting(let start, let goal):
            now >= goal ? "Fast complete · \(duration(now.timeIntervalSince(start)))"
                : "Fasting \(duration(now.timeIntervalSince(start)))"
        case .eating(_, let closes): "Eating window · \(duration(closes.timeIntervalSince(now))) left"
        }
    }

    private func subtitle(_ state: FastingClock.State, now: Date) -> String {
        switch state {
        case .notStarted: "Log food or start a fast to begin the timer."
        case .fasting(_, let goal):
            now >= goal ? "Eat whenever you're ready." : "\(duration(goal.timeIntervalSince(now))) to go · done at \(goal.formatted(date: .omitted, time: .shortened))"
        case .eating(_, let closes): "Closes at \(closes.formatted(date: .omitted, time: .shortened))"
        }
    }
}

/// "5h 12m".
func duration(_ seconds: TimeInterval) -> String {
    let minutes = max(0, Int(seconds / 60))
    return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
}

/// Today's foods that break the whole-food rule.
struct WholeFoodsCard: View {
    let foods: [FoodEntry]

    var body: some View {
        let off = foods.compactMap { entry -> (String, String)? in
            if case .off(let reason) = WholeFoods.verdict(for: entry.name) { return (entry.name, reason) }
            return nil
        }
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Whole Foods", systemImage: "leaf.fill").font(.headline).foregroundStyle(.green)
                Spacer()
                Text(foods.isEmpty ? "Nothing logged yet" : off.isEmpty ? "All on plan today" : "\(off.count) off plan")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(off.isEmpty ? Color.secondary : Color.orange)
            }
            ForEach(Array(off.enumerated()), id: \.offset) { _, item in
                HStack {
                    Text(item.0).lineLimit(1)
                    Spacer()
                    Text(item.1).font(.caption).foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
        }
        .card()
    }
}

// MARK: - History (Plus)

struct FastingHistoryView: View {
    let profile: UserProfile
    @Query private var entries: [FoodEntry]

    init(profile: UserProfile) {
        self.profile = profile
        let start = Date.now.startOfDay.adding(days: -35)
        _entries = Query(filter: #Predicate<FoodEntry> { $0.date >= start })
    }

    var body: some View {
        let clock = FastingClock(profile: profile, entries: entries)
        let fasts = clock?.fasts ?? []
        List {
            if let clock {
                Section {
                    LabeledContent("Streak", value: "\(clock.streak()) \(clock.streak() == 1 ? "fast" : "fasts")")
                    if !fasts.isEmpty {
                        LabeledContent("Average", value: duration(fasts.map(\.hours).reduce(0, +) / Double(fasts.count) * 3600))
                        LabeledContent("Longest", value: duration((fasts.map(\.hours).max() ?? 0) * 3600))
                        LabeledContent("Reached \(Int(clock.fastHours))h", value: "\(fasts.filter(clock.reachedGoal).count) of \(fasts.count)")
                    }
                } footer: {
                    Text("Worked out from when you logged food over the last 5 weeks. Gaps of 12 hours or more count as fasts.")
                }
                Section("Fasts") {
                    if fasts.isEmpty { Text("No fasts yet.").foregroundStyle(.secondary) }
                    ForEach(fasts, id: \.self) { fast in
                        HStack {
                            Image(systemName: clock.reachedGoal(fast) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(clock.reachedGoal(fast) ? .teal : .secondary)
                            VStack(alignment: .leading) {
                                Text(fast.end.formatted(.dateTime.weekday(.wide).month().day()))
                                Text("\(fast.start.formatted(date: .omitted, time: .shortened)) – \(fast.end.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(duration(fast.hours * 3600)).monospacedDigit()
                        }
                    }
                }
            }
        }
        .navigationTitle("Fasting History")
    }
}

// MARK: - Notifications

/// "Fast complete" and "eating window closes soon", kept to the one coming up next.
enum FastingAlerts {
    static let enabledKey = "fasting.alerts"
    private static let ids = ["fasting-done", "fasting-window"]

    @MainActor
    static func update(profile: UserProfile, context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: ids)
        guard UserDefaults.standard.bool(forKey: enabledKey),
              let clock = FastingClock(profile: profile, entries: recentFoodEntries(context, days: 2)) else { return }
        let content = UNMutableNotificationContent()
        content.title = "Bite"
        content.sound = .default
        let fire: Date, id: String
        switch clock.state() {
        case .notStarted: return
        case .fasting(_, let goal):
            content.body = "You've reached your \(Int(clock.fastHours))-hour fast. Nice work!"
            fire = goal; id = ids[0]
        case .eating(_, let closes):
            content.body = "Your eating window closes in 30 minutes."
            fire = closes.addingTimeInterval(-30 * 60); id = ids[1]
        }
        guard fire > .now else { return }
        center.add(UNNotificationRequest(identifier: id, content: content,
                                         trigger: UNTimeIntervalNotificationTrigger(timeInterval: fire.timeIntervalSinceNow, repeats: false)))
    }
}
