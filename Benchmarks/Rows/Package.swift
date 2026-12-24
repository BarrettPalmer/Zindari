// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Rows",
    products: [.library(name: "RowsShared", targets: ["RowsShared"])],
    dependencies: [.package(name: "zindari", path: "../..")],
    targets: [
        .target(name: "RowsShared", dependencies: [.product(name: "ZindariWeb", package: "zindari")]),
        .executableTarget(name: "Rows1000", dependencies: ["RowsShared"]),
        .executableTarget(name: "Rows10000", dependencies: ["RowsShared"]),
        .executableTarget(name: "List1000", dependencies: ["RowsShared"]),
        .executableTarget(name: "List10000", dependencies: ["RowsShared"]),
    ],
    swiftLanguageModes: [.v6]
)
