import Foundation
import CScrubPony

/// The container format the core detected for a file.
public enum ImageFormat: Int, Sendable {
    case jpeg = 0
    case png  = 1
    case webp = 2
    case heic = 3
}

/// Status codes returned by the core, mirroring `sp_status` in scrubpony.h.
/// `ok` is success; `unsupported` is a valid file whose layout the rewriter
/// won't touch (a real outcome to report, not a corruption failure); the rest
/// are error conditions.
public enum ScrubStatus: Int32, Sendable {
    case ok           = 0
    case io           = 1
    case notJPEG      = 2
    case notPNG       = 3
    case notWebP      = 4
    case notHEIF      = 5
    case notRegular   = 6
    case truncated    = 7
    case malformed    = 8
    case unsupported  = 9
    case exists       = 10
    case outputGrew   = 11
    case usage        = 12

    /// Human-readable, lowercase message from the core (`sp_strstatus`).
    public var message: String {
        String(cString: sp_scrub_status_message(rawValue))
    }
}

/// The decoded outcome of a scrub, unpacked from the core's `long[9]` — the
/// same layout `ScrubStats.kt` decodes on Android.
public struct ScrubResult: Sendable {
    public let status: ScrubStatus
    public let dropped: Int
    public let kept: Int
    public let inputSize: Int
    public let outputSize: Int
    public let hadGPS: Bool
    public let orientationMattered: Bool
    public let orientationKept: Bool
    public let format: ImageFormat

    /// A clean copy was written.
    public var didScrub: Bool { status == .ok }

    /// The file is a valid image the core recognises but declines to rewrite.
    /// Callers typically surface this to the user rather than treating it as an
    /// error (no clean copy is produced, and the original is untouched).
    public var isUnsupported: Bool { status == .unsupported }
}

/// Options controlling what a scrub removes.
public struct ScrubOptions: Sendable {
    /// Also drop the colour profile (APP0/ICC/APP14). Off by default so colours
    /// are preserved.
    public var strict: Bool
    /// Re-emit a minimal orientation-only EXIF block so portrait photos don't
    /// come out sideways. On by default; independent of `strict`.
    public var keepOrientation: Bool

    public init(strict: Bool = false, keepOrientation: Bool = true) {
        self.strict = strict
        self.keepOrientation = keepOrientation
    }

    public static let `default` = ScrubOptions()
}

/// Errors thrown before the core is even invoked.
public enum ScrubberError: Error {
    /// A path could not be represented for the C API.
    case invalidPath(URL)
}

/// The Swift face of the ScrubPony core. Stateless; every call is a single
/// probe-then-rewrite against real filesystem paths.
///
/// The core needs real files because its atomic write is a temp-file-then-
/// rename in the same directory as `output`. On iOS, copy the picked or shared
/// item into the app sandbox (temp/caches) first, then point `input` at that
/// copy and `output` at a sibling path — see the ScrubEngine layer.
public enum Scrubber {

    /// Scrub `input` into `output`, returning the decoded result.
    ///
    /// Never mutates `input`. On any failure the core aborts and removes the
    /// temp file, so `output` is either a complete clean copy or absent.
    /// Non-`ok` statuses are returned in the result (not thrown) so callers can
    /// distinguish `unsupported` from real errors; only a path that can't be
    /// bridged to C throws.
    @discardableResult
    public static func scrub(
        input: URL,
        output: URL,
        options: ScrubOptions = .default
    ) throws -> ScrubResult {
        guard let inPath = input.path(percentEncoded: false)
                .cString(using: .utf8) else {
            throw ScrubberError.invalidPath(input)
        }
        guard let outPath = output.path(percentEncoded: false)
                .cString(using: .utf8) else {
            throw ScrubberError.invalidPath(output)
        }

        var packed = [CLong](repeating: 0, count: 9)
        let strict: Int32 = options.strict ? 1 : 0
        let noOrientation: Int32 = options.keepOrientation ? 0 : 1

        packed.withUnsafeMutableBufferPointer { buf in
            _ = sp_scrub(inPath, outPath, strict, noOrientation, buf.baseAddress)
        }

        return ScrubResult(
            status: ScrubStatus(rawValue: Int32(packed[0])) ?? .io,
            dropped: packed[1],
            kept: packed[2],
            inputSize: packed[3],
            outputSize: packed[4],
            hadGPS: packed[5] != 0,
            orientationMattered: packed[6] != 0,
            orientationKept: packed[7] != 0,
            format: ImageFormat(rawValue: packed[8]) ?? .jpeg
        )
    }
}
