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
import SIMDSerialization

// MARK: - Helper Types for Raw Slice & Mid-Container Tests

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawJSONValue: Equatable, JSONCodable {
    let bytes: [UInt8]

    init(_ bytes: [UInt8]) {
        self.bytes = bytes
    }

    init(_ string: String) {
        self.bytes = Array(string.utf8)
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawJSONValue {
        RawJSONValue(try decoder.decodeRawJSONBytes())
    }

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeUncheckedRawJSON(bytes.span)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawJSONSpanValue: Equatable, JSONDecodable {
    let bytes: [UInt8]

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawJSONSpanValue {
        let captured: [UInt8] = try decoder.withRawJSONBytes { span throws(CodingError.Decoding) in
            span.withUnsafeBufferPointer { Array($0) }
        }
        return RawJSONSpanValue(bytes: captured)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct OpenUnionWithRawFallback: Equatable, JSONDecodable {
    let typeTag: String?
    let rawBytes: [UInt8]

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> OpenUnionWithRawFallback {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let captured = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try d.decodeRawJSONBytes()
            }
            return OpenUnionWithRawFallback(typeTag: tag, rawBytes: captured)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct WrapperWithRawField: Equatable, JSONCodable {
    let id: Int
    let payload: RawJSONValue
    let after: String

    enum CodingFields: JSONOptimizedCodingField {
        case id, payload, after, unknown
        @_transparent var staticString: StaticString {
            switch self {
            case .id: "id"
            case .payload: "payload"
            case .after: "after"
            case .unknown: ""
            }
        }
        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CodingFields {
            switch UTF8SpanComparator(key) {
            case "id": .id
            case "payload": .payload
            case "after": .after
            default: .unknown
            }
        }
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> WrapperWithRawField {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var id: Int?
            var payload: RawJSONValue?
            var after: String?
            var field: CodingFields = .unknown
            try s.decodeEachField { f throws(CodingError.Decoding) in
                field = try f.decode(CodingFields.self)
            } andValue: { v throws(CodingError.Decoding) in
                switch field {
                case .id: id = try v.decode(Int.self)
                case .payload: payload = try v.decode(RawJSONValue.self)
                case .after: after = try v.decode(String.self)
                case .unknown: break
                }
            }
            guard let id, let payload, let after else {
                throw CodingError.dataCorrupted(debugDescription: "missing field")
            }
            return WrapperWithRawField(id: id, payload: payload, after: after)
        }
    }

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeStructFields(count: 3) { s throws(CodingError.Encoding) in
            try s.encode(field: CodingFields.id, value: id)
            try s.encode(field: CodingFields.payload, value: payload)
            try s.encode(field: CodingFields.after, value: after)
        }
    }
}

// MARK: - SIMD String Scanning & Escaping Tests

@Suite("SIMD Codec & Raw Slice Tests")
struct SIMDCodecTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD string boundary lengths (0..128) decode and encode roundtrip")
    func simdStringBoundaryLengths() throws {
        let lengths = [0, 1, 2, 7, 8, 9, 14, 15, 16, 17, 23, 24, 30, 31, 32, 33, 47, 48, 49, 63, 64, 65, 95, 96, 128]
        let decoder = NewJSONDecoder()
        let encNoSlash = NewJSONEncoder(options: .init(withoutEscapingSlashes: true))
        let encSlash = NewJSONEncoder(options: .init(withoutEscapingSlashes: false))

        for len in lengths {
            let s = String(repeating: "a", count: len)
            // Top-level fragment (tests exact EOF tail without trailing padding!)
            let encoded1 = try encNoSlash.encode(s) { Data($0.withUnsafeBytes { $0 }) }
            #expect(encoded1.count == len + 2)
            let decoded1 = try decoder.decode(String.self, from: encoded1.bytes)
            #expect(decoded1 == s)

            // With slashes in every position
            let withSlash = String(repeating: "/", count: len)
            let eNo = try encNoSlash.encode(withSlash) { Data($0.withUnsafeBytes { $0 }) }
            #expect(eNo.count == len + 2)
            #expect(try decoder.decode(String.self, from: eNo.bytes) == withSlash)

            let eYes = try encSlash.encode(withSlash) { Data($0.withUnsafeBytes { $0 }) }
            #expect(eYes.count == len * 2 + 2)
            #expect(try decoder.decode(String.self, from: eYes.bytes) == withSlash)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Escapes, quotes, slashes, and control chars at every SIMD lane 0..35")
    func escapesAndControlCharsEveryLane() throws {
        let decoder = NewJSONDecoder()
        let encNoSlash = NewJSONEncoder(options: .init(withoutEscapingSlashes: true))
        let encSlash = NewJSONEncoder(options: .init(withoutEscapingSlashes: false))

        let specialChars: [Character] = [
            "\"", "\\", "/", "\u{0000}", "\u{0001}", "\u{0008}", "\u{0009}", "\u{000A}", "\u{000C}", "\u{000D}", "\u{001F}"
        ]

        for lane in 0...35 {
            let prefix = String(repeating: "x", count: lane)
            let suffix = String(repeating: "y", count: 35 - lane)
            for ch in specialChars {
                let original = prefix + String(ch) + suffix
                let d1 = try encNoSlash.encode(original) { Data($0.withUnsafeBytes { $0 }) }
                #expect(try decoder.decode(String.self, from: d1.bytes) == original)

                let d2 = try encSlash.encode(original) { Data($0.withUnsafeBytes { $0 }) }
                #expect(try decoder.decode(String.self, from: d2.bytes) == original)
            }

            // Also test raw unescaped control chars (0x00, 0x09, 0x0A, 0x1F) at every lane are REJECTED on decode.
            for ctrl: UInt8 in [0x00, 0x09, 0x0A, 0x1F] {
                var raw: [UInt8] = [UInt8(ascii: "\"")]
                raw.append(contentsOf: Array(repeating: UInt8(ascii: "a"), count: lane))
                raw.append(ctrl)
                raw.append(contentsOf: Array(repeating: UInt8(ascii: "b"), count: 36 - lane))
                raw.append(UInt8(ascii: "\""))
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(String.self, from: Data(raw).bytes)
                }
            }
        }

        // Also test every single control char 0x00...0x1F encodes & decodes cleanly.
        for byte: UInt8 in 0x00...0x1F {
            let s = "pre" + String(UnicodeScalar(byte)) + "post"
            let encoded = try encNoSlash.encode(s) { Data($0.withUnsafeBytes { $0 }) }
            #expect(try decoder.decode(String.self, from: encoded.bytes) == s)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("UTF-8 multibyte strings across SIMD boundaries and invalid UTF-8 rejection")
    func utf8MultibyteAndInvalidRejection() throws {
        let decoder = NewJSONDecoder()
        let encoder = NewJSONEncoder(options: .init(withoutEscapingSlashes: true))

        let samples = [
            "é",          // 2-byte
            "中",          // 3-byte
            "🚀",          // 4-byte
            "café 🚀 日本語",
        ]

        // Place multibyte sequences at every alignment offset 0..33 (crossing 16- and 32-byte SIMD boundaries).
        for offset in 0...33 {
            let pad = String(repeating: "a", count: offset)
            for sample in samples {
                let s = pad + sample + String(repeating: "z", count: 17)
                let encoded = try encoder.encode(s) { Data($0.withUnsafeBytes { $0 }) }
                let decoded = try decoder.decode(String.self, from: encoded.bytes)
                #expect(decoded == s)
            }
        }

        // Ensure non-ASCII right AFTER closing quote does not corrupt ASCII fast path or fail.
        let dictJSON = #"{"k":"abc","emoji":"🎉🎉🎉🎉🎉🎉🎉🎉"}"#
        let decodedDict = try decoder.decode([String: String].self, from: Data(dictJSON.utf8).bytes)
        #expect(decodedDict["k"] == "abc")
        #expect(decodedDict["emoji"] == "🎉🎉🎉🎉🎉🎉🎉🎉")

        // Reject invalid UTF-8 bytes at every SIMD boundary offset (0, 1, 15, 16, 17, 31, 32, 33, 48).
        for offset in [0, 1, 7, 15, 16, 17, 31, 32, 33, 48] {
            for tail in [0, 1, 5, 20] {
                var bad: [UInt8] = [UInt8(ascii: "\"")]
                bad.append(contentsOf: Array(repeating: UInt8(ascii: "a"), count: offset))
                bad.append(0xFF)
                bad.append(contentsOf: Array(repeating: UInt8(ascii: "b"), count: tail))
                bad.append(UInt8(ascii: "\""))
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(String.self, from: Data(bad).bytes)
                }
            }
        }
    }

    // MARK: - SIMD16 Whitespace Skipping Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Whitespace skipping at SIMD boundaries 0..65 and control char rejection")
    func whitespaceBoundaries() throws {
        let decoder = NewJSONDecoder()
        let pattern: [UInt8] = [0x20, 0x09, 0x0A, 0x0D] // space, tab, LF, CR

        for count in [0, 1, 2, 3, 7, 8, 15, 16, 17, 31, 32, 33, 48, 64, 65] {
            var bytes = [UInt8]()
            for i in 0..<count {
                bytes.append(pattern[i % pattern.count])
            }
            bytes.append(contentsOf: "42".utf8)
            for i in 0..<count {
                bytes.append(pattern[(i + 1) % pattern.count])
            }
            let val = try decoder.decode(Int.self, from: Data(bytes).bytes)
            #expect(val == 42)
        }

        // Whitespace-only payloads of every length must throw EOF.
        for count in [0, 1, 2, 15, 16, 17, 32, 33] {
            let ws = Array(repeating: UInt8(ascii: " "), count: count)
            #expect(throws: CodingError.Decoding.self) {
                _ = try decoder.decode(Int.self, from: Data(ws).bytes)
            }
        }

        // Non-RFC-8259 control characters (0x00, 0x0B vertical tab, 0x0C form feed) must NOT be treated as whitespace.
        for invalidWS: UInt8 in [0x00, 0x0B, 0x0C, 0x1F] {
            let bytes: [UInt8] = [UInt8(ascii: " "), invalidWS, UInt8(ascii: "1")]
            #expect(throws: CodingError.Decoding.self) {
                _ = try decoder.decode(Int.self, from: Data(bytes).bytes)
            }
        }
    }

    // MARK: - SWAR Integer Parsing Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SWAR integer parsing edge cases (Int64/UInt64/Int128/UInt128/narrow)")
    func swarIntegerEdgeCases() throws {
        let decoder = NewJSONDecoder()

        let validInt64s: [(String, Int64)] = [
            ("0", 0),
            ("-0", 0),
            ("1", 1),
            ("-1", -1),
            ("1234567", 1_234_567),
            ("12345678", 12_345_678),
            ("123456789", 123_456_789),
            ("99999999", 99_999_999),
            ("9007199254740992", 9_007_199_254_740_992),       // 2^53
            ("9007199254740993", 9_007_199_254_740_993),       // 2^53 + 1 (exact!)
            ("-9007199254740993", -9_007_199_254_740_993),     // -(2^53 + 1)
            ("1234567890123456", 1_234_567_890_123_456),       // exactly 16 digits (2x SWAR8)
            ("12345678901234567", 12_345_678_901_234_567),     // 17 digits
            ("999999999999999999", 999_999_999_999_999_999),   // 18 digits
            ("9223372036854775807", Int64.max),                // 19 digits
            ("-9223372036854775808", Int64.min),               // 19 digits negative
            ("1e3", 1000),
            ("42.0", 42),
            ("10000000000000000000000e-20", 100),              // overflows Int64 before negative exponent!
        ]
        for (json, expected) in validInt64s {
            #expect(try decoder.decode(Int64.self, from: Data(json.utf8).bytes) == expected, "Failed for \(json)")
            #expect(try decoder.decode([Int64].self, from: Data("[\(json),0]".utf8).bytes) == [expected, 0])
        }

        let validUInt64s: [(String, UInt64)] = [
            ("0", 0),
            ("-0", 0),
            ("12345678", 12_345_678),
            ("9007199254740993", 9_007_199_254_740_993),
            ("9223372036854775808", 9_223_372_036_854_775_808), // Int64.max + 1
            ("18446744073709551615", UInt64.max),               // 20 digits
        ]
        for (json, expected) in validUInt64s {
            #expect(try decoder.decode(UInt64.self, from: Data(json.utf8).bytes) == expected, "Failed for \(json)")
        }

        // Invalid & overflowing integers must throw (never hang or trap!).
        let invalidInt64s = [
            "00", "01", "-01", "012345678", "+1", "+0",
            "9223372036854775808",    // Int64.max + 1
            "-9223372036854775809",   // Int64.min - 1
            "99999999999999999999999",
            "-", ".5", "1.",
        ]
        for bad in invalidInt64s {
            #expect(throws: CodingError.Decoding.self, "Expected throw for Int64 input \(bad)") {
                _ = try decoder.decode(Int64.self, from: Data(bad.utf8).bytes)
            }
            // Also inside an array (verifies _scanRestOfNumberFindingExponent stops at ']' without hanging).
            #expect(throws: CodingError.Decoding.self, "Expected throw for [Int64] input [\(bad)]") {
                _ = try decoder.decode([Int64].self, from: Data("[\(bad)]".utf8).bytes)
            }
        }

        // Negative values into unsigned types must throw cleanly (not trap).
        for badUnsigned in ["-1", "-12345678", "-9223372036854775808", "18446744073709551616"] {
            #expect(throws: CodingError.Decoding.self) {
                _ = try decoder.decode(UInt64.self, from: Data(badUnsigned.utf8).bytes)
            }
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(UInt8.self, from: Data("-1".utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(UInt128.self, from: Data("-1".utf8).bytes)
        }
    }

    // MARK: - Modern Float64 / Float32 Parsing Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Clinger & Eisel-Lemire float64 bit-exactness and edge cases")
    func modernFloatParsing() throws {
        let decoder = NewJSONDecoder()

        // Signed zero preservation
        let posZero = try decoder.decode(Double.self, from: Data("0".utf8).bytes)
        let negZero = try decoder.decode(Double.self, from: Data("-0".utf8).bytes)
        let negZeroExp = try decoder.decode(Double.self, from: Data("-0.0e400".utf8).bytes)
        #expect(posZero.bitPattern == (0.0 as Double).bitPattern)
        #expect(negZero.bitPattern == (-0.0 as Double).bitPattern)
        #expect(negZeroExp.bitPattern == (-0.0 as Double).bitPattern)

        // Exact bit-pattern parity with Swift Double(string) across Clinger, Eisel-Lemire, subnormal & >19-digit paths.
        let floatStrings = [
            "0.0", "-0.0", "1", "-1", "0.5", "0.1", "0.2", "0.3",
            "1.5", "-55.66", "12345678.87654321",
            "-65.613616999999977", "43.420273000000009", "-123.45678901234567",
            "9007199254740992", "9007199254740993", "9007199254740994", "9007199254740995",
            "1e22", "1e-22", "1e23", "1e-23", "1e308", "1e-308",
            "1.7976931348623157e+308", "-1.7976931348623157e+308",
            "2.2250738585072014e-308", "-2.2250738585072014e-308",
            "2.2250738585072009e-308", // largest subnormal
            "5e-324",                  // least nonzero subnormal
            "7.45673334164903e-115",
            "3.14159265358979323846264338327950288419",
            "100000000000000000000000e-23",
            "0.0000000000000000000001e22",
            "0.000000000000000000000000000001",
        ]

        for s in floatStrings {
            let expected = Double(s)!
            let actual = try decoder.decode(Double.self, from: Data(s.utf8).bytes)
            #expect(actual.bitPattern == expected.bitPattern, "Bit mismatch for \(s): got \(actual) vs \(expected)")
        }

        // Overflow and underflow-to-zero must throw.
        for badFloat in ["1e309", "-1e309", "1.8e308", "1e-325", "1e-400", "01.5", "-01.5", "0.", ".5", "1.e2", "1e", "1e+", "1e-", "-", "0x42"] {
            #expect(throws: CodingError.Decoding.self, "Expected throw for Double input \(badFloat)") {
                _ = try decoder.decode(Double.self, from: Data(badFloat.utf8).bytes)
            }
        }
    }

    // MARK: - Zero-Copy Raw JSON Slice Capture & Verbatim Encode Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Raw JSON slice capture (all JSON value types, whitespace trim, roundtrip)")
    func rawSliceAllTypesAndRoundTrip() throws {
        let decoder = NewJSONDecoder()
        let encoder = NewJSONEncoder(options: .init(withoutEscapingSlashes: true))

        let cases: [(input: String, expectedSlice: String)] = [
            (#"  {"a":1,"b":[true,false,null,"hi {\"x\":2}"]}  "#, #"{"a":1,"b":[true,false,null,"hi {\"x\":2}"]}"#),
            (" \n\t {} \r\n ", "{}"),
            ("  []  ", "[]"),
            (#"  [1, 2, {"nested": [3, "esc\"\\\/\b\f\n\r\t\u0041\uD83D\uDE80"]}]  "#, #"[1, 2, {"nested": [3, "esc\"\\\/\b\f\n\r\t\u0041\uD83D\uDE80"]}]"#),
            (#"  "hello 🚀 world"  "#, #""hello 🚀 world""#),
            ("  9007199254740993  ", "9007199254740993"),
            ("  -12.34e+5  ", "-12.34e+5"),
            ("  true  ", "true"),
            ("  false  ", "false"),
            ("  null  ", "null"),
        ]

        for (input, expectedSlice) in cases {
            let captured = try decoder.decode(RawJSONValue.self, from: Data(input.utf8).bytes)
            #expect(String(decoding: captured.bytes, as: UTF8.self) == expectedSlice)

            let capturedSpan = try decoder.decode(RawJSONSpanValue.self, from: Data(input.utf8).bytes)
            #expect(String(decoding: capturedSpan.bytes, as: UTF8.self) == expectedSlice)

            // Verbatim re-encode via encodeRawJSON matches exact slice bytes!
            let reencoded = try encoder.encode(captured) { Data($0.withUnsafeBytes { $0 }) }
            #expect(String(decoding: reencoded, as: UTF8.self) == expectedSlice)
        }

        // Embedded inside a struct (verifies cursor advances cleanly to following field!).
        let wrapperJSON = #"{"id":7,"payload":   {"$type":"com.example.ext","n":9007199254740993,"arr":[1,{"k":"v"}]}  ,"after":"ok"}"#
        let wrapped = try decoder.decode(WrapperWithRawField.self, from: Data(wrapperJSON.utf8).bytes)
        #expect(wrapped.id == 7)
        #expect(String(decoding: wrapped.payload.bytes, as: UTF8.self) == #"{"$type":"com.example.ext","n":9007199254740993,"arr":[1,{"k":"v"}]}"#)
        #expect(wrapped.after == "ok")

        let reencodedWrapper = try encoder.encode(wrapped) { Data($0.withUnsafeBytes { $0 }) }
        #expect(try decoder.decode(WrapperWithRawField.self, from: reencodedWrapper.bytes) == wrapped)

        // Empty raw JSON write must throw CodingError.Encoding.
        #expect(throws: CodingError.Encoding.self) {
            _ = try encoder.encode(RawJSONValue([])) { $0.byteCount }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Raw JSON slice capture inside midContainer (peekField + withWrappingDecoder)")
    func rawSliceMidContainerInvariant() throws {
        let decoder = NewJSONDecoder()

        let json = """
        [
          {"a": 1, "nested": {"x": [1, 2, {"y": "hello } ] \\" world"}]}, "$type": "example.unknown.v1"},
          {},
          {"$type": "example.unknown.v2", "emoji": "🚀"}
        ]
        """
        let items = try decoder.decode([OpenUnionWithRawFallback].self, from: Data(json.utf8).bytes)
        #expect(items.count == 3)
        #expect(items[0].typeTag == "example.unknown.v1")
        #expect(String(decoding: items[0].rawBytes, as: UTF8.self) == #"{"a": 1, "nested": {"x": [1, 2, {"y": "hello } ] \" world"}]}, "$type": "example.unknown.v1"}"#)
        #expect(items[1].typeTag == nil)
        #expect(String(decoding: items[1].rawBytes, as: UTF8.self) == "{}")
        #expect(items[2].typeTag == "example.unknown.v2")
        #expect(String(decoding: items[2].rawBytes, as: UTF8.self) == #"{"$type": "example.unknown.v2", "emoji": "🚀"}"#)

        // Each captured midContainer slice must independently re-decode as valid JSON!
        for item in items {
            _ = try decoder.decode(JSONPrimitive.self, from: Data(item.rawBytes).bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Raw JSON slice JSONPrimitiveDecoder parity")
    func rawSlicePrimitiveDecoderParity() throws {
        let decoder = NewJSONDecoder()
        let json = #"{"id":42,"payload":{"$type":"com.example.x","nums":[1,2,3],"flag":true,"nilVal":null},"after":"done"}"#
        let prim = try decoder.decode(JSONPrimitive.self, from: Data(json.utf8).bytes)
        var primDecoder = JSONPrimitiveDecoder(value: prim)
        let decoded = try WrapperWithRawField.decode(from: &primDecoder)
        #expect(decoded.id == 42)
        #expect(decoded.after == "done")
        let roundTrippedPayload = try decoder.decode(JSONPrimitive.self, from: Data(decoded.payload.bytes).bytes)
        let expectedPayload = try decoder.decode(JSONPrimitive.self, from: Data(#"{"$type":"com.example.x","nums":[1,2,3],"flag":true,"nilVal":null}"#.utf8).bytes)
        #expect(roundTrippedPayload == expectedPayload)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Raw JSON slice rejects malformed JSON and all JSON/fail fixtures")
    func rawSliceRejectsMalformed() throws {
        let decoder = NewJSONDecoder()

        let malformed = [
            "",
            "   ",
            "{",
            "[",
            #"{"a":1"#,
            #"[1,2}"#,
            #"{"a":[1,2}}"#,
            #"{"a" 1}"#,
            #"{"a":1,}"#,
            #"[1,]"#,
            #"{"a":tru}"#,
            #"{"a":fals}"#,
            #"{"a":nul}"#,
            #"{"a":01}"#,
            #"{"a":3.}"#,
            #"{"a":1e+}"#,
            #"{"a":"unclosed"#,
            #"{"a":"bad\xescape"}"#,
            #"{"a":"bad\u123G"}"#,
            #"{"a":"lone\uD800surrogate"}"#,
            #"{"a":"lone\uDC00low"}"#,
            #"{"a":"raw\nnewline"}"#.replacingOccurrences(of: "\\n", with: "\n"),
            #"{"a":1} trailing"#,
        ]
        for bad in malformed {
            #expect(throws: CodingError.Decoding.self, "Expected rawSlice throw for: \(bad)") {
                _ = try decoder.decode(RawJSONValue.self, from: Data(bad.utf8).bytes)
            }
        }

        // Invalid UTF-8 inside raw slice must be rejected.
        let invalidUTF8: [UInt8] = [UInt8(ascii: "{"), UInt8(ascii: "\""), UInt8(ascii: "a"), UInt8(ascii: "\""), UInt8(ascii: ":"), UInt8(ascii: "\""), 0xFF, UInt8(ascii: "\""), UInt8(ascii: "}")]
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(RawJSONValue.self, from: Data(invalidUTF8).bytes)
        }

        // Nesting depth > 512 must be rejected.
        let tooDeep = String(repeating: "[", count: 520) + String(repeating: "]", count: 520)
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(RawJSONValue.self, from: Data(tooDeep.utf8).bytes)
        }

        // Every bundled RFC 8259 fail fixture (fail2..fail41) must be rejected by decodeRawJSONBytes.
        for i in 2...41 where i != 20 {
            if let data = testData(forResource: "fail\(i)", withExtension: "json", subdirectory: "JSON/fail") {
                #expect(throws: CodingError.Decoding.self, "Expected rawSlice throw for fail\(i).json") {
                    _ = try decoder.decode(RawJSONValue.self, from: data.bytes)
                }
            }
        }

        // Valid RFC 8259 pass fixtures pass rawSlice capture cleanly.
        for name in ["pass1-utf8", "pass2", "pass3", "pass4", "pass5", "pass6", "pass7", "pass8", "pass9", "pass10", "pass11", "pass12", "pass14"] {
            if let data = testData(forResource: name, withExtension: "json", subdirectory: "JSON/pass") {
                let raw = try decoder.decode(RawJSONValue.self, from: data.bytes)
                #expect(!raw.bytes.isEmpty)
            }
        }
        // pass13 and pass15 repeat a key inside one object. RFC 8259 allows that, so they are
        // captured when duplicate rejection is turned off and refused by the default decoder.
        let firstWinsDecoder = NewJSONDecoder(options: .init(rejectsDuplicateKeys: false))
        for name in ["pass13", "pass15"] {
            if let data = testData(forResource: name, withExtension: "json", subdirectory: "JSON/pass") {
                let raw = try firstWinsDecoder.decode(RawJSONValue.self, from: data.bytes)
                #expect(!raw.bytes.isEmpty)
                #expect(throws: CodingError.Decoding.self, "Expected duplicate-key refusal for \(name)") {
                    _ = try decoder.decode(RawJSONValue.self, from: data.bytes)
                }
            }
        }
    }

    // MARK: - SIMD16 fastSkipValue & peekField Stress Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 fastSkipValue handles long nested payloads, escapes, and depth guard")
    func simdFastSkipValueStress() throws {
        let decoder = NewJSONDecoder()

        // Long plain runs of whitespace, numbers, booleans, and >64-byte strings with escapes before $type.
        let longString = String(repeating: "abcdef0123456789", count: 6) + #"\"nested{[\"$type\":\"fake\"]}\""# + String(repeating: "xyz", count: 20)
        let longNums = (0..<40).map(String.init).joined(separator: ",        ")
        let json = """
        {
          "hugeArray": [
            \(longNums),
            true,     false,     null,
            {"deep": {"inner": "\(longString)", "more": [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]}}
          ],
          "\u{005c}u0024type": "example.escaped.final"
        }
        """
        let decoded = try decoder.decode(OpenUnionWithRawFallback.self, from: Data(json.utf8).bytes)
        #expect(decoded.typeTag == "example.escaped.final")

        // Depth > 512 during peekField lookahead must throw cleanly.
        let tooDeep = #"{"nested":"# + String(repeating: "[", count: 520) + String(repeating: "]", count: 520) + #","$type":"x"}"#
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(OpenUnionWithRawFallback.self, from: Data(tooDeep.utf8).bytes)
        }
    }
}
