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

import Testing
#if canImport(FoundationEssentials)
import FoundationEssentials
#elseif FOUNDATION_FRAMEWORK
import Foundation
#endif
import SIMDSerialization

// Input-reachable paths that used to trap (fatalError / precondition / force-unwrap)
// or accept malformed JSON, and now throw typed errors.

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawNumber: JSONDecodable {
    let number: JSONPrimitive.Number
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawNumber {
        RawNumber(number: try decoder.decodeNumber())
    }
}

/// Reads only the first byte from the iterator, then lets the decoder drain the rest.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct FirstByteVisitor: DecodingBytesVisitor {
    typealias DecodedValue = UInt8?
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> UInt8? {
        span.byteCount > 0 ? span.unsafeLoad(fromUncheckedByteOffset: 0, as: UInt8.self) : nil
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> UInt8? {
        try iterator.next()
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> UInt8? { array.first }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct FirstByte: JSONDecodable {
    let value: UInt8?
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> FirstByte {
        FirstByte(value: try decoder.decodeBytes(visitor: FirstByteVisitor()))
    }
}

@Suite("Decoder hardening: typed errors instead of traps")
struct DecoderHardeningTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decode<T: JSONDecodable>(_: T.Type, _ json: String) throws(CodingError.Decoding) -> T {
        try NewJSONDecoder().decode(T.self, from: Data(json.utf8).bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeNumber() on a non-number throws instead of trapping")
    func decodeNumberOnNonNumber() {
        for json in [#""abc""#, "true", "null", "[1]", "{}", "x"] {
            #expect(throws: CodingError.Decoding.self, "\(json)") { _ = try decode(RawNumber.self, json) }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Arbitrary-precision number paths enforce the RFC 8259 number grammar")
    func arbitraryPrecisionGrammar() throws {
        let invalid = ["1e", "1e+", "--1", "-", "1.e5", "1.", "01", "-01", "1-2", "1e5e5", "1..2", "1.5.2", "+1"]
        for json in invalid {
            #expect(throws: CodingError.Decoding.self, "decodeNumber \(json)") { _ = try decode(RawNumber.self, json) }
            #expect(throws: CodingError.Decoding.self, "JSONPrimitive \(json)") { _ = try decode(JSONPrimitive.self, json) }
            #expect(throws: CodingError.Decoding.self, "JSONPrimitive nested \(json)") {
                _ = try decode(JSONPrimitive.self, #"{"k":[\#(json)]}"#)
            }
        }
        for json in ["0", "-0", "1", "-12.5e-3", "1E+9", "0.000", "123456789012345678901234567890"] {
            #expect(try decode(RawNumber.self, json).number == JSONPrimitive.Number(extendedPrecisionRepresentation: json), "\(json)")
            #expect(try decode(JSONPrimitive.self, json) == .number(.init(extendedPrecisionRepresentation: json)), "\(json)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Array elements the closure leaves unconsumed are drained and validated")
    func unconsumedArrayElements() throws {
        // PartialRangeUpTo reads only the first element.
        #expect(try decode(PartialRangeUpTo<Int>.self, #"[3, 4, "x", {"k": [true, null]}]"#).upperBound == 3)
        for json in ["[3, 01]", "[3, 1e]", "[3, tru]", "[3, [1,,2]]", #"[3, "\q"]"#, "[3, 4"] {
            #expect(throws: CodingError.Decoding.self, "\(json)") { _ = try decode(PartialRangeUpTo<Int>.self, json) }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("InlineArray count mismatches throw descriptive errors")
    func inlineArrayCountMismatch() throws {
        #expect(try decode(InlineArray<2, Int>.self, "[1, 2]")[1] == 2)
        for json in ["[1]", "[1, 2, 3]", "[]"] {
            do {
                _ = try decode(InlineArray<2, Int>.self, json)
                Issue.record("expected an error for \(json)")
            } catch {
                #expect(error.debugDescription.contains("Expected exactly 2 elements"), "\(error.debugDescription)")
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Bool decoding of a truncated or wrong literal throws")
    func boolLiterals() {
        for json in ["tru", "fals", "t", "f", "trux", "falsy"] {
            #expect(throws: CodingError.Decoding.self, "\(json)") { _ = try decode(Bool.self, json) }
            #expect(throws: CodingError.Decoding.self, "\(json) in skipped member") {
                _ = try decode([String: Int].self, #"{"a":\#(json)}"#)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Byte-array iterator: early-stopping visitor drains and validates the rest")
    func byteArrayIteratorDrain() throws {
        #expect(try decode(FirstByte.self, "[7, 8, 9]").value == 7)
        #expect(try decode([FirstByte].self, "[[1, 2], [3]]").map(\.value) == [1, 3])
        // Previously these trapped with fatalError("TODO: Error types are confusing here").
        for json in [#"[7, "x"]"#, "[7, 300]", "[7, -1]", "[7, 8", "[7 8]", "[7, {}]"] {
            #expect(throws: CodingError.Decoding.self, "\(json)") { _ = try decode(FirstByte.self, json) }
        }
    }
}
