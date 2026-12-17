// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "RouteEats",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "RouteEatsCore"),
        .executableTarget(name: "RouteEats", dependencies: ["RouteEatsCore"]),
        .testTarget(name: "RouteEatsCoreTests", dependencies: ["RouteEatsCore"]),
    ]
)
