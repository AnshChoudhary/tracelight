// swift-tools-version:5.9
import PackageDescription

// TracelightCore: the pure-Swift heart of the app (map, matcher, rubric, DNS and IP packet handling).
// No UIKit, no NetworkExtension: it builds and tests on macOS and Linux, and is shared by the app and the tunnel extension.
// The Python package in ../tracelight is the reference implementation; golden tests pin this port to it.
let package = Package(
    name: "TracelightCore",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [.library(name: "TracelightCore", targets: ["TracelightCore"])],
    targets: [
        .target(name: "TracelightCore"),
        .testTarget(name: "TracelightCoreTests", dependencies: ["TracelightCore"], resources: [.copy("Resources")]),
    ]
)
