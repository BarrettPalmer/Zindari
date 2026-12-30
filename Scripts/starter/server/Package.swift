// swift-tools-version: 6.3
import PackageDescription

// StarterShared and StarterClient do not list the server, so browser code that imports it does not compile.
let package = Package(
    name: "Starter",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(name: "zindari", path: "../../.."),
        .package(name: "zindari-hummingbird", path: "../../../Adapters/ZindariHummingbird"),
    ],
    targets: [
        .target(
            name: "StarterShared",
            dependencies: [
                .product(name: "ZindariNetworking", package: "zindari"),
                .product(name: "ZindariUI", package: "zindari"),
            ]
        ),
        .executableTarget(
            name: "StarterClient",
            dependencies: ["StarterShared", .product(name: "ZindariWeb", package: "zindari")]
        ),
        .executableTarget(
            name: "StarterServer",
            dependencies: [
                "StarterShared",
                .product(name: "ZindariServer", package: "zindari"),
                .product(name: "ZindariHummingbird", package: "zindari-hummingbird"),
            ]
        ),
        .testTarget(name: "StarterServerTests", dependencies: ["StarterServer"]),
    ],
    swiftLanguageModes: [.v6]
)
