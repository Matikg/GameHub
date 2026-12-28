// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "Router",
    // macOS is listed only so that `swift test` can run without a simulator.
    platforms: [.iOS(.v26), .tvOS(.v26), .macOS(.v15)],
    products: [.library(name: "Router", targets: ["Router"])],
    dependencies: [.package(path: "../DependencyInjection")],
    targets: [
        .target(name: "Router", dependencies: ["DependencyInjection"]),
        .testTarget(name: "RouterTests", dependencies: ["Router", "DependencyInjection"])
    ]
)
