// swift-tools-version: 6.4

import Foundation
import PackageDescription

let rootPackageIdentity = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .lastPathComponent

let package = Package(
    name: "DirectJSONBenchmark",
    platforms: [
        .macOS("27"),
        .iOS("27"),
    ],
    dependencies: [
        .package(path: "../.."),
        .package(url: "https://github.com/swiftlang/swift-serialization.git", branch: "main"),
        .package(url: "https://github.com/ibireme/yyjson.git", from: "0.13.0"),
    ],
    targets: [
        .executableTarget(
            name: "DirectJSONBenchmark",
            dependencies: [
                .product(name: "DirectJSON", package: rootPackageIdentity),
                .product(name: "Serialization", package: "swift-serialization"),
                .product(name: "SerializationJSON", package: "swift-serialization"),
                .product(name: "yyjson", package: "yyjson"),
            ],
            swiftSettings: [
                .enableExperimentalFeature("Lifetimes"),
            ]
        ),
    ]
)
