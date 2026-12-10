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
// Full Foundation where it exists: this file uses APIs that FoundationEssentials, the module
// the other test files import on Linux, does not have.
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
@testable import SIMDSerialization

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodePrettyString<T: JSONEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init(pretty: true)
) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in
        raw.withUnsafeBytes { Array($0) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrettyRawSpanBytes: JSONEncodable {
    let bytes: [UInt8]
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeBytes(bytes.span.bytes)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrettyArrayBytes: JSONEncodable {
    let bytes: [UInt8]
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeBytes(bytes)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrettySequenceBytes: JSONEncodable {
    let bytes: [UInt8]
    let passCount: Bool
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        let seq = AnySequence(bytes)
        try encoder.encodeBytes(seq, count: passCount ? bytes.count : nil)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrettyEnumCaseEmpty: JSONEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        let name = "emptyCase"
        try encoder.encodeEnumCase(name.utf8Span)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrettyNestedEmptyContainers: JSONEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
            try dict.encode(key: "rawSpan", value: PrettyRawSpanBytes(bytes: []))
            try dict.encode(key: "u8Bytes", value: PrettyArrayBytes(bytes: []))
            try dict.encode(key: "seqBytes", value: PrettySequenceBytes(bytes: [], passCount: true))
            try dict.encode(key: "seqBytesNilCount", value: PrettySequenceBytes(bytes: [], passCount: false))
            try dict.encode(key: "data", value: Data())
            try dict.encode(key: "emptyArray", value: [Int]())
            try dict.encode(key: "emptyDict", value: [String: Int]())
            try dict.encode(key: "afterEmpty", value: "stillIndented")
            try dict.encode(key: "nestedArrays") { inner throws(CodingError.Encoding) in
                try inner.encodeArray { arr throws(CodingError.Encoding) in
                    try arr.encode(PrettyRawSpanBytes(bytes: []))
                    try arr.encode([Int]())
                    try arr.encode([1, 2])
                    try arr.encode(PrettyArrayBytes(bytes: [9]))
                    try arr.encode(PrettyRawSpanBytes(bytes: []))
                }
            }
            try dict.encode(key: "enumEmpty", value: PrettyEnumCaseEmpty())
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct DeepNestedEmptyBytes: JSONEncodable {
    let depth: Int
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        if depth == 0 {
            let empty: [UInt8] = []
            try encoder.encodeBytes(empty.span.bytes)
        } else {
            try encoder.encodeArray { arr throws(CodingError.Encoding) in
                try arr.encode(DeepNestedEmptyBytes(depth: depth - 1))
            }
        }
    }
}

private final class PrettyStackBox<T>: @unchecked Sendable {
    var value: T?
}

private func runOnLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = PrettyStackBox<T>()
    let done = DispatchSemaphore(value: 0)
    let thread = Thread {
        box.value = body()
        done.signal()
    }
    thread.stackSize = 32 << 20
    thread.start()
    done.wait()
    return box.value!
}

@Suite("Pretty-Print Empty Container Regression Tests")
struct PrettyPrintRegressionTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Top-level empty byte arrays and empty containers do not trap under pretty: true")
    func topLevelEmptyContainersPretty() throws {
        // Every empty byte-array encoding path
        #expect(try encodePrettyString(PrettyRawSpanBytes(bytes: [])) == "[]")
        #expect(try encodePrettyString(PrettyArrayBytes(bytes: [])) == "[]")
        #expect(try encodePrettyString(PrettySequenceBytes(bytes: [], passCount: true)) == "[]")
        #expect(try encodePrettyString(PrettySequenceBytes(bytes: [], passCount: false)) == "[]")
        #expect(try encodePrettyString(Data()) == "[]")
        #expect(try encodePrettyString([UInt8]()) == "[]")

        // Other empty arrays and objects
        #expect(try encodePrettyString([Int]()) == "[]")
        #expect(try encodePrettyString([String]()) == "[]")
        #expect(try encodePrettyString([String: Int]()) == "{}")
        #expect(try encodePrettyString(JSONPrimitive.array([])) == "[]")
        #expect(try encodePrettyString(JSONPrimitive.dictionary([])) == "{}")

        // Empty enum case with no associated values
        let enumOut = try encodePrettyString(PrettyEnumCaseEmpty())
        #expect(enumOut == "{\n  \"emptyCase\" : {}\n}")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Nested empty byte arrays, empty arrays, and empty dicts preserve exact indentation")
    func nestedEmptyContainersPretty() throws {
        let out = try encodePrettyString(PrettyNestedEmptyContainers())
        let expected = #"""
            {
              "rawSpan" : [],
              "u8Bytes" : [],
              "seqBytes" : [],
              "seqBytesNilCount" : [],
              "data" : [],
              "emptyArray" : [],
              "emptyDict" : {},
              "afterEmpty" : "stillIndented",
              "nestedArrays" : [
                [],
                [],
                [
                  1,
                  2
                ],
                [
                  9
                ],
                []
              ],
              "enumEmpty" : {
                "emptyCase" : {}
              }
            }
            """#
        #expect(out == expected)

        // Must round-trip cleanly through NewJSONDecoder
        let decoded = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(out.utf8))
        guard case .dictionary(let pairs) = decoded else {
            Issue.record("Expected dictionary from pretty-printed output")
            return
        }
        let dict = Dictionary(uniqueKeysWithValues: pairs.map { ($0.key, $0.value) })
        #expect(dict["rawSpan"] == .array([]))
        #expect(dict["u8Bytes"] == .array([]))
        #expect(dict["seqBytes"] == .array([]))
        #expect(dict["data"] == .array([]))
        #expect(dict["emptyArray"] == .array([]))
        #expect(dict["emptyDict"] == .dictionary([]))
        #expect(dict["afterEmpty"] == .string("stillIndented"))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Pretty-print parity across byte-encoding paths for empty, single, and multi-byte inputs")
    func prettyByteEncodingParity() throws {
        let samples: [[UInt8]] = [[], [0], [255], [0, 42, 255]]
        for sample in samples {
            let expected = try encodePrettyString(sample)
            #expect(try encodePrettyString(PrettyRawSpanBytes(bytes: sample)) == expected)
            #expect(try encodePrettyString(PrettyArrayBytes(bytes: sample)) == expected)
            #expect(try encodePrettyString(PrettySequenceBytes(bytes: sample, passCount: true)) == expected)
            #expect(try encodePrettyString(PrettySequenceBytes(bytes: sample, passCount: false)) == expected)
            #expect(try encodePrettyString(Data(sample)) == expected)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Deeply nested empty byte arrays (>10 indent levels and depth 512/513 boundary) under pretty: true")
    func deeplyNestedEmptyBytesPretty() throws {
        // Depth 15 exercises writeIndent()'s `default:` loop (>10) with an empty byte array at the leaf.
        let deep15 = try encodePrettyString(DeepNestedEmptyBytes(depth: 15))
        #expect(deep15.contains("[]"))
        let parsed15 = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(deep15.utf8))
        var cursor = parsed15
        for _ in 0..<15 {
            guard case .array(let elems) = cursor, elems.count == 1 else {
                Issue.record("Expected single-element nested array")
                return
            }
            cursor = elems[0]
        }
        #expect(cursor == .array([]))

        // Depth 511 outer arrays + 1 empty byte array = 512 succeeds; 512 + 1 = 513 throws without trapping.
        let ok512: Result<String, CodingError.Encoding> = runOnLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodePrettyString(DeepNestedEmptyBytes(depth: 511)))
            } catch {
                return .failure(error)
            }
        }
        if case .failure(let err) = ok512 {
            Issue.record("Expected depth-512 pretty empty bytes to succeed, got \(err)")
        }

        let fail513: Result<String, CodingError.Encoding> = runOnLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodePrettyString(DeepNestedEmptyBytes(depth: 512)))
            } catch {
                return .failure(error)
            }
        }
        if case .success = fail513 {
            Issue.record("Expected depth-513 pretty empty bytes to throw CodingError.Encoding")
        }
    }
}
