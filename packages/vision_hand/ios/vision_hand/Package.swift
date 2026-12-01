// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "vision_hand",
    platforms: [
        .iOS("13.0")
    ],
    products: [
        .library(name: "vision-hand", targets: ["vision_hand"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "vision_hand",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: []
        )
    ]
)
