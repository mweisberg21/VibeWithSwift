// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftUIComponents",
    platforms: [.iOS(.v15)],
    products: [
        .library(name: "IslandRefresh", targets: ["IslandRefresh"]),
        .library(name: "WaveSlider", targets: ["WaveSlider"]),
        .library(name: "CascadeChart", targets: ["CascadeChart"]),
        .library(name: "RippleSignIn", targets: ["RippleSignIn"]),
        .library(name: "OverflowRing", targets: ["OverflowRing"]),
        .library(name: "BadgeSheet", targets: ["BadgeSheet"]),
        .library(name: "RollingTitle", targets: ["RollingTitle"]),
        .library(name: "AvatarUpload", targets: ["AvatarUpload"]),
        .library(name: "FlipCounter", targets: ["FlipCounter"]),
        .library(name: "FloatingTabs", targets: ["FloatingTabs"]),
        .library(name: "TearOffCalendar", targets: ["TearOffCalendar"]),
        .library(name: "KeyboardDock", targets: ["KeyboardDock"])
    ],
    targets: [
        .target(name: "IslandRefresh", path: "Components/IslandRefresh/Sources"),
        .target(name: "WaveSlider", path: "Components/WaveSlider/Sources"),
        .target(name: "CascadeChart", path: "Components/CascadeChart/Sources"),
        .target(name: "RippleSignIn", path: "Components/RippleSignIn/Sources"),
        .target(name: "OverflowRing", path: "Components/OverflowRing/Sources"),
        .target(name: "BadgeSheet", path: "Components/BadgeSheet/Sources"),
        .target(name: "RollingTitle", path: "Components/RollingTitle/Sources"),
        .target(name: "AvatarUpload", path: "Components/AvatarUpload/Sources"),
        .target(name: "FlipCounter", path: "Components/FlipCounter/Sources"),
        .target(name: "FloatingTabs", path: "Components/FloatingTabs/Sources"),
        .target(name: "TearOffCalendar", path: "Components/TearOffCalendar/Sources"),
        .target(name: "KeyboardDock", path: "Components/KeyboardDock/Sources")
    ]
)
