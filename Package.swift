// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Mado",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "MadoCore", targets: ["MadoCore"]),
        .executable(name: "Mado", targets: ["Mado"]),
    ],
    targets: [
        .target(name: "MadoCore", path: "Sources/MadoCore"),
        .executableTarget(name: "Mado", dependencies: ["MadoCore"], path: "Sources/Mado"),
        .testTarget(name: "MadoCoreTests", dependencies: ["MadoCore"], path: "Tests/MadoCoreTests"),
        .testTarget(name: "MadoTests", dependencies: ["Mado", "MadoCore"]),
    ],
    swiftLanguageVersions: [.v5]
)
