import SwiftUI
import UIKit

/// Wraps `UIDocumentPickerViewController` in export mode so the results screen
/// can drop the clean copies into a folder the user chooses. `asCopy: true`
/// leaves ScrubPony's cache files in place; the picker writes copies. No
/// permission is required.
struct DocumentExporter: UIViewControllerRepresentable {
    let urls: [URL]
    var onComplete: (Bool) -> Void = { _ in }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onComplete: onComplete) }

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onComplete: (Bool) -> Void
        init(onComplete: @escaping (Bool) -> Void) { self.onComplete = onComplete }

        func documentPicker(_ controller: UIDocumentPickerViewController,
                            didPickDocumentsAt urls: [URL]) {
            onComplete(true)
        }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
            onComplete(false)
        }
    }
}
