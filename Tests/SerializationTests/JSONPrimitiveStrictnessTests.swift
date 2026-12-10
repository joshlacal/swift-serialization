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

/// Visitor that eagerly walks every value through `decodeAny`, never asking for
/// arbitrary-precision numbers (the opposite of `JSONPrimitive`'s internal visitor).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EagerAnyVisitor: JSONDecodingVisitor {
    typealias DecodedValue = Int

    func visit(decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Int {
        var count = 0
        try decoder.decodeEachKeyAndValue { _, value throws(CodingError.Decoding) in
            count += try value.decodeAny(self)
            return false
        }
        return count + 1
    }

    func visit(decoder: inout some JSONArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> Int {
        var count = 0
        try decoder.decodeEachElement { element throws(CodingError.Decoding) in
            count += try element.decodeAny(self)
        }
        return count + 1
    }

    var prefersArbitraryPrecisionNumbers: Bool { false }
    func visitArbitraryPrecisionNumber(_ span: UTF8Span) throws(CodingError.Decoding) -> Int { 1 }
    func visitArbitraryPrecisionNumber(_ string: String) throws(CodingError.Decoding) -> Int { 1 }
    func visitNone() throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ bool: Bool) throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ integer: Int64) throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ integer: UInt64) throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ number: Double) throws(CodingError.Decoding) -> Int { 1 }
    func visitString(_ string: String) throws(CodingError.Decoding) -> Int { 1 }
    func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> Int { 1 }
}

