import SwiftUI

/// Where every calculation and recommendation in Bite comes from (App Store guideline 1.4.1).
struct SourcesView: View {
    /// False when pushed onto an existing NavigationStack (Me tab) rather than shown as a sheet.
    var inSheet = true
    @Environment(\.dismiss) private var dismiss

    private struct Source: Identifiable {
        let title: String
        let detail: String
        let url: String
        var id: String { url }
    }

    private struct Topic: Identifiable {
        let title: String
        let summary: String
        let sources: [Source]
        var id: String { title }
    }

    private let topics: [Topic] = [
        Topic(title: "Calorie Goal",
              summary: "Your resting calories (BMR) use the Mifflin-St Jeor equation from your sex, age, height and weight. Maintenance multiplies BMR by an activity factor: 1.2 (not very active), 1.375 (lightly active), 1.55 (active) or 1.725 (very active).",
              sources: [
                Source(title: "Mifflin MD, St Jeor ST, et al. A new predictive equation for resting energy expenditure in healthy individuals.",
                       detail: "American Journal of Clinical Nutrition, 1990;51(2):241–247",
                       url: "https://pubmed.ncbi.nlm.nih.gov/2305711/"),
                Source(title: "Human Energy Requirements: physical activity levels",
                       detail: "FAO / WHO / UNU Expert Consultation, 2004",
                       url: "https://www.fao.org/4/y5686e/y5686e00.htm"),
              ]),
        Topic(title: "Weekly Weight Goal",
              summary: "Bite uses the common estimate that about 3,500 calories equals 1 lb (0.45 kg) of body weight, so 1 lb a week is about 500 calories a day. Real change slows over time; the NIH Body Weight Planner models this more precisely. Goals never go below 1,200 calories a day (women) or 1,500 (men) unless you set them manually.",
              sources: [
                Source(title: "Body Weight Planner",
                       detail: "National Institute of Diabetes and Digestive and Kidney Diseases (NIH)",
                       url: "https://www.niddk.nih.gov/bwp"),
                Source(title: "Calorie counting made easy",
                       detail: "Harvard Health Publishing, Harvard Medical School",
                       url: "https://www.health.harvard.edu/staying-healthy/calorie-counting-made-easy"),
              ]),
        Topic(title: "Macros",
              summary: "Macro grams come from your calorie goal: carbs and protein have 4 calories per gram, fat has 9. The default split (50% carbs, 30% fat, 20% protein) is inside the ranges recommended for adults: 45–65% carbs, 20–35% fat, 10–35% protein.",
              sources: [
                Source(title: "Food energy: methods of analysis and conversion factors",
                       detail: "Food and Agriculture Organization of the United Nations, 2003",
                       url: "https://www.fao.org/4/y5022e/y5022e00.htm"),
                Source(title: "Dietary Reference Intakes for Energy, Carbohydrate, Fiber, Fat, Fatty Acids, Cholesterol, Protein, and Amino Acids",
                       detail: "National Academies of Sciences, Engineering, and Medicine, 2005",
                       url: "https://nap.nationalacademies.org/catalog/10490"),
              ]),
        Topic(title: "Fiber, Sugar and Sodium",
              summary: "Default goals: at least 30 g fiber (adults are advised 25–38 g), at most 50 g sugar (the Daily Value for added sugars) and at most 2,300 mg sodium.",
              sources: [
                Source(title: "Dietary Guidelines for Americans",
                       detail: "U.S. Department of Agriculture and Department of Health and Human Services",
                       url: "https://www.dietaryguidelines.gov/"),
                Source(title: "Daily Value on the Nutrition Facts Label",
                       detail: "U.S. Food and Drug Administration",
                       url: "https://www.fda.gov/food/nutrition-facts-label/daily-value-nutrition-and-supplement-facts-labels"),
              ]),
        Topic(title: "Exercise Calories",
              summary: "Workout estimates use MET values: calories = MET × body weight in kg × hours.",
              sources: [
                Source(title: "2024 Adult Compendium of Physical Activities",
                       detail: "Herrmann SD, et al. Journal of Sport and Health Science, 2024",
                       url: "https://pacompendium.com/"),
              ]),
        Topic(title: "Food Nutrition Data",
              summary: "Food search results come from these public databases. Values for packaged foods are supplied by manufacturers and may contain errors.",
              sources: [
                Source(title: "FoodData Central", detail: "U.S. Department of Agriculture",
                       url: "https://fdc.nal.usda.gov/"),
                Source(title: "Open Food Facts", detail: "Open Food Facts contributors",
                       url: "https://world.openfoodfacts.org/"),
              ]),
    ]

    var body: some View {
        if inSheet {
            NavigationStack {
                list.toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                }
            }
        } else {
            list
        }
    }

    private var list: some View {
            List {
                Section {
                    Label("Bite gives general estimates, not medical advice. Talk to a doctor or registered dietitian before changing your diet, especially if you are pregnant, under 18, or have a health condition.",
                          systemImage: "stethoscope")
                        .font(.subheadline)
                }
                ForEach(topics) { topic in
                    Section {
                        Text(topic.summary).font(.subheadline)
                        ForEach(topic.sources) { source in
                            if let url = URL(string: source.url) {
                                Link(destination: url) {
                                    HStack(alignment: .firstTextBaseline) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(source.title).font(.subheadline.weight(.medium))
                                            Text(source.detail).font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "arrow.up.right.square").foregroundStyle(.tint)
                                    }
                                }
                                .tint(.primary)
                            }
                        }
                    } header: {
                        Text(topic.title)
                    }
                }
            }
            .navigationTitle("Sources")
            .navigationBarTitleDisplayMode(.inline)
    }
}

/// A small "Sources" button that opens ``SourcesView``. Put it next to any number Bite calculates.
struct SourcesButton: View {
    var label = "Sources"
    @State private var showing = false

    var body: some View {
        Button { showing = true } label: {
            Label(label, systemImage: "info.circle").font(.caption.weight(.semibold))
        }
        .buttonStyle(.borderless)
        .accessibilityHint("Shows where Bite's calculations and recommendations come from")
        .sheet(isPresented: $showing) { SourcesView() }
    }
}
