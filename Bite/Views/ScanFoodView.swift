import SwiftUI
import SwiftData
import VisionKit
import Vision

/// Scan a barcode → find the food locally or on Open Food Facts → hand back a `Food`.
struct ScanFoodView: View {
    var onFound: (Food) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL

    private enum Phase: Equatable {
        case scanning
        case lookingUp(String)
        case notFound(String, name: String, brand: String)
        case failed(String)
    }

    private struct Prefill: Identifiable {
        let barcode: String, name: String, brand: String
        var id: String { barcode }
    }

    @State private var phase: Phase = .scanning
    @State private var manualCode = ""
    @State private var showingManualEntry = false
    @State private var createPrefill: Prefill?

    private var scannerSupported: Bool { DataScannerViewController.isSupported }
    private var scannerAvailable: Bool { DataScannerViewController.isAvailable }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if scannerSupported && scannerAvailable {
                    BarcodeScanner(isActive: phase == .scanning) { handle($0) }
                        .ignoresSafeArea()
                    Reticle(active: phase == .scanning)
                } else {
                    unavailableMessage
                }

                // Without a camera the idle "point your camera" card is noise.
                if phase != .scanning || (scannerSupported && scannerAvailable) {
                    VStack {
                        Spacer()
                        statusCard
                            .padding()
                    }
                }
            }
            .navigationTitle("Scan Barcode")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Enter Code", systemImage: "keyboard") { showingManualEntry = true }
                }
            }
            .alert("Enter Barcode", isPresented: $showingManualEntry) {
                TextField("UPC or EAN number", text: $manualCode)
                    .keyboardType(.numberPad)
                Button("Look Up") { handle(manualCode) }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Type the digits printed under the barcode.")
            }
            .sheet(item: $createPrefill) { prefill in
                CreateFoodView(barcode: prefill.barcode, name: prefill.name, brand: prefill.brand) { food in
                    onFound(food)
                }
            }
            .sensoryFeedback(.success, trigger: phase) { _, new in
                if case .lookingUp = new { true } else { false }
            }
        }
    }

    // MARK: - Lookup

    private func handle(_ raw: String) {
        let code = raw.filter(\.isNumber)
        guard code.count >= 6 else { return }
        if case .lookingUp = phase { return }
        phase = .lookingUp(code)

        // 1. Already scanned before? Use the saved food (works offline).
        for candidate in Self.variants(of: code) {
            let descriptor = FetchDescriptor<Food>(predicate: #Predicate { $0.barcode == candidate })
            if let existing = try? context.fetch(descriptor).first {
                onFound(existing)
                return
            }
        }

        // 2. Ask Open Food Facts.
        Task {
            do {
                var product: OpenFoodFacts.Product?
                for candidate in Self.variants(of: code) where product == nil {
                    product = try await OpenFoodFacts.lookup(candidate)
                }
                guard let product else {
                    phase = .notFound(code, name: "", brand: "")
                    return
                }
                guard let food = OpenFoodFacts.saveFood(product, barcode: code, context: context) else {
                    phase = .notFound(code, name: product.name, brand: product.brand)
                    return
                }
                onFound(food)
            } catch {
                phase = .failed(code)
            }
        }
    }

    /// UPC-A (12 digits) and EAN-13 (same code with a leading 0) refer to the same product.
    private static func variants(of code: String) -> [String] {
        if code.count == 12 { return [code, "0" + code] }
        if code.count == 13, code.hasPrefix("0") { return [code, String(code.dropFirst())] }
        return [code]
    }

    // MARK: - Pieces

    @ViewBuilder
    private var statusCard: some View {
        VStack(spacing: 12) {
            switch phase {
            case .scanning:
                Label("Point your camera at a barcode", systemImage: "barcode.viewfinder")
                    .font(.headline)

            case .lookingUp(let code):
                ProgressView()
                Text("Looking up \(code)…").font(.headline)

            case .notFound(let code, let name, let brand):
                Image(systemName: "questionmark.circle.fill").font(.largeTitle).foregroundStyle(.orange)
                Text(name.isEmpty ? "Food not found" : "No nutrition info for \(name)")
                    .font(.headline).multilineTextAlignment(.center)
                Text("Barcode \(code). Add it yourself and it'll be found next time.")
                    .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                HStack {
                    Button("Scan Again") { phase = .scanning }
                        .buttonStyle(.bordered)
                    Button("Create Food") {
                        createPrefill = Prefill(barcode: code, name: name, brand: brand)
                    }
                    .buttonStyle(.borderedProminent)
                }

            case .failed(let code):
                Image(systemName: "wifi.exclamationmark").font(.largeTitle).foregroundStyle(.red)
                Text("Couldn't reach the food database").font(.headline)
                Text("Check your connection and try again.")
                    .font(.subheadline).foregroundStyle(.secondary)
                HStack {
                    Button("Scan Again") { phase = .scanning }
                        .buttonStyle(.bordered)
                    Button("Retry") {
                        phase = .scanning
                        handle(code)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var unavailableMessage: some View {
        VStack(spacing: 16) {
            Image(systemName: scannerSupported ? "camera.fill" : "barcode")
                .font(.system(size: 56))
                .foregroundStyle(.white.opacity(0.8))
            Text(scannerSupported ? "Camera access is off" : "Camera scanning isn't available on this device")
                .font(.headline).foregroundStyle(.white)
                .multilineTextAlignment(.center)
            if scannerSupported {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(.borderedProminent)
            }
            Button("Enter Barcode Number") { showingManualEntry = true }
                .buttonStyle(.bordered)
                .tint(.white)
        }
        .padding(32)
        .padding(.bottom, 160)
    }
}

/// Corner-bracket viewfinder drawn over the camera feed.
private struct Reticle: View {
    var active: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: 24, style: .continuous)
            .stroke(style: StrokeStyle(lineWidth: 5, lineCap: .round, dash: [60, 1000]))
            .foregroundStyle(active ? Color.white : Color.accentColor)
            .frame(width: 280, height: 170)
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(.white.opacity(0.25), lineWidth: 1)
            }
            .padding(.bottom, 120)
            .allowsHitTesting(false)
            .animation(.easeInOut, value: active)
    }
}

/// Wraps VisionKit's live barcode scanner.
struct BarcodeScanner: UIViewControllerRepresentable {
    var isActive: Bool
    var onScan: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.ean13, .ean8, .upce, .code128])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
        if isActive && !scanner.isScanning {
            // Defer so the view is in the window before the camera starts.
            DispatchQueue.main.async { try? scanner.startScanning() }
        } else if !isActive && scanner.isScanning {
            scanner.stopScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator { Coordinator(onScan: onScan) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (String) -> Void
        init(onScan: @escaping (String) -> Void) { self.onScan = onScan }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            report(addedItems)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            report([item])
        }

        private func report(_ items: [RecognizedItem]) {
            for item in items {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onScan(payload)
                    return
                }
            }
        }
    }
}
