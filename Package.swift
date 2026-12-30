// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "zindari",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "ZindariModels", targets: ["ZindariModels"]),
        .library(name: "ZindariNetworking", targets: ["ZindariNetworking"]),
        .plugin(name: "ZindariPages", targets: ["ZindariPages"]),
        .library(name: "ZindariRouter", targets: ["ZindariRouter"]),
        .library(name: "ZindariServer", targets: ["ZindariServer"]),
        .library(name: "ZindariSignals", targets: ["ZindariSignals"]),
        .library(name: "ZindariUI", targets: ["ZindariUI"]),
        .library(name: "ZindariWeb", targets: ["ZindariWeb"]),
    ],
    targets: [
        .target(name: "ZindariModels"),
        .target(
            name: "ZindariNetworking", dependencies: ["ZindariModels", "ZindariRouter", "ZindariSignals"]),
        .target(name: "ZindariRouter", dependencies: ["ZindariModels"]),
        .target(name: "ZindariServer", dependencies: ["ZindariModels", "ZindariRouter", "ZindariUI"]),
        .target(name: "ZindariSignals"),
        .target(name: "ZindariUI", dependencies: ["ZindariRouter", "ZindariSignals"]),
        .target(name: "CZindariWebBridge"),
        .target(
            name: "ZindariWeb",
            dependencies: [
                "ZindariNetworking",
                "ZindariUI",
                .target(name: "CZindariWebBridge", condition: .when(platforms: [.wasi])),
            ]
        ),
        // Runs while an application is built, never inside it.
        .plugin(name: "ZindariPages", capability: .buildTool(), dependencies: ["ZindariPageList"]),
        .executableTarget(name: "ZindariPageList", path: "Plugins/ZindariPageList"),
        .testTarget(name: "ZindariModelsTests", dependencies: ["ZindariModels"]),
        .testTarget(name: "ZindariNetworkingTests", dependencies: ["ZindariNetworking"]),
        .testTarget(name: "ZindariPageListTests", dependencies: ["ZindariPageList"]),
        .testTarget(name: "ZindariRouterTests", dependencies: ["ZindariRouter"]),
        .testTarget(name: "ZindariServerTests", dependencies: ["ZindariServer"]),
        .testTarget(name: "ZindariSignalsTests", dependencies: ["ZindariSignals"]),
        .testTarget(name: "ZindariUITests", dependencies: ["ZindariUI"]),
        .testTarget(name: "ZindariWebTests", dependencies: ["ZindariWeb"]),
    ],
    swiftLanguageModes: [.v6]
)
