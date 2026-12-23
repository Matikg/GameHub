// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "LocalConnection",
    // macOS is listed only so that `swift test` can run without a simulator.
    platforms: [.iOS(.v26), .tvOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "LocalConnection", targets: ["LocalConnection"]),
        .library(name: "ConnectionDemo", targets: ["ConnectionDemo"])
    ],
    targets: [
        .target(name: "LocalConnection"),
        .target(name: "ConnectionDemo", dependencies: ["LocalConnection"]),
        .testTarget(name: "LocalConnectionTests", dependencies: ["LocalConnection"]),
        .testTarget(name: "ConnectionDemoTests", dependencies: ["ConnectionDemo", "LocalConnection"])
    ]
)
