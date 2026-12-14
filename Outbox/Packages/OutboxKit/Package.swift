// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "OutboxKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "OutboxKit", targets: ["OutboxKit"]),
    ],
    targets: [
        .target(name: "OutboxKit"),
        .testTarget(name: "OutboxKitTests", dependencies: ["OutboxKit"]),
    ]
)
