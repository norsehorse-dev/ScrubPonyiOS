import SwiftUI
import UIKit

/// A thin wrapper over `UIActivityViewController` so the results screen can hand
/// the clean copies to the system share sheet. This is the permission-free
/// output path; Save-to-Photos and Save-to-Files arrive in the export step.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
