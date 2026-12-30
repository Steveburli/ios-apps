// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "FWKKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "FWKKit", targets: ["FWKKit"]),
    ],
    targets: [
        .target(name: "FWKKit", resources: [.copy("Resources/data")]),
        .testTarget(name: "FWKKitTests", dependencies: ["FWKKit"], resources: [.copy("Resources/engine-cases.json")]),
    ]
)
