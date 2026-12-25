// swift-tools-version: 6.3
import PackageDescription

// OrdersShared and OrdersClient do not list OrdersServer, so browser code that imports it does not compile.
let package = Package(
    name: "Orders",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(name: "zindari", path: "../.."),
        .package(name: "zindari-hummingbird", path: "../../Adapters/ZindariHummingbird"),
        .package(name: "zindari-postgres", path: "../../Adapters/ZindariPostgres"),
    ],
    targets: [
        .target(
            name: "OrdersShared",
            dependencies: [
                .product(name: "ZindariNetworking", package: "zindari"),
                .product(name: "ZindariRouter", package: "zindari"),
                .product(name: "ZindariUI", package: "zindari"),
            ]
        ),
        .executableTarget(
            name: "OrdersClient",
            dependencies: ["OrdersShared", .product(name: "ZindariWeb", package: "zindari")]
        ),
        .executableTarget(
            name: "OrdersServer",
            dependencies: [
                "OrdersShared",
                .product(name: "ZindariServer", package: "zindari"),
                .product(name: "ZindariHummingbird", package: "zindari-hummingbird"),
                .product(name: "ZindariPostgres", package: "zindari-postgres"),
            ]
        ),
        .testTarget(name: "OrdersServerTests", dependencies: ["OrdersServer"]),
    ],
    swiftLanguageModes: [.v6]
)
