// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "colada_sdk",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "colada-sdk", targets: ["colada_sdk"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework"),
        .package(url: "https://github.com/3laween/colada-sdk-ios.git", exact: "0.4.3"),
    ],
    targets: [
        .target(
            name: "colada_sdk",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework"),
                .product(name: "Colada", package: "colada-sdk-ios"),
            ]
        )
    ]
)
