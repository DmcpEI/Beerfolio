#if os(iOS)
import SwiftUI
import VisionKit
import Vision
import UIKit
import AVFoundation

struct CameraScreen: View {
    var scan: Bool
    var callback: (String?, Data?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var permitted = false
    @State private var problem: String?
    var body: some View {
        NavigationStack {
            Group {
                if let problem {
                    ContentUnavailableView {
                        Label("Camera unavailable", systemImage: "camera")
                    } description: { Text(problem) } actions: {
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                        }
                    }
                } else if permitted {
                    if scan {
                        Scanner { value in callback(value, nil); dismiss() } failed: { problem = $0 }
                            .safeAreaInset(edge: .bottom) {
                                Text("Tap a barcode or product QR code.").padding().background(.regularMaterial, in: Capsule())
                            }
                    } else {
                        StillCamera { data in callback(nil, data); dismiss() }
                    }
                } else { ProgressView() }
            }
            .navigationTitle(scan ? "Scan beer" : "Take photo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .task {
            guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
                problem = "This device has no camera. Use search or Photos instead."
                return
            }
            guard await AVCaptureDevice.requestAccess(for: .video) else {
                problem = "Allow camera access in Settings or use manual entry."
                return
            }
            if scan && (!DataScannerViewController.isSupported || !DataScannerViewController.isAvailable) {
                problem = "Live scanning isn't available on this device. Enter the barcode in search."
                return
            }
            permitted = true
        }
    }
}

private struct Scanner: UIViewControllerRepresentable {
    let found: (String) -> Void
    let failed: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(found: found) }
    func makeUIViewController(context: Context) -> DataScannerViewController {
        let controller = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.ean8, .ean13, .qr, .code128, .itf14])],
            qualityLevel: .balanced, recognizesMultipleItems: false, isGuidanceEnabled: true, isHighlightingEnabled: true)
        controller.delegate = context.coordinator
        Task { @MainActor in
            do { try controller.startScanning() } catch { failed(error.localizedDescription) }
        }
        return controller
    }
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {}
    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }
    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let found: (String) -> Void
        var sent = false
        init(found: @escaping (String) -> Void) { self.found = found }
        func dataScanner(_ scanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            guard !sent, case .barcode(let barcode) = item, let payload = barcode.payloadStringValue else { return }
            sent = true
            scanner.stopScanning()
            found(payload)
        }
    }
}

private struct StillCamera: UIViewControllerRepresentable {
    let done: (Data?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(done: done) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let done: (Data?) -> Void
        init(done: @escaping (Data?) -> Void) { self.done = done }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
        func imagePickerController(_ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.9))
        }
    }
}
#endif

#if os(iOS)
struct LabelReading: Identifiable {
    let id = UUID()
    let lines: [String]
    let facts: LabelFacts
    static func read(_ data: Data) async throws -> Self {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(data: data, options: [:]).perform([request])
        let lines = (request.results ?? []).compactMap { observation -> String? in
            guard let item = observation.topCandidates(1).first, item.confidence >= 0.5 else { return nil }
            return item.string.clean
        }
        guard !lines.isEmpty else { throw Problem("No clear text found. Try a closer photo in good light.") }
        return Self(lines: lines, facts: LabelFacts(text: lines.joined(separator: "\n")))
    }
}

struct ReviewLabel: View {
    @Environment(\.dismiss) private var dismiss
    let reading: LabelReading
    let apply: (Beer) -> Void
    @State private var name = ""
    var body: some View {
        NavigationStack {
            List {
                let facts = reading.facts
                Section {
                    if let abv = facts.abv { LabeledContent("Alcohol", value: abv.formatted() + "%") }
                    if let ibu = facts.ibu { LabeledContent("Bitterness", value: ibu.formatted() + " IBU") }
                    if !facts.country.isEmpty { LabeledContent("Origin", value: Geography.name(facts.country)) }
                    if !facts.style.isEmpty { LabeledContent("Style", value: facts.style) }
                    TextField("Optional beer name", text: $name)
                } footer: {
                    Text("Only empty fields will be filled. Check the label before saving.")
                }
                Section("Tap a line to use as the name") {
                    ForEach(Array(reading.lines.enumerated()), id: \.offset) { _, line in
                        Button { name = line } label: {
                            HStack {
                                Text(line).multilineTextAlignment(.leading)
                                if line == name { Spacer(); Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Review label")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        let f = reading.facts
                        apply(Beer(name: name.clean, style: f.style, family: BeerReference.family(f.style),
                                   country: f.country, abv: f.abv, ibu: f.ibu))
                        dismiss()
                    }
                }
            }
        }
    }
}
#endif
