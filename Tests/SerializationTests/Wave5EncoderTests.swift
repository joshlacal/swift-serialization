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

#if !hasFeature(Embedded)

import Foundation
import Testing
@testable import SIMDSerialization

#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

// MARK: - Helpers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeJSONString<T: JSONEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init()
) throws -> String {
    try NewJSONEncoder(options: options).encode(value) { span in
        span.withUnsafeBytes { raw in
            String(decoding: raw, as: UTF8.self)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeJSONBytesReturn<T: JSONEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init()
) throws -> String {
    let bytes: GrowableEncodingBytes = try NewJSONEncoder(options: options).encode(value)
    return bytes.span.bytes.withUnsafeBytes { raw in
        String(decoding: raw, as: UTF8.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeCommonString<T: CommonEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init()
) throws -> String {
    try NewJSONEncoder(options: options).encode(value) { span in
        span.withUnsafeBytes { raw in
            String(decoding: raw, as: UTF8.self)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeJSON<T: JSONDecodable>(_ type: T.Type, from json: String) throws -> T {
    try NewJSONDecoder().decode(type, from: Data(json.utf8).bytes)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeViaPrimitive<T: JSONDecodable>(_ type: T.Type, from json: String) throws -> T {
    let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(json.utf8).bytes)
    var dec = JSONPrimitiveDecoder(value: prim)
    return try T.decode(from: &dec)
}

// MARK: - Fixtures

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5CollectBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]

    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        span.withUnsafeBytes { Array($0) }
    }

    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] {
        array
    }

    func visitBytes(_ iterator: inout some DecodingBytesIterator & ~Copyable & ~Escapable) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        while let b = try iterator.next() {
            out.append(b)
        }
        return out
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawBytesBox: JSONEncodable, JSONDecodable, Equatable {
    let bytes: [UInt8]
    let useSequenceAPI: Bool

    init(_ bytes: [UInt8], useSequenceAPI: Bool = false) {
        self.bytes = bytes
        self.useSequenceAPI = useSequenceAPI
    }

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        if useSequenceAPI {
            try encoder.encodeBytes(AnySequence(bytes), count: bytes.count)
        } else {
            try encoder.encodeBytes(bytes.span.bytes)
        }
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawBytesBox {
        RawBytesBox(try decoder.decodeBytes(visitor: Wave5CollectBytesVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawBytesPointerBox: JSONEncodable {
    let ptr: UnsafeRawPointer?
    let count: Int

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        let buf = UnsafeRawBufferPointer(start: ptr, count: count)
        try encoder.encodeBytes(RawSpan(_unsafeBytes: buf))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct DecoupledBytesStruct: Equatable {
    let byteArray: [UInt8]
    let rawPayload: RawBytesBox
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct InlineUInt8Struct {
    let inlineBytes: InlineArray<4, UInt8>
    let byteArray: [UInt8]
    let rawPayload: RawBytesBox
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private enum Wave5MixedEnum: Equatable {
    case simple
    case safeWithPayload(alpha: Int, beta: String)
    @CodingKey("é")
    case singleUnicodeScalar
    @CodingKey("日本語")
    case multiByteUTF8(v: Bool)
    @CodingKey("a/b")
    case slashCase
    @CodingKey("x\"y\\z")
    case quoteBackslashCase(msg: String)
    @CodingKey("line\nbreak\t\u{0001}")
    case controlCase
    @CodingKey("")
    case emptyKeyCase(n: Int)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
@JSONCodable
private enum Wave5DualMixedEnum: Equatable {
    case safeCase
    @CodingKey("dual/slash")
    case slashCase(x: Int)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wave5EmptyStruct: Equatable {}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wave5NestedChild: Equatable {
    let z: Int
    let a: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wave5UnsortedStruct: Equatable {
    let zeta: Int
    let alpha: String
    let nested: Wave5NestedChild
    let list: [Wave5NestedChild]
    let emptyObj: Wave5EmptyStruct
    let emptyArr: [Int]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct Wave5UnsortedCommonStruct: Equatable {
    let z: Int
    let m: Bool
    let a: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5LegacyEncodable: Encodable {
    let z: Int
    let a: String
    let nested: [String: Int]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONEncodable
private struct Wave5LegacyHolder {
    let zeta: Int
    let legacy: Wave5LegacyEncodable
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5DuplicateKeyEmitter: JSONEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { d throws(CodingError.Encoding) in
            try d.encode(key: "b", value: 1)
            try d.encode(key: "a", value: 10)
            try d.encode(key: "b", value: 2)
            try d.encode(key: "a", value: 20)
            try d.encode(key: "b", value: 3)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5CustomKeyListEmitter: JSONEncodable {
    let pairs: [(String, Int)]
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { d throws(CodingError.Encoding) in
            for (k, v) in pairs {
                try d.encode(key: k, value: v)
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave5NothingEmitter: JSONEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {}
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wave5BadFloatStruct {
    let z: Int
    let bad: Double
    let a: String
}

// MARK: - Test Suite

@Suite("Wave 5E Encoder Tests")
struct Wave5EncoderTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 Base64 encode: lengths 0...300, 4096 (including all-0xFF slash stress), roundtrip, and non-contiguous Sequence")
    func simd16Base64EncodeExhaustive() throws {
        var rngState: UInt64 = 0x5EED_BA5E_6400_5E5E
        func nextByte() -> UInt8 {
            rngState = rngState &* 6364136223846793005 &+ 1442695040888963407
            return UInt8(truncatingIfNeeded: rngState >> 56)
        }

        for withoutSlashes in [true, false] {
            let opts = NewJSONEncoder.Options(
                withoutEscapingSlashes: withoutSlashes,
                bytesEncodingStrategy: .base64
            )
            // Every length 0...300 + 4096
            for len in Array(0...300) + [4096] {
                var input = [UInt8](repeating: 0, count: len)
                for i in 0..<len {
                    input[i] = nextByte()
                }
                let expectedB64 = Data(input).base64EncodedString()
                let expectedJSON = withoutSlashes
                    ? "\"\(expectedB64)\""
                    : "\"\(expectedB64.replacingOccurrences(of: "/", with: "\\/"))\""

                let encoded = try encodeJSONString(RawBytesBox(input), options: opts)
                #expect(encoded == expectedJSON, "Mismatch at len=\(len), withoutSlashes=\(withoutSlashes)")

                let roundtripped = try decodeJSON(RawBytesBox.self, from: encoded)
                #expect(roundtripped.bytes == input, "Roundtrip mismatch at len=\(len)")
            }

            // Worst-case slash expansion: 4096 bytes of 0xFF ("////..." -> "\/\/\/\/...")
            // Forces buffer regrowth inside _writeBase64EscapingSlashes under ASan.
            let allFF = [UInt8](repeating: 0xFF, count: 4096)
            let expectedFF = Data(allFF).base64EncodedString()
            let expectedFFJSON = withoutSlashes
                ? "\"\(expectedFF)\""
                : "\"\(expectedFF.replacingOccurrences(of: "/", with: "\\/"))\""
            let encodedFF = try encodeJSONString(RawBytesBox(allFF), options: opts)
            #expect(encodedFF == expectedFFJSON)
            #expect(try decodeJSON(RawBytesBox.self, from: encodedFF).bytes == allFF)

            // All-zero + all-byte-values 0...255 + non-contiguous Sequence<UInt8>
            let all256 = Array(UInt8(0)...UInt8(255))
            let expected256 = Data(all256).base64EncodedString()
            let expected256JSON = withoutSlashes
                ? "\"\(expected256)\""
                : "\"\(expected256.replacingOccurrences(of: "/", with: "\\/"))\""
            let seqEncoded = try encodeJSONString(RawBytesBox(all256, useSequenceAPI: true), options: opts)
            #expect(seqEncoded == expected256JSON)
            #expect(try decodeJSON(RawBytesBox.self, from: seqEncoded).bytes == all256)
        }
    }

    #if canImport(Darwin) || canImport(Glibc)
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 Base64 encode: guard-page boundary safety (zero over-read)")
    func simd16Base64GuardPageSafety() throws {
        let pageSize = Int(getpagesize())
        guard let mem = mmap(nil, pageSize * 2, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0),
              mem != MAP_FAILED else {
            return
        }
        defer { munmap(mem, pageSize * 2) }
        #expect(mprotect(mem.advanced(by: pageSize), pageSize, PROT_NONE) == 0)

        for withoutSlashes in [true, false] {
            let opts = NewJSONEncoder.Options(
                withoutEscapingSlashes: withoutSlashes,
                bytesEncodingStrategy: .base64
            )
            for len in 0...64 {
                let start = mem.advanced(by: pageSize - len)
                var expected = [UInt8](repeating: 0, count: len)
                for i in 0..<len {
                    let b = UInt8(truncatingIfNeeded: (i * 37) ^ 0xFF)
                    start.storeBytes(of: b, toByteOffset: i, as: UInt8.self)
                    expected[i] = b
                }
                let json = try encodeJSONString(RawBytesPointerBox(ptr: start, count: len), options: opts)
                let decoded = try decodeJSON(RawBytesBox.self, from: json)
                #expect(decoded.bytes == expected)
            }
        }
    }
    #endif

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("BytesEncodingStrategy: default .array backwards-compatibility & [UInt8]/InlineArray decoupling under .base64")
    func bytesEncodingStrategyDecoupling() throws {
        // Default strategy is .array
        let defaultOpts = NewJSONEncoder.Options()
        #expect(defaultOpts.bytesEncodingStrategy == .array)
        #expect(try encodeJSONString(RawBytesBox([1, 2, 3]), options: defaultOpts) == "[1,2,3]")

        // Under .base64: [UInt8] and InlineArray<N, UInt8> MUST stay integer arrays, while encodeBytes emits base64
        let b64Opts = NewJSONEncoder.Options(withoutEscapingSlashes: true, bytesEncodingStrategy: .base64)
        let b64PrettyOpts = NewJSONEncoder.Options(withoutEscapingSlashes: true, pretty: true, bytesEncodingStrategy: .base64)

        #expect(try encodeJSONString([UInt8]([1, 2, 3]), options: b64Opts) == "[1,2,3]")
        let inlineTop: InlineArray<4, UInt8> = [10, 20, 30, 40]
        let inlineTopJSON = try NewJSONEncoder(options: b64Opts).encode(inlineTop) { span in
            span.withUnsafeBytes { String(decoding: $0, as: UTF8.self) }
        }
        #expect(inlineTopJSON == "[10,20,30,40]")

        let s = DecoupledBytesStruct(byteArray: [1, 2, 3], rawPayload: RawBytesBox([1, 2, 3]))
        #expect(try encodeJSONString(s, options: b64Opts) == #"{"byteArray":[1,2,3],"rawPayload":"AQID"}"#)
        #expect(try decodeJSON(DecoupledBytesStruct.self, from: encodeJSONString(s, options: b64Opts)) == s)

        let prettyS = try encodeJSONString(s, options: b64PrettyOpts)
        #expect(prettyS.contains("\"rawPayload\" : \"AQID\""))
        #expect(try decodeJSON(DecoupledBytesStruct.self, from: prettyS) == s)

        let inlineStruct = InlineUInt8Struct(
            inlineBytes: [5, 6, 7, 8],
            byteArray: [9, 10],
            rawPayload: RawBytesBox([0xDE, 0xAD, 0xBE, 0xEF])
        )
        #expect(
            try encodeJSONString(inlineStruct, options: b64Opts)
                == #"{"inlineBytes":[5,6,7,8],"byteArray":[9,10],"rawPayload":"3q2+7w=="}"#
        )
        let inlinePretty = try encodeJSONString(inlineStruct, options: b64PrettyOpts)
        #expect(inlinePretty.contains("\"rawPayload\" : \"3q2+7w==\""))
        #expect(inlinePretty.contains("5,"))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Safe & unsafe macro enum case names (with/without associated values, slashes, quotes, control chars, single Unicode scalar)")
    func macroEnumSafeAndUnsafeCaseNames() throws {
        let cases: [Wave5MixedEnum] = [
            .simple,
            .safeWithPayload(alpha: 7, beta: "hi"),
            .singleUnicodeScalar,
            .multiByteUTF8(v: true),
            .slashCase,
            .quoteBackslashCase(msg: "a/b\"c"),
            .controlCase,
            .emptyKeyCase(n: 99),
        ]
        for withoutSlashes in [false, true] {
            for pretty in [false, true] {
                let opts = NewJSONEncoder.Options(withoutEscapingSlashes: withoutSlashes, pretty: pretty)
                for value in cases {
                    let json = try encodeJSONString(value, options: opts)
                    if value == .slashCase {
                        if withoutSlashes {
                            #expect(json.contains("\"a/b\""))
                            #expect(!json.contains("a\\/b"))
                        } else {
                            #expect(json.contains("a\\/b"))
                        }
                    }
                    #expect(try decodeJSON(Wave5MixedEnum.self, from: json) == value)
                    #expect(try decodeViaPrimitive(Wave5MixedEnum.self, from: json) == value)
                }
            }
        }

        // Dual-macro (@CommonCodable + @JSONCodable) enum parity
        for value in [Wave5DualMixedEnum.safeCase, .slashCase(x: 42)] {
            for withoutSlashes in [false, true] {
                let opts = NewJSONEncoder.Options(withoutEscapingSlashes: withoutSlashes)
                let jJSON = try encodeJSONString(value, options: opts)
                let cJSON = try encodeCommonString(value, options: opts)
                #expect(jJSON == cJSON)
                #expect(try decodeJSON(Wave5DualMixedEnum.self, from: jJSON) == value)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("NewJSONEncoder.Options.assumesTopLevelDictionary: empty, multi-field, nested, enum, pretty, and non-object top-level")
    func assumesTopLevelDictionary() throws {
        let compactOpts = NewJSONEncoder.Options(assumesTopLevelDictionary: true)
        let prettyOpts = NewJSONEncoder.Options(assumesTopLevelDictionary: true, pretty: true)

        // Empty objects -> empty output (0 bytes)
        #expect(try encodeJSONString(Wave5EmptyStruct(), options: compactOpts) == "")
        #expect(try encodeJSONString(Wave5EmptyStruct(), options: prettyOpts) == "")
        #expect(try encodeJSONString([String: String](), options: compactOpts) == "")
        #expect(try encodeJSONString([String: Int](), options: compactOpts) == "")
        #expect(try encodeJSONString([String: String](), options: prettyOpts) == "")

        // Multi-field struct with nested object & array (nested objects keep braces!)
        let obj = Wave5UnsortedStruct(
            zeta: 1,
            alpha: "hi",
            nested: Wave5NestedChild(z: 9, a: "in"),
            list: [Wave5NestedChild(z: 2, a: "el")],
            emptyObj: Wave5EmptyStruct(),
            emptyArr: []
        )
        let compact = try encodeJSONString(obj, options: compactOpts)
        #expect(compact == #" "zeta":1,"alpha":"hi","nested":{"z":9,"a":"in"},"list":[{"z":2,"a":"el"}],"emptyObj":{},"emptyArr":[]"#.dropFirst())
        #expect(try decodeJSON(Wave5UnsortedStruct.self, from: "{\(compact)}") == obj)

        let pretty = try encodeJSONString(obj, options: prettyOpts)
        let expectedPretty = """
        "zeta" : 1,
        "alpha" : "hi",
        "nested" : {
          "z" : 9,
          "a" : "in"
        },
        "list" : [
          {
            "z" : 2,
            "a" : "el"
          }
        ],
        "emptyObj" : {},
        "emptyArr" : []
        """
        #expect(pretty == expectedPretty)
        #expect(try decodeJSON(Wave5UnsortedStruct.self, from: "{\n\(pretty)\n}") == obj)

        // [String: String] compact fast path + pretty path
        #expect(try encodeJSONString(["k": "v"], options: compactOpts) == #""k":"v""#)
        #expect(try encodeJSONString(["k": "v"], options: prettyOpts) == #""k" : "v""#)

        // CommonEncodable struct
        let commonObj = Wave5UnsortedCommonStruct(z: 3, m: true, a: "c")
        #expect(try encodeCommonString(commonObj, options: compactOpts) == #""z":3,"m":true,"a":"c""#)

        // Top-level enum omits ONLY outer braces
        #expect(try encodeJSONString(Wave5MixedEnum.simple, options: compactOpts) == #""simple":{}"#)
        #expect(try encodeJSONString(Wave5MixedEnum.simple, options: prettyOpts) == #""simple" : {}"#)
        #expect(try encodeJSONString(Wave5MixedEnum.safeWithPayload(alpha: 1, beta: "x"), options: compactOpts) == #""safeWithPayload":{"alpha":1,"beta":"x"}"#)
        #expect(
            try encodeJSONString(Wave5MixedEnum.safeWithPayload(alpha: 1, beta: "x"), options: prettyOpts) == """
            "safeWithPayload" : {
              "alpha" : 1,
              "beta" : "x"
            }
            """
        )

        // Non-object top-level values are completely unaffected
        #expect(try encodeJSONString([1, 2, 3], options: compactOpts) == "[1,2,3]")
        #expect(try encodeJSONString("hello", options: compactOpts) == "\"hello\"")
        #expect(try encodeJSONString(42, options: compactOpts) == "42")
        #expect(try encodeJSONString(true, options: compactOpts) == "true")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("NewJSONEncoder.Options.sortedKeys: recursive structs/dicts/legacy, pretty, assumesTopLevelDictionary, escaped/UTF-8 keys, duplicate stability")
    func sortedKeysComprehensive() throws {
        let sortOpts = NewJSONEncoder.Options(sortedKeys: true)
        let sortPrettyOpts = NewJSONEncoder.Options(pretty: true, sortedKeys: true)
        let sortBracelessOpts = NewJSONEncoder.Options(assumesTopLevelDictionary: true, sortedKeys: true)
        let sortBracelessPrettyOpts = NewJSONEncoder.Options(assumesTopLevelDictionary: true, pretty: true, sortedKeys: true)

        // 1. Recursive struct + nested struct + array of structs + empty containers (both span & GrowableEncodingBytes APIs)
        let obj = Wave5UnsortedStruct(
            zeta: 1,
            alpha: "hi",
            nested: Wave5NestedChild(z: 9, a: "in"),
            list: [Wave5NestedChild(z: 2, a: "el")],
            emptyObj: Wave5EmptyStruct(),
            emptyArr: []
        )
        let expectedCompact = #"{"alpha":"hi","emptyArr":[],"emptyObj":{},"list":[{"a":"el","z":2}],"nested":{"a":"in","z":9},"zeta":1}"#
        #expect(try encodeJSONString(obj, options: sortOpts) == expectedCompact)
        #expect(try encodeJSONBytesReturn(obj, options: sortOpts) == expectedCompact)
        #expect(try decodeJSON(Wave5UnsortedStruct.self, from: expectedCompact) == obj)

        let expectedPretty = """
        {
          "alpha" : "hi",
          "emptyArr" : [],
          "emptyObj" : {},
          "list" : [
            {
              "a" : "el",
              "z" : 2
            }
          ],
          "nested" : {
            "a" : "in",
            "z" : 9
          },
          "zeta" : 1
        }
        """
        #expect(try encodeJSONString(obj, options: sortPrettyOpts) == expectedPretty)

        // Combined sortedKeys + assumesTopLevelDictionary
        #expect(try encodeJSONString(obj, options: sortBracelessOpts) == String(expectedCompact.dropFirst().dropLast()))
        #expect(try encodeJSONString(Wave5EmptyStruct(), options: sortBracelessOpts) == "")
        #expect(try encodeJSONString(Wave5EmptyStruct(), options: sortBracelessPrettyOpts) == "")
        let expectedBracelessPretty = """
        "alpha" : "hi",
        "emptyArr" : [],
        "emptyObj" : {},
        "list" : [
          {
            "a" : "el",
            "z" : 2
          }
        ],
        "nested" : {
          "a" : "in",
          "z" : 9
        },
        "zeta" : 1
        """
        #expect(try encodeJSONString(obj, options: sortBracelessPrettyOpts) == expectedBracelessPretty)

        // 2. CommonEncodable struct & [String: String] dictionary
        let commonObj = Wave5UnsortedCommonStruct(z: 3, m: true, a: "c")
        #expect(try encodeCommonString(commonObj, options: sortOpts) == #"{"a":"c","m":true,"z":3}"#)
        let dict = ["z": "1", "b": "2", "a": "3", "m": "4"]
        #expect(try encodeJSONString(dict, options: sortOpts) == #"{"a":"3","b":"2","m":"4","z":"1"}"#)

        // 3. Legacy Encodable bridged via AdaptorEncoder
        let legacyHolder = Wave5LegacyHolder(
            zeta: 7,
            legacy: Wave5LegacyEncodable(z: 1, a: "ok", nested: ["y": 2, "x": 1])
        )
        let legacyJSON = try encodeJSONString(legacyHolder, options: sortOpts)
        #expect(legacyJSON == #"{"legacy":{"a":"ok","nested":{"x":1,"y":2},"z":1},"zeta":7}"#)

        // 4. Escaped & UTF-8 keys: sort by UNESCAPED UTF-8 byte order (while preserving raw wire escaping!)
        // True unescaped UTF-8 order: "\0" (0x00) < "\t" (0x09) < "\n" (0x0A) < "Z" (0x5A) < "a" (0x61)
        //   < "a\"b" (0x61 0x22) < "a#b" (0x61 0x23) < "a/b" (0x61 0x2F) < "a0b" (0x61 0x30)
        //   < "café" (0xC3) < "日本語" (0xE6) < "🚀" (0xF0)
        let orderedKeys = ["\u{0000}", "\t", "\n", "Z", "a", "a\"b", "a#b", "a/b", "a0b", "café", "日本語", "🚀"]
        let scrambled = orderedKeys.reversed().enumerated().map { ($0.element, $0.offset) }
        for withoutSlashes in [false, true] {
            let opts = NewJSONEncoder.Options(withoutEscapingSlashes: withoutSlashes, sortedKeys: true)
            let json = try encodeJSONString(Wave5CustomKeyListEmitter(pairs: scrambled), options: opts)
            // Verify wire order of keys by finding the value sequence: reversed indices count down 11, 10, ..., 0
            let expectedSlashKey = withoutSlashes ? #""a/b""# : #""a\/b""#
            #expect(json.contains(expectedSlashKey))
            let expected = #"{"\u0000":11,"\t":10,"\n":9,"Z":8,"a":7,"a\"b":6,"a#b":5,"# + expectedSlashKey + #":4,"a0b":3,"café":2,"日本語":1,"🚀":0}"#
            #expect(json == expected)
        }

        // 5. Duplicate-key stability
        #expect(try encodeJSONString(Wave5DuplicateKeyEmitter(), options: sortOpts) == #"{"a":10,"a":20,"b":1,"b":2,"b":3}"#)

        // 6. Top-level primitives, empty containers, encodes-nothing
        #expect(try encodeJSONString(42, options: sortOpts) == "42")
        #expect(try encodeJSONString("hello", options: sortOpts) == "\"hello\"")
        #expect(try encodeJSONString([Int](), options: sortOpts) == "[]")
        #expect(try encodeJSONString(Wave5EmptyStruct(), options: sortOpts) == "{}")
        #expect(try encodeJSONString(Wave5NothingEmitter(), options: sortOpts) == "")

        // 7. Error during pass 1 still preserves exact codingPath
        let err = #expect(throws: CodingError.Encoding.self) {
            _ = try encodeJSONString(Wave5BadFloatStruct(z: 1, bad: .nan, a: "ok"), options: sortOpts)
        }
        #expect(err?.codingPath?.description.contains("bad") == true)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Commit 5A/5C SWAR 4..7B & 8..16B key/string escape scanner: all lengths 0...40, non-ASCII, and every escape position")
    func swarKeyAndStringEscapeBoundaries() throws {
        let escapeChars: [Character] = ["\"", "\\", "/", "\0", "\u{0001}", "\n", "\u{001F}"]
        for withoutSlashes in [false, true] {
            let opts = NewJSONEncoder.Options(withoutEscapingSlashes: withoutSlashes)
            // Clean ASCII + non-ASCII (0x80..0xFF) across every length 0...40
            for len in 0...40 {
                let ascii = String(repeating: "k", count: len)
                let asciiDict = [ascii: ascii]
                let encodedAscii = try encodeJSONString(asciiDict, options: opts)
                #expect(try decodeJSON([String: String].self, from: encodedAscii) == asciiDict)

                // Non-ASCII UTF-8 bytes >= 0x80 must never trigger false escapes in SWAR
                if len > 0 {
                    let utf8Str = String(repeating: "é", count: (len + 1) / 2)
                    let utf8Dict = [utf8Str: utf8Str]
                    let encodedUTF8 = try encodeJSONString(utf8Dict, options: opts)
                    #expect(!encodedUTF8.contains("\\"))
                    #expect(try decodeJSON([String: String].self, from: encodedUTF8) == utf8Dict)
                }
            }

            // Single escape char at EVERY offset 0..<len for lengths 1...20 (covers 1..3, 4..7, 8..16, 17..20)
            for len in 1...20 {
                for pos in 0..<len {
                    for esc in escapeChars {
                        var chars = [Character](repeating: "x", count: len)
                        chars[pos] = esc
                        let s = String(chars)
                        let d = [s: s]
                        let json = try encodeJSONString(d, options: opts)
                        if esc == "/" {
                            if withoutSlashes {
                                #expect(!json.contains("\\/"))
                            } else {
                                #expect(json.contains("\\/"))
                            }
                        }
                        #expect(try decodeJSON([String: String].self, from: json) == d)
                    }
                }
            }
        }
    }
}

#endif
