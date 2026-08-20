import Foundation

/// What happened to a single file.
public enum FileOutcome: Sendable {
    /// A clean copy was written and metadata was removed.
    case scrubbed
    /// A clean copy was written, but there was nothing to remove.
    case alreadyClean
    /// Not one of the four supported containers, or a valid HEIC whose layout
    /// the core will not rewrite. The original is left exactly as it was and no
    /// copy is produced.
    case unsupported
    /// A real error (couldn't read the input, an I/O failure, etc.).
    case failed
}

/// The result of scrubbing one file. Mirrors Android's `ScrubItemResult`.
public struct ScrubItemResult: Sendable {
    public let displayName: String
    public let outcome: FileOutcome
    public let message: String
    /// The clean copy, when one was produced (scrubbed or already-clean).
    public let outputURL: URL?
    public let bytesRemoved: Int
    public let hadGPS: Bool
    public let orientationKept: Bool
    /// The detected container, when the core got far enough to identify one.
    public let format: ImageFormat?

    public init(displayName: String, outcome: FileOutcome, message: String,
                outputURL: URL?, bytesRemoved: Int, hadGPS: Bool,
                orientationKept: Bool, format: ImageFormat?) {
        self.displayName = displayName
        self.outcome = outcome
        self.message = message
        self.outputURL = outputURL
        self.bytesRemoved = bytesRemoved
        self.hadGPS = hadGPS
        self.orientationKept = orientationKept
        self.format = format
    }
}

/// A tally over a batch, counted the same way the desktop CLI's summary line
/// does. Mirrors Android's `BatchSummary`.
public struct BatchSummary: Sendable {
    public let results: [ScrubItemResult]

    public init(results: [ScrubItemResult]) { self.results = results }

    public var scrubbed: Int { results.lazy.filter { $0.outcome == .scrubbed }.count }
    public var alreadyClean: Int { results.lazy.filter { $0.outcome == .alreadyClean }.count }
    public var unsupported: Int { results.lazy.filter { $0.outcome == .unsupported }.count }
    public var failed: Int { results.lazy.filter { $0.outcome == .failed }.count }
    public var bytesRemoved: Int { results.reduce(0) { $0 + $1.bytesRemoved } }
    public var withGPS: Int { results.lazy.filter { $0.hadGPS }.count }
    public var orientationPreserved: Int { results.lazy.filter { $0.orientationKept }.count }
}

/// One input to scrub: a readable file URL and the name to show for it.
public struct ScrubInput: Sendable {
    public let url: URL
    public let displayName: String

    /// - Parameters:
    ///   - url: a readable file URL (a PhotosPicker temp copy, a fileImporter
    ///     security-scoped URL, or a Share Extension item URL).
    ///   - displayName: the name to show and to base the output name on. If
    ///     nil, the URL's last path component is used.
    public init(url: URL, displayName: String? = nil) {
        self.url = url
        self.displayName = displayName ?? url.lastPathComponent
    }
}

/// Stages input into real files in the app sandbox, calls the core, renames the
/// output to the detected format, and tallies results — the iOS equivalent of
/// Android's `ScrubEngine`.
///
/// The core writes through a temp-file-then-rename, which needs a real POSIX
/// path it controls; that guarantee is preserved here because everything runs
/// against files this process staged into its own working directory, never over
/// the caller's original.
///
/// A batch is processed **sequentially**, one file fully done before the next.
/// That keeps peak memory flat, which matters most in the Share Extension where
/// iOS enforces a tight memory ceiling.
public final class ScrubEngine: @unchecked Sendable {

    // Safe to mark @unchecked Sendable: the engine holds only immutable URLs and
    // FileManager, and each scrub works on files named with a fresh UUID, so
    // there is no shared mutable state to race on.
    private let inputDir: URL
    private let outputDir: URL
    private let fileManager: FileManager

    /// - Parameter workingDirectory: where staged inputs and clean outputs live.
    ///   Pass an App Group container URL from the Share Extension so the main
    ///   app can pick up any overflow; defaults to a folder under the temporary
    ///   directory.
    public init(workingDirectory: URL? = nil,
                fileManager: FileManager = .default) throws {
        self.fileManager = fileManager
        let base = workingDirectory
            ?? fileManager.temporaryDirectory.appendingPathComponent("ScrubPony", isDirectory: true)
        inputDir = base.appendingPathComponent("inputs", isDirectory: true)
        outputDir = base.appendingPathComponent("outputs", isDirectory: true)
        try fileManager.createDirectory(at: inputDir, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: outputDir, withIntermediateDirectories: true)
    }

    /// Where clean copies are written.
    public var outputDirectory: URL { outputDir }

