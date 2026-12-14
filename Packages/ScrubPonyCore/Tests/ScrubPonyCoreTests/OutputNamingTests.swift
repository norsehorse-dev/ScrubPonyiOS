import XCTest
@testable import ScrubPonyCore

final class OutputNamingTests: XCTestCase {

    private func isNeutral(_ name: String) -> Bool {
        name.range(of: #"^IMG_\d{4}\.[A-Za-z]+$"#, options: .regularExpression) != nil
    }

    func testKeepsAnOrdinaryName() {
        XCTAssertEqual(OutputNaming.outputName(original: "IMG_1234.jpg", formatExt: "jpg"), "IMG_1234.jpg")
        XCTAssertEqual(OutputNaming.outputName(original: "holiday beach.png", formatExt: "png"), "holiday beach.png")
    }

    func testKeepsTheTypedExtensionWhenItMatchesTheFormat() {
        XCTAssertEqual(OutputNaming.outputName(original: "IMG_0007.HEIC", formatExt: "heic"), "IMG_0007.HEIC")
        XCTAssertEqual(OutputNaming.outputName(original: "DSC_0042.JPG", formatExt: "jpg"), "DSC_0042.JPG")
        XCTAssertEqual(OutputNaming.outputName(original: "scan.jpeg", formatExt: "jpg"), "scan.jpeg")
    }

    func testReplacesAnExtensionThatDisagreesWithTheFormat() {
        XCTAssertEqual(OutputNaming.outputName(original: "picture.jpg", formatExt: "png"), "picture.png")
        XCTAssertEqual(OutputNaming.outputName(original: "picture", formatExt: "jpg"), "picture.jpg")
    }

    func testRenamesNamesThatCarryADate() {
        let dated = [
            "IMG_20261107_231000.jpg",
            "PXL_20261107_231000123.jpg",
            "Screenshot_2026-11-07-23-10-00.png",
            "Screenshot 2026-11-07 at 23.10.00.png",
            "IMG-20261107-WA0003.jpg",
            "1730000000000.jpg",
            "FB_IMG_1730000000.jpg"
        ]
        for name in dated {
            let ext = (name as NSString).pathExtension
            let out = OutputNaming.outputName(original: name, formatExt: ext)
            XCTAssertTrue(isNeutral(out), "\(name) -> \(out)")
            XCTAssertTrue(out.hasSuffix("." + ext))
        }
    }

    func testLeavesShortCameraCountersAlone() {
        for stem in ["IMG_1234", "IMG_E1234", "DSC_0042", "P1010023", "GOPR0123", "photo 12", "2026"] {
            XCTAssertFalse(OutputNaming.carriesDate(stem), stem)
        }
    }

    func testFallsBackWhenThereIsNoRealName() {
        XCTAssertTrue(isNeutral(OutputNaming.outputName(original: nil, formatExt: "jpg")))
        XCTAssertTrue(isNeutral(OutputNaming.outputName(original: "  ", formatExt: "webp")))
        XCTAssertTrue(isNeutral(OutputNaming.outputName(original: ".jpg", formatExt: "jpg")))
        XCTAssertTrue(isNeutral(OutputNaming.outputName(
            original: "3F2504E0-4F89-11D3-9A0C-0305E82C3301.jpeg", formatExt: "jpg")))
        XCTAssertTrue(isNeutral(OutputNaming.outputName(original: "FullSizeRender.jpg", formatExt: "jpg")))
    }

    func testShownName() {
        XCTAssertEqual(OutputNaming.shownName("IMG_1234.HEIC", fallbackExt: "jpg"), "IMG_1234.HEIC")
        XCTAssertEqual(OutputNaming.shownName("IMG_20261107_231000.jpg", fallbackExt: "jpg"), "IMG_20261107_231000.jpg")
        XCTAssertTrue(isNeutral(OutputNaming.shownName(nil, fallbackExt: "heic")))
        XCTAssertTrue(isNeutral(OutputNaming.shownName("3F2504E0-4F89-11D3-9A0C-0305E82C3301.heic", fallbackExt: "jpg")))
    }

    func testStripsPathSeparators() {
        XCTAssertEqual(OutputNaming.outputName(original: "a/b\\c.jpg", formatExt: "jpg"), "a_b_c.jpg")
    }
}
