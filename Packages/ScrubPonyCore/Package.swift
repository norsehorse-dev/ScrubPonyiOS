// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ScrubPonyCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v13) // lets `swift test` run on macOS CI as well as the simulator
    ],
    products: [
        .library(name: "ScrubPonyCore", targets: ["ScrubPonyCore"])
    ],
    targets: [
        // The vendored C core (verbatim from ScrubPony) plus the sp_scrub shim.
        // Only include/sp_scrub.h is public; every core type stays private.
        .target(
            name: "CScrubPony",
            path: "Sources/CScrubPony",
            publicHeadersPath: "include"
        ),
        // The Swift API the app and Share Extension consume.
        .target(
            name: "ScrubPonyCore",
            dependencies: ["CScrubPony"],
            path: "Sources/ScrubPonyCore"
        ),
        // Parity gate: runs sp_scrub over the desktop fixtures and checks the
        // packed result against known-good values. Port of tests/run_golden.sh.
        .testTarget(
            name: "ScrubPonyCoreTests",
            dependencies: ["ScrubPonyCore"],
            path: "Tests/ScrubPonyCoreTests",
            resources: [.copy("Fixtures")]
        )
    ]
)
