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

import Benchmark
import Foundation
import SIMDSerialization

// MARK: Top-level coder shims
//
// The benchmark models conform to both `JSONDecodable`/`JSONEncodable` and
// `CommonDecodable`/`CommonEncodable`, so `NewJSONDecoder.decode(_:from:)` is
// ambiguous. These shims pick the protocol family explicitly.

protocol CommonTopLevelEncoder: ~Copyable {
    func encode(_ value: borrowing some CommonEncodable & ~Copyable) throws(CodingError.Encoding) -> Data
}
protocol JSONTopLevelEncoder: ~Copyable {
    func encode(_ value: borrowing some JSONEncodable & ~Copyable) throws(CodingError.Encoding) -> Data
}
protocol CommonTopLevelDecoder: ~Copyable {
    func decode<T: CommonDecodable>(_ type: T.Type, from data: Data) throws(CodingError.Decoding) -> T
}
protocol JSONTopLevelDecoder: ~Copyable {
    func decode<T: JSONDecodable>(_ type: T.Type, from data: Data) throws(CodingError.Decoding) -> T
}

extension NewJSONEncoder: CommonTopLevelEncoder { }
extension NewJSONEncoder: JSONTopLevelEncoder { }
extension NewJSONDecoder: CommonTopLevelDecoder { }
extension NewJSONDecoder: JSONTopLevelDecoder { }

// MARK: Resources

func resourceData(_ name: String) -> Data {
    let url = Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Resources")!
    return try! Data(contentsOf: url)
}

let twitterData = resourceData("twitter")
let canadaData = resourceData("canada")
let catalogData = resourceData("citm_catalog")

// MARK: Configuration

extension Benchmark.Configuration {
    /// Standard configuration for throughput-style benchmarks that process `bytes` per iteration.
    static var standard: Benchmark.Configuration {
        Benchmark.Configuration(
            metrics: [.wallClock, .cpuTotal, .mallocCountTotal, .throughput],
            scalingFactor: .one,
            maxDuration: .seconds(3)
        )
    }
}

/// `Benchmark.blackHole` requires `Copyable`; this variant accepts noncopyable results.
@inline(never)
func blackHoleNoncopyable<T: ~Copyable & ~Escapable>(_ t: consuming T) {}
