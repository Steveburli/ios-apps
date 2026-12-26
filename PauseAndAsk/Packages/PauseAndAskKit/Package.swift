// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PauseAndAskKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "PauseAndAskKit", targets: ["PauseAndAskKit"]),
    ],
    targets: [
        .target(name: "PauseAndAskKit"),
        .testTarget(name: "PauseAndAskKitTests", dependencies: ["PauseAndAskKit"]),
    ]
)
