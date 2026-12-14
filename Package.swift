// swift-tools-version: 6.4

import CompilerPluginSupport
import PackageDescription

let package = Package(
    name: "DirectJSON",
    platforms: [
        .macOS("27"),
        .iOS("27"),
    ],
    products: [
        .library(
            name: "DirectJSON",
            targets: ["DirectJSON"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-syntax", "604.0.0"..<"700.0.0"),
    ],
    targets: [
        .macro(
            name: "DirectJSONMacros",
            dependencies: [
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
            ]
        ),
        .target(
            name: "CDirectJSONSIMD",
            publicHeadersPath: "include"
        ),
        .target(
            name: "DirectJSON",
            dependencies: ["DirectJSONMacros", "CDirectJSONSIMD"],
            swiftSettings: [
                .enableExperimentalFeature("Lifetimes"),
            ]
        ),
        .testTarget(
            name: "DirectJSONTests",
            dependencies: [
                "DirectJSON",
                "DirectJSONMacros",
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacroExpansion", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacrosGenericTestSupport", package: "swift-syntax"),
            ],
            swiftSettings: [
                .enableExperimentalFeature("Lifetimes"),
            ]
        ),
    ]
)
