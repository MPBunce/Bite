import SwiftUI
import SwiftData

struct OnboardingView: View {
    @Bindable var profile: UserProfile
    @Environment(\.modelContext) private var context

    private enum Direction: CaseIterable {
        case lose, maintain, gain
        var title: String {
            switch self { case .lose: "Lose weight"; case .maintain: "Maintain weight"; case .gain: "Gain weight" }
        }
        var icon: String {
            switch self { case .lose: "arrow.down.right"; case .maintain: "equal"; case .gain: "arrow.up.right" }
        }
    }

    private enum Step { case welcome, goal, body, weight, activity, pace, summary }

    @State private var stepIndex = 0
    @State private var direction: Direction = .lose
    @State private var weightText = ""
    @State private var goalWeightText = ""

    private var steps: [Step] {
        direction == .maintain
            ? [.welcome, .goal, .body, .weight, .activity, .summary]
            : [.welcome, .goal, .body, .weight, .activity, .pace, .summary]
    }

    private var step: Step { steps[stepIndex] }

    var body: some View {
        VStack(spacing: 0) {
            if stepIndex > 0 {
                HStack {
                    Button { withAnimation { stepIndex -= 1 } } label: {
                        Image(systemName: "chevron.left").font(.title3.weight(.semibold))
                    }
                    ProgressView(value: Double(stepIndex), total: Double(steps.count - 1))
                        .padding(.horizontal)
                }
                .padding()
            }

            ScrollView {
                content
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .id(stepIndex)
                    .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                            removal: .opacity))
            }
            .scrollDismissesKeyboard(.interactively)

