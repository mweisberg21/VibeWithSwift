// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftUIComponents",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "IslandRefresh", targets: ["IslandRefresh"])
    ],
    targets: [
        .target(name: "IslandRefresh", path: "Components/IslandRefresh/Sources")
    ]
)
