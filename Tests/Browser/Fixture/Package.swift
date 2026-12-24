// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Fixture",
    dependencies: [.package(name: "zindari", path: "../../..")],
    targets: [
        .executableTarget(
            name: "Fixture",
            dependencies: [
                .product(name: "ZindariModels", package: "zindari"),
                .product(name: "ZindariWeb", package: "zindari"),
            ]
        )
    ],
    swiftLanguageModes: [.v6]
)