            Button(action: next) {
                Text(step == .summary ? "Start Tracking" : step == .welcome ? "Get Started" : "Continue")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(!canContinue)
            .padding(24)
        }
        .onAppear {
            weightText = profile.weightUnit.number(profile.currentWeight)
            goalWeightText = profile.weightUnit.number(profile.goalWeight)
        }
        .interactiveDismissDisabled()
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome:
            VStack(alignment: .leading, spacing: 16) {
                Image(systemName: "fork.knife.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(.tint)
                    .padding(.top, 60)
                Text("Welcome to Bite").font(.largeTitle.bold())
                Text("Track what you eat, hit your macros, and reach your goal weight. Let's set a daily calorie goal that fits you. It takes about a minute.")
                    .font(.title3).foregroundStyle(.secondary)
            }

        case .goal:
            VStack(alignment: .leading, spacing: 16) {
                title("What's your goal?")
                ForEach(Direction.allCases, id: \.self) { d in
                    choice(d.title, icon: d.icon, selected: direction == d) { direction = d }
                }
            }

        case .body:
            VStack(alignment: .leading, spacing: 20) {
                title("Tell us about yourself", subtitle: "We use this to estimate how many calories you burn.")
                Picker("Sex", selection: $profile.sex) {
                    ForEach(Sex.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Stepper("Age: \(profile.age)", value: $profile.age, in: 13...100)
                    .font(.headline)
                HeightPicker(heightInches: $profile.heightInches, metric: profile.weightUnit == .kg).font(.headline)
            }

        case .weight:
            VStack(alignment: .leading, spacing: 20) {
                title("Your weight")
                Picker("Units", selection: weightUnitBinding) {
                    ForEach(WeightUnit.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                weightField("Current weight", text: $weightText)
                if direction != .maintain {
                    weightField("Goal weight", text: $goalWeightText)
                    if let warning = goalWarning {
                        Label(warning, systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(.orange)
                    }
                }
            }

        case .activity:
            VStack(alignment: .leading, spacing: 16) {
                title("How active are you?", subtitle: "Not counting workouts. You'll log those separately.")
                ForEach(ActivityLevel.allCases) { level in
                    choice(level.title, detail: level.detail, icon: level.icon,
                           selected: profile.activity == level) { profile.activity = level }
                }
            }

        case .pace:
            VStack(alignment: .leading, spacing: 16) {
                title("How fast?", subtitle: "Slower goals are easier to stick with.")
                ForEach(direction == .lose ? WeeklyGoal.loseOptions : WeeklyGoal.gainOptions, id: \.self) { v in
                    choice(WeeklyGoal.label(v, unit: profile.weightUnit), icon: v == -2 ? "hare.fill" : "tortoise.fill",
                           selected: profile.weeklyGoal == v) { profile.weeklyGoal = v }
                }
            }

        case .summary:
            VStack(spacing: 20) {
                title("Your daily goal")
                ZStack {
                    RingView(progress: 1, color: .accentColor, lineWidth: 18)
                    VStack {
                        Text(profile.calorieGoal.formatted())
                            .font(.system(size: 52, weight: .bold, design: .rounded))
                        Text("calories / day").foregroundStyle(.secondary)
                    }
                }
                .frame(width: 220, height: 220)
                .frame(maxWidth: .infinity)

                HStack {
                    macro("Carbs", profile.carbsGoal, Theme.carbs)
                    macro("Fat", profile.fatGoal, Theme.fat)
                    macro("Protein", profile.proteinGoal, Theme.protein)
                }
                Text(summaryText)
                    .font(.subheadline).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                SourcesButton(label: "How this is calculated")
                    .frame(maxWidth: .infinity)
            }
        }
    }

    // MARK: - Logic

    private var goalWarning: String? {
        guard let current = enteredPounds(weightText), let goal = enteredPounds(goalWeightText) else { return nil }
        if direction == .lose && goal >= current { return "Goal should be below your current weight." }
        if direction == .gain && goal <= current { return "Goal should be above your current weight." }
        return nil
    }

    private var canContinue: Bool {
        guard step == .weight else { return true }
        guard (enteredPounds(weightText) ?? 0) > 50 else { return false }
        return direction == .maintain || ((enteredPounds(goalWeightText) ?? 0) > 50 && goalWarning == nil)
    }

    private var summaryText: String {
        if profile.weeklyGoal == 0 { return "This keeps you at \(profile.weightUnit.format(profile.currentWeight)). You can change it anytime in Me." }
        let weeks = abs(profile.currentWeight - profile.goalWeight) / abs(profile.weeklyGoal)
        let date = Date.now.adding(days: Int(weeks * 7))
        return "At \(profile.weightUnit.format(abs(profile.weeklyGoal)))/week you could reach \(profile.weightUnit.format(profile.goalWeight)) around \(date.formatted(.dateTime.month(.wide).day().year())). You can change this anytime in Me."
    }

    /// Typed text (in the chosen unit) → pounds.
    private func enteredPounds(_ text: String) -> Double? {
        text.doubleValue.map(profile.weightUnit.toPounds)
    }

    /// Switching lb ↔ kg converts whatever was already typed.
    private var weightUnitBinding: Binding<WeightUnit> {
        Binding(get: { profile.weightUnit }, set: { newUnit in
            let current = enteredPounds(weightText)
            let goal = enteredPounds(goalWeightText)
            profile.weightUnit = newUnit
            if let current { weightText = newUnit.number(current) }
            if let goal { goalWeightText = newUnit.number(goal) }
        })
    }

    private func next() {
        switch step {
        case .goal:
            switch direction {
            case .maintain: profile.weeklyGoal = 0
            case .lose where profile.weeklyGoal >= 0: profile.weeklyGoal = -1
            case .gain where profile.weeklyGoal <= 0: profile.weeklyGoal = 0.5
            default: break
            }
        case .weight:
            let weight = enteredPounds(weightText) ?? profile.currentWeight
            profile.currentWeight = weight
            profile.startWeight = weight
            profile.goalWeight = direction == .maintain ? weight : (enteredPounds(goalWeightText) ?? weight)
        case .summary:
            context.insert(WeightEntry(date: .now, pounds: profile.currentWeight))
            profile.hasOnboarded = true
            return
        default: break
        }
        withAnimation { stepIndex = min(stepIndex + 1, steps.count - 1) }
    }

    // MARK: - Pieces

    private func title(_ text: String, subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text).font(.largeTitle.bold())
            if let subtitle { Text(subtitle).foregroundStyle(.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 8)
    }

    private func choice(_ title: String, detail: String? = nil, icon: String,
                        selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.title2).frame(width: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    if let detail { Text(detail).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer()
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(selected ? Color.accentColor : .secondary)
            }
            .padding()
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.12) : Color(.secondarySystemBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(selected ? Color.accentColor : .clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    private func weightField(_ label: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.headline)
            HStack {
                TextField("0", text: text)
                    .keyboardType(.decimalPad)
                    .font(.system(size: 34, weight: .semibold, design: .rounded))
                Text(profile.weightUnit.symbol).font(.title2).foregroundStyle(.secondary)
            }
            .padding()
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
        }
    }

    private func macro(_ name: String, _ grams: Double, _ color: Color) -> some View {
        VStack {
            Text(grams.grams).font(.title3.bold()).foregroundStyle(color)
            Text(name).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}
