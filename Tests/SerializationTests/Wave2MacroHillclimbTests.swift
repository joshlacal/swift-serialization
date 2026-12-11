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
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
@testable import SIMDSerialization

// MARK: - Helpers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeJSONString<T: JSONEncodable & ~Copyable>(
    _ value: borrowing T,
    options: NewJSONEncoder.Options = .init()
) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in
        raw.withUnsafeBytes { Array($0) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeCommonString<T: CommonEncodable & ~Copyable>(
    _ value: borrowing T,
    options: NewJSONEncoder.Options = .init()
) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in
        raw.withUnsafeBytes { Array($0) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct CommonDecodeBox<T: CommonDecodable & ~Copyable>: JSONDecodable, ~Copyable {
    let value: T
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        Self(value: try T.decode(from: &decoder))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeJSON<T: JSONDecodable & ~Copyable>(
    _ type: T.Type, from json: String, options: NewJSONDecoder.Options = .init()
) throws(CodingError.Decoding) -> T {
    let bytes = Array(json.utf8)
    return try NewJSONDecoder(options: options).decode(T.self, from: bytes.span.bytes)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeCommon<T: CommonDecodable & ~Copyable>(
    _ type: T.Type, from json: String, options: NewJSONDecoder.Options = .init()
) throws(CodingError.Decoding) -> T {
    let bytes = Array(json.utf8)
    return try NewJSONDecoder(options: options).decode(CommonDecodeBox<T>.self, from: bytes.span.bytes).value
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeViaPrimitive<T: JSONDecodable & ~Copyable>(
    _ type: T.Type, from json: String, options: NewJSONDecoder.Options = .init()
) throws(CodingError.Decoding) -> T {
    let bytes = Array(json.utf8)
    let prim = try NewJSONDecoder(options: options).decode(JSONPrimitive.self, from: bytes.span.bytes)
    var decoder = JSONPrimitiveDecoder(value: prim, options: options)
    return try T.decode(from: &decoder)
}

// MARK: - Fixtures: Out-of-order, Unknown Keys, Escaped Wire Keys & Multi-Format Parity

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct DualOrderFixture: Equatable {
    let name: String
    let age: Int
    @DecodableAlias("flag_alias", "f")
    let active: Bool
    @CodableDefault("fallback")
    let note: String
    let score: Double?
}

// MARK: - Fixtures: Unsafe @CodingKey & Escaping

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct UnsafeKeysFixture: Equatable {
    @CodingKey("") let emptyKey: Int
    @CodingKey("a\"b") let quoteKey: String
    @CodingKey("a\\b") let backslashKey: Int
    @CodingKey("a/b") let slashKey: String
    @CodingKey("line1\nline2\t\r") let controlKey: Bool
    @CodingKey("\u{0001}ctrl") let rawCtrlKey: Int
    @CodingKey("safe_middle") let safeMiddle: String
    @CodingKey("日本語") let cjkKey: Int
    @CodingKey("emoji_🚀") let emojiKey: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct UnsafeFirstThenSafeFixture: Equatable {
    @CodingKey("path/one") let first: Int
    let second: String
    @CodingKey("third\"key") let third: Bool
    let fourth: Double
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct EmptyKeyFloatFixture: Equatable {
    @CodingKey("") let v: Double
    let other: Int
}

// MARK: - Fixtures: Packed-UInt64 Length Bucket Boundaries (0..32) + Shared Prefixes

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct LengthBucketFixture: Equatable {
    @CodingKey("") let k0: Int
    @CodingKey("a") let k1a: Int
    @CodingKey("b") let k1b: Int
    @CodingKey("ab") let k2a: Int
    @CodingKey("cd") let k2b: Int
    @CodingKey("abc") let k3a: Int
    @CodingKey("abd") let k3b: Int
    @CodingKey("abcd") let k4a: Int
    @CodingKey("abce") let k4b: Int
    @CodingKey("abcde") let k5a: Int
    @CodingKey("abcdf") let k5b: Int
    @CodingKey("abcdef") let k6a: Int
    @CodingKey("abcdefg") let k7a: Int
    @CodingKey("abcdefh") let k7b: Int
    @CodingKey("abcdefgh") let k8a: Int
    @CodingKey("abcdefgi") let k8b: Int
    @CodingKey("user_id_1") @DecodableAlias("u1", "user_id_alias_1") let k9a: Int
    @CodingKey("user_id_2") let k9b: Int
    @CodingKey("user_id_10") let k10a: Int
    @CodingKey("user_id_11") let k10b: Int
    @CodingKey("prefix_1234567a") let k15a: Int
    @CodingKey("prefix_1234567b") let k15b: Int
    @CodingKey("prefix_12345678a") let k16a: Int
    @CodingKey("prefix_12345678b") let k16b: Int
    @CodingKey("long_key_12345678a") let k18a: Int
    @CodingKey("long_key_12345678b") let k18b: Int
    @CodingKey("twenty_four_byte_key_001") let k24: Int
    @CodingKey("thirty_two_byte_long_wire_key_01") let k32: Int
}

// MARK: - Fixtures: Canonical Unicode Equivalence (@CommonDecodable vs @JSONDecodable)

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct CommonASCIIKelvinFixture: Equatable {
    let K: Int
    let name: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct CommonUnicodeCafeFixture: Equatable {
    @CodingKey("caf\u{00E9}") let cafe: String
    let count: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct DualKelvinFixture: Equatable {
    let K: Int
    let label: String
}

// MARK: - Fixtures: Large Struct (>64 Required Fields: 70 Fields) & NUL Keys

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct SeventyRequiredFieldsFixture: Equatable {
    let f00: Int; let f01: Int; let f02: Int; let f03: Int; let f04: Int
    let f05: Int; let f06: Int; let f07: Int; let f08: Int; let f09: Int
    let f10: Int; let f11: Int; let f12: Int; let f13: Int; let f14: Int
    let f15: Int; let f16: Int; let f17: Int; let f18: Int; let f19: Int
    let f20: Int; let f21: Int; let f22: Int; let f23: Int; let f24: Int
    let f25: Int; let f26: Int; let f27: Int; let f28: Int; let f29: Int
    let f30: Int; let f31: Int; let f32: Int; let f33: Int; let f34: Int
    let f35: Int; let f36: Int; let f37: Int; let f38: Int; let f39: Int
    let f40: Int; let f41: Int; let f42: Int; let f43: Int; let f44: Int
    let f45: Int; let f46: Int; let f47: Int; let f48: Int; let f49: Int
    let f50: Int; let f51: Int; let f52: Int; let f53: Int; let f54: Int
    let f55: Int; let f56: Int; let f57: Int; let f58: Int; let f59: Int
    let f60: Int; let f61: Int; let f62: Int; let f63: Int; let f64: Int
    let f65: Int; let f66: Int; let f67: Int; let f68: Int; let f69: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct NulKeyFixture: Equatable {
    @CodingKey("a\0b") let first: Int
    @CodingKey("c\0d") let second: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct SingleCharRequiredFixture: Equatable {
    let x: Int
}

// MARK: - Fixtures: ~Copyable Structs

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct NonCopyableInner: ~Copyable {
    let token: String
    let sequence: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct NonCopyableOuter: ~Copyable {
    let id: Int
    let inner: NonCopyableInner
    let optionalTag: String?
    @CodableDefault(99) let priority: Int
}

// MARK: - Fixtures: Enums (Single-Format JSON, Single-Format Common, Multi-Format)

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private enum JSONRichEnum: Equatable {
    case idle
    @CodingKey("unit_count")
    @DecodableAlias("cnt")
    case count(Int)
    case pair(String, Int)
    case labeled(name: String, weight: Double, flags: [Bool])
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private enum CommonRichEnum: Equatable {
    case K
    case idle
    @CodingKey("unit_count")
    @DecodableAlias("cnt")
    case count(Int)
    case labeled(title: String, level: Int)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private enum DualRichEnum: Equatable {
    case K
    case empty
    @CodingKey("custom_case")
    @DecodableAlias("cc")
    case single(String)
    case pair(Int, Bool)
    case detailed(key: String, value: Double)
}

// MARK: - Fixtures: Full Preformatted Overload Matrix + Legacy Codable + Strategies

private struct LegacyBox: Codable, Equatable {
    let code: Int
    let text: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct CommonOnlyNested: Equatable {
    let label: String
    let value: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct JSONOnlyNested: Equatable {
    let flag: Bool
    let score: Double
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct FullOverloadMatrixFixture: Equatable {
    let s: String
    let b: Bool
    let i: Int
    let i8: Int8
    let i16: Int16
    let i32: Int32
    let i64: Int64
    let i128: Int128
    let u: UInt
    let u8: UInt8
    let u16: UInt16
    let u32: UInt32
    let u64: UInt64
    let u128: UInt128
    let d: Double
    let f: Float
    let optSSome: String?
    let optSNone: String?
    let optBSome: Bool?
    let optBNone: Bool?
    let optISome: Int?
    let optINone: Int?
    let optI32Some: Int32?
    let optI64Some: Int64?
    let optU32Some: UInt32?
    let optU64Some: UInt64?
    let optDSome: Double?
    let optDNone: Double?
    let optFSome: Float?
    let optFNone: Float?
    let arrD: [Double]
    let arrF: [Float]
    let arrU64: [UInt64]
    let arrU64OptSome: [UInt64]?
    let arrU64OptNone: [UInt64]?
    let arrI64: [Int64]
    let arrI: [Int]
    let arrU32: [UInt32]
    let arrI32: [Int32]
    let arrU8: [UInt8]
    let arrS: [String]
    let dictSS: [String: String]
    let jsonNested: JSONOnlyNested
    let commonNested: CommonOnlyNested
    let dualNested: DualKelvinFixture
    let legacy: LegacyBox
    @CodableBy(.base64) let payload: Data
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct PrettyParityFixture: Equatable {
    let title: String
    let count: Int
    let active: Bool
    let ratio: Double
    let missing: String?
    let values: [Int]
    let tags: [String]
    let meta: [String: String]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct NonConformingPreformattedFixture {
    let prefixField: String
    let badDouble: Double
    let badFloat: Float
    let optBadDouble: Double?
    let arrBadDouble: [Double]
    let nestedDict: [Int: Double]
}

// MARK: - Test Suite

@Suite("Wave 2M Macro & Encoder Hillclimb Tests")
struct Wave2MacroHillclimbTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Out-of-order, unknown nested keys, duplicate keys, escaped wire keys, and JSONPrimitiveDecoder parity")
    func orderUnknownDuplicateEscapedAndPrimitiveParity() throws {
        // Out-of-order + unknown nested keys + escaped wire key ("\u006eame") + alias ("flag_alias"):
        // identical across JSONParserDecoder, CommonDecodable, and JSONPrimitiveDecoder.
        let cleanJSON = #"""
        {
          "leading_unknown": {"nested": [1, true, {"deep": "x"}]},
          "score": 1.5,
          "age": 37,
          "middle_unknown": [null, "skip", 42],
          "flag_alias": true,
          "\u006eame": "Alice",
          "trailing_unknown": {"empty": {}}
        }
        """#

        let expected = DualOrderFixture(name: "Alice", age: 37, active: true, note: "fallback", score: 1.5)
        #expect(try decodeJSON(DualOrderFixture.self, from: cleanJSON) == expected)
        #expect(try decodeCommon(DualOrderFixture.self, from: cleanJSON) == expected)
        #expect(try decodeViaPrimitive(DualOrderFixture.self, from: cleanJSON) == expected)

        // Duplicate keys on streaming parser: `@JSONDecodable` uses first-occurrence-wins (matching JSONPrimitiveDecoder
        // and Foundation/AdaptorDecoder), while `@CommonDecodable` yields in wire order (last-wins).
        let dupJSON = #"""
        {
          "score": 1.5,
          "f": false,
          "age": 10,
          "\u006eame": "first",
          "flag_alias": true,
          "age": 37,
          "name": "Alice"
        }
        """#
        let expectedFirstWins = DualOrderFixture(name: "first", age: 10, active: false, note: "fallback", score: 1.5)
        #expect(try decodeJSON(DualOrderFixture.self, from: dupJSON, options: .init(rejectsDuplicateKeys: false)) == expectedFirstWins)
        #expect(try decodeViaPrimitive(DualOrderFixture.self, from: dupJSON, options: .init(rejectsDuplicateKeys: false)) == expectedFirstWins)
        #expect(try decodeCommon(DualOrderFixture.self, from: dupJSON, options: .init(rejectsDuplicateKeys: false)) == expected)
        // The default decoder refuses the repeated key, including the escaped spelling of "name".
        #expect(throws: CodingError.Decoding.self) { _ = try decodeJSON(DualOrderFixture.self, from: dupJSON) }
        #expect(throws: CodingError.Decoding.self) { _ = try decodeCommon(DualOrderFixture.self, from: dupJSON) }
        #expect(throws: CodingError.Decoding.self) { _ = try decodeViaPrimitive(DualOrderFixture.self, from: dupJSON) }

        // Malformed duplicate earlier value must still be rejected even when a valid duplicate follows.
        let badDup = #"{"name":"Alice","age":"not-an-int","age":37,"active":true}"#
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(DualOrderFixture.self, from: badDup)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeCommon(DualOrderFixture.self, from: badDup)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeViaPrimitive(DualOrderFixture.self, from: badDup)
        }

        // Missing required field parity between JSONParserDecoder, CommonDecodable, and JSONPrimitiveDecoder.
        let missingAge = #"{"name":"Alice","active":true}"#
        let errJSON = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(DualOrderFixture.self, from: missingAge)
        }
        let errCommon = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeCommon(DualOrderFixture.self, from: missingAge)
        }
        let errPrim = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeViaPrimitive(DualOrderFixture.self, from: missingAge)
        }
        #expect(errJSON?.userDebugDescription == "Missing required field 'age'")
        #expect(errCommon?.userDebugDescription == "Missing required field 'age'")
        #expect(errPrim?.userDebugDescription == "Missing required field 'age'")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Unsafe @CodingKey escaping (quotes, backslashes, slashes, control chars, empty, UTF-8) + pretty parity")
    func unsafeCodingKeysEscapingAndPrettyParity() throws {
        let sample = UnsafeKeysFixture(
            emptyKey: 1,
            quoteKey: "q\"v",
            backslashKey: 2,
            slashKey: "x/y",
            controlKey: true,
            rawCtrlKey: 3,
            safeMiddle: "ok",
            cjkKey: 4,
            emojiKey: "🎉"
        )

        // Default options (escape slashes = true)
        let jsonEscaped = try encodeJSONString(sample)
        let commonEscaped = try encodeCommonString(sample)
        #expect(jsonEscaped == commonEscaped)
        #expect(jsonEscaped.contains(#""a\/b":"x\/y""#))
        #expect(jsonEscaped.contains(#""":1"#))
        #expect(jsonEscaped.contains(#""a\"b":"q\"v""#))
        #expect(jsonEscaped.contains(#""a\\b":2"#))
        #expect(jsonEscaped.contains(#""line1\nline2\t\r":true"#))
        #expect(jsonEscaped.contains(#""\u0001ctrl":3"#))

        #expect(try decodeJSON(UnsafeKeysFixture.self, from: jsonEscaped) == sample)
        #expect(try decodeCommon(UnsafeKeysFixture.self, from: jsonEscaped) == sample)
        #expect(try decodeViaPrimitive(UnsafeKeysFixture.self, from: jsonEscaped) == sample)

        // withoutEscapingSlashes = true
        var noSlashOpts = NewJSONEncoder.Options()
        noSlashOpts.withoutEscapingSlashes = true
        let jsonNoSlash = try encodeJSONString(sample, options: noSlashOpts)
        let commonNoSlash = try encodeCommonString(sample, options: noSlashOpts)
        #expect(jsonNoSlash == commonNoSlash)
        #expect(jsonNoSlash.contains(#""a/b":"x/y""#))
        #expect(try decodeJSON(UnsafeKeysFixture.self, from: jsonNoSlash) == sample)

        // pretty = true parity on both unsafe-key and mixed safe/unsafe structs
        var prettyOpts = NewJSONEncoder.Options()
        prettyOpts.pretty = true
        let jsonPretty = try encodeJSONString(sample, options: prettyOpts)
        let commonPretty = try encodeCommonString(sample, options: prettyOpts)
        #expect(jsonPretty == commonPretty)
        #expect(try decodeJSON(UnsafeKeysFixture.self, from: jsonPretty) == sample)

        let mixed = UnsafeFirstThenSafeFixture(first: 7, second: "two", third: false, fourth: 3.5)
        let mixedCompact = try encodeJSONString(mixed)
        #expect(mixedCompact == #"{"path\/one":7,"second":"two","third\"key":false,"fourth":3.5}"#)
        #expect(try decodeJSON(UnsafeFirstThenSafeFixture.self, from: mixedCompact) == mixed)
        let mixedPretty = try encodeJSONString(mixed, options: prettyOpts)
        #expect(try decodeJSON(UnsafeFirstThenSafeFixture.self, from: mixedPretty) == mixed)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Packed-UInt64 length-bucket boundaries (0..32B), shared 8-byte prefixes, aliases, and near-miss unknown keys")
    func packedUInt64LengthBucketBoundaries() throws {
        let expected = LengthBucketFixture(
            k0: 0, k1a: 1, k1b: 2, k2a: 3, k2b: 4, k3a: 5, k3b: 6,
            k4a: 7, k4b: 8, k5a: 9, k5b: 10, k6a: 11, k7a: 12, k7b: 13,
            k8a: 14, k8b: 15, k9a: 16, k9b: 17, k10a: 18, k10b: 19,
            k15a: 20, k15b: 21, k16a: 22, k16b: 23, k18a: 24, k18b: 25,
            k24: 26, k32: 27
        )

        let encodedJSON = try encodeJSONString(expected)
        let encodedCommon = try encodeCommonString(expected)
        #expect(encodedJSON == encodedCommon)
        #expect(try decodeJSON(LengthBucketFixture.self, from: encodedJSON) == expected)
        #expect(try decodeCommon(LengthBucketFixture.self, from: encodedJSON) == expected)
        #expect(try decodeViaPrimitive(LengthBucketFixture.self, from: encodedJSON) == expected)

        // Reverse-order payload with near-miss unknown keys at every length bucket + alias usage ("u1" -> k9a)
        let reverseWithNoise = #"""
        {
          "z": 999,
          "zz": 999,
          "abz": 999,
          "abcz": 999,
          "abcdz": 999,
          "abcdez": 999,
          "abcdefz": 999,
          "abcdefgz": 999,
          "user_id_9": 999,
          "user_id_99": 999,
          "prefix_1234567z": 999,
          "prefix_12345678z": 999,
          "long_key_12345678z": 999,
          "thirty_two_byte_long_wire_key_99": 999,
          "thirty_two_byte_long_wire_key_01": 27,
          "twenty_four_byte_key_001": 26,
          "long_key_12345678b": 25,
          "long_key_12345678a": 24,
          "prefix_12345678b": 23,
          "prefix_12345678a": 22,
          "prefix_1234567b": 21,
          "prefix_1234567a": 20,
          "user_id_11": 19,
          "user_id_10": 18,
          "user_id_2": 17,
          "u1": 16,
          "abcdefgi": 15,
          "abcdefgh": 14,
          "abcdefh": 13,
          "abcdefg": 12,
          "abcdef": 11,
          "abcdf": 10,
          "abcde": 9,
          "abce": 8,
          "abcd": 7,
          "abd": 6,
          "abc": 5,
          "cd": 4,
          "ab": 3,
          "b": 2,
          "a": 1,
          "": 0
        }
        """#
        #expect(try decodeJSON(LengthBucketFixture.self, from: reverseWithNoise) == expected)
        #expect(try decodeCommon(LengthBucketFixture.self, from: reverseWithNoise) == expected)
        #expect(try decodeViaPrimitive(LengthBucketFixture.self, from: reverseWithNoise) == expected)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("@CommonDecodable preserves canonical Unicode equivalence (Kelvin U+212A <-> 'K', NFD <-> NFC) while @JSONDecodable uses raw bytes")
    func canonicalUnicodeEquivalence() throws {
        // ASCII key "K" matched by Kelvin sign U+212A via _fieldCanonicalFallback when !key.isKnownASCII
        let kelvinJSON = "{\"\\u212A\":42,\"name\":\"kelvin\"}"
        let decodedASCII = try decodeCommon(CommonASCIIKelvinFixture.self, from: kelvinJSON)
        #expect(decodedASCII == CommonASCIIKelvinFixture(K: 42, name: "kelvin"))

        // Non-ASCII precomposed "caf\u{00E9}" matched by decomposed "cafe\u{0301}"
        let nfdJSON = "{\"cafe\\u0301\":\"espresso\",\"count\":3}"
        let decodedCafe = try decodeCommon(CommonUnicodeCafeFixture.self, from: nfdJSON)
        #expect(decodedCafe == CommonUnicodeCafeFixture(cafe: "espresso", count: 3))

        // Multi-format struct: CommonDecodable accepts Kelvin U+212A as "K"; JSONDecodable uses raw bytes so K is missing
        let dualKelvinJSON = "{\"\\u212A\":7,\"label\":\"temp\"}"
        let dualCommon = try decodeCommon(DualKelvinFixture.self, from: dualKelvinJSON)
        #expect(dualCommon == DualKelvinFixture(K: 7, label: "temp"))

        let jsonErr = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(DualKelvinFixture.self, from: dualKelvinJSON)
        }
        #expect(jsonErr?.userDebugDescription == "Missing required field 'K'")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Large struct (>64 required fields: 70 fields) roundtrip + exact missing-field error at indices 0, 1, 63, 64, 69 + NUL keys")
    func largeStructOver64FieldsAndNulKeys() throws {
        var pairs: [String] = []
        pairs.reserveCapacity(70)
        for i in 0..<70 {
            let key = i < 10 ? "f0\(i)" : "f\(i)"
            pairs.append("\"\(key)\":\(i * 3)")
        }
        let fullJSON = "{\(pairs.joined(separator: ","))}"

        let decodedJSON = try decodeJSON(SeventyRequiredFieldsFixture.self, from: fullJSON)
        let decodedCommon = try decodeCommon(SeventyRequiredFieldsFixture.self, from: fullJSON)
        let decodedPrim = try decodeViaPrimitive(SeventyRequiredFieldsFixture.self, from: fullJSON)
        #expect(decodedJSON == decodedCommon)
        #expect(decodedJSON == decodedPrim)
        #expect(decodedJSON.f00 == 0)
        #expect(decodedJSON.f63 == 189)
        #expect(decodedJSON.f64 == 192)
        #expect(decodedJSON.f69 == 207)

        let reencodedJSON = try encodeJSONString(decodedJSON)
        let reencodedCommon = try encodeCommonString(decodedJSON)
        #expect(reencodedJSON == fullJSON)
        #expect(reencodedCommon == fullJSON)

        for omitIndex in [0, 1, 63, 64, 69] {
            let omitKey = omitIndex < 10 ? "f0\(omitIndex)" : "f\(omitIndex)"
            let partial = "{\(pairs.enumerated().compactMap { $0.offset == omitIndex ? nil : $0.element }.joined(separator: ","))}"
            let errJ = #expect(throws: CodingError.Decoding.self) {
                _ = try decodeJSON(SeventyRequiredFieldsFixture.self, from: partial)
            }
            let errC = #expect(throws: CodingError.Decoding.self) {
                _ = try decodeCommon(SeventyRequiredFieldsFixture.self, from: partial)
            }
            let errP = #expect(throws: CodingError.Decoding.self) {
                _ = try decodeViaPrimitive(SeventyRequiredFieldsFixture.self, from: partial)
            }
            #expect(errJ?.userDebugDescription == "Missing required field '\(omitKey)'")
            #expect(errC?.userDebugDescription == "Missing required field '\(omitKey)'")
            #expect(errP?.userDebugDescription == "Missing required field '\(omitKey)'")
        }

        // Single 1-byte required field exercises StaticString `!hasPointerRepresentation` scalar path.
        let singleErrJ = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(SingleCharRequiredFixture.self, from: "{}")
        }
        let singleErrC = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeCommon(SingleCharRequiredFixture.self, from: "{}")
        }
        #expect(singleErrJ?.userDebugDescription == "Missing required field 'x'")
        #expect(singleErrC?.userDebugDescription == "Missing required field 'x'")

        // NUL-containing @CodingKey fallback (must NOT split on NUL inside key name)
        let nulSample = NulKeyFixture(first: 11, second: 22)
        let nulJSON = try encodeJSONString(nulSample)
        #expect(nulJSON == #"{"a\u0000b":11,"c\u0000d":22}"#)
        #expect(try encodeCommonString(nulSample) == nulJSON)
        #expect(try decodeJSON(NulKeyFixture.self, from: nulJSON) == nulSample)
        #expect(try decodeCommon(NulKeyFixture.self, from: nulJSON) == nulSample)

        let missingFirstNul = #"{"c\u0000d":22}"#
        let nulErr1 = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(NulKeyFixture.self, from: missingFirstNul)
        }
        #expect(nulErr1?.userDebugDescription == "Missing required field 'a\0b'")

        let missingSecondNul = #"{"a\u0000b":11}"#
        let nulErr2 = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(NulKeyFixture.self, from: missingSecondNul)
        }
        #expect(nulErr2?.userDebugDescription == "Missing required field 'c\0d'")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("~Copyable structs (@JSONCodable and @CommonCodable) roundtrip and missing-field errors")
    func nonCopyableStructRoundtrip() throws {
        let original = NonCopyableOuter(
            id: 42,
            inner: NonCopyableInner(token: "abc", sequence: 7),
            optionalTag: "live",
            priority: 5
        )
        let jsonOut = try encodeJSONString(original)
        let commonOut = try encodeCommonString(original)
        #expect(jsonOut == commonOut)
        #expect(jsonOut == #"{"id":42,"inner":{"token":"abc","sequence":7},"optionalTag":"live","priority":5}"#)

        let decodedJSON = try decodeJSON(NonCopyableOuter.self, from: jsonOut)
        #expect(decodedJSON.id == 42)
        #expect(decodedJSON.inner.token == "abc")
        #expect(decodedJSON.inner.sequence == 7)
        #expect(decodedJSON.optionalTag == "live")
        #expect(decodedJSON.priority == 5)

        let decodedCommon = try decodeCommon(NonCopyableOuter.self, from: #"{"id":9,"inner":{"token":"z","sequence":1}}"#)
        #expect(decodedCommon.id == 9)
        #expect(decodedCommon.inner.token == "z")
        #expect(decodedCommon.optionalTag == nil)
        #expect(decodedCommon.priority == 99)

        let err = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(NonCopyableOuter.self, from: #"{"id":9}"#)
        }
        #expect(err?.userDebugDescription == "Missing required field 'inner'")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Enums (single JSON, single Common, multi-format): packed dispatch, aliases, Unicode, strict unknown-key & missing-fields errors, primitive parity")
    func enumPackedDispatchErrorsAndParity() throws {
        // Single-format @JSONCodable enum
        let jsonCases: [JSONRichEnum] = [
            .idle,
            .count(12),
            .pair("hi", 99),
            .labeled(name: "w", weight: 2.5, flags: [true, false]),
        ]
        for value in jsonCases {
            let s = try encodeJSONString(value)
            #expect(try decodeJSON(JSONRichEnum.self, from: s) == value)
            #expect(try decodeViaPrimitive(JSONRichEnum.self, from: s) == value)
        }
        // Alias lookup
        #expect(try decodeJSON(JSONRichEnum.self, from: #"{"cnt":{"_0":77}}"#) == .count(77))
        // Strict unknown case key
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(JSONRichEnum.self, from: #"{"bogus":{}}"#)
        }
        // Strict unknown associated-value field key
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(JSONRichEnum.self, from: #"{"pair":{"_0":"a","_1":1,"extra":true}}"#)
        }
        // Missing associated-value field exact message
        let missingAssoc = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(JSONRichEnum.self, from: #"{"pair":{"_0":"a"}}"#)
        }
        #expect(missingAssoc?.userDebugDescription == "Missing required fields")

        // Single-format @CommonCodable enum + Kelvin canonical Unicode equivalence on case "K"
        #expect(try decodeCommon(CommonRichEnum.self, from: "{\"\\u212A\":{}}") == .K)
        #expect(try decodeCommon(CommonRichEnum.self, from: #"{"cnt":{"_0":5}}"#) == .count(5))
        let commonVal = CommonRichEnum.labeled(title: "ok", level: 3)
        let commonStr = try encodeCommonString(commonVal)
        #expect(try decodeCommon(CommonRichEnum.self, from: commonStr) == commonVal)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeCommon(CommonRichEnum.self, from: #"{"unknown_case":{}}"#)
        }

        // Multi-format @JSONCodable @CommonCodable enum
        let dualCases: [DualRichEnum] = [
            .K,
            .empty,
            .single("hello"),
            .pair(10, true),
            .detailed(key: "temp", value: 98.6),
        ]
        for value in dualCases {
            let sj = try encodeJSONString(value)
            let sc = try encodeCommonString(value)
            #expect(sj == sc)
            #expect(try decodeJSON(DualRichEnum.self, from: sj) == value)
            #expect(try decodeCommon(DualRichEnum.self, from: sj) == value)
            #expect(try decodeViaPrimitive(DualRichEnum.self, from: sj) == value)
        }
        #expect(try decodeJSON(DualRichEnum.self, from: #"{"cc":{"_0":"via-alias"}}"#) == .single("via-alias"))
        #expect(try decodeCommon(DualRichEnum.self, from: #"{"cc":{"_0":"via-alias"}}"#) == .single("via-alias"))
        // Kelvin works on CommonDecodable, rejected on JSONDecodable
        #expect(try decodeCommon(DualRichEnum.self, from: "{\"\\u212A\":{}}") == .K)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(DualRichEnum.self, from: "{\"\\u212A\":{}}")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("All _encodePreformatted overloads, pretty parity, and CodingPath preservation on non-conforming floats & dictionary keys")
    func preformattedOverloadMatrixPrettyAndCodingPaths() throws {
        let matrix = FullOverloadMatrixFixture(
            s: "hello \"world\" / line\n2",
            b: true,
            i: -42,
            i8: -128,
            i16: -32768,
            i32: -2_147_483_648,
            i64: Int64.min,
            i128: -170_141_183_460_469_231_731_687_303_715_884_105_728,
            u: 42,
            u8: 255,
            u16: 65535,
            u32: UInt32.max,
            u64: UInt64.max,
            u128: UInt128.max,
            d: -123.456,
            f: 3.5,
            optSSome: "yes",
            optSNone: nil,
            optBSome: false,
            optBNone: nil,
            optISome: 9,
            optINone: nil,
            optI32Some: -7,
            optI64Some: 9_000_000_000,
            optU32Some: 77,
            optU64Some: 18_000_000_000,
            optDSome: 0.25,
            optDNone: nil,
            optFSome: -0.5,
            optFNone: nil,
            arrD: [1.5, -2.25, 0.0],
            arrF: [0.5, -1.0],
            arrU64: [0, 1, UInt64.max],
            arrU64OptSome: [10, 20],
            arrU64OptNone: nil,
            arrI64: [Int64.min, 0, Int64.max],
            arrI: [-1, 0, 1],
            arrU32: [0, UInt32.max],
            arrI32: [Int32.min, Int32.max],
            arrU8: [0, 127, 255],
            arrS: ["a", "b\"c", ""],
            dictSS: ["k": "v"],
            jsonNested: JSONOnlyNested(flag: true, score: 9.5),
            commonNested: CommonOnlyNested(label: "c", value: 3),
            dualNested: DualKelvinFixture(K: 1, label: "d"),
            legacy: LegacyBox(code: 200, text: "ok"),
            payload: Data([0xDE, 0xAD, 0xBE, 0xEF])
        )

        let compact = try encodeJSONString(matrix)
        #expect(try decodeJSON(FullOverloadMatrixFixture.self, from: compact) == matrix)

        var prettyOpts = NewJSONEncoder.Options()
        prettyOpts.pretty = true
        let pretty = try encodeJSONString(matrix, options: prettyOpts)
        #expect(try decodeJSON(FullOverloadMatrixFixture.self, from: pretty) == matrix)

        // Exact byte-for-byte compact & pretty parity between @JSONCodable preformatted path and @CommonCodable path,
        // plus JSONPrimitiveDecoder roundtrip parity.
        let parityVal = PrettyParityFixture(
            title: "Wave 2M",
            count: 42,
            active: false,
            ratio: 0.125,
            missing: nil,
            values: [1, 2, 3],
            tags: ["fast", "small"],
            meta: ["only": "one"]
        )
        let parityCompact = try encodeJSONString(parityVal)
        #expect(parityCompact == (try encodeCommonString(parityVal)))
        #expect(try decodeViaPrimitive(PrettyParityFixture.self, from: parityCompact) == parityVal)
        #expect(try encodeJSONString(parityVal, options: prettyOpts) == encodeCommonString(parityVal, options: prettyOpts))

        // CodingPath preservation on non-conforming Double, Float, Optional<Double>, [Double], and trivial-node Int-keyed Dictionary!
        let badDouble = NonConformingPreformattedFixture(
            prefixField: "ok", badDouble: .nan, badFloat: 1, optBadDouble: nil, arrBadDouble: [], nestedDict: [:]
        )
        let errD = #expect(throws: CodingError.Encoding.self) { _ = try encodeJSONString(badDouble) }
        #expect(errD?.codingPath?.description.contains("badDouble") == true)

        let badFloat = NonConformingPreformattedFixture(
            prefixField: "ok", badDouble: 1, badFloat: .infinity, optBadDouble: nil, arrBadDouble: [], nestedDict: [:]
        )
        let errF = #expect(throws: CodingError.Encoding.self) { _ = try encodeJSONString(badFloat) }
        #expect(errF?.codingPath?.description.contains("badFloat") == true)

        let badOptDouble = NonConformingPreformattedFixture(
            prefixField: "ok", badDouble: 1, badFloat: 1, optBadDouble: -.infinity, arrBadDouble: [], nestedDict: [:]
        )
        let errOptD = #expect(throws: CodingError.Encoding.self) { _ = try encodeJSONString(badOptDouble) }
        #expect(errOptD?.codingPath?.description.contains("optBadDouble") == true)

        let badArrDouble = NonConformingPreformattedFixture(
            prefixField: "ok", badDouble: 1, badFloat: 1, optBadDouble: nil, arrBadDouble: [1.0, .nan], nestedDict: [:]
        )
        let errArr = #expect(throws: CodingError.Encoding.self) { _ = try encodeJSONString(badArrDouble) }
        #expect(errArr?.codingPath?.description.contains("arrBadDouble") == true)
        #expect(errArr?.codingPath?.description.contains("1") == true)

        // DictionaryKeyEncoder capturedKey stack storage (trivial CodingPathNode): Int key "777" preserved in codingPath!
        let badDict = NonConformingPreformattedFixture(
            prefixField: "ok", badDouble: 1, badFloat: 1, optBadDouble: nil, arrBadDouble: [], nestedDict: [777: .nan]
        )
        let errDict = #expect(throws: CodingError.Encoding.self) { _ = try encodeJSONString(badDict) }
        #expect(errDict?.codingPath?.description.contains("nestedDict") == true)
        #expect(errDict?.codingPath?.description.contains("777") == true)

        // Empty-key preformatted field non-conforming float (tests 0-length _rawKeySlice in CodingPathNode)
        let emptyKeyBad = EmptyKeyFloatFixture(v: .nan, other: 1)
        let errEmpty = #expect(throws: CodingError.Encoding.self) { _ = try encodeJSONString(emptyKeyBad) }
        #expect(errEmpty?.codingPath != nil)
    }

    // MARK: - Wave 3E: Zero-Closure Speculative Wire-Order Macro Decode Edge Cases

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3E: Zero-closure speculative wire-order decode edge cases, peekField Mode 1 & 2, and JSONPrimitiveDecoder parity")
    func speculativeWireOrderDecodeEdgeCases() throws {
        // 1. Exact wire order (compact & pretty-printed with `: ` and `,\n  "`)
        let full = SpecWireOrderFixture(
            leadOpt: "first", id: 9001, midOpt: "middle", count: 7, score: 3.25, flag: true, nested: [1, 2, 3], tailOpt: "last"
        )
        let compactFull = try encodeJSONString(full)
        var prettyOpts = NewJSONEncoder.Options()
        prettyOpts.pretty = true
        let prettyFull = try encodeJSONString(full, options: prettyOpts)
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: compactFull) == full)
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: prettyFull) == full)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: compactFull) == full)

        // 2. Omitted optionals at start, middle, and end + omitted @CodableDefault (speculative path stays engaged!)
        let omittedJSON = #"{"id":123,"score":1.5,"flag":false,"nested":[9]}"#
        let expectedOmitted = SpecWireOrderFixture(
            leadOpt: nil, id: 123, midOpt: nil, count: 42, score: 1.5, flag: false, nested: [9], tailOpt: nil
        )
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: omittedJSON) == expectedOmitted)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: omittedJSON) == expectedOmitted)

        // 3. Explicit null on optional String? fields vs non-optional @CodableDefault rejecting null
        let explicitNulls = #"{"leadOpt":null,"id":5,"midOpt":null,"count":10,"score":0.5,"flag":true,"nested":[],"tailOpt":null}"#
        let expectedNulls = SpecWireOrderFixture(
            leadOpt: nil, id: 5, midOpt: nil, count: 10, score: 0.5, flag: true, nested: [], tailOpt: nil
        )
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: explicitNulls) == expectedNulls)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: explicitNulls) == expectedNulls)

        let nullOnNonOptionalDefault = #"{"id":5,"count":null,"score":0.5,"flag":true,"nested":[]}"#
        #expect(throws: CodingError.Decoding.self) { _ = try decodeJSON(SpecWireOrderFixture.self, from: nullOnNonOptionalDefault) }
        #expect(throws: CodingError.Decoding.self) { _ = try decodeViaPrimitive(SpecWireOrderFixture.self, from: nullOnNonOptionalDefault) }

        // 4. Duplicate key AFTER full speculative match (first-wins parity with JSONPrimitiveDecoder)
        let dupAfter = #"{"id":1,"count":2,"score":1.0,"flag":false,"nested":[1],"id":999,"tailOpt":"dup"}"#
        let expectedDupAfter = SpecWireOrderFixture(
            leadOpt: nil, id: 1, midOpt: nil, count: 2, score: 1.0, flag: false, nested: [1], tailOpt: "dup"
        )
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: dupAfter, options: .init(rejectsDuplicateKeys: false)) == expectedDupAfter)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: dupAfter, options: .init(rejectsDuplicateKeys: false)) == expectedDupAfter)

        // 5. Duplicate key in the MIDDLE of speculative sequence (first-wins parity with JSONPrimitiveDecoder)
        let dupMid = #"{"id":1,"id":2,"score":2.5,"flag":true,"nested":[4,5]}"#
        let expectedDupMid = SpecWireOrderFixture(
            leadOpt: nil, id: 1, midOpt: nil, count: 42, score: 2.5, flag: true, nested: [4, 5], tailOpt: nil
        )
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: dupMid, options: .init(rejectsDuplicateKeys: false)) == expectedDupMid)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: dupMid, options: .init(rejectsDuplicateKeys: false)) == expectedDupMid)

        // 6. Leading, interspersed, and trailing unknown keys (with nested objects/arrays) + trailing comma
        let unknowns = #"{"extraLead":{"a":[1,2]},"id":77,"extraMid":[true,null],"score":4.0,"flag":true,"nested":[],"extraTail":"bye",}"#
        let expectedUnknowns = SpecWireOrderFixture(
            leadOpt: nil, id: 77, midOpt: nil, count: 42, score: 4.0, flag: true, nested: [], tailOpt: nil
        )
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: unknowns) == expectedUnknowns)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: unknowns) == expectedUnknowns)

        // 7. @DecodableAlias, escaped wire key (`\u0069d`), and whitespace before colon (`"id" : 88`)
        let viaAlias = #"{"old_id":55,"score":1.25,"flag":false,"nested":[]}"#
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: viaAlias).id == 55)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: viaAlias).id == 55)

        let escapedKey = #"{"\u0069d":66,"score" : 2.0 , "flag" : true , "nested" : [ 3 ] }"#
        let expectedEscaped = SpecWireOrderFixture(
            leadOpt: nil, id: 66, midOpt: nil, count: 42, score: 2.0, flag: true, nested: [3], tailOpt: nil
        )
        #expect(try decodeJSON(SpecWireOrderFixture.self, from: escapedKey) == expectedEscaped)
        #expect(try decodeViaPrimitive(SpecWireOrderFixture.self, from: escapedKey) == expectedEscaped)

        // 8. peekField Mode 1 (withWrappingDecoder) & Mode 2 (withWrappingDecoderSkippingPeekedField):
        //    $type at leading, middle, and trailing positions!
        for mode in ["keep", "skip"] {
            let lead = #"{"$type":"\#(mode)","id":10,"score":1.5,"flag":true,"nested":[1]}"#
            let mid = #"{"id":10,"$type":"\#(mode)","score":1.5,"flag":true,"nested":[1]}"#
            let trail = #"{"id":10,"score":1.5,"flag":true,"nested":[1],"$type":"\#(mode)"}"#
            let expectedPayload = SpecWireOrderFixture(
                leadOpt: nil, id: 10, midOpt: nil, count: 42, score: 1.5, flag: true, nested: [1], tailOpt: nil
            )
            for doc in [lead, mid, trail] {
                let w = try decodeJSON(PeekedUnionWrapper.self, from: doc)
                #expect(w.discriminator == mode)
                #expect(w.payload == expectedPayload)
                let wp = try decodeViaPrimitive(PeekedUnionWrapper.self, from: doc)
                #expect(wp == w)
            }
        }

        // 9. Exact codingPath on value type-mismatch inside speculative fast path
        let badScore = #"{"id":1,"score":"not-a-double","flag":true,"nested":[]}"#
        let errBad = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(SpecWireOrderFixture.self, from: badScore)
        }
        #expect(errBad?.codingPath?.description.contains("score") == true)

        // 10. Malformed object syntax rejected cleanly
        for malformed in [
            "{,}",
            #"{"id":1,x":2,"score":1.0,"flag":true,"nested":[]}"#,
            #"{"id":1 "score":1.0,"flag":true,"nested":[]}"#,
            #"{"id":1,"score":1.0"#,
        ] {
            #expect(throws: CodingError.Decoding.self) {
                _ = try decodeJSON(SpecWireOrderFixture.self, from: malformed)
            }
        }
    }

    // MARK: - Wave 4E: Raw-Byte Key Scanner, _decodeStructCold, and _decodeEachFieldCompact

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 4E: _JSONRawKeyDecodingField raw-byte key scanner (short/long/empty/non-ASCII/escaped/malformed), _decodeStructCold, and _decodeEachFieldCompact")
    func wave4ERawKeyAndColdStateEdgeCases() throws {
        let sample = Wave4ERawKeyFixture(
            empty: "e",
            oneByte: 1,
            len15: "fifteen",
            len16: 16,
            len28: "twenty-eight-byte-key-value",
            utf8Key: true,
            escapedKey: 99
        )
        let compact = try encodeJSONString(sample)
        #expect(try decodeJSON(Wave4ERawKeyFixture.self, from: compact) == sample)
        #expect(try decodeViaPrimitive(Wave4ERawKeyFixture.self, from: compact) == sample)

        // Reverse order + unicode escapes for ASCII & non-ASCII keys + spaces around ':' + unknown long/non-ASCII keys
        let reversedAndEscaped = """
        {
          "unknown_very_long_key_over_16_bytes": [1, 2, 3],
          "a\\"b" : 99,
          "caf\\u00e9" : true,
          "this_key_is_twenty_eight_byt" : "twenty-eight-byte-key-value",
          "sixteen_byte_key" : 16,
          "fifteen_byte_ky" : "fifteen",
          "\\u0061" : 1,
          "" : "e",
          "日本語_unknown": {"nested": true}
        }
        """
        #expect(try decodeJSON(Wave4ERawKeyFixture.self, from: reversedAndEscaped) == sample)
        #expect(try decodeViaPrimitive(Wave4ERawKeyFixture.self, from: reversedAndEscaped) == sample)

        // Raw-bytes scanner must reject unescaped control chars in keys, missing colons, and EOF inside keys
        let malformedKeys: [[UInt8]] = [
            Array(#"{"a"#.utf8) + [0x01] + Array(#"":"x"}"#.utf8),
            Array(#"{"sixteen_byte_key"#.utf8) + [0x1F] + Array(#"":16}"#.utf8),
            Array(#"{"a" 1}"#.utf8),
            Array(#"{"sixteen_byte_key" 16}"#.utf8),
            Array(#"{"unterminated"#.utf8),
            // Invalid UTF-8 in key (> 0x80)
            Array(#"{"#.utf8) + [0x22, 0xFF, 0xFE, 0x22] + Array(#":1}"#.utf8),
        ]
        for bytes in malformedKeys {
            #expect(throws: CodingError.Decoding.self) {
                _ = try NewJSONDecoder().decode(Wave4ERawKeyFixture.self, from: Data(bytes))
            }
        }

        // Cold generic _decodeStructCold error reporting on missing required field
        let missingCold = #"{"": "e", "a": 1}"#
        let errCold = #expect(throws: CodingError.Decoding.self) {
            _ = try decodeViaPrimitive(Wave4ERawKeyFixture.self, from: missingCold)
        }
        #expect(errCold?.userDebugDescription == "Missing required field 'fifteen_byte_ky'")

        // Enum associated-value _decodeEachFieldCompact: single-format & dual-format, valid, missing, unknown key
        let e1 = Wave4EAssocEnum.pair(first: "hi", second: 42)
        let e1JSON = try encodeJSONString(e1)
        #expect(try decodeJSON(Wave4EAssocEnum.self, from: e1JSON) == e1)
        #expect(try decodeViaPrimitive(Wave4EAssocEnum.self, from: e1JSON) == e1)
        #expect(try decodeJSON(Wave4EAssocEnum.self, from: #"{"pair":{"second":42,"first":"hi"}}"#) == e1)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(Wave4EAssocEnum.self, from: #"{"pair":{"first":"hi"}}"#)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(Wave4EAssocEnum.self, from: #"{"pair":{"first":"hi","second":42,"bogus":1}}"#)
        }

        let d1 = Wave4EDualAssocEnum.tagged(label: "dual", count: 7)
        let d1JSON = try encodeJSONString(d1)
        #expect(try decodeJSON(Wave4EDualAssocEnum.self, from: d1JSON) == d1)
        #expect(try decodeCommon(Wave4EDualAssocEnum.self, from: d1JSON) == d1)
        #expect(try decodeViaPrimitive(Wave4EDualAssocEnum.self, from: d1JSON) == d1)
        // Verify dual-macro enum `case none` does not shadow Optional<CodingFields>.none
        let dNoneJSON = try encodeJSONString(Wave4EDualAssocEnum.none)
        #expect(try decodeJSON(Wave4EDualAssocEnum.self, from: dNoneJSON) == .none)
        #expect(try decodeCommon(Wave4EDualAssocEnum.self, from: dNoneJSON) == .none)
        #expect(try decodeViaPrimitive(Wave4EDualAssocEnum.self, from: dNoneJSON) == .none)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeJSON(Wave4EDualAssocEnum.self, from: #"{"tagged":{"label":"dual","extra":1}}"#)
        }

        // Macro hygiene & Self-scope regression tests (#74 bounce):
        // - Properties named `field`, `output`, `valueDecoder`
        // - Nested types named `Field`, `Output`
        // - Type named `V` (with recursive `[V]?`)
        // - Default values using `Self.<member>` & unqualified static members, plus `@CodableBy(Self.*)`
        let hygieneFull = WithStaticDefaultAndField(
            port: 9090,
            host: "example.com",
            explicitPort: 9091,
            explicitHost: "explicit.example.com",
            field: .init(a: 11),
            output: .init(b: "ok"),
            valueDecoder: 42,
            tagged: 77
        )
        let hygieneJSON = try encodeJSONString(hygieneFull)
        #expect(try decodeJSON(WithStaticDefaultAndField.self, from: hygieneJSON) == hygieneFull)
        #expect(try decodeViaPrimitive(WithStaticDefaultAndField.self, from: hygieneJSON) == hygieneFull)

        // Omitted defaults must evaluate `Self.fallbackPort` and unqualified `defaultHost`
        // for BOTH bare property initializers (`= ...`) and `@CodableDefault(...)`
        let hygieneMinimal = #"{"field":{"a":5},"output":{"b":"min"},"valueDecoder":9,"tagged":"123"}"#
        let expectedMinimal = WithStaticDefaultAndField(
            port: 8080,
            host: "localhost",
            explicitPort: 8080,
            explicitHost: "localhost",
            field: .init(a: 5),
            output: .init(b: "min"),
            valueDecoder: 9,
            tagged: 123
        )
        #expect(try decodeJSON(WithStaticDefaultAndField.self, from: hygieneMinimal) == expectedMinimal)
        #expect(try decodeViaPrimitive(WithStaticDefaultAndField.self, from: hygieneMinimal) == expectedMinimal)

        // Recursive type literally named `V`
        let vTree = V(id: 1, children: [V(id: 2, children: nil), V(id: 3, children: [V(id: 4, children: nil)])])
        let vJSON = try encodeJSONString(vTree)
        #expect(try decodeJSON(V.self, from: vJSON) == vTree)
        #expect(try decodeViaPrimitive(V.self, from: vJSON) == vTree)

        // Recursive property typed via `[Self]?`
        let selfTree = Wave4ESelfTypeNode(id: 10, children: [Wave4ESelfTypeNode(id: 20, children: nil)])
        let selfJSON = try encodeJSONString(selfTree)
        #expect(try decodeJSON(Wave4ESelfTypeNode.self, from: selfJSON) == selfTree)
        #expect(try decodeViaPrimitive(Wave4ESelfTypeNode.self, from: selfJSON) == selfTree)

        // Struct with `private init` + no defaults (exercises shared `_DecodeState._finish()`)
        let privJSON = #"{"secret":42,"label":"ok"}"#
        let privDecoded = try decodeJSON(Wave4EPrivateInitFixture.self, from: privJSON)
        #expect(privDecoded.secret == 42)
        #expect(privDecoded.label == "ok")
        let privCold = try decodeViaPrimitive(Wave4EPrivateInitFixture.self, from: privJSON)
        #expect(privCold == privDecoded)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave4ESelfScopedIntStrategy: JSONCodingStrategy {
    func encode(_ value: borrowing Int, to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeString(value.description)
    }

    func decode(from decoder: inout some (JSONDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> Int {
        let s = try decoder.decode(String.self)
        guard let v = Int(s) else {
            throw CodingError.dataCorrupted(debugDescription: "bad int")
        }
        return v
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
struct WithStaticDefaultAndField: Equatable {
    static let fallbackPort = 8080
    static let defaultHost = "localhost"
    private static let intAsString = Wave4ESelfScopedIntStrategy()

    @JSONCodable
    struct Field: Equatable {
        let a: Int
    }

    @JSONCodable
    struct Output: Equatable {
        let b: String
    }

    var port: Int = Self.fallbackPort
    var host: String = defaultHost
    @CodableDefault(Self.fallbackPort)
    var explicitPort: Int
    @CodableDefault(defaultHost)
    var explicitHost: String
    var field: Field
    var output: Output
    var valueDecoder: Int
    @CodableBy(Self.intAsString)
    var tagged: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
struct V: Equatable {
    let id: Int
    let children: [V]?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
struct Wave4ESelfTypeNode: Equatable {
    let id: Int
    let children: [Self]?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wave4EPrivateInitFixture: Equatable {
    let secret: Int
    let label: String

    private init(secret: Int, label: String) {
        self.secret = secret
        self.label = label
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wave4ERawKeyFixture: Equatable {
    @CodingKey("") let empty: String
    @CodingKey("a") let oneByte: Int
    @CodingKey("fifteen_byte_ky") let len15: String
    @CodingKey("sixteen_byte_key") let len16: Int
    @CodingKey("this_key_is_twenty_eight_byt") let len28: String
    @CodingKey("café") let utf8Key: Bool
    @CodingKey("a\"b") let escapedKey: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private enum Wave4EAssocEnum: Equatable {
    case empty
    case pair(first: String, second: Int)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
@JSONCodable
private enum Wave4EDualAssocEnum: Equatable {
    case none
    case tagged(label: String, count: Int)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct SpecWireOrderFixture: Equatable {
    let leadOpt: String?
    @DecodableAlias("identifier", "old_id")
    let id: Int64
    let midOpt: String?
    @CodableDefault(42)
    let count: Int
    let score: Double
    let flag: Bool
    let nested: [Int]
    let tailOpt: String?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PeekedUnionWrapper: JSONDecodable, Equatable {
    let discriminator: String
    let payload: SpecWireOrderFixture
    let skipPeeked: Bool

    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> PeekedUnionWrapper {
        try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
            guard let disc = try structDecoder.peekField(key: "$type", decodeValue: { v throws(CodingError.Decoding) in try v.decode(String.self) }) else {
                throw CodingError.dataCorrupted(debugDescription: "Missing $type")
            }
            let payload: SpecWireOrderFixture
            if disc == "skip" {
                payload = try structDecoder.withWrappingDecoderSkippingPeekedField { d throws(CodingError.Decoding) in
                    try d.decode(SpecWireOrderFixture.self)
                }
                return PeekedUnionWrapper(discriminator: disc, payload: payload, skipPeeked: true)
            } else {
                payload = try structDecoder.withWrappingDecoder { d throws(CodingError.Decoding) in
                    try d.decode(SpecWireOrderFixture.self)
                }
                return PeekedUnionWrapper(discriminator: disc, payload: payload, skipPeeked: false)
            }
        }
    }
}
