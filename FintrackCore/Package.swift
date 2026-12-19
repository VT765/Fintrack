// swift-tools-version: 6.0
import PackageDescription

// Pure Swift: no UI, no SwiftData. Every number the app shows is computed
// here, so it can be tested on any machine (Linux CI included).
let package = Package(
    name: "FintrackCore",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "FintrackCore", targets: ["FintrackCore"]),
    ],
    targets: [
        .target(name: "FintrackCore"),
        .testTarget(name: "FintrackCoreTests", dependencies: ["FintrackCore"]),
    ]
)
