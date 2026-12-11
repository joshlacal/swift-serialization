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
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
@testable import SIMDSerialization

// MARK: - Guard-Page Helper

#if canImport(Darwin) || canImport(Glibc)
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func withWave5GuardPage<R, E: Error>(
    _ bytes: [UInt8],
    _ body: (RawSpan) throws(E) -> R
) throws(E) -> R {
    let pageSize = Int(getpagesize())
    precondition(bytes.count <= pageSize, "Guard-page payload must fit in one page")
    #if canImport(Darwin)
    let anonFlag = MAP_ANON
    #else
    let anonFlag = MAP_ANONYMOUS
    #endif
    let base = mmap(nil, pageSize * 2, PROT_READ | PROT_WRITE, MAP_PRIVATE | anonFlag, -1, 0)
    precondition(base != MAP_FAILED && base != nil, "mmap failed")
    defer { _ = munmap(base, pageSize * 2) }

    let guardPage = base!.advanced(by: pageSize)
    precondition(mprotect(guardPage, pageSize, PROT_NONE) == 0, "mprotect(PROT_NONE) failed")

    let startPtr = base!.advanced(by: pageSize - bytes.count)
    if !bytes.isEmpty {
        bytes.withUnsafeBytes { src in
            startPtr.copyMemory(from: src.baseAddress!, byteCount: bytes.count)
        }
    }
    let rawBuf = UnsafeRawBufferPointer(start: startPtr, count: bytes.count)
    return try body(RawSpan(_unsafeBytes: rawBuf))
}
#endif

