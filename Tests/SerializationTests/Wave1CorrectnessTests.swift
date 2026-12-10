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
#if canImport(FoundationEssentials)
import FoundationEssentials
#elseif FOUNDATION_FRAMEWORK
import Foundation
#endif
import SIMDSerialization

// MARK: - Helpers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct AllBytesVisitor: DecodingBytesVisitor {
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
        while let byte = try iterator.next() {
            out.append(byte)
        }
        return out
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { array }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct DecodedBytesBox: Equatable, JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> DecodedBytesBox {
        DecodedBytesBox(bytes: try decoder.decodeBytes(visitor: AllBytesVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrefixNBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    let limit: Int
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        for i in 0..<min(limit, span.byteCount) {
            out.append(span.unsafeLoad(fromUncheckedByteOffset: i, as: UInt8.self))
        }
        return out
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        while out.count < limit, let byte = try iterator.next() {
            out.append(byte)
        }
        return out
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { Array(array.prefix(limit)) }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct FirstThreeBytesBox: Equatable, JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> FirstThreeBytesBox {
        FirstThreeBytesBox(bytes: try decoder.decodeBytes(visitor: PrefixNBytesVisitor(limit: 3)))
    }
}

/// Decodes `{"a": <early-stop bytes>, "b": <Int>}`, catching any error on `"a"` so we can verify
/// that early-stop quote handling never leaves the reader desynchronized before `"b"`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RecoverAfterEarlyStopPair: JSONDecodable {
    let aError: CodingError.Decoding?
    let aBytes: [UInt8]?
    let b: Int?

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RecoverAfterEarlyStopPair {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var aError: CodingError.Decoding?
            var aBytes: [UInt8]?
            var b: Int?
            try s.decodeEachKeyAndValue { key, v throws(CodingError.Decoding) in
                switch key {
                case "a":
                    do throws(CodingError.Decoding) {
                        aBytes = try v.decodeBytes(visitor: PrefixNBytesVisitor(limit: 3))
                    } catch {
                        aError = error
                    }
                case "b":
                    b = try v.decode(Int.self)
                default:
                    break
                }
                return false
            }
            return RecoverAfterEarlyStopPair(aError: aError, aBytes: aBytes, b: b)
        }
    }
}

/// Calls `peekField(key: "$type")` ONLY (and skips the rest of the object via non-validating/minimal decode
/// or returns immediately) so tests can directly observe what `peekField` sees without masking by the full pass.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PeekOnlyDollarType: JSONDecodable {
    let peeked: String?
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> PeekOnlyDollarType {
        // Note: decodeStruct runs `_finish()` after the closure, which validates the rest of the object.
        // We capture what peekField returned BEFORE `_finish()` via a dedicated box if needed,
        // or return the peeked value when we use a throwing sentinel or valid tail.
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type", decodeValue: { v throws(CodingError.Decoding) in
                try v.decode(String.self)
            })
            return PeekOnlyDollarType(peeked: tag)
        }
    }
}

