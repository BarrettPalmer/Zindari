// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Starter",
    platforms: [.macOS(.v14)],
    dependencies: [.package(name: "zindari", path: "../../..")],
    targets: [
        .executableTarget(name: "Starter", dependencies: [.product(name: "ZindariWeb", package: "zindari")]),
        .testTarget(
            name: "StarterTests",
            dependencies: ["Starter", .product(name: "ZindariUI", package: "zindari")]
        ),
    ],
    swiftLanguageModes: [.v6]
)
