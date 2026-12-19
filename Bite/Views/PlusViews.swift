import SwiftUI
import SwiftData

struct PlusBadge: View {
    var body: some View {
        Text("PLUS")
            .font(.caption2.weight(.heavy))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(.white)
            .background(LinearGradient(colors: [.accentColor, .teal], startPoint: .leading, endPoint: .trailing),
                        in: Capsule())
    }
}

/// The "Bite Plus" section on the Me tab.
struct PlusSection: View {
    let profile: UserProfile
    /// Owned by the screen: sheets attached inside a Form section don't present reliably.
    @Binding var showingPaywall: Bool
    @Environment(PlusStore.self) private var plus

    var body: some View {
        @Bindable var plus = plus
        Section {
            plusRow("Reports", icon: "chart.bar.doc.horizontal") { ReportsView(profile: profile) }
            plusRow("Weekday Calorie Goals", icon: "calendar.badge.clock") { WeekdayGoalsView(profile: profile) }
            plusRow("Export Data (CSV)", icon: "square.and.arrow.up") { ExportView(profile: profile) }
            #if DEBUG
            Toggle("Plus unlocked (debug only)", isOn: $plus.debugUnlocked)
                .font(.footnote)
                .foregroundStyle(.secondary)
            #endif
        } header: {
            Text("Bite Plus")
        } footer: {
            Text(plus.isPlus
                 ? "You have Bite Plus. Thanks for supporting Bite!"
                 : "Every tracking tool in Bite is free. Plus is an optional one-time upgrade.")
        }
    }

    /// Opens the feature for Plus members, or the paywall for everyone else.
    @ViewBuilder
    private func plusRow<Destination: View>(_ title: String, icon: String,
                                            @ViewBuilder destination: @escaping () -> Destination) -> some View {
        if plus.isPlus {
            NavigationLink(destination: destination) { Label(title, systemImage: icon) }
        } else {
            Button { showingPaywall = true } label: {
                HStack {
                    Label(title, systemImage: icon)
                    Spacer()
                    PlusBadge()
                }
            }
            .tint(.primary)
        }
    }
}

struct PlusPaywallView: View {
    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var plus = plus
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 44))
                            .foregroundStyle(.tint)
                        Text("Bite Plus").font(.largeTitle.bold())
                        Text("Bite gives you every tracking tool for free. Plus adds extras for people who want more out of their data.")
                            .foregroundStyle(.secondary)
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        feature("tablecells", "Export to CSV",
                                "Download your food diary, exercise, water and weight history as spreadsheets for Excel, Numbers or Google Sheets.")
                        feature("chart.bar.doc.horizontal", "Reports",
                                "Monthly and yearly trends, your top calorie sources, how often you hit your goal and your best streak.")
                        feature("calendar.badge.clock", "Weekday calorie goals",
                                "Eat more on training days and less on rest days, with a separate target for each day of the week.")
                        feature("timer", "Fasting history",
                                "Every fast you've done, your average and longest, how often you reached your goal and your streak.")
                        feature("heart.fill", "Support an indie app",
                                "A one-time purchase with no subscription. Plus is yours forever, on all your devices.")
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Always free").font(.headline)
                        ForEach(["Food diary & macros", "Barcode scanner", "Online food search",
                                 "Exercise, water & weight tracking", "Progress charts"], id: \.self) { item in
                            Label(item, systemImage: "checkmark")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                }
                .padding(24)
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    Button {
                        Task { await plus.purchase() }
                    } label: {
                        Group {
                            if plus.isWorking {
                                ProgressView()
                            } else if let product = plus.product {
                                Text("Unlock Plus · \(product.displayPrice)")
                            } else {
                                Text(plus.hasLoaded ? "Not available right now" : "Loading…")
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(plus.product == nil || plus.isWorking)

                    Button("Restore Purchase") { Task { await plus.restore() } }
                        .font(.subheadline)
                        .disabled(plus.isWorking)
                }
                .padding()
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Not Now") { dismiss() }
                }
            }
            .alert("Bite Plus", isPresented: Binding(
                get: { plus.errorMessage != nil },
                set: { if !$0 { plus.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(plus.errorMessage ?? "")
            }
            .onChange(of: plus.isPlus) { _, unlocked in
                if unlocked { dismiss() }
            }
            .task { if plus.product == nil { await plus.loadProduct() } }
        }
    }

    private func feature(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 32)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct ExportView: View {
    let profile: UserProfile
    @Environment(\.modelContext) private var context
    @State private var range: ExportRange = .all
    @State private var files: [URL] = []
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Picker("Date Range", selection: $range) {
                    ForEach(ExportRange.allCases) { Text($0.rawValue).tag($0) }
                }
            } footer: {
                Text("Weight and water use your current units (\(profile.weightUnit.symbol), \(profile.waterUnit.title.lowercased())).")
            }

            Section("Included Files") {
                ForEach(CSVExporter.fileDescriptions, id: \.name) { file in
                    VStack(alignment: .leading, spacing: 2) {
                        Label(file.name, systemImage: "doc.text").font(.subheadline.monospaced())
                        Text(file.detail).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            Section {
                if files.isEmpty {
                    Button("Create CSV Files", systemImage: "tablecells", action: generate)
                } else {
                    ShareLink(items: files) {
                        Label("Share or Save \(files.count) Files", systemImage: "square.and.arrow.up")
                    }
                    Button("Start Over", role: .destructive) { files = [] }
                }
            } footer: {
                if !files.isEmpty {
                    Text("Tip: choose “Save to Files” to keep them, or AirDrop them to your Mac.")
                }
            }
        }
        .navigationTitle("Export Data")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: range) { files = [] }
        .alert("Export Failed", isPresented: Binding(
            get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func generate() {
        do {
            files = try CSVExporter(context: context, profile: profile).export(range)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
