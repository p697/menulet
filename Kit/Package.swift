// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Kit",
    defaultLocalization: "zh-Hans",
    platforms: [.iOS(.v26), .macOS(.v26)],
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
        .target(name: "Ink", dependencies: ["Catalog"], resources: [.copy("Resources/Fonts"), .copy("Resources/Sounds"), .copy("Resources/Bottles")]),
        .target(name: "Screens", dependencies: ["Catalog", "Engine", "Ink"]),
        .target(name: "Scan", dependencies: ["Catalog"]),
        .executableTarget(name: "Gallery", dependencies: ["Catalog", "Engine", "Ink", "Screens"]),
        .testTarget(name: "CatalogTests", dependencies: ["Catalog"]),
        .testTarget(name: "ScreensTests", dependencies: ["Catalog", "Engine", "Screens"]),
        .testTarget(name: "EngineTests", dependencies: ["Catalog", "Engine"]),
        .testTarget(name: "InkTests", dependencies: ["Ink"]),
        .testTarget(name: "ScanTests", dependencies: ["Scan"]),
    ],
    swiftLanguageModes: [.v6]
)
