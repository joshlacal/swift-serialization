//===----------------------------------------------------------------------===//
//
// This source file is part of the Swift.org open source project
//
// Copyright (c) 2014 - 2017 Apple Inc. and the Swift project authors
// Licensed under Apache License v2.0 with Runtime Library Exception
//
// See https://swift.org/LICENSE.txt for license information
// See https://swift.org/CONTRIBUTORS.txt for the list of Swift project authors
//
//===----------------------------------------------------------------------===//
//
#if canImport(FoundationEssentials)
import FoundationEssentials
#elseif FOUNDATION_FRAMEWORK
import Foundation
#endif

import class Foundation.Bundle

/// Loads a test resource that SwiftPM copied into this test target's resource bundle.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
func testData(forResource resource: String, withExtension ext: String, subdirectory: String? = nil) -> Data? {
    guard let url = Bundle.module.url(forResource: resource, withExtension: ext, subdirectory: subdirectory) else {
        return nil
    }
    return try? Data(contentsOf: url)
}
