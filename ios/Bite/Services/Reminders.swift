import SwiftUI
import SwiftData
import UserNotifications

/// Meal and weigh-in reminders. Scheduled one day at a time (a week ahead) so a reminder
/// can be skipped for today once that meal, or a weigh-in, is already logged.
enum Reminders {
    struct Item: Identifiable {
        let id: String
        let title: String
        let body: String
        let defaultMinutes: Int // minutes after midnight
        /// The diary meal that satisfies this reminder (nil = weigh-in).
        let meal: Meal?
    }

    static let items: [Item] = [
        Item(id: "breakfast", title: "Breakfast", body: "What did you have for breakfast? Log it in Bite.",
             defaultMinutes: 8 * 60 + 30, meal: .breakfast),
        Item(id: "lunch", title: "Lunch", body: "Lunch time! Take 10 seconds to log it.",
             defaultMinutes: 12 * 60 + 30, meal: .lunch),
        Item(id: "dinner", title: "Dinner", body: "Don't forget to log dinner.",
             defaultMinutes: 19 * 60, meal: .dinner),
        Item(id: "weighin", title: "Weigh-in", body: "Morning weigh-in: step on the scale and log it.",
             defaultMinutes: 7 * 60, meal: nil),
    ]

    private static let daysAhead = 7
    private static let skipKey = "reminders.skipToday"
    private static let skipDateKey = "reminders.skipDate"

    static func enabledKey(_ id: String) -> String { "reminder.\(id).enabled" }
    static func timeKey(_ id: String) -> String { "reminder.\(id).minutes" }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Reminder IDs already satisfied today ("lunch" once lunch is logged).
    private static var skippedToday: Set<String> {
        let defaults = UserDefaults.standard
        guard let date = defaults.object(forKey: skipDateKey) as? Date,
              Calendar.current.isDateInToday(date) else { return [] }
        return Set(defaults.stringArray(forKey: skipKey) ?? [])
    }

    /// Called whenever today's diary changes.
    @MainActor
    static func skipTodayIfLogged(context: ModelContext) {
        let start = Date.now.startOfDay, end = start.adding(days: 1)
        let foods = (try? context.fetch(FetchDescriptor<FoodEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))) ?? []
        let weighed = ((try? context.fetchCount(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.date >= start && $0.date < end }))) ?? 0) > 0
        let logged = Set(foods.map(\.meal))
        var skip = Set(items.filter { $0.meal.map(logged.contains) ?? weighed }.map(\.id))
        skip.formUnion(skippedToday) // never un-skip once handled today
        let savedToday = (UserDefaults.standard.object(forKey: skipDateKey) as? Date)
            .map { Calendar.current.isDateInToday($0) } ?? false
        if savedToday && skip == skippedToday { return }
        UserDefaults.standard.set(Array(skip), forKey: skipKey)
        UserDefaults.standard.set(Date.now, forKey: skipDateKey)
        reschedule()
    }

    /// Rebuilds the next week of reminders from saved settings.
    static func reschedule() {
        let center = UNUserNotificationCenter.current()
        let defaults = UserDefaults.standard
        let skip = skippedToday
        center.getPendingNotificationRequests { pending in
            let ours = pending.map(\.identifier).filter { id in items.contains { id.hasPrefix($0.id) } }
            center.removePendingNotificationRequests(withIdentifiers: ours)

            let calendar = Calendar.current
            for item in items where defaults.bool(forKey: enabledKey(item.id)) {
                let minutes = defaults.object(forKey: timeKey(item.id)) as? Int ?? item.defaultMinutes
                for offset in 0..<daysAhead {
                    if offset == 0 && skip.contains(item.id) { continue }
                    let day = Date.now.startOfDay.adding(days: offset)
                    let fire = day.addingTimeInterval(TimeInterval(minutes * 60))
                    guard fire > .now else { continue }

                    let content = UNMutableNotificationContent()
                    content.title = "Bite"
                    content.body = item.body
                    content.sound = .default
                    let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                    let id = "\(item.id)-\(parts.year!)-\(parts.month!)-\(parts.day!)"
                    center.add(UNNotificationRequest(
                        identifier: id, content: content,
                        trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
                }
            }
        }
    }
}

struct RemindersView: View {
    @State private var permissionDenied = false

    var body: some View {
        Form {
            Section {
                ForEach(Reminders.items) { item in
                    ReminderRow(item: item, permissionDenied: $permissionDenied)
                }
            } footer: {
                Text("Reminders skip themselves on days you've already logged that meal or weighed in.")
            }
            if permissionDenied {
                Section {
                    Label("Notifications are turned off for Bite. Turn them on in Settings to get reminders.",
                          systemImage: "bell.slash")
                        .foregroundStyle(.secondary)
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            }
        }
        .navigationTitle("Reminders")
    }
}

private struct ReminderRow: View {
    let item: Reminders.Item
    @Binding var permissionDenied: Bool
    @AppStorage private var enabled: Bool
    @AppStorage private var minutes: Int

    init(item: Reminders.Item, permissionDenied: Binding<Bool>) {
        self.item = item
        _permissionDenied = permissionDenied
        _enabled = AppStorage(wrappedValue: false, Reminders.enabledKey(item.id))
        _minutes = AppStorage(wrappedValue: item.defaultMinutes, Reminders.timeKey(item.id))
    }

    private var time: Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(minutes * 60)) },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                Reminders.reschedule()
            })
    }

    var body: some View {
        Toggle(item.title, isOn: Binding(get: { enabled }, set: { on in
            enabled = on
            Task {
                if on, !(await Reminders.requestPermission()) {
                    permissionDenied = true
                    enabled = false
                }
                Reminders.reschedule()
            }
        }))
        if enabled {
            DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                .padding(.leading)
        }
    }
}
