// swift-tools-version: 6.3
import PackageDescription

let package = Package(
    name: "Tasks",
    dependencies: [.package(name: "zindari", path: "../..")],
    targets: [
        .executableTarget(name: "Tasks", dependencies: [.product(name: "ZindariWeb", package: "zindari")])
    ],
    swiftLanguageModes: [.v6]
)
