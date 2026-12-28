// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "DependencyInjection",
    // macOS is listed only so that `swift test` can run without a simulator.
    platforms: [.iOS(.v26), .tvOS(.v26), .macOS(.v15)],
    products: [
        .library(name: "DependencyInjection", targets: ["DependencyInjection"])
    ],
    targets: [
        .target(name: "DependencyInjection"),
        .testTarget(name: "DependencyInjectionTests", dependencies: ["DependencyInjection"])
    ]
)
