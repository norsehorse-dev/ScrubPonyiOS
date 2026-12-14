import XCTest
@testable import ScrubPonyCore

/// Exercises the engine layer: staging, the format-based output rename, the
/// outcome taxonomy, and the batch summary. Complements ScrubberParityTests,
/// which checks the raw core numbers.
final class ScrubEngineTests: XCTestCase {

    private var engine: ScrubEngine!
    private var workDir: URL!

    override func setUpWithError() throws {
        workDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("scrubpony-engine-\(UUID().uuidString)", isDirectory: true)
        engine = try ScrubEngine(workingDirectory: workDir)
    }

    override func tearDownWithError() throws {
        engine = nil
        try? FileManager.default.removeItem(at: workDir)
    }

    private func fixture(_ name: String) throws -> URL {
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        return try XCTUnwrap(
            Bundle.module.url(forResource: base, withExtension: ext, subdirectory: "Fixtures"),
            "missing fixture \(name)")
    }

    // The output file is renamed to the format the core actually detected.

    func testOutputRenamedToDetectedFormat() throws {
        let cases: [(file: String, ext: String, format: ImageFormat)] = [
            ("phone_gps.jpg", "jpg", .jpeg),
            ("png_metadata.png", "png", .png),
            ("webp_metadata.webp", "webp", .webp),
            ("heic_metadata.heic", "heic", .heic)
        ]
        for c in cases {
            let r = engine.scrubOne(ScrubInput(url: try fixture(c.file)))
            XCTAssertEqual(r.outcome, .scrubbed, "\(c.file): \(r.message)")
            XCTAssertEqual(r.format, c.format, "\(c.file): format")
            let out = try XCTUnwrap(r.outputURL, "\(c.file): no output")
            XCTAssertEqual(out.pathExtension, c.ext, "\(c.file): output extension")
            XCTAssertEqual(out.lastPathComponent, c.file, "\(c.file): output keeps the original name")
            XCTAssertTrue(FileManager.default.fileExists(atPath: out.path))
            XCTAssertGreaterThan(r.bytesRemoved, 0, "\(c.file): expected bytes removed")
        }
    }

    // A clean file scrubs to a copy but reports nothing removed; a re-scrub of
    // any output is already clean.

    func testAlreadyCleanAndIdempotent() throws {
        let clean = engine.scrubOne(ScrubInput(url: try fixture("clean_no_metadata.jpg")))
        XCTAssertEqual(clean.outcome, .alreadyClean)
        XCTAssertEqual(clean.message, "already clean")
        XCTAssertNotNil(clean.outputURL, "a copy should still be produced")

        let first = engine.scrubOne(ScrubInput(url: try fixture("phone_gps.jpg")))
        XCTAssertEqual(first.outcome, .scrubbed)
        XCTAssertTrue(first.hadGPS)

        let firstOut = try XCTUnwrap(first.outputURL)
        let second = engine.scrubOne(ScrubInput(url: firstOut))
        XCTAssertEqual(second.outcome, .alreadyClean, "GPS/metadata survived the first pass")
        XCTAssertFalse(second.hadGPS)
    }

    // A non-image is reported as unsupported, not failed, and no copy is made.

    func testUnsupportedForNonImage() throws {
        let junk = workDir.appendingPathComponent("notes.txt")
        try "just some text, definitely not a photo".write(to: junk, atomically: true, encoding: .utf8)

        let r = engine.scrubOne(ScrubInput(url: junk))
        XCTAssertEqual(r.outcome, .unsupported)
        XCTAssertEqual(r.message, "not a JPEG, PNG, WebP, or HEIC, skipped")
        XCTAssertNil(r.outputURL)
    }

    // The original input file is never modified.

    func testOriginalUntouched() throws {
        // Work from a copy we own so the read-only bundle resource isn't the
        // thing under test (the engine must not touch whatever we hand it).
        let original = workDir.appendingPathComponent("keepme.jpg")
        try FileManager.default.copyItem(at: try fixture("phone_gps.jpg"), to: original)
        let before = try Data(contentsOf: original)

        _ = engine.scrubOne(ScrubInput(url: original))

        let after = try Data(contentsOf: original)
        XCTAssertEqual(before, after, "the engine modified the caller's original")
    }

    // A mixed batch tallies each outcome and rolls up GPS and bytes.

    func testBatchSummary() throws {
        let junk = workDir.appendingPathComponent("readme.txt")
        try "nope".write(to: junk, atomically: true, encoding: .utf8)

        let inputs = [
            ScrubInput(url: try fixture("clean_no_metadata.jpg")), // already clean
            ScrubInput(url: try fixture("phone_gps.jpg")),         // scrubbed, has GPS
            ScrubInput(url: try fixture("kitchen_sink.jpg")),      // scrubbed, has GPS
            ScrubInput(url: junk)                                  // unsupported
        ]
        let summary = engine.scrub(inputs)

        XCTAssertEqual(summary.results.count, 4)
        XCTAssertEqual(summary.scrubbed, 2)
        XCTAssertEqual(summary.alreadyClean, 1)
        XCTAssertEqual(summary.unsupported, 1)
        XCTAssertEqual(summary.failed, 0)
        XCTAssertEqual(summary.withGPS, 2)
        XCTAssertGreaterThan(summary.bytesRemoved, 0)
    }

    // Two inputs with the same name both get a copy under that name.

    func testSameNameTwiceDoesNotCollide() throws {
        let a = engine.scrubOne(ScrubInput(url: try fixture("phone_gps.jpg")))
        let b = engine.scrubOne(ScrubInput(url: try fixture("phone_gps.jpg")))
        let outA = try XCTUnwrap(a.outputURL)
        let outB = try XCTUnwrap(b.outputURL)
        XCTAssertEqual(outA.lastPathComponent, "phone_gps.jpg")
        XCTAssertEqual(outB.lastPathComponent, "phone_gps.jpg")
        XCTAssertNotEqual(outA, outB)
        XCTAssertTrue(FileManager.default.fileExists(atPath: outA.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: outB.path))
    }

    // A dated name is replaced with a neutral camera-style one.

    func testDatedNameIsNotKept() throws {
        let r = engine.scrubOne(ScrubInput(url: try fixture("phone_gps.jpg"),
                                           displayName: "IMG_20261107_231000.jpg"))
        let out = try XCTUnwrap(r.outputURL)
        XCTAssertNotNil(out.lastPathComponent.range(of: #"^IMG_\d{4}\.jpg$"#, options: .regularExpression))
    }

    // clearWorkingFiles empties the staging and output directories.

    func testClearWorkingFiles() throws {
        _ = engine.scrubOne(ScrubInput(url: try fixture("phone_gps.jpg")))
        let outputs = try FileManager.default.contentsOfDirectory(
            at: engine.outputDirectory, includingPropertiesForKeys: nil)
        XCTAssertFalse(outputs.isEmpty)

        engine.clearWorkingFiles()
        let after = try FileManager.default.contentsOfDirectory(
            at: engine.outputDirectory, includingPropertiesForKeys: nil)
        XCTAssertTrue(after.isEmpty)
    }
}
