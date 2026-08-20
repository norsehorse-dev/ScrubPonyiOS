import XCTest
@testable import ScrubPonyCore

/// Parity gate. Runs `sp_scrub` over the desktop synthetic fixtures and checks
/// the packed result against known-good values captured from the reference C
/// core. This is the iOS port of ScrubPonyDesktop/tests/run_golden.sh and is
/// meant to run on the simulator (and on macOS via `swift test`) before any UI
/// exists. If these ever drift, the core behaviour has changed — investigate
/// before shipping.
final class ScrubberParityTests: XCTestCase {

    /// One golden row per fixture under the default policy (keep orientation,
    /// non-strict).
    private struct Golden {
        let file: String
        let format: ImageFormat
        let dropped: Int
        let kept: Int
        let gps: Bool
        let orMatters: Bool
        let orKept: Bool
    }

    private let golden: [Golden] = [
        Golden(file: "clean_no_metadata.jpg", format: .jpeg, dropped: 0, kept: 9,  gps: false, orMatters: false, orKept: false),
        Golden(file: "cmyk_adobe.jpg",        format: .jpeg, dropped: 0, kept: 7,  gps: false, orMatters: false, orKept: false),
        Golden(file: "ducky_app12.jpg",       format: .jpeg, dropped: 2, kept: 10, gps: false, orMatters: false, orKept: false),
        Golden(file: "fill_padding.jpg",      format: .jpeg, dropped: 0, kept: 10, gps: false, orMatters: false, orKept: false),
        Golden(file: "iptc_comment.jpg",      format: .jpeg, dropped: 2, kept: 10, gps: false, orMatters: false, orKept: false),
        Golden(file: "kitchen_sink.jpg",      format: .jpeg, dropped: 5, kept: 11, gps: true,  orMatters: true,  orKept: true),
        Golden(file: "mirrored_rot270.jpg",   format: .jpeg, dropped: 1, kept: 10, gps: false, orMatters: true,  orKept: true),
        Golden(file: "mpf_app2.jpg",          format: .jpeg, dropped: 1, kept: 10, gps: false, orMatters: false, orKept: false),
        Golden(file: "phone_gps.jpg",         format: .jpeg, dropped: 1, kept: 10, gps: true,  orMatters: false, orKept: false),
        Golden(file: "portrait_rot90.jpg",    format: .jpeg, dropped: 1, kept: 10, gps: true,  orMatters: true,  orKept: true),
        Golden(file: "progressive.jpg",       format: .jpeg, dropped: 1, kept: 8,  gps: false, orMatters: false, orKept: false),
        Golden(file: "restart_markers.jpg",   format: .jpeg, dropped: 0, kept: 11, gps: false, orMatters: false, orKept: false),
        Golden(file: "xmp_icc.jpg",           format: .jpeg, dropped: 1, kept: 11, gps: false, orMatters: false, orKept: false),
        Golden(file: "png_metadata.png",      format: .png,  dropped: 1, kept: 4,  gps: true,  orMatters: true,  orKept: true),
        Golden(file: "webp_metadata.webp",    format: .webp, dropped: 2, kept: 3,  gps: true,  orMatters: true,  orKept: true),
        Golden(file: "heic_metadata.heic",    format: .heic, dropped: 2, kept: 1,  gps: true,  orMatters: true,  orKept: true)
    ]

    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("scrubpony-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: workDir)
    }

    private func fixture(_ name: String) throws -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        let url = Bundle.module.url(forResource: base, withExtension: ext, subdirectory: "Fixtures")
        return try XCTUnwrap(url, "missing fixture \(name)")
    }

    // MARK: - Golden values under the default policy

    func testGoldenParity() throws {
        for g in golden {
            let input = try fixture(g.file)
            let output = workDir.appendingPathComponent("out-\(g.file)")

            let r = try Scrubber.scrub(input: input, output: output)

            XCTAssertEqual(r.status, .ok, "\(g.file): \(r.status.message)")
            XCTAssertEqual(r.format, g.format, "\(g.file): format")
            XCTAssertEqual(r.dropped, g.dropped, "\(g.file): dropped")
            XCTAssertEqual(r.kept, g.kept, "\(g.file): kept")
            XCTAssertEqual(r.hadGPS, g.gps, "\(g.file): gps")
            XCTAssertEqual(r.orientationMattered, g.orMatters, "\(g.file): orientationMattered")
            XCTAssertEqual(r.orientationKept, g.orKept, "\(g.file): orientationKept")
            XCTAssertTrue(FileManager.default.fileExists(atPath: output.path),
                          "\(g.file): clean copy not written")
            XCTAssertLessThanOrEqual(r.outputSize, r.inputSize,
                                     "\(g.file): scrubbing must only remove bytes")
        }
    }

    // MARK: - The original is never modified

    func testOriginalUntouched() throws {
        let input = try fixture("phone_gps.jpg")
        let before = try Data(contentsOf: input)
        let output = workDir.appendingPathComponent("phone_gps.out.jpg")
        _ = try Scrubber.scrub(input: input, output: output)
        let after = try Data(contentsOf: input)
        XCTAssertEqual(before, after, "the original input was modified")
    }

    // MARK: - GPS is gone and a re-scrub finds nothing to remove

    func testGpsRemovedAndIdempotent() throws {
        let input = try fixture("phone_gps.jpg")
        let firstOut = workDir.appendingPathComponent("first.jpg")
        let secondOut = workDir.appendingPathComponent("second.jpg")

        let first = try Scrubber.scrub(input: input, output: firstOut)
        XCTAssertTrue(first.hadGPS, "fixture should carry GPS to begin with")

        // Scrubbing the clean copy should find no GPS and drop nothing.
        let second = try Scrubber.scrub(input: firstOut, output: secondOut)
        XCTAssertFalse(second.hadGPS, "GPS survived the first scrub")
        XCTAssertEqual(second.dropped, 0, "clean copy still had droppable segments")
        XCTAssertEqual(second.outputSize, first.outputSize, "re-scrub changed size")
    }

    // MARK: - strict + no-orientation drops more and re-emits nothing

    func testStrictNoOrientation() throws {
        let input = try fixture("kitchen_sink.jpg")
        let output = workDir.appendingPathComponent("strict.jpg")
        let r = try Scrubber.scrub(input: input, output: output,
                                   options: ScrubOptions(strict: true, keepOrientation: false))
        XCTAssertEqual(r.status, .ok)
        XCTAssertFalse(r.orientationKept, "no-orientation should not re-emit the block")
        XCTAssertGreaterThan(r.dropped, 5, "strict should drop more than the default policy")
    }
}
