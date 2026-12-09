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
import CompilerPluginSupport

// Embedded Swift: every library target must also build with
// `--toolset Toolsets/Embedded.json` (see .github/workflows/pull_request.yml).
//
// NOTE: Directories already use their final names (Serialization, SerializationMacros, ...).
// The target/module names below are still the imported NewCodable names; they will be
// renamed, and the JSON code split into SerializationJSON, in a later step.

var dependencies: [Package.Dependency] = []

if let useLocalDepsEnv = Context.environment["SWIFTCI_USE_LOCAL_DEPS"], !useLocalDepsEnv.isEmpty {
    let root = useLocalDepsEnv == "1" ? ".." : useLocalDepsEnv
    dependencies += [
        .package(name: "swift-collections", path: "\(root)/swift-collections"),
        .package(name: "swift-syntax", path: "\(root)/swift-syntax"),
    ]
} else {
    dependencies += [
        .package(url: "https://github.com/apple/swift-collections", .upToNextMinor(from: "1.7.0")),
        .package(url: "https://github.com/swiftlang/swift-syntax", "604.0.0"..<"700.0.0"),
    ]
}

let macroSwiftSettings: [SwiftSetting] = [
    .enableExperimentalFeature("StrictConcurrency"),
    .enableExperimentalFeature("ImportMacroAliases"),
    .enableUpcomingFeature("InferSendableFromCaptures"),
    .enableUpcomingFeature("MemberImportVisibility"),
    .swiftLanguageMode(.v5),
]

let package = Package(
    name: "swift-serialization-simd",
    products: [
        .library(name: "NewCodable", targets: ["NewCodable"]),
    ],
    dependencies: dependencies,
    targets: [
        .macro(
            name: "NewCodableMacros",
            dependencies: [
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "SwiftSyntaxMacros", package: "swift-syntax"),
                .product(name: "SwiftSyntaxBuilder", package: "swift-syntax"),
                .product(name: "SwiftDiagnostics", package: "swift-syntax"),
                .product(name: "SwiftCompilerPlugin", package: "swift-syntax"),
            ],
            path: "Sources/SerializationMacros",
            swiftSettings: macroSwiftSettings
        ),
        .target(
            name: "NewCodable",
            dependencies: [
                "NewCodableMacros",
                .product(name: "OrderedCollections", package: "swift-collections"),
                .product(name: "BasicContainers", package: "swift-collections"),
            ],
            path: "Sources/Serialization",
            swiftSettings: [
                .enableExperimentalFeature("BuiltinModule"),
                .enableExperimentalFeature("Lifetimes"),
                .enableExperimentalFeature("SuppressedAssociatedTypesWithDefaults"),
                .enableUpcomingFeature("MemberImportVisibility"),
            ]
        ),
        .target(
            name: "NewCodableCompileSmokeTest",
            dependencies: ["NewCodable"],
            path: "Sources/CompileSmokeTest"
        ),

        // Tests may use Foundation (FoundationEssentials where available) but the library must not.
        // FoundationSupport/ holds temporary copies of the Foundation conformances for NewCodable
        // that will live in swift-foundation once the dependency is reversed.
        .testTarget(
            name: "NewCodableTests",
            dependencies: [
                "NewCodable",
                .product(name: "OrderedCollections", package: "swift-collections"),
                .product(name: "BasicContainers", package: "swift-collections"),
            ],
            path: "Tests/SerializationTests",
            resources: [
                .copy("Resources/JSON"),
                .copy("Resources/JSON5"),
            ],
            swiftSettings: [
                .enableExperimentalFeature("Lifetimes"),
                .enableExperimentalFeature("SuppressedAssociatedTypesWithDefaults"),
                .enableUpcomingFeature("MemberImportVisibility"),
                // Apple SDKs only expose Foundation, not FoundationEssentials.
                .define("FOUNDATION_FRAMEWORK", .when(platforms: [.macOS, .iOS, .tvOS, .watchOS, .visionOS])),
            ]
        ),
        .testTarget(
            name: "NewCodableMacrosTests",
            dependencies: [
                "NewCodableMacros",
                .product(name: "SwiftSyntaxMacrosTestSupport", package: "swift-syntax"),
            ],
            path: "Tests/SerializationMacrosTests",
            swiftSettings: macroSwiftSettings
        ),
    ]
)
