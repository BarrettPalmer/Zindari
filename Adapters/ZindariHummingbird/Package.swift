// swift-tools-version: 6.3
import PackageDescription

// A package of its own, so that applications without a server never download Hummingbird.
let package = Package(
    name: "zindari-hummingbird",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ZindariHummingbird", targets: ["ZindariHummingbird"])],
    dependencies: [
        .package(name: "zindari", path: "../.."),
        .package(url: "https://github.com/hummingbird-project/hummingbird.git", exact: "2.29.0"),
    ],
    targets: [
        .target(
            name: "ZindariHummingbird",
            dependencies: [
                .product(name: "ZindariServer", package: "zindari"),
                .product(name: "Hummingbird", package: "hummingbird"),
            ]
        ),
        .testTarget(
            name: "ZindariHummingbirdTests",
            dependencies: [
                "ZindariHummingbird", .product(name: "HummingbirdTesting", package: "hummingbird"),
            ]
        ),
    ],
    swiftLanguageModes: [.v6]
)
