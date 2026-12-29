import SwiftUI
import SwiftData

struct ProfileView: View {
    @Bindable var profile: UserProfile
    @State private var showingPaywall = false
    @AppStorage("appearance") private var appearance: AppAppearance = .system
    @State private var showingLogWeight = false
    @State private var iCloudSync = SharedStore.iCloudEnabled
    @Environment(HealthManager.self) private var health
    @Environment(\.modelContext) private var context

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 4) {
                        Text("Daily Calorie Goal").font(.subheadline).foregroundStyle(.secondary)
                        Text(profile.calorieGoal.formatted())
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                        Text("Maintenance ≈ \(profile.maintenanceCalories.kcal) cal · BMR \(profile.bmr.kcal)")
                            .font(.caption).foregroundStyle(.secondary)
                        SourcesButton(label: "How this is calculated").padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }

                Section("Goal") {
                    Picker("Weekly Goal", selection: $profile.weeklyGoal) {
                        ForEach(WeeklyGoal.all, id: \.self) {
                            Text(WeeklyGoal.label($0, unit: profile.weightUnit)).tag($0)
                        }
                    }
                    HStack {
                        Text("Goal Weight")
                        Spacer()
                        TextField(profile.weightUnit.symbol, value: goalWeightInUnit,
                                  format: .number.precision(.fractionLength(0...1)))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(maxWidth: 80)
                        Text(profile.weightUnit.symbol).foregroundStyle(.secondary)
                    }
                    Picker("Activity Level", selection: $profile.activity) {
                        ForEach(ActivityLevel.allCases) { Text($0.title).tag($0) }
                    }
                }

                Section("About You") {
                    Picker("Sex", selection: $profile.sex) {
                        ForEach(Sex.allCases) { Text($0.title).tag($0) }
                    }
                    Stepper("Age: \(profile.age)", value: $profile.age, in: 13...100)
                    HeightPicker(heightInches: $profile.heightInches, metric: profile.weightUnit == .kg)
                    Button { showingLogWeight = true } label: {
                        LabeledContent("Current Weight") {
                            HStack(spacing: 6) {
                                Text(profile.weightUnit.format(profile.currentWeight))
                                Image(systemName: "pencil.circle.fill").foregroundStyle(.tint)
                            }
                        }
                    }
                    .tint(.primary)
                }

                Section {
                    Toggle("Set Calories Manually", isOn: $profile.useCustomCalories)
                    if profile.useCustomCalories {
                        Stepper("\(profile.customCalories) cal", value: $profile.customCalories,
                                in: 1000...6000, step: 50)
                    }
                } footer: {
                    Text("By default your goal is calculated with the Mifflin-St Jeor equation from your stats, activity level and weekly goal.")
                }

                DietSection(profile: profile)

                Section {
                    macroStepper(profile.useNetCarbs ? "Net Carbs" : "Carbs", $profile.carbsPercent, grams: profile.carbsGoal, Theme.carbs)
                    macroStepper("Fat", $profile.fatPercent, grams: profile.fatGoal, Theme.fat)
                    macroStepper("Protein", $profile.proteinPercent, grams: profile.proteinGoal, Theme.protein)
                } header: {
                    Text("Macronutrient Goals")
                } footer: {
                    if profile.macroPercentTotal != 100 {
                        Label("Macros add up to \(profile.macroPercentTotal)%. They should total 100%.",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }

                Section {
                    Stepper(value: $profile.fiberGoal, in: 10...70, step: 1) {
                        LabeledContent("Fiber (at least)", value: "\(Int(profile.fiberGoal))g")
                    }
                    Stepper(value: $profile.sugarGoal, in: 10...150, step: 5) {
                        LabeledContent("Sugar (at most)", value: "\(Int(profile.sugarGoal))g")
                    }
                    Stepper(value: $profile.sodiumGoal, in: 1000...5000, step: 100) {
                        LabeledContent("Sodium (at most)", value: "\(Int(profile.sodiumGoal).formatted()) mg")
                    }
                } header: {
                    Text("Nutrient Goals")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Common guidelines: 25–38 g fiber, under 50 g sugar and 2,300 mg sodium a day.")
                        SourcesButton()
                    }
                }

                Section {
                    Toggle("Calorie Target per Meal", isOn: $profile.mealTargetsEnabled)
                    if profile.mealTargetsEnabled {
                        ForEach(Array(Meal.allCases.enumerated()), id: \.element) { index, meal in
                            Stepper(value: mealPercent(index), in: 0...100, step: 5) {
                                HStack {
                                    Label(meal.title, systemImage: meal.icon)
                                    Spacer()
                                    Text("\(profile.mealTargetPercents[index])% · \(profile.mealTarget(meal, on: .now).formatted()) cal")
                                        .foregroundStyle(.secondary).monospacedDigit()
                                }
                            }
                        }
                    }
                } header: {
                    Text("Meal Targets")
                } footer: {
                    let total = profile.mealTargetPercents.reduce(0, +)
                    if profile.mealTargetsEnabled && total != 100 {
                        Label("Meals add up to \(total)%. They should total 100%.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Shows a target next to each meal in your Diary.")
                    }
                }


                FastingSection(profile: profile)
                Section("Water") {
                    Stepper(value: waterGoalInUnit,
                            in: profile.waterUnit.glass...profile.waterUnit.fromCups(20),
                            step: profile.waterUnit.glass) {
                        Text("\(profile.waterUnit.format(profile.waterGoal)) per day")
                            .monospacedDigit()
                    }
                }

                Section("Appearance") {
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppAppearance.allCases) { option in
                            Label(option.title, systemImage: option.icon).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                Section {
                    Picker("Weight & Height", selection: $profile.weightUnit) {
                        ForEach(WeightUnit.allCases) { Text($0.title).tag($0) }
                    }
                    Picker("Water", selection: $profile.waterUnit) {
                        ForEach(WaterUnit.allCases) { Text($0.title).tag($0) }
                    }
                    .onChange(of: profile.waterUnitRaw) {
                        // Snap the goal to whole glasses: 8 cups → 2,000 ml rather than 1,893 ml.
                        let unit = profile.waterUnit
                        let glasses = (unit.fromCups(profile.waterGoal) / unit.glass).rounded()
                        profile.waterGoal = unit.toCups(max(1, glasses) * unit.glass)
                    }
                } header: {
                    Text("Units")
                } footer: {
                    Text("Switching units only changes how things are shown. Your logged history is converted, not lost.")
                }

                Section {
                    if health.isAvailable {
                        Toggle(isOn: Binding(
                            get: { health.isEnabled },
                            set: { on in
                                if on { Task { await health.enable() } } else { health.isEnabled = false }
                            })) {
                            Label("Apple Health", systemImage: "heart.fill")
                        }
                        if health.isEnabled {
                            Button("Import Workouts & Weigh-ins Now", systemImage: "arrow.down.circle") {
                                Task { await health.importFromHealth(context: context, profile: profile) }
                            }
                            Toggle(isOn: Binding(
                                get: { profile.useActivityCalories },
                                set: { on in
                                    profile.useActivityCalories = on
                                    if on {
                                        Task {
                                            await health.enable() // asks for steps/active energy if new
                                            await health.importFromHealth(context: context, profile: profile)
                                        }
                                    } else {
                                        health.clearActivity(context: context)
                                    }
                                })) {
                                Label("Count Steps & Activity", systemImage: "figure.walk")
                            }
                        }
                    } else {
                        Label("Apple Health isn't available on this device", systemImage: "heart.slash")
                            .foregroundStyle(.secondary)
                    }
                    Toggle(isOn: Binding(
                        get: { iCloudSync },
                        set: { iCloudSync = $0; SharedStore.iCloudEnabled = $0 })) {
                        Label("iCloud Sync", systemImage: "icloud")
                    }
                    if iCloudSync != SharedStore.isUsingICloud {
                        Text(iCloudSync
                             ? "Close and reopen Bite to start syncing. If it doesn't turn on, check you're signed in to iCloud in Settings."
                             : "Close and reopen Bite to stop syncing. Your data stays on this iPhone.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                    NavigationLink {
                        RemindersView()
                    } label: {
                        Label("Reminders", systemImage: "bell.badge")
                    }
                } header: {
                    Text("Connections")
                } footer: {
                    Text("iCloud Sync keeps your diary on all your devices and safe if you lose your phone. With Apple Health on, Bite saves the food, water and weight you log, and imports workouts and weigh-ins from your Watch, scale or other apps. Count Steps & Activity adds the active calories your iPhone or Watch measures to your daily budget, and sets your base goal from a resting baseline so nothing is counted twice.")
                }
                .alert("Apple Health", isPresented: Binding(
                    get: { health.errorMessage != nil }, set: { if !$0 { health.errorMessage = nil } }
                )) {
                    Button("OK", role: .cancel) {}
                } message: {
                    Text(health.errorMessage ?? "")
                }

                PlusSection(profile: profile, showingPaywall: $showingPaywall)

                Section {
                    NavigationLink("My Foods") { MyFoodsView() }
                    NavigationLink { SourcesView(inSheet: false) } label: {
                        Label("Sources & Health Info", systemImage: "book.pages")
                    }
                    Button("Redo Setup") { profile.hasOnboarded = false }
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle("Me")
            .sheet(isPresented: $showingLogWeight) { LogWeightView(profile: profile) }
            .sheet(isPresented: $showingPaywall) { PlusPaywallView() }
        }
    }

    private func mealPercent(_ index: Int) -> Binding<Int> {
        Binding(get: { profile.mealTargetPercents[index] },
                set: { value in
                    var all = profile.mealTargetPercents
                    all[index] = value
                    profile.mealTargetPercents = all
                })
    }

    private var goalWeightInUnit: Binding<Double> {
        Binding(get: { profile.weightUnit.fromPounds(profile.goalWeight) },
                set: { profile.goalWeight = profile.weightUnit.toPounds($0) })
    }

    /// Snaps to whole "glasses" so ml steps land on 250, 500, … instead of 236.6, 473.2, …
    private var waterGoalInUnit: Binding<Double> {
        let unit = profile.waterUnit
        return Binding(get: { (unit.fromCups(profile.waterGoal) / unit.glass).rounded() * unit.glass },
                       set: { profile.waterGoal = unit.toCups($0) })
    }

    private func macroStepper(_ name: String, _ value: Binding<Int>, grams: Double, _ color: Color) -> some View {
        Stepper(value: value, in: 0...100, step: 5) {
            HStack {
                Circle().fill(color).frame(width: 10, height: 10)
                Text(name)
                Spacer()
                Text("\(value.wrappedValue)% · \(grams.grams)")
                    .foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
}

struct HeightPicker: View {
    @Binding var heightInches: Double
    /// Show centimeters instead of feet + inches (follows the weight unit).
    var metric = false

    private var feet: Binding<Int> {
        Binding(get: { Int(heightInches.rounded()) / 12 },
                set: { heightInches = Double($0 * 12 + Int(heightInches.rounded()) % 12) })
    }

    private var inches: Binding<Int> {
        Binding(get: { Int(heightInches.rounded()) % 12 },
                set: { heightInches = Double((Int(heightInches.rounded()) / 12) * 12 + $0) })
    }

    private var centimeters: Binding<Int> {
        Binding(get: { Int((heightInches * 2.54).rounded()) },
                set: { heightInches = Double($0) / 2.54 })
    }

    var body: some View {
        HStack {
            Text("Height")
            Spacer()
            if metric {
                Picker("Centimeters", selection: centimeters) {
                    ForEach(120...230, id: \.self) { Text("\($0) cm").tag($0) }
                }
                .labelsHidden()
            } else {
                Picker("Feet", selection: feet) {
                    ForEach(3...7, id: \.self) { Text("\($0) ft").tag($0) }
                }
                .labelsHidden()
                Picker("Inches", selection: inches) {
                    ForEach(0...11, id: \.self) { Text("\($0) in").tag($0) }
                }
                .labelsHidden()
            }
        }
    }
}