/// Same walk, but opting into arbitrary-precision numbers (the `JSONPrimitive` path).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ArbitraryPrecisionAnyVisitor: JSONDecodingVisitor {
    typealias DecodedValue = Int

    func visit(decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Int {
        var count = 0
        try decoder.decodeEachKeyAndValue { _, value throws(CodingError.Decoding) in
            count += try value.decodeAny(self)
            return false
        }
        return count + 1
    }

    func visit(decoder: inout some JSONArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> Int {
        var count = 0
        try decoder.decodeEachElement { element throws(CodingError.Decoding) in
            count += try element.decodeAny(self)
        }
        return count + 1
    }

    var prefersArbitraryPrecisionNumbers: Bool { true }
    func visitArbitraryPrecisionNumber(_ span: UTF8Span) throws(CodingError.Decoding) -> Int { 1 }
    func visitArbitraryPrecisionNumber(_ string: String) throws(CodingError.Decoding) -> Int { 1 }
    func visitNone() throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ bool: Bool) throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ integer: Int64) throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ integer: UInt64) throws(CodingError.Decoding) -> Int { 1 }
    func visit(_ number: Double) throws(CodingError.Decoding) -> Int { 1 }
    func visitString(_ string: String) throws(CodingError.Decoding) -> Int { 1 }
    func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> Int { 1 }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EagerAny: JSONDecodable {
    let count: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> EagerAny {
        EagerAny(count: try decoder.decodeAny(EagerAnyVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ArbitraryAny: JSONDecodable {
    let count: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> ArbitraryAny {
        ArbitraryAny(count: try decoder.decodeAny(ArbitraryPrecisionAnyVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeBytes<T: JSONDecodable>(_ type: T.Type, _ bytes: [UInt8]) throws(CodingError.Decoding) -> T {
    try NewJSONDecoder().decode(T.self, from: Data(bytes))
}

/// Malformed documents (RFC 8259). Each is checked standalone, nested in an array and as an object member.
private let malformedNumberTexts: [String] = [
    "--45", "012", "-074", "2186-", "-", "1.", ".5", "1e", "1e+", "-01", "00", "1.e5", "+1", "0x10", "1..2", "1ee2", "01.5",
]

private let malformedDocuments: [[UInt8]] = [
    Array("{\"a\":01}".utf8),
    Array("[1 2]".utf8),
    Array("{\"a\" 1}".utf8),
    Array("{\"a\":}".utf8),
    Array("[".utf8),
    Array("{".utf8),
    Array("{\"a\":1".utf8),
    Array("[,1]".utf8),
    Array("{,}".utf8),
    Array("{a:1}".utf8),
    [UInt8(ascii: "{"), 0xFF, UInt8(ascii: "a"), UInt8(ascii: "\""), UInt8(ascii: ":"), UInt8(ascii: "1"), UInt8(ascii: "}")],
    [UInt8(ascii: "{"), UInt8(ascii: "\""), UInt8(ascii: "a"), UInt8(ascii: "\""), UInt8(ascii: ":"), UInt8(ascii: "1"), UInt8(ascii: ","), 0xFF, UInt8(ascii: "b"), UInt8(ascii: "\""), UInt8(ascii: ":"), UInt8(ascii: "2"), UInt8(ascii: "}")],
    Array("tru".utf8),
    Array("nul".utf8),
    Array("[1]]".utf8),
    Array("1 2".utf8),
]

private func allMalformedDocuments() -> [[UInt8]] {
    var docs = malformedDocuments
    for text in malformedNumberTexts {
        docs.append(Array(text.utf8))
        docs.append(Array("[\(text)]".utf8))
        docs.append(Array("{\"a\":\(text)}".utf8))
        docs.append(Array("[1,{\"a\":[\(text)]}]".utf8))
    }
    return docs
}

@Suite("JSONPrimitive / decodeAny strictness")
struct JSONPrimitiveStrictnessTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitive rejects malformed documents", arguments: allMalformedDocuments())
    func primitiveRejects(_ bytes: [UInt8]) {
        #expect(throws: CodingError.Decoding.self, "\(String(decoding: bytes, as: UTF8.self))") {
            _ = try decodeBytes(JSONPrimitive.self, bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeAny (eager numbers) rejects malformed documents", arguments: allMalformedDocuments())
    func eagerAnyRejects(_ bytes: [UInt8]) {
        #expect(throws: CodingError.Decoding.self, "\(String(decoding: bytes, as: UTF8.self))") {
            _ = try decodeBytes(EagerAny.self, bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeAny (arbitrary precision) rejects malformed documents", arguments: allMalformedDocuments())
    func arbitraryAnyRejects(_ bytes: [UInt8]) {
        #expect(throws: CodingError.Decoding.self, "\(String(decoding: bytes, as: UTF8.self))") {
            _ = try decodeBytes(ArbitraryAny.self, bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Well-formed documents still decode", arguments: [
        "0", "-0", "1", "-1", "0.5", "-0.5", "1e5", "1E+5", "-1.25e-3", "1.5e300",
        "[]", "{}", "[1,2,3]", "{\"a\":1,\"b\":[true,false,null],\"c\":{\"d\":\"e\"}}", " [ 1 , -2.5e10 ] ",
    ])
    func wellFormedDecodes(_ text: String) throws {
        let bytes = Array(text.utf8)
        _ = try decodeBytes(JSONPrimitive.self, bytes)
        _ = try decodeBytes(EagerAny.self, bytes)
        _ = try decodeBytes(ArbitraryAny.self, bytes)
    }

    /// Integers wider than 64 bits keep their exact text in `JSONPrimitive` and on the arbitrary
    /// precision path; an eager (non-arbitrary-precision) unhinted visit rejects them rather than
    /// silently rounding through `Double` (same behaviour on the parser and primitive decoders).
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Integers beyond 64 bits: exact on arbitrary-precision paths, rejected by eager visits")
    func hugeIntegers() throws {
        let bytes = Array("123456789012345678901234567890".utf8)
        #expect(try decodeBytes(JSONPrimitive.self, bytes) == .number(.init(extendedPrecisionRepresentation: "123456789012345678901234567890")))
        _ = try decodeBytes(ArbitraryAny.self, bytes)
        #expect(throws: CodingError.Decoding.self) { _ = try decodeBytes(EagerAny.self, bytes) }
        var primitiveDecoder = JSONPrimitiveDecoder(value: .number(.init(extendedPrecisionRepresentation: "123456789012345678901234567890")))
        #expect(throws: CodingError.Decoding.self) { _ = try EagerAny.decode(from: &primitiveDecoder) }
    }

    /// A single trailing comma is accepted on every decoding path, including `JSONPrimitive` and
    /// `decodeAny`, matching the typed decoders (see `trailingComma_*` in JSONEncodingDecodingTests).
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Single trailing comma is accepted consistently with the typed decoders", arguments: ["[1,]", "{\"a\":1,}"])
    func trailingCommaConsistent(_ text: String) throws {
        let bytes = Array(text.utf8)
        _ = try decodeBytes(JSONPrimitive.self, bytes)
        _ = try decodeBytes(EagerAny.self, bytes)
        _ = try decodeBytes(ArbitraryAny.self, bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitive preserves the exact number text")
    func numberTextPreserved() throws {
        let value = try decodeBytes(JSONPrimitive.self, Array("[-0.0, 1E+2, 123456789012345678901234567890]".utf8))
        guard case .array(let elements) = value else { Issue.record("not an array"); return }
        let texts = elements.compactMap { element -> String? in
            if case .number(let n) = element { return n.extendedPrecisionRepresentation }
            return nil
        }
        #expect(texts == ["-0.0", "1E+2", "123456789012345678901234567890"])
    }

    /// fail1 (`"A JSON payload should be an object or array, not a string."`) is accepted on purpose:
    /// RFC 8259 allows any value at top level, and this decoder decodes fragments.
    /// (fail20 is absent from the bundle; fail18 here is the "no separator" case, not the classic depth test.)
    static let legitimatelyAcceptedFixtures: Set<String> = ["fail1"]

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Every bundled fail fixture is rejected by JSONPrimitive decode (except documented ones)")
    func bundledFailFixtures() throws {
        let names = (1...41).map { "fail\($0)" }
        var found = 0
        for name in names {
            guard let data = testData(forResource: name, withExtension: "json", subdirectory: "JSON/fail") else { continue }
            found += 1
            let bytes = Array(data)
            if Self.legitimatelyAcceptedFixtures.contains(name) {
                #expect(throws: Never.self, "\(name) is expected to be accepted") {
                    _ = try decodeBytes(JSONPrimitive.self, bytes)
                }
            } else {
                #expect(throws: CodingError.Decoding.self, "\(name) must be rejected") {
                    _ = try decodeBytes(JSONPrimitive.self, bytes)
                }
                #expect(throws: CodingError.Decoding.self, "\(name) must be rejected via decodeAny") {
                    _ = try decodeBytes(EagerAny.self, bytes)
                }
            }
        }
        #expect(found == 40)
    }

    /// `Number.init(extendedPrecisionRepresentation:)` does not validate, so every consumer must.
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Hand-built malformed Number text is rejected by every read path", arguments: malformedNumberTexts + ["", " 1", "1 ", "nan", "inf", "1_000"])
    func handBuiltMalformedNumber(_ text: String) {
        let number = JSONPrimitive.Number(extendedPrecisionRepresentation: text)
        #expect(throws: (any Error).self) { _ = try number[Int.self] }
        #expect(throws: (any Error).self) { _ = try number[UInt8.self] }
        #expect(throws: (any Error).self) { _ = try number[Double.self] }

        let value = JSONPrimitive.number(number)
        let d1 = JSONPrimitiveDecoder(value: value)
        #expect(throws: CodingError.Decoding.self) { _ = try d1.decode(Int.self) }
        let d2 = JSONPrimitiveDecoder(value: value)
        #expect(throws: CodingError.Decoding.self) { _ = try d2.decode(Double.self) }
        var d3 = JSONPrimitiveDecoder(value: value)
        #expect(throws: CodingError.Decoding.self) { _ = try EagerAny.decode(from: &d3) }
        var d4 = JSONPrimitiveDecoder(value: value)
        #expect(throws: CodingError.Decoding.self) { _ = try ArbitraryAny.decode(from: &d4) }
        var d5 = JSONPrimitiveDecoder(value: .array([.number(.init(extendedPrecisionRepresentation: "1")), value]))
        #expect(throws: CodingError.Decoding.self) { _ = try EagerAny.decode(from: &d5) }

        #expect(throws: CodingError.Encoding.self) { _ = try NewJSONEncoder().encode(value) }
    }
}
