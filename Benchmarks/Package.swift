// swift-tools-version: 6.4
//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2026 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//

import PackageDescription

// Usage (from this directory):
//   swift package benchmark                        # run all benchmarks
//   swift package benchmark --filter 'twitter.*'   # run a subset
//   swift package --allow-writing-to-package-directory benchmark baseline update <name>
//   swift package benchmark baseline compare <name>

let package = Package(
    name: "benchmarks",
    platforms: [.macOS("27"), .iOS("27"), .tvOS("27"), .watchOS("27"), .visionOS("27")],  // Should match the parent package
    dependencies: [
        .package(name: "swift-serialization-simd", path: ".."),
        .package(url: "https://github.com/apple/swift-collections", .upToNextMinor(from: "1.7.0")),
        .package(url: "https://github.com/ordo-one/benchmark", from: "1.11.1"),
    ],
    targets: [
        .executableTarget(
            name: "JSONBenchmarks",
            dependencies: [
                .product(name: "Benchmark", package: "benchmark"),
                .product(name: "SIMDSerialization", package: "swift-serialization-simd"),
                .product(name: "BasicContainers", package: "swift-collections"),
                .product(name: "OrderedCollections", package: "swift-collections"),
            ],
            path: "Benchmarks/JSON",
            resources: [.copy("Resources")],
            swiftSettings: [
                .swiftLanguageMode(.v5),
                .enableExperimentalFeature("Lifetimes"),
                .enableUpcomingFeature("MemberImportVisibility"),
            ],
            plugins: [
                .plugin(name: "BenchmarkPlugin", package: "benchmark")
            ]
        ),
    ]
)