// MARK: - Helper Models

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5JSONStruct: Equatable {
    let x: Int
    let label: String
    let nested: [String: [Int]]?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5AllOptionalJSON: Equatable {
    let a: Int?
    let b: String?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonDecodable
private struct Wave5CommonStruct: Equatable {
    let name: String
    let count: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5LegacyDecodable: Decodable, Equatable {
    let x: Int
    let tag: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5LegacyBox: Equatable, JSONDecodable {
    let value: Wave5LegacyDecodable
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave5LegacyBox {
        Wave5LegacyBox(value: try decoder.decode(Wave5LegacyDecodable.self))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5OuterError: Equatable {
    let outer: Wave5InnerError
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5InnerError: Equatable {
    let inner: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5AlphaPayload: Equatable {
    let value: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5PeekedUnion: Equatable, JSONDecodable {
    let kind: String
    let value: Int

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave5PeekedUnion {
        try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
            let kind = try structDecoder.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            } ?? "missing"
            let payload: Wave5AlphaPayload = try structDecoder.withWrappingDecoderSkippingPeekedField { wrapped throws(CodingError.Decoding) in
                try wrapped.decode(Wave5AlphaPayload.self)
            }
            return Wave5PeekedUnion(kind: kind, value: payload.value)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5RawBytesBox: Equatable, JSONDecodable {
    let raw: String

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave5RawBytesBox {
        let str = try decoder.withRawJSONBytes { span throws(CodingError.Decoding) in
            var bytes: [UInt8] = []
            bytes.reserveCapacity(span.count)
            for i in 0..<span.count {
                bytes.append(span[i])
            }
            return String(decoding: bytes, as: UTF8.self)
        }
        return Wave5RawBytesBox(raw: str)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5BytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(span.byteCount)
        for i in 0..<span.byteCount {
            out.append(span.unsafeLoad(fromUncheckedByteOffset: i, as: UInt8.self))
        }
        return out
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        while let b = try iterator.next() {
            out.append(b)
        }
        return out
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { array }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5BytesBox: Equatable, JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave5BytesBox {
        Wave5BytesBox(bytes: try decoder.decodeBytes(visitor: Wave5BytesVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5LongKeyStruct: Equatable {
    let key16_abcdefghij: Int
    let key24_abcdefghijklmnopqr: Int
    let key32_abcdefghijklmnopqrstuvwxyz: Int
    let key40_abcdefghijklmnopqrstuvwxyz12345678: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave5SkipHarness: Equatable {
    let keep: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5NestedNode: JSONDecodable {
    let a: [Wave5NestedNode]?
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave5NestedNode {
        var child: [Wave5NestedNode]? = nil
        try decoder.decodeStruct { sd throws(CodingError.Decoding) in
            try sd.decodeEachKeyAndValue { key, vd throws(CodingError.Decoding) in
                if key == "a" {
                    child = [try vd.decode(Wave5NestedNode.self)]
                }
                return false
            }
        }
        return Wave5NestedNode(a: child)
    }
}

private final class _Wave5DepthBox: @unchecked Sendable {
    var ok512Passed = false
    var fail513Threw = false
}

// MARK: - Wave 5D Decoder Test Suite

@Suite("Wave 5D Decoder Optimizations & Options")
struct Wave5DecoderTests {

    // MARK: 1. Exhaustive 651/651 Compressed Embedded Eisel-Lemire Table Proof

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Compressed Embedded Eisel-Lemire 5^q table is 651/651 bit-exact with flat host Hi/Lo tables")
    func compressedEiselLemireExhaustive651() {
        #if !hasFeature(Embedded)
        let totalEntries = _FastFloatParser.maxExponent - _FastFloatParser.minExponent + 1
        #expect(totalEntries == 651)
        for idx in 0..<totalEntries {
            let expectedHi = _FastFloatParser.powerOfFive128Hi[idx]
            let expectedLo = _FastFloatParser.powerOfFive128Lo[idx]
            let (gotHi, gotLo) = _FastFloatParser._compressedPowerOfFive128(index: idx)
            #expect(
                gotHi == expectedHi && gotLo == expectedLo,
                "Mismatch at idx=\(idx) (q=\(idx + _FastFloatParser.minExponent)): got (\(String(gotHi, radix: 16)), \(String(gotLo, radix: 16))) expected (\(String(expectedHi, radix: 16)), \(String(expectedLo, radix: 16)))"
            )
        }
        #endif
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Float and Double edge-case parsing matches Swift stdlib bit-identically")
    func floatAndDoubleExtremePrecision() throws {
        let doubleCases: [String] = [
            "0.0", "-0.0", "1e-308", "2.2250738585072014e-308", "2.225073858507201e-308",
            "5e-324", "1.7976931348623157e308", "-1.7976931348623157e308",
            "9007199254740992", "9007199254740993", "18446744073709551615",
            "1.0000000000000001", "0.1", "0.2", "0.3", "1.2345678901234567e-100",
            "9.876543210987654e200", "2.2250738585072011e-308"
        ]
        let decoder = NewJSONDecoder()
        for s in doubleCases {
            let expected = Double(s)!
            let got = try decoder.decode(Double.self, from: Data(s.utf8).bytes)
            #expect(got.bitPattern == expected.bitPattern, "Double mismatch for \(s)")
        }

        let floatCases: [String] = [
            "0.0", "-0.0", "1.17549435e-38", "1.40129846e-45", "3.40282347e38",
            "-3.40282347e38", "16777216", "16777217", "0.1", "123456.789"
        ]
        for s in floatCases {
            let expected = Float(s)!
            let got = try decoder.decode(Float.self, from: Data(s.utf8).bytes)
            #expect(got.bitPattern == expected.bitPattern, "Float mismatch for \(s)")
        }
        // Sub-half-ULP underflow to 0 must throw (not silently lose precision)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Float.self, from: Data("7.0064923e-46".utf8).bytes)
        }
    }

    // MARK: 2. assumesTopLevelDictionary

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("assumesTopLevelDictionary core contract: brace-less, braced, empty, stray close, unclosed start")
    func assumesTopLevelDictionaryCoreContract() throws {
        let decoder = NewJSONDecoder(options: .init(assumesTopLevelDictionary: true))

        // Brace-less top-level object
        let json = "\"x\" : 42"
        var result = try decoder.decode([String: Int].self, from: Data(json.utf8).bytes)
        #expect(result == ["x": 42])

        // Braced top-level object still works
        let jsonWithBraces = "{\"x\" : 42}"
        result = try decoder.decode([String: Int].self, from: Data(jsonWithBraces.utf8).bytes)
        #expect(result == ["x": 42])

        // Leading & trailing whitespace around both braced and brace-less inputs
        result = try decoder.decode([String: Int].self, from: Data("  \n\t {\"x\" : 42} \r\n ".utf8).bytes)
        #expect(result == ["x": 42])
        result = try decoder.decode([String: Int].self, from: Data("  \n\t \"x\" : 42 \r\n ".utf8).bytes)
        #expect(result == ["x": 42])

        // Empty and whitespace-only inputs decode as empty object
        result = try decoder.decode([String: Int].self, from: Data().bytes)
        #expect(result == [:])
        result = try decoder.decode([String: Int].self, from: Data("   \t\r\n  ".utf8).bytes)
        #expect(result == [:])

        // Stray closing brace in brace-less input MUST fail
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: Int].self, from: Data("\"x\" : 42}".utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: Int].self, from: Data("}".utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: Int].self, from: Data("\"x\" : 42} {\"y\": 1}".utf8).bytes)
        }

        // Unclosed opening brace MUST fail
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: Int].self, from: Data("{\"x\" : 42".utf8).bytes)
        }

        // Trailing garbage after braced object MUST fail
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: Int].self, from: Data("{\"x\" : 42} extra".utf8).bytes)
        }

        // Default decoder (assumesTopLevelDictionary == false) still rejects brace-less and empty inputs
        let defaultDecoder = NewJSONDecoder()
        #expect(throws: CodingError.Decoding.self) {
            _ = try defaultDecoder.decode([String: Int].self, from: Data(json.utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try defaultDecoder.decode([String: Int].self, from: Data().bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("assumesTopLevelDictionary across JSONDecodable, CommonDecodable, Decodable, UTF8Span, JSONPrimitive, peekField, raw bytes, and >510 B heap wrap")
    func assumesTopLevelDictionaryAllSurfaces() throws {
        let decoder = NewJSONDecoder(options: .init(assumesTopLevelDictionary: true))

        // 1. @JSONDecodable struct (in-order & out-of-order, RawSpan & UTF8Span)
        let structJSON = "\"x\": 7, \"label\": \"hi\\\"}\\\\\", \"nested\": {\"k\": [1, 2, 3]}"
        let s1 = try decoder.decode(Wave5JSONStruct.self, from: Data(structJSON.utf8).bytes)
        #expect(s1 == Wave5JSONStruct(x: 7, label: "hi\"}\\", nested: ["k": [1, 2, 3]]))

        let utf8Str = structJSON
        let s2 = try utf8Str.utf8Span.span.withUnsafeBytes { raw throws(CodingError.Decoding) in
            let u = UTF8Span(unchecked: Span<UInt8>(_bytes: RawSpan(_unsafeBytes: raw)))
            return try decoder.decode(Wave5JSONStruct.self, from: u)
        }
        #expect(s2 == s1)

        // Out-of-order fields on brace-less object
        let oooJSON = "\"label\": \"ooo\", \"x\": 99"
        let sOOO = try decoder.decode(Wave5JSONStruct.self, from: Data(oooJSON.utf8).bytes)
        #expect(sOOO == Wave5JSONStruct(x: 99, label: "ooo", nested: nil))

        // All-optional struct on empty input
        let emptyOpt = try decoder.decode(Wave5AllOptionalJSON.self, from: Data().bytes)
        #expect(emptyOpt == Wave5AllOptionalJSON(a: nil, b: nil))

        // 2. @CommonDecodable struct (RawSpan & UTF8Span)
        let commonJSON = "\"name\": \"catbird\", \"count\": 12"
        let c1 = try decoder.decode(Wave5CommonStruct.self, from: Data(commonJSON.utf8).bytes)
        #expect(c1 == Wave5CommonStruct(name: "catbird", count: 12))
        let c2 = try commonJSON.utf8Span.span.withUnsafeBytes { raw throws(CodingError.Decoding) in
            let u = UTF8Span(unchecked: Span<UInt8>(_bytes: RawSpan(_unsafeBytes: raw)))
            return try decoder.decode(Wave5CommonStruct.self, from: u)
        }
        #expect(c2 == c1)

        // 3. Legacy Decodable via AdaptorDecoder
        let legacy = try decoder.decode(Wave5LegacyBox.self, from: Data("\"x\": 5, \"tag\": \"legacy\"".utf8).bytes)
        #expect(legacy.value == Wave5LegacyDecodable(x: 5, tag: "legacy"))

        // 4. JSONPrimitive (brace-less & empty)
        let prim = try decoder.decode(JSONPrimitive.self, from: Data("\"k\": [true, null, 3]".utf8).bytes)
        #expect(prim == .dictionary([("k", .array([.bool(true), .null, .number(.init(extendedPrecisionRepresentation: "3"))]))]))
        let emptyPrim = try decoder.decode(JSONPrimitive.self, from: Data().bytes)
        #expect(emptyPrim == .dictionary([]))

        // 5. peekField + withWrappingDecoderSkippingPeekedField
        let union = try decoder.decode(Wave5PeekedUnion.self, from: Data("\"$type\": \"alpha\", \"value\": 42".utf8).bytes)
        #expect(union == Wave5PeekedUnion(kind: "alpha", value: 42))

        // 6. withRawJSONBytes synthesizes valid braced JSON object
        let rawBox = try decoder.decode(Wave5RawBytesBox.self, from: Data("\"x\": 42".utf8).bytes)
        #expect(rawBox.raw == "{\"x\": 42}")

        // 7. Duplicate keys are refused by default, and the first occurrence wins when refusal is turned off
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: Int].self, from: Data("\"a\": 1, \"a\": 2".utf8).bytes)
        }
        let firstWins = NewJSONDecoder(options: .init(assumesTopLevelDictionary: true, rejectsDuplicateKeys: false))
        let dup = try firstWins.decode([String: Int].self, from: Data("\"a\": 1, \"a\": 2".utf8).bytes)
        #expect(dup == ["a": 1])

        // 8. Large brace-less input (> 510 bytes -> heap-backed wrap path)
        var pairs: [String] = []
        var expectedLarge: [String: Int] = [:]
        for i in 0..<80 {
            let k = "field_\(String(format: "%03d", i))"
            pairs.append("\"\(k)\": \(i)")
            expectedLarge[k] = i
        }
        let largeJSON = pairs.joined(separator: ", ")
        #expect(largeJSON.utf8.count > 510)
        let largeDecoded = try decoder.decode([String: Int].self, from: Data(largeJSON.utf8).bytes)
        #expect(largeDecoded == expectedLarge)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("assumesTopLevelDictionary rejects nested brace-less objects, unclosed nested containers, invalid UTF-8, primitives, and preserves codingPath & depth limits")
    func assumesTopLevelDictionaryStrictnessAndSafety() throws {
        let decoder = NewJSONDecoder(options: .init(assumesTopLevelDictionary: true))

        // Nested objects must still have braces
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: [String: Int]].self, from: Data("\"a\": \"b\": 1".utf8).bytes)
        }
        // Unclosed nested object
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: [String: Int]].self, from: Data("\"a\": {\"b\": 1".utf8).bytes)
        }
        // Unclosed nested array
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: [Int]].self, from: Data("\"a\": [1, 2".utf8).bytes)
        }
        // Non-object top-level primitives / arrays rejected when assuming top-level dictionary
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Int.self, from: Data("42".utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([Int].self, from: Data("[1, 2]".utf8).bytes)
        }
        // Invalid UTF-8 inside brace-less RawSpan still rejected
        let badUTF8: [UInt8] = Array("\"k\": \"".utf8) + [0xFF, 0xFE] + Array("\"".utf8)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: String].self, from: Data(badUTF8).bytes)
        }

        // Exact codingPath on nested error inside brace-less input
        do {
            _ = try decoder.decode(Wave5OuterError.self, from: Data("\"outer\": {\"inner\": \"bad\"}".utf8).bytes)
            Issue.record("Expected CodingError.Decoding")
        } catch {
            let pathDesc = error.codingPath?.description ?? ""
            #expect(pathDesc.contains("outer"))
            #expect(pathDesc.contains("inner"))
        }

        // Max recursion depth: 512 allowed (outer brace-less = depth 1 + 511 nested `{`), 513 rejected
        func makeNestedBracelessSkip(totalDepth: Int) -> String {
            precondition(totalDepth >= 2)
            let inner = totalDepth - 1
            return "\"skip\":" + String(repeating: "[", count: inner) + String(repeating: "]", count: inner) + ",\"keep\":7"
        }
        let ok512Skip = makeNestedBracelessSkip(totalDepth: 512)
        let okDecoded = try decoder.decode(Wave5SkipHarness.self, from: Data(ok512Skip.utf8).bytes)
        #expect(okDecoded == Wave5SkipHarness(keep: 7))
        let fail513Skip = makeNestedBracelessSkip(totalDepth: 513)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Wave5SkipHarness.self, from: Data(fail513Skip.utf8).bytes)
        }

        #if canImport(Foundation)
        // Also verify recursive nested struct depth 512/513 on an 8 MB stack thread (avoids 512 KB debug worker stack overflow)
        func makeNestedBracelessObjects(totalDepth: Int) -> String {
            precondition(totalDepth >= 2)
            let nested = totalDepth - 1
            return String(repeating: "\"a\":{", count: nested - 1) + "\"a\":{}" + String(repeating: "}", count: nested - 1)
        }
        let ok512Obj = makeNestedBracelessObjects(totalDepth: 512)
        let fail513Obj = makeNestedBracelessObjects(totalDepth: 513)
        let box = _Wave5DepthBox()
        let sem = DispatchSemaphore(value: 0)
        let thread = Thread {
            do {
                _ = try decoder.decode(Wave5NestedNode.self, from: Data(ok512Obj.utf8).bytes)
                box.ok512Passed = true
            } catch {
                box.ok512Passed = false
            }
            do {
                _ = try decoder.decode(Wave5NestedNode.self, from: Data(fail513Obj.utf8).bytes)
                box.fail513Threw = false
            } catch {
                box.fail513Threw = true
            }
            sem.signal()
        }
        thread.stackSize = 8 * 1024 * 1024
        thread.start()
        sem.wait()
        #expect(box.ok512Passed)
        #expect(box.fail513Threw)
        #endif

        #if canImport(Darwin) || canImport(Glibc)
        // Guard-page safety for both small (<= 510 B stack) and large (> 510 B heap) brace-less inputs
        let smallBytes = Array("\"x\": 42, \"y\": 99".utf8)
        let smallOut = try withWave5GuardPage(smallBytes) { span throws(CodingError.Decoding) in
            try decoder.decode([String: Int].self, from: span)
        }
        #expect(smallOut == ["x": 42, "y": 99])

        let bigPayload = (0..<50).map { "\"k\($0)\": \($0)" }.joined(separator: ", ")
        let bigBytes = Array(bigPayload.utf8)
        #expect(bigBytes.count > 510)
        let bigOut = try withWave5GuardPage(bigBytes) { span throws(CodingError.Decoding) in
            try decoder.decode([String: Int].self, from: span)
        }
        #expect(bigOut.count == 50 && bigOut["k49"] == 49)
        #endif
    }

    // MARK: 3. SIMD / Scalar-Embedded Fallback Guard-Page & Boundary Parity

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Strings, escapes, CJK/UTF-8, whitespace, Base64, fastSkip, and long keys are guard-page safe across SIMD and scalar-fallback builds")
    func simdAndScalarFallbackGuardPageParity() throws {
        let decoder = NewJSONDecoder()

        #if canImport(Darwin) || canImport(Glibc)
        // 1. Clean ASCII, escaped strings (including >512 B heap spill), and CJK/Emoji runs on guard pages
        let stringPayloads: [(json: String, expected: String)] = [
            ("\"\"", ""),
            ("\"" + String(repeating: "a", count: 15) + "\"", String(repeating: "a", count: 15)),
            ("\"" + String(repeating: "b", count: 16) + "\"", String(repeating: "b", count: 16)),
            ("\"" + String(repeating: "c", count: 32) + "\"", String(repeating: "c", count: 32)),
            ("\"" + String(repeating: "d", count: 71) + "\"", String(repeating: "d", count: 71)),
            ("\"pre\\n" + String(repeating: "x", count: 600) + "\\uD83D\\uDE00post\"",
             "pre\n" + String(repeating: "x", count: 600) + "😀post"),
            ("\"" + String(repeating: "日本語テスト", count: 12) + " gap " + String(repeating: "漢字", count: 9) + "\"",
             String(repeating: "日本語テスト", count: 12) + " gap " + String(repeating: "漢字", count: 9)),
            ("\"\\t" + String(repeating: "東京", count: 20) + "\\\"end\"",
             "\t" + String(repeating: "東京", count: 20) + "\"end"),
        ]
        for (json, expected) in stringPayloads {
            let decoded = try withWave5GuardPage(Array(json.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(String.self, from: span)
            }
            #expect(decoded == expected)
        }

        // 2. Mixed whitespace runs across 0...72 bytes on guard page
        let wsPrefix = String(repeating: " \t\r\n", count: 18)
        let wsJSON = wsPrefix + "{\"keep\":" + wsPrefix + "123}" + wsPrefix
        let wsDecoded = try withWave5GuardPage(Array(wsJSON.utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(Wave5SkipHarness.self, from: span)
        }
        #expect(wsDecoded == Wave5SkipHarness(keep: 123))

        // 3. fastSkipContainer / _validateAndSkip on unknown nested payloads of sizes crossing 16B & 64B boundaries
        let nestedSkip = "{\"skip\":{\"arr\":[1,2,{\"s\":\"quote\\\"brace}bracket]\\\\\"},[3,4,5,6,7,8,9,10]],\"pad\":\"" + String(repeating: "z", count: 90) + "\"},\"keep\":77}"
        let skipOut = try withWave5GuardPage(Array(nestedSkip.utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(Wave5SkipHarness.self, from: span)
        }
        #expect(skipOut == Wave5SkipHarness(keep: 77))

        // 4. Base64 lengths 0...72 on guard page (tests SIMD16 & scalar fallback equally)
        for len in [0, 1, 2, 3, 11, 12, 13, 15, 16, 17, 31, 32, 48, 63, 64, 72] {
            let rawBytes = (0..<len).map { UInt8(($0 * 37 + 11) & 0xFF) }
            let b64 = Data(rawBytes).base64EncodedString()
            let b64JSON = Array("\"\(b64)\"".utf8)
            let decoded = try withWave5GuardPage(b64JSON) { span throws(CodingError.Decoding) in
                try decoder.decode(Wave5BytesBox.self, from: span)
            }
            #expect(decoded.bytes == rawBytes, "Base64 mismatch for len=\(len)")
        }

        // 5. Long key matching (16, 24, 32, 40 bytes) in-order & out-of-order on guard page
        let longKeyJSON = """
        {"key16_abcdefghij":1,"key24_abcdefghijklmnopqr":2,"key32_abcdefghijklmnopqrstuvwxyz":3,"key40_abcdefghijklmnopqrstuvwxyz12345678":4}
        """
        let lk1 = try withWave5GuardPage(Array(longKeyJSON.utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(Wave5LongKeyStruct.self, from: span)
        }
        #expect(lk1 == Wave5LongKeyStruct(key16_abcdefghij: 1, key24_abcdefghijklmnopqr: 2, key32_abcdefghijklmnopqrstuvwxyz: 3, key40_abcdefghijklmnopqrstuvwxyz12345678: 4))

        let longKeyOOO = """
        {"key40_abcdefghijklmnopqrstuvwxyz12345678":4,"key32_abcdefghijklmnopqrstuvwxyz":3,"key24_abcdefghijklmnopqr":2,"key16_abcdefghij":1}
        """
        let lk2 = try withWave5GuardPage(Array(longKeyOOO.utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(Wave5LongKeyStruct.self, from: span)
        }
        #expect(lk2 == lk1)
        #endif
    }
}
