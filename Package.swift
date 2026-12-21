// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AStockVolume",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(
            name: "AStockVolume",
            targets: ["AStockVolume"]
        )
    ],
    targets: [
        .executableTarget(
            name: "AStockVolume",
            path: "Sources/AStockVolume"
        ),
        .testTarget(
            name: "AStockVolumeTests",
            dependencies: ["AStockVolume"],
            path: "Tests/AStockVolumeTests"
        )
    ]
)
