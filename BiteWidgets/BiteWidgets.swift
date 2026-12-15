import WidgetKit
import SwiftUI
import AppIntents

private let brand = Color(red: 0.133, green: 0.722, blue: 0.459)
private let carbsColor = Color.cyan
private let fatColor = Color.purple
private let proteinColor = Color.orange

struct BiteEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

struct BiteProvider: TimelineProvider {
    func placeholder(in context: Context) -> BiteEntry {
        BiteEntry(date: .now, snapshot: .placeholder)
    }

    /// Reads today straight from the shared store; falls back to the app's last snapshot.
    @MainActor
    private func latest() -> WidgetSnapshot {
        WidgetSnapshot.refresh(from: SharedStore.shared.mainContext, reloadWidgets: false)
            ?? WidgetSnapshot.load() ?? .placeholder
    }

    func getSnapshot(in context: Context, completion: @escaping (BiteEntry) -> Void) {
        if context.isPreview {
            completion(BiteEntry(date: .now, snapshot: .placeholder))
            return
        }
        Task { @MainActor in completion(BiteEntry(date: .now, snapshot: latest().current())) }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BiteEntry>) -> Void) {
        Task { @MainActor in
            completion(timeline(from: latest()))
        }
    }

    private func timeline(from snapshot: WidgetSnapshot) -> Timeline<BiteEntry> {
        let now = Date.now
        let midnight = Calendar.current.startOfDay(for: now).addingTimeInterval(24 * 3600)
        // Show today's numbers now, then a fresh day at midnight. The app reloads us on every change.
        let entries = [
            BiteEntry(date: now, snapshot: snapshot.current(at: now)),
            BiteEntry(date: midnight, snapshot: snapshot.current(at: midnight)),
        ]
        return Timeline(entries: entries, policy: .after(midnight.addingTimeInterval(60)))
    }
}

@main
struct BiteWidgetsBundle: WidgetBundle {
    var body: some Widget {
        CaloriesWidget()
        QuickAddWidget()
    }
}

/// One tap to type in calories: opens Quick Add straight away. Made for the Lock Screen.
struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BiteQuickAdd", provider: BiteProvider()) { entry in
            QuickAddWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(BiteLink.quickAdd.url)
        }
        .configurationDisplayName("Quick Add")
        .description("Opens Bite ready to type in calories.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .systemSmall])
    }
}

struct QuickAddWidgetView: View {
    let entry: BiteEntry
    @Environment(\.widgetFamily) private var family

    private var leftText: String {
        let r = entry.snapshot.remaining
        return "\(Int(abs(r).rounded()).formatted()) cal \(r < 0 ? "over" : "left")"
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 1) {
                    Image(systemName: "plus").font(.title2.bold())
                    Text("Cal").font(.caption2.bold())
                }
            }
            .accessibilityLabel("Quick add calories")
        case .accessoryRectangular:
            HStack(spacing: 8) {
                Image(systemName: "plus.circle.fill").font(.title)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Quick Add").font(.headline).widgetAccentable()
                    Text(leftText).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 44)).foregroundStyle(brand)
                Spacer(minLength: 0)
                Text("Quick Add").font(.headline)
                Text(leftText).font(.caption).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

struct CaloriesWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "BiteCalories", provider: BiteProvider()) { entry in
            CaloriesWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Calories Remaining")
        .description("Today's calories left, macros and quick logging.")
        .supportedFamilies([.systemSmall, .systemMedium,
                            .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct CaloriesWidgetView: View {
    let entry: BiteEntry
    @Environment(\.widgetFamily) private var family

    private var s: WidgetSnapshot { entry.snapshot }
    private var over: Bool { s.remaining < 0 }
    private var remainingText: String { Int(abs(s.remaining).rounded()).formatted() }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: Text("\(remainingText) cal \(over ? "over" : "left")")
        case .systemMedium: medium
        default: small
        }
    }

    // MARK: Home Screen

    private var ring: some View {
        ZStack {
            Circle().stroke(brand.opacity(0.18), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(s.progress, 1))
                .stroke(over ? Color.red : brand, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(remainingText)
                    .font(.system(.title2, design: .rounded).bold())
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(over ? "Over" : "Left")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 8)
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Calories").font(.caption.bold())
                Spacer()
                Image(systemName: "fork.knife").font(.caption).foregroundStyle(brand)
            }
            ring.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .widgetURL(BiteLink.diary.url)
    }

    private var medium: some View {
        HStack(spacing: 14) {
            ring.frame(width: 100, height: 100)
            VStack(alignment: .leading, spacing: 6) {
                macro("Carbs", s.carbs, s.carbsGoal, carbsColor)
                macro("Fat", s.fat, s.fatGoal, fatColor)
                macro("Protein", s.protein, s.proteinGoal, proteinColor)
                HStack(spacing: 6) {
                    Link(destination: BiteLink.logFood.url) { chip("plus", "Food") }
                    Link(destination: BiteLink.scan.url) { chip("barcode.viewfinder", "Scan") }
                    // Logs a glass right from the Home Screen, no app launch.
                    Button(intent: LogWaterIntent()) { chip("drop.fill", "Water") }
                        .buttonStyle(.plain)
                }
                .padding(.top, 2)
            }
        }
        .widgetURL(BiteLink.diary.url)
    }

    private func macro(_ name: String, _ value: Double, _ goal: Double, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(name).font(.caption2.bold())
                Spacer()
                Text("\(Int(value.rounded()))/\(Int(goal.rounded()))g")
                    .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            }
            ProgressView(value: min(goal > 0 ? value / goal : 0, 1)).tint(color)
        }
    }

    private func chip(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
            Text(title)
        }
        .font(.caption2.bold())
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
        .padding(.vertical, 5)
        .background(brand.opacity(0.18), in: Capsule())
        .foregroundStyle(brand)
    }

    // MARK: Lock Screen

    private var circular: some View {
        Gauge(value: min(s.progress, 1)) {
            Image(systemName: "fork.knife")
        } currentValueLabel: {
            Text(remainingText).minimumScaleFactor(0.5)
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetURL(BiteLink.diary.url)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(remainingText) cal \(over ? "over" : "left")")
                .font(.headline)
                .widgetAccentable()
            Text("\(Int(s.foodCalories.rounded())) eaten · \(Int(s.exerciseCalories.rounded())) burned")
                .font(.caption)
            Gauge(value: min(s.progress, 1)) { EmptyView() }
                .gaugeStyle(.accessoryLinearCapacity)
        }
        .widgetURL(BiteLink.diary.url)
    }
}

#Preview(as: .systemMedium) {
    CaloriesWidget()
} timeline: {
    BiteEntry(date: .now, snapshot: .placeholder)
}

#Preview(as: .accessoryRectangular) {
    CaloriesWidget()
} timeline: {
    BiteEntry(date: .now, snapshot: .placeholder)
}
