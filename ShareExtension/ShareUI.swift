import SwiftUI
import Photos
import UIKit
import ScrubPonyCore

/// Minimal palette for the extension (kept self-contained — the extension can't
/// reach the main app target's Theme). Values mirror the app's dark tokens.
enum SEPalette {
    static let background = Color(hex: 0x0B0A0F)
    static let panel      = Color(hex: 0x16141D)
    static let line       = Color(hex: 0x2A2636)
    static let ink        = Color(hex: 0xF1ECFA)
    static let dim        = Color(hex: 0x948EA6)
    static let accent     = Color(hex: 0xA878E6)
    static let onAccent   = Color(hex: 0x130F1E)
    static let success    = Color(hex: 0x4CC38A)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

/// Shown while the shared images are being scrubbed.
struct LoadingView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView().tint(SEPalette.accent)
            Text("Scrubbing…").foregroundStyle(SEPalette.dim)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SEPalette.background)
    }
}

/// The result screen: a one-line summary and the save options, then Done.
struct ShareResultView: View {
    let summary: BatchSummary
    let onDone: () -> Void

    private struct ExportItem: Identifiable { let id = UUID(); let urls: [URL] }
    @State private var exportItem: ExportItem?
    @State private var isSaving = false
    @State private var status: String?

    private var outputs: [URL] { summary.results.compactMap { $0.outputURL } }

    var body: some View {
        VStack(spacing: 14) {
            Text("ScrubPony")
                .font(.title2.weight(.semibold))
                .foregroundStyle(SEPalette.ink)

            Text(summaryLine)
                .font(.callout)
                .multilineTextAlignment(.center)
                .foregroundStyle(SEPalette.dim)
                .padding(.horizontal, 8)

            if let status {
                Text(status).font(.footnote).foregroundStyle(SEPalette.success)
            }

            if !outputs.isEmpty {
                Button { savePhotos() } label: { primary("Save to Photos") }
                Button { exportItem = ExportItem(urls: outputs) } label: { secondary("Save to Files") }
            }

            Button(action: onDone) {
                Text("Done")
                    .foregroundStyle(SEPalette.accent)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }

            if isSaving { ProgressView().tint(SEPalette.accent) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(SEPalette.background)
        .sheet(item: $exportItem) { item in
            SEDocumentExporter(urls: item.urls)
        }
    }

    private var summaryLine: String {
        if summary.results.isEmpty { return "No photos to scrub." }
        return "\(summary.scrubbed) scrubbed · \(summary.alreadyClean) clean · \(summary.unsupported) skipped · \(summary.failed) failed"
    }

    private func primary(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(SEPalette.onAccent)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(SEPalette.accent, in: RoundedRectangle(cornerRadius: 14))
    }

    private func secondary(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(SEPalette.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(SEPalette.line, lineWidth: 1))
    }

    private func savePhotos() {
        guard !outputs.isEmpty else { return }
        isSaving = true
        Task {
            let saved = await SharePhotoSaver.save(outputs)
            await MainActor.run {
                isSaving = false
                status = saved
            }
        }
    }
}

/// Add-only photo saving for the extension (its own copy — the app's PhotoSaver
/// lives in the app target).
enum SharePhotoSaver {
    static func save(_ urls: [URL]) async -> String {
        let auth = await authorize()
        guard auth == .authorized || auth == .limited else {
            return "Photos access is off — use Save to Files instead."
        }
        var saved = 0
        for url in urls {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let options = PHAssetResourceCreationOptions()
                    options.originalFilename = url.lastPathComponent
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: url, options: options)
                }
                saved += 1
            } catch {
                continue
            }
        }
        return saved == 1 ? "Saved 1 photo to your library." : "Saved \(saved) photos to your library."
    }

    private static func authorize() async -> PHAuthorizationStatus {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if current == .notDetermined {
            return await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        return current
    }
}

/// Document-picker export for the extension.
struct SEDocumentExporter: UIViewControllerRepresentable {
    let urls: [URL]

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        UIDocumentPickerViewController(forExporting: urls, asCopy: true)
    }
    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}
}
