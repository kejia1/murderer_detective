// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MurdererDetective",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "GameCore", targets: ["GameCore"]),
        .library(name: "GameNet", targets: ["GameNet"]),
        .library(name: "GameRender", targets: ["GameRender"]),
        .executable(name: "MurdererDetectiveApp", targets: ["MurdererDetectiveApp"])
    ],
    targets: [
        .target(
            name: "GameCore",
            path: "Packages/GameCore/Sources/GameCore"
        ),
        .target(
            name: "GameNet",
            dependencies: ["GameCore"],
            path: "Packages/GameNet/Sources/GameNet"
        ),
        .target(
            name: "GameRender",
            dependencies: ["GameCore"],
            path: "Packages/GameRender/Sources/GameRender"
        ),
        .executableTarget(
            name: "MurdererDetectiveApp",
            dependencies: ["GameCore", "GameNet", "GameRender"],
            path: "App/Sources/MurdererDetectiveApp"
        ),
        .testTarget(
            name: "GameCoreTests",
            dependencies: ["GameCore"],
            path: "Packages/GameCore/Tests/GameCoreTests"
        ),
        .testTarget(
            name: "GameNetTests",
            dependencies: ["GameCore", "GameNet"],
            path: "Packages/GameNet/Tests/GameNetTests"
        )
    ]
)