    /// Deletes staged inputs and previously produced outputs. Call this when
    /// starting a new batch so old copies don't accumulate.
    public func clearWorkingFiles() {
        for dir in [inputDir, outputDir] {
            let items = (try? fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
            for item in items { try? fileManager.removeItem(at: item) }
        }
    }

    /// Scrub a batch, sequentially.
    @discardableResult
    public func scrub(_ inputs: [ScrubInput], options: ScrubOptions = .default) -> BatchSummary {
        BatchSummary(results: inputs.map { scrubOne($0, options: options) })
    }

    /// Scrub a single file. Never throws; every failure mode is reported as an
    /// outcome, matching Android.
    public func scrubOne(_ input: ScrubInput, options: ScrubOptions = .default) -> ScrubItemResult {
        let displayName = input.displayName.isEmpty ? "image-\(UUID().uuidString).jpg" : input.displayName

        // Some sources (fileImporter, share items) hand back security-scoped
        // URLs; others (PhotosPicker temp copies) don't. Requesting access is
        // harmless when it isn't needed.
        let scoped = input.url.startAccessingSecurityScopedResource()
        defer { if scoped { input.url.stopAccessingSecurityScopedResource() } }

        // Stage the input into a real file we own. copyItem streams, so a large
        // photo never has to sit in memory.
        let safeName = displayName.replacingOccurrences(of: "/", with: "_")
        let stagedInput = inputDir.appendingPathComponent("\(UUID().uuidString)-\(safeName)")
        do {
            if fileManager.fileExists(atPath: stagedInput.path) {
                try fileManager.removeItem(at: stagedInput)
            }
            try fileManager.copyItem(at: input.url, to: stagedInput)
        } catch {
            return ScrubItemResult(displayName: displayName, outcome: .failed,
                                   message: error.localizedDescription, outputURL: nil,
                                   bytesRemoved: 0, hadGPS: false, orientationKept: false,
                                   format: nil)
        }
        defer { try? fileManager.removeItem(at: stagedInput) }

        let baseName: String = {
            let stem = (displayName as NSString).deletingPathExtension
            return stem.isEmpty ? "photo" : stem
        }()
        let suffix = String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8))
        // The extension is a guess until the core has looked at the bytes; it's
        // renamed below once the real format is known, rather than trusting the
        // input's claimed extension.
        let guessOutput = outputDir.appendingPathComponent("\(baseName)-scrubbed-\(suffix).jpg")

        let result: ScrubResult
        do {
            result = try Scrubber.scrub(input: stagedInput, output: guessOutput, options: options)
        } catch {
            try? fileManager.removeItem(at: guessOutput)
            return ScrubItemResult(displayName: displayName, outcome: .failed,
                                   message: error.localizedDescription, outputURL: nil,
                                   bytesRemoved: 0, hadGPS: false, orientationKept: false,
                                   format: nil)
        }

        guard result.status == .ok else {
            try? fileManager.removeItem(at: guessOutput)
            return failureResult(displayName: displayName, status: result.status, format: result.format)
        }

        // Rename the output to the format the core actually wrote. A PNG named
        // ".jpg" would decode fine, but the mismatch confuses a gallery app or a
        // person double-checking the file later.
        let ext: String?
        let unit: String
        switch result.format {
        case .png:  ext = "png";  unit = "chunk"
        case .webp: ext = "webp"; unit = "chunk"
        case .heic: ext = "heic"; unit = "item"
        case .jpeg: ext = nil;    unit = "segment"
        }
        var finalURL = guessOutput
        if let ext {
            let renamed = outputDir.appendingPathComponent("\(baseName)-scrubbed-\(suffix).\(ext)")
            try? fileManager.removeItem(at: renamed)
            do {
                try fileManager.moveItem(at: guessOutput, to: renamed)
                finalURL = renamed
            } catch {
                finalURL = guessOutput // keep the .jpg-named file rather than lose it
            }
        }

        let removed = max(result.inputSize - result.outputSize, 0)
        let outcome: FileOutcome = result.dropped == 0 ? .alreadyClean : .scrubbed
        let message: String
        if outcome == .alreadyClean {
            message = "already clean"
        } else {
            let plural = result.dropped == 1 ? "" : "s"
            message = "removed \(result.dropped) \(unit)\(plural), \(removed) bytes"
        }

        return ScrubItemResult(displayName: displayName, outcome: outcome, message: message,
                               outputURL: finalURL, bytesRemoved: removed,
                               hadGPS: result.hadGPS, orientationKept: result.orientationKept,
                               format: result.format)
    }

    private func failureResult(displayName: String, status: ScrubStatus,
                               format: ImageFormat) -> ScrubItemResult {
        let unrecognised: Bool
        switch status {
        case .notJPEG, .notPNG, .notWebP, .notHEIF: unrecognised = true
        default: unrecognised = false
        }
        // SP_ERR_UNSUPPORTED is different from an unrecognised format: the
        // container WAS identified (a valid HEIC), but its layout is one the
        // core will not rewrite, so the original is left exactly as it was.
        let unsupportedLayout = status == .unsupported
        let skipped = unrecognised || unsupportedLayout
        let outcome: FileOutcome = skipped ? .unsupported : .failed
        let message: String
        if unrecognised {
            message = "not a JPEG, PNG, WebP, or HEIC, skipped"
        } else if unsupportedLayout {
            message = "unsupported HEIC layout, left unchanged"
        } else {
            message = status.message
        }
        return ScrubItemResult(displayName: displayName, outcome: outcome, message: message,
                               outputURL: nil, bytesRemoved: 0, hadGPS: false,
                               orientationKept: false,
                               format: unrecognised ? nil : format)
    }
}
