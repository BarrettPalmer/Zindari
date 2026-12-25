// swift-tools-version: 6.3
import PackageDescription

// A package of its own, so that applications with another database never download this driver.
let package = Package(
    name: "zindari-postgres",
    platforms: [.macOS(.v14)],
    products: [.library(name: "ZindariPostgres", targets: ["ZindariPostgres"])],
    dependencies: [
        .package(name: "zindari", path: "../.."),
        .package(url: "https://github.com/vapor/postgres-nio.git", exact: "1.33.3"),
    ],
    targets: [
        .target(
            name: "ZindariPostgres",
            dependencies: [
                .product(name: "ZindariServer", package: "zindari"),
                .product(name: "PostgresNIO", package: "postgres-nio"),
            ]
        ),
        .testTarget(name: "ZindariPostgresTests", dependencies: ["ZindariPostgres"]),
    ],
    swiftLanguageModes: [.v6]
)
