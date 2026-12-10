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

import SIMDSerialization

// Structs borrowed from SIMDSerializationTests

/// A JSON-specific decoding strategy that extracts the JSONPrimtivie.Number
/// of a JSON number using `decodeNumber()` on `JSONDecoderProtocol`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
struct JSONNumberDecodingStrategy: JSONDecodingStrategy {
    typealias Value = JSONPrimitive.Number

    func decode(from decoder: inout some (JSONDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> JSONPrimitive.Number {
        return try decoder.decodeNumber()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
struct DecodableByJSONNumberAsString {
    @DecodableBy(JSONNumberDecodingStrategy())
    let price: JSONPrimitive.Number
    let name: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
struct CodableByDictionaryWithLosslessKey {
    @CodableBy([.losslessStringConversion : .pass])
    let scores: [Int:String]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
enum SimpleStatus: Equatable {
    case active
    case inactive
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
enum TaskStatus: Equatable {
    @CodingKey("in_progress") case inProgress
    case done
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
enum FlexibleStatus: Equatable {
    @DecodableAlias("in-progress") @CodingKey("in_progress") case inProgress
    case done
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
enum Shape: Equatable {
    case circle(radius: Double)
    case point
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
enum Wrapper: Equatable {
    case single(Int)
    case pair(String, Int)
}
