import Photos
import Foundation

/// Result of saving clean copies into the photo library.
enum PhotoSaveResult {
    case saved(count: Int)
    case partial(saved: Int, failed: Int)
    /// Add-only access was denied — the user can still use Save to Files or Share.
    case permissionDenied
    case failed(String)
}

/// Saves scrubbed copies into the photo library using **add-only**
/// authorization — the single permission ScrubPony ever asks for, and only the
/// first time you save into Photos. Picking and scrubbing need nothing.
///
/// iOS has no equivalent of Android's Pictures/ScrubPony collection under
/// add-only access (naming and reading albums needs broader permission), so
/// copies are added to the library directly. The originals are never involved.
enum PhotoSaver {

    static func save(_ urls: [URL]) async -> PhotoSaveResult {
        guard !urls.isEmpty else { return .saved(count: 0) }

        let status = await authorizeAddOnly()
        guard status == .authorized || status == .limited else {
            return .permissionDenied
        }

        var saved = 0
        var failed = 0
        for url in urls {
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    let request = PHAssetCreationRequest.forAsset()
                    // The clean copy already carries the name it should keep
                    // (see OutputNaming); record it as the asset's file name.
                    let options = PHAssetResourceCreationOptions()
                    options.originalFilename = url.lastPathComponent
                    request.addResource(with: .photo, fileURL: url, options: options)
                }
                saved += 1
            } catch {
                failed += 1
            }
        }
        if saved == 0 { return .failed(L.photosFailed) }
        return failed == 0 ? .saved(count: saved) : .partial(saved: saved, failed: failed)
    }

    private static func authorizeAddOnly() async -> PHAuthorizationStatus {
        let current = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        if current == .notDetermined {
            return await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        }
        return current
    }
}
