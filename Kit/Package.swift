// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kit",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS(.v18), .macOS(.v26)],
    products: [
        .library(name: "Catalog", targets: ["Catalog"]),
        .library(name: "Engine", targets: ["Engine"]),
        .library(name: "Ink", targets: ["Ink"]),
        .library(name: "Screens", targets: ["Screens"]),
        .library(name: "Scan", targets: ["Scan"]),
    ],
    targets: [
        .target(name: "Catalog", resources: [.process("Resources")]),
        .target(name: "Engine", dependencies: ["Catalog", "Scan"]),
        // The iOS app owns the two full-size art folders. Its widget links Ink
        // too, but needs only fonts and sound. macOS Gallery has its own bundle.
        .target(name: "InkPlates", path: "Sources/Ink",
                exclude: ["Resources/Fonts", "Resources/Sounds", "Components", "Core", "Illustration",
                          "Chime.swift", "CoastArt.swift", "Fonts.swift", "MixingSoundPlayer.swift"],
                sources: ["InkPlates.swift"], resources: [.copy("Resources/Bottles"), .copy("Resources/Coast")]),
        .target(name: "Ink", dependencies: ["Catalog", .target(name: "InkPlates", condition: .when(platforms: [.macOS]))],
                exclude: ["InkPlates.swift", "Resources/Bottles", "Resources/Coast"],
                resources: [.copy("Resources/Fonts"), .copy("Resources/Sounds")]),
        .target(name: "Screens", dependencies: ["Catalog", "Engine", "Ink"]),
        .target(name: "Scan", dependencies: ["Catalog"]),
        .executableTarget(name: "Gallery", dependencies: ["Catalog", "Engine", "Ink", "Screens"]),
        .testTarget(name: "CatalogTests", dependencies: ["Catalog"]),
        .testTarget(name: "ScreensTests", dependencies: ["Catalog", "Engine", "Screens"]),
        .testTarget(name: "EngineTests", dependencies: ["Catalog", "Engine"]),
        .testTarget(name: "InkTests", dependencies: ["Ink"]),
        // Keeps every core and the graphics device busy, so it runs in a process of its own.
        .testTarget(name: "PourTests", dependencies: ["Catalog", "Ink"]),
        .testTarget(name: "ScanTests", dependencies: ["Scan"]),
    ],
    swiftLanguageModes: [.v6]
)