/// Captures the exact result of `peekField(key: "$type")` (even when the subsequent validating full-object
/// pass rejects malformed escapes) by surfacing the peeked value through a custom error or result box.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PeekProbeResult {
    let peeked: String?
    let peekError: CodingError.Decoding?
    let fullDecodeError: CodingError.Decoding?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func probePeekFieldDollarType(_ json: String) -> PeekProbeResult {
    final class Capture: @unchecked Sendable {
        var peeked: String?
        var peekError: CodingError.Decoding?
    }
    let capture = Capture()
    // Run `decodeStruct` with a sentinel `CodingError.custom` right after `peekField` to observe
    // `peekField`'s exact return value before `_finish()` validates the object, then run a full `JSONPrimitive`
    // decode to verify strict validation rejects malformed escapes.
    struct PeekSentinel: JSONDecodable {
        static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> PeekSentinel {
            try decoder.decodeStruct { s throws(CodingError.Decoding) in
                let tag = try s.peekField(key: "$type", decodeValue: { v throws(CodingError.Decoding) in
                    try v.decode(String.self)
                })
                if let tag {
                    throw CodingError.Decoding(kind: .custom(description: "PEEKED:\(tag)"))
                } else {
                    throw CodingError.Decoding(kind: .custom(description: "PEEKED_NIL"))
                }
            }
        }
    }

    let bytes = Array(json.utf8)
    do {
        _ = try bytes.withUnsafeBytes { raw in
            try NewJSONDecoder().decode(PeekSentinel.self, from: RawSpan(_unsafeBytes: raw))
        }
    } catch let err as CodingError.Decoding {
        switch err.kind {
        case .custom(let desc) where desc.hasPrefix("PEEKED:"):
            capture.peeked = String(desc.dropFirst("PEEKED:".count))
        case .custom("PEEKED_NIL"):
            capture.peeked = nil
        default:
            capture.peekError = err
        }
    } catch {
        // unreachable with typed throws
    }

    var fullDecodeError: CodingError.Decoding?
    do {
        _ = try bytes.withUnsafeBytes { raw in
            try NewJSONDecoder().decode(JSONPrimitive.self, from: RawSpan(_unsafeBytes: raw))
        }
    } catch let err as CodingError.Decoding {
        fullDecodeError = err
    } catch {
        // unreachable
    }

    return PeekProbeResult(
        peeked: capture.peeked,
        peekError: capture.peekError,
        fullDecodeError: fullDecodeError
    )
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawNumberBox: JSONDecodable {
    let number: JSONPrimitive.Number
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawNumberBox {
        RawNumberBox(number: try decoder.decodeNumber())
    }
}

// MARK: - Wave 1 Correctness Tests

@Suite("Wave 1 Fork Correctness Fixes (Items 1–4)")
struct Wave1CorrectnessTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decode<T: JSONDecodable>(_: T.Type, _ json: String) throws(CodingError.Decoding) -> T {
        try NewJSONDecoder().decode(T.self, from: Data(json.utf8).bytes)
    }

    // MARK: Item 1 — Escaped Base64 (\/) & early-stop \" in JSONParserDecoder.decodeBytes

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 1: decodeBytes handles escaped slashes (\\/) and \\u002f in Base64")
    func item1EscapedBase64Slashes() throws {
        // Foundation JSONEncoder escapes '/' as '\/' by default: [0xFF, 0xFF, 0xFF] -> "\/\/\/\/".
        #expect(try decode(DecodedBytesBox.self, #""\/\/\/\/""#).bytes == [0xFF, 0xFF, 0xFF])
        // Mixed escaped and unescaped slashes.
        #expect(try decode(DecodedBytesBox.self, #""/\/\/\/""#).bytes == [0xFF, 0xFF, 0xFF])
        #expect(try decode(DecodedBytesBox.self, #""\/\///""#).bytes == [0xFF, 0xFF, 0xFF])
        // Unicode-escaped slashes (\u002f / \u002F) are valid JSON string representations of '/'.
        #expect(try decode(DecodedBytesBox.self, #""\u002f\u002F\/\u002f""#).bytes == [0xFF, 0xFF, 0xFF])
        // Parity with Foundation JSONEncoder's default output (which escapes '/').
        let sample = Data([0xFF, 0xFF, 0xFF, 0xFE, 0xFF, 0xBF])
        let foundationEncoded = try JSONEncoder().encode([sample])
        let foundationJSON = String(decoding: foundationEncoded, as: UTF8.self)
        #expect(foundationJSON.contains(#"\/"#), "Expected Foundation JSONEncoder to escape '/' as '\\/'")
        let decodedArr = try NewJSONDecoder().decode([DecodedBytesBox].self, from: foundationEncoded.bytes)
        #expect(decodedArr.count == 1)
        #expect(decodedArr[0].bytes == Array(sample))
        // Parity with JSONPrimitiveDecoder.
        let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(#""\/\/\/\/""#.utf8).bytes)
        var primDecoder = JSONPrimitiveDecoder(value: prim)
        #expect(try DecodedBytesBox.decode(from: &primDecoder).bytes == [0xFF, 0xFF, 0xFF])
        // Early-stop visitor on escaped Base64 followed by another member.
        let earlyDict = try decode([String: FirstThreeBytesBox].self, #"{"a":"QUJD\/\/\/\/","b":"WFla"}"#)
        #expect(earlyDict["a"]?.bytes == [65, 66, 67])
        #expect(earlyDict["b"]?.bytes == [88, 89, 90])
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 1: decodeBytes early-stop with escaped quote (\\\") does not desync reader or lose codingPath")
    func item1EarlyStopEscapedQuoteNoDesync() throws {
        // String has valid 4-char Base64 prefix "QUJD", followed by \" and more chars before the real closing quote.
        // An early-stopping visitor stops after 3 bytes; finish() must reject '"' as invalid Base64 AND the reader
        // must have advanced past the true closing quote so the following field "b" still decodes cleanly.
        let pair = try decode(RecoverAfterEarlyStopPair.self, #"{"a":"QUJD\"extra","b":42}"#)
        #expect(pair.aBytes == nil)
        #expect(pair.aError != nil)
        #expect(pair.aError?.codingPath?.description == "a")
        #expect(pair.b == 42)

        // Invalid JSON escape inside Base64 string throws a typed error with accurate codingPath.
        do {
            _ = try decode([String: DecodedBytesBox].self, #"{"payload":"QUJD\q"}"#)
            Issue.record("Expected invalid escape error")
        } catch let err {
            #expect(err.codingPath?.description == "payload")
        }

        // Unterminated string with escaped quote throws cleanly without hanging.
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode(FirstThreeBytesBox.self, #""QUJD\""#)
        }
    }

    // MARK: Item 2 — NUL-terminated buffer & LC_NUMERIC-independent C-locale strtod/strtof fallback

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 2: Float and long-mantissa Double fallbacks are NUL-terminated and LC_NUMERIC-independent")
    func item2FloatAndDoubleFallbackLocaleAndNullTermination() throws {
        // Exact-sized heap buffers with NO trailing NUL byte (exercises ASan bounds safety on non-NUL buffers).
        func decodeFromExactNonNulBuffer<T: JSONDecodable>(_ type: T.Type, _ ascii: String) throws(CodingError.Decoding) -> T {
            let bytes = Array(ascii.utf8)
            let buf = UnsafeMutableRawBufferPointer.allocate(byteCount: bytes.count, alignment: 1)
            defer { buf.deallocate() }
            bytes.withUnsafeBytes { buf.copyMemory(from: $0) }
            let span = RawSpan(_unsafeBytes: UnsafeRawBufferPointer(buf))
            return try NewJSONDecoder().decode(type, from: span)
        }

        // Numbers that bypass Clinger/Eisel-Lemire and hit _slowpath_parseFloatingPointFallback:
        // - Float: mantissa > 2^24 (16_777_216), e.g. 3.14159265 (314_159_265) and 123456789
        // - Double (< 64 bytes, stack InlineArray<64, UInt8>): >19 significant digits
        // - Double (exact 63 bytes, stack boundary; 64 & 82 bytes, heap fallback)
        let double26 = "3.1415926535897932384626433"
        let double63 = "3." + String(repeating: "1", count: 61)
        let double64 = "3." + String(repeating: "1", count: 62)
        let double82 = "3." + String(repeating: "14159265", count: 10)
        #expect(double63.utf8.count == 63)
        #expect(double64.utf8.count == 64)
        #expect(double82.utf8.count == 82)

        func runChecks() throws {
            // Standalone (endIndex == endOffset)
            #expect(try decodeFromExactNonNulBuffer(Float.self, "3.14159265") == Float(3.14159265))
            #expect(try decodeFromExactNonNulBuffer(Double.self, double26) == Double.pi)
            #expect(try decodeFromExactNonNulBuffer(Double.self, double63) == Double("3." + String(repeating: "1", count: 61)))
            #expect(try decodeFromExactNonNulBuffer(Double.self, double64) == Double("3." + String(repeating: "1", count: 62)))
            #expect(try decodeFromExactNonNulBuffer(Double.self, double82) == Double(double82))

            // Followed immediately by commas/digits (endIndex < endOffset) in exact non-NUL-terminated buffers!
            #expect(try decodeFromExactNonNulBuffer([Float].self, "[3.14159265,2.5,123456789,25]") == [Float(3.14159265), 2.5, 123456789.0, 25.0])
            #expect(try decodeFromExactNonNulBuffer([Float].self, "[123456789,25]") == [123456789.0, 25.0])
            #expect(try decodeFromExactNonNulBuffer([Double].self, "[\(double26),1.5,\(double63),\(double64),\(double82)]") == [
                Double.pi,
                1.5,
                Double(double63)!,
                Double(double64)!,
                Double(double82)!,
            ])

            // Sub-slice RawSpan followed immediately by digits inside a larger buffer.
            let combined = Array("3.1415926599999999".utf8)
            let sliceFloat: Float = try combined.withUnsafeBytes { raw in
                let sub = RawSpan(_unsafeBytes: raw).extracting(first: 10) // "3.14159265"
                return try NewJSONDecoder().decode(Float.self, from: sub)
            }
            #expect(sliceFloat == Float(3.14159265))
        }

        // Run under default locale first.
        try runChecks()

        // Switch current thread's LC_NUMERIC to comma-decimal German locale ("de_DE.UTF-8") and re-run.
        #if canImport(Darwin) || canImport(Glibc)
        if let germanLocale = newlocale(LC_NUMERIC_MASK, "de_DE.UTF-8", nil) {
            let previousLocale = uselocale(germanLocale)
            defer {
                uselocale(previousLocale)
                freelocale(germanLocale)
            }
            try runChecks()
        } else {
            // Darwin always ships this locale. A Linux host has it only if it was generated
            // (`locale-gen de_DE.UTF-8`), so its absence there is not a failure.
            #if canImport(Darwin)
            Issue.record("de_DE.UTF-8 locale unavailable on test host")
            #endif
        }
        #endif
    }

    // MARK: Item 3 — Replace skipUnicodeHexSequence() in non-validating fastSkipValue with 2-byte \ skip

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 3: peekField does not desynchronize on malformed \\u005\\\" and typed decode still rejects it")
    func item3FastSkipMalformedUnicodeEscape() {
        // Spoof attempt: \u005\" must NOT consume '\' and treat '"' as closing quote.
        let spoof = probePeekFieldDollarType(#"{"a":"\u005\","b":"fake","$type":"spoofed"}"#)
        #expect(spoof.peeked == nil, "peekField must not desynchronize and return spoofed $type")
        #expect(spoof.peekError != nil, "peekField should fail on broken object structure after unescaped quote")
        #expect(spoof.fullDecodeError != nil, "strict decode must reject invalid \\u005\\\" escape")

        // Real $type after malformed \u005\" inside a properly closed string:
        // peekField's non-validating skip must find "$type":"real", while full typed decode rejects \u005\".
        let real = probePeekFieldDollarType(#"{"a":"\u005\"","$type":"real"}"#)
        #expect(real.peekError == nil, "peekField should not desync on \\u005\\\"")
        #expect(real.peeked == "real")
        #expect(real.fullDecodeError != nil, "strict typed decode must still reject invalid \\u005\\\" escape")

        // Spoofed "$type" embedded inside string after \u005\" followed by real "$type":
        let embedded = probePeekFieldDollarType(#"{"a":"\u005\",\"$type\":\"spoofed\"","$type":"real"}"#)
        #expect(embedded.peekError == nil)
        #expect(embedded.peeked == "real")
        #expect(embedded.fullDecodeError != nil)

        // Trailing backslash at EOF inside string must throw cleanly (no OOB read).
        let truncated = probePeekFieldDollarType(#"{"a":"abc\"#)
        #expect(truncated.peeked == nil)
        #expect(truncated.peekError != nil)

        // Valid unicode escapes followed by escaped quotes still work in BOTH peekField and full decode.
        let valid = probePeekFieldDollarType(#"{"a":"\u0022\u005c\"","$type":"real"}"#)
        #expect(valid.peekError == nil)
        #expect(valid.peeked == "real")
        #expect(valid.fullDecodeError == nil)
    }

    // MARK: Item 4 — Zero-allocation decodingError classification (no throwaway JSONPrimitive AST)

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 4: decodingError classifies all 6 JSON value kinds accurately without AST allocation")
    func item4TypeMismatchClassificationAllKinds() {
        func expectTypeMismatch<T: JSONDecodable>(
            _ type: T.Type,
            json: String,
            expectedTypeDesc: String,
            actualDesc: String,
            expectedPath: String = ""
        ) {
            do {
                _ = try decode(type, json)
                Issue.record("Expected typeMismatch for \(type) on \(json)")
            } catch let err {
                guard case let .typeMismatch(expected, actual) = err.kind else {
                    Issue.record("Expected .typeMismatch, got \(err.kind) (\(err.debugDescription)) for \(json)")
                    return
                }
                #expect(expected == expectedTypeDesc)
                #expect(actual == actualDesc)
                #expect(err.sourceLocation == nil)
                #expect(err.codingPath?.description == expectedPath)
            }
        }

        // All 6 actual kinds when expecting Int / String / Bool / Double / Number / Bytes.
        expectTypeMismatch(Int.self, json: #"{"k":1}"#, expectedTypeDesc: "integer number", actualDesc: "object")
        expectTypeMismatch(Int.self, json: "[1,2,3]", expectedTypeDesc: "integer number", actualDesc: "array")
        expectTypeMismatch(Int.self, json: #""hello""#, expectedTypeDesc: "integer number", actualDesc: "string")
        expectTypeMismatch(Int.self, json: "true", expectedTypeDesc: "integer number", actualDesc: "boolean")
        expectTypeMismatch(Int.self, json: "false", expectedTypeDesc: "integer number", actualDesc: "boolean")
        expectTypeMismatch(Int.self, json: "null", expectedTypeDesc: "integer number", actualDesc: "null")
        expectTypeMismatch(String.self, json: "12345", expectedTypeDesc: "string", actualDesc: "number")
        expectTypeMismatch(String.self, json: "-3.14e2", expectedTypeDesc: "string", actualDesc: "number")
        expectTypeMismatch(Bool.self, json: #"{"a":[1]}"#, expectedTypeDesc: "boolean", actualDesc: "object")
        expectTypeMismatch(Double.self, json: "[1,2]", expectedTypeDesc: "floating point number", actualDesc: "array")
        expectTypeMismatch(RawNumberBox.self, json: "null", expectedTypeDesc: "number", actualDesc: "null")
        expectTypeMismatch(DecodedBytesBox.self, json: "true", expectedTypeDesc: "base64 string or integer array", actualDesc: "boolean")

        // Nested codingPath preservation on typeMismatch.
        expectTypeMismatch([String: [String: Int]].self, json: #"{"outer":{"inner":{"nested":true}}}"#, expectedTypeDesc: "integer number", actualDesc: "object", expectedPath: "outer.inner")

        // Large (~50 KB) nested object with UTF-8 content still classifies cleanly as "object".
        let chunk = #"{"text":"héllo 🌍","nums":[1,2,3,4,5],"flag":true,"nil":null}"#
        let largeObject = #"{"items":["# + Array(repeating: chunk, count: 800).joined(separator: ",") + "]}"
        expectTypeMismatch(Int.self, json: largeObject, expectedTypeDesc: "integer number", actualDesc: "object")

        // Malformed JSON at type-mismatch site still reports .dataCorrupted (not .typeMismatch).
        for malformed in ["x", "tru_", "nul_", "01", #""bad\q""#, #"{"a":[1,,2]}"#, "[1,2"] {
            do {
                _ = try decode(Bool.self, malformed)
                Issue.record("Expected error on malformed input \(malformed)")
            } catch let err {
                guard case .dataCorrupted = err.kind else {
                    Issue.record("Expected .dataCorrupted on malformed \(malformed), got \(err.kind)")
                    continue
                }
            }
        }

        // Invalid UTF-8 inside a mismatched object reports .dataCorrupted.
        let invalidUTF8Bytes: [UInt8] = Array(#"{"k":""#.utf8) + [0xFF, 0xFE] + Array(#""}"#.utf8)
        do {
            _ = try invalidUTF8Bytes.withUnsafeBytes { raw in
                try NewJSONDecoder().decode(Int.self, from: RawSpan(_unsafeBytes: raw))
            }
            Issue.record("Expected error on invalid UTF-8 inside mismatched object")
        } catch let err as CodingError.Decoding {
            guard case .dataCorrupted = err.kind else {
                Issue.record("Expected .dataCorrupted on invalid UTF-8, got \(err.kind)")
                return
            }
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 4: decodingError handles maximum nesting depth (512) and rejects >512 iteratively")
    func item4TypeMismatchDeepNesting() {
        // Depth 512: valid nesting depth, must return .typeMismatch(expected: "integer number", actual: "array")
        // without deep Swift recursion or AST allocation.
        let depth512 = String(repeating: "[", count: 512) + String(repeating: "]", count: 512)
        do {
            _ = try decode(Int.self, depth512)
            Issue.record("Expected typeMismatch on depth-512 array")
        } catch let err {
            guard case let .typeMismatch(expected, actual) = err.kind else {
                Issue.record("Expected .typeMismatch on depth-512 array, got \(err.kind): \(err.debugDescription)")
                return
            }
            #expect(expected == "integer number")
            #expect(actual == "array")
        }

        // Depth 513: exceeds maximumRecursionDepth (512), must return .dataCorrupted.
        let depth513 = String(repeating: "[", count: 513) + String(repeating: "]", count: 513)
        do {
            _ = try decode(Int.self, depth513)
            Issue.record("Expected dataCorrupted on depth-513 array")
        } catch let err {
            guard case .dataCorrupted = err.kind else {
                Issue.record("Expected .dataCorrupted on depth-513 array, got \(err.kind)")
                return
            }
            #expect(err.debugDescription.contains("Too many nested containers"))
        }
    }
}
