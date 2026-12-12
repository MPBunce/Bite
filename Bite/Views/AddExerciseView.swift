import SwiftUI
import SwiftData

struct AddExerciseView: View {
    let date: Date
    let weightLbs: Double

    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var results: [ExerciseCatalog.Activity] {
        let q = search.trimmed.lowercased()
        return q.isEmpty ? ExerciseCatalog.activities
            : ExerciseCatalog.activities.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        ExerciseLogForm(activity: nil, date: date, weightLbs: weightLbs) { dismiss() }
                    } label: {
                        Label("Custom Exercise", systemImage: "square.and.pencil")
                    }
                }
                Section("Cardio & Strength") {
                    ForEach(results) { activity in
                        NavigationLink {
                            ExerciseLogForm(activity: activity, date: date, weightLbs: weightLbs) { dismiss() }
                        } label: {
                            Label(activity.name, systemImage: activity.icon)
                        }
                    }
                }
            }
            .searchable(text: $search, prompt: "Search exercises")
            .navigationTitle("Add Exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}

struct ExerciseLogForm: View {
    let activity: ExerciseCatalog.Activity?
    let date: Date
    let weightLbs: Double
    let onComplete: () -> Void

    @Environment(\.modelContext) private var context
    @Query private var profiles: [UserProfile]
    private var weightUnit: WeightUnit { profiles.first?.weightUnit ?? .lb }
    @State private var name = ""
    @State private var minutesText = "30"
    @State private var caloriesText = ""
    @State private var caloriesEdited = false

    private var minutes: Int { Int(minutesText.doubleValue ?? 0) }

    private var estimated: Double? {
        guard let activity else { return nil }
        return ExerciseCatalog.calories(met: activity.met, minutes: minutes, weightLbs: weightLbs)
    }

    private var isValid: Bool {
        minutes > 0 && (caloriesText.doubleValue ?? 0) > 0 && (activity != nil || !name.trimmed.isEmpty)
    }

    var body: some View {
        Form {
            Section {
                if let activity {
                    Label(activity.name, systemImage: activity.icon).font(.headline)
                } else {
                    TextField("Exercise name", text: $name)
                }
                NumberField(title: "Duration", text: $minutesText, unit: "min")
                NumberField(title: "Calories Burned", text: Binding(
                    get: { caloriesText },
                    set: { caloriesText = $0; caloriesEdited = true }
                ), unit: "cal")
            } footer: {
                if activity != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Estimated from your weight (\(weightUnit.format(weightLbs))) using the Compendium of Physical Activities. You can override it.")
                        SourcesButton()
                    }
                }
            }
        }
        .navigationTitle("Log Exercise")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: updateEstimate)
        .onChange(of: minutesText) { updateEstimate() }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Add", action: save).bold().disabled(!isValid)
            }
        }
    }

    private func updateEstimate() {
        guard !caloriesEdited, let estimated else { return }
        caloriesText = estimated.kcal.replacingOccurrences(of: ",", with: "")
    }

    private func save() {
        context.insert(ExerciseEntry(date: date,
                                     name: activity?.name ?? name.trimmed,
                                     minutes: minutes,
                                     caloriesBurned: caloriesText.doubleValue ?? 0))
        onComplete()
    }
}
