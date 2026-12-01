import SwiftUI
import UserNotifications

/// Daily local reminders to log meals and weigh in.
enum Reminders {
    struct Item: Identifiable {
        let id: String
        let title: String
        let body: String
        let defaultMinutes: Int // minutes after midnight
    }

    static let items: [Item] = [
        Item(id: "breakfast", title: "Breakfast", body: "What did you have for breakfast? Log it in Bite.", defaultMinutes: 8 * 60 + 30),
        Item(id: "lunch", title: "Lunch", body: "Lunch time! Take 10 seconds to log it.", defaultMinutes: 12 * 60 + 30),
        Item(id: "dinner", title: "Dinner", body: "Don't forget to log dinner.", defaultMinutes: 19 * 60),
        Item(id: "weighin", title: "Weigh-in", body: "Morning weigh-in: step on the scale and log it.", defaultMinutes: 7 * 60),
    ]

    static func enabledKey(_ id: String) -> String { "reminder.\(id).enabled" }
    static func timeKey(_ id: String) -> String { "reminder.\(id).minutes" }

    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// Rebuilds all scheduled reminders from saved settings.
    static func reschedule() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: items.map(\.id))
        let defaults = UserDefaults.standard
        for item in items where defaults.bool(forKey: enabledKey(item.id)) {
            let minutes = defaults.object(forKey: timeKey(item.id)) as? Int ?? item.defaultMinutes
            let content = UNMutableNotificationContent()
            content.title = "Bite"
            content.body = item.body
            content.sound = .default
            var time = DateComponents()
            time.hour = minutes / 60
            time.minute = minutes % 60
            let request = UNNotificationRequest(
                identifier: item.id, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: time, repeats: true))
            center.add(request)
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
                Text("Reminders repeat every day at the time you choose.")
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
