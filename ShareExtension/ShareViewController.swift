import UIKit
import SwiftUI
import UniformTypeIdentifiers
import ScrubPonyCore

/// The Share Extension's principal view controller. It receives the images
/// shared from another app, scrubs them in-process with the shared
/// `ScrubPonyCore` engine (sequentially, to stay under the extension memory
/// ceiling), and hosts a small SwiftUI result screen with the save options.
///
/// Registered as `NSExtensionPrincipalClass` in Info.plist via the @objc name.
@objc(ShareViewController)
final class ShareViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        overrideUserInterfaceStyle = .dark
        view.backgroundColor = UIColor(red: 0x0B / 255, green: 0x0A / 255, blue: 0x0F / 255, alpha: 1)
        host(AnyView(LoadingView()))
        Task { await run() }
    }

    private func run() async {
        let inputs = await extractInputs()
        let summary: BatchSummary
        if let engine = try? ScrubEngine(workingDirectory: workingDirectory()), !inputs.isEmpty {
            summary = engine.scrub(inputs)          // sequential by design
        } else {
            summary = BatchSummary(results: [])
        }
        await MainActor.run {
            self.host(AnyView(ShareResultView(summary: summary, onDone: { [weak self] in self?.finish() })))
        }
    }

    // MARK: - Hosting

    private var hosting: UIHostingController<AnyView>?

    private func host(_ view: AnyView) {
        if let hosting {
            hosting.rootView = view
            return
        }
        let controller = UIHostingController(rootView: view)
        controller.view.backgroundColor = .clear
        addChild(controller)
        controller.view.frame = self.view.bounds
        controller.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        self.view.addSubview(controller.view)
        controller.didMove(toParent: self)
        hosting = controller
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    // MARK: - Input

    /// A private working directory in the extension's own container. No App
    /// Group needed for the in-process flow; the clean copies are saved or
    /// exported from the result screen before the extension closes.
    private func workingDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("ShareScrub-\(UUID().uuidString)", isDirectory: true)
    }

    private func extractInputs() async -> [ScrubInput] {
        var inputs: [ScrubInput] = []
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let imageType = UTType.image.identifier
        for item in items {
            for provider in item.attachments ?? [] where provider.hasItemConformingToTypeIdentifier(imageType) {
                if let url = await copyOut(provider, type: imageType) {
                    inputs.append(ScrubInput(url: url))
                }
            }
        }
        return inputs
    }

    /// Copies the provider's file out of its transient location into a folder
    /// of its own in our temp dir, so the URL stays valid while we scrub and
    /// the file keeps the name it was shared with.
    private func copyOut(_ provider: NSItemProvider, type: String) async -> URL? {
        await withCheckedContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, _ in
                guard let url else { continuation.resume(returning: nil); return }
                let dir = FileManager.default.temporaryDirectory
                    .appendingPathComponent("ShareInput-\(UUID().uuidString)", isDirectory: true)
                let dest = dir.appendingPathComponent(url.lastPathComponent)
                do {
                    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                    try FileManager.default.copyItem(at: url, to: dest)
                    continuation.resume(returning: dest)
                } catch {
                    continuation.resume(returning: nil)
                }
            }
        }
    }
}
