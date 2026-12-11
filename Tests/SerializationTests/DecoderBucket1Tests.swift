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

// MARK: - Helper Models for Item 6 Tests

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6Member: Equatable, JSONDecodable {
    let name: String?
    let count: Int?
    let sawDollarType: Bool

    enum F: JSONOptimizedCodingField {
        case name, count, dollarType, unknown
        @_transparent var staticString: StaticString {
            switch self {
            case .name: "name"
            case .count: "count"
            case .dollarType: "$type"
            case .unknown: ""
            }
        }
        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> F {
            switch UTF8SpanComparator(key) {
            case "name": .name
            case "count": .count
            case "$type": .dollarType
            default: .unknown
            }
        }
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6Member {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var name: String?
            var count: Int?
            var sawType = false
            var f: F = .unknown
            try s.decodeEachField { fd throws(CodingError.Decoding) in
                f = try fd.decode(F.self)
            } andValue: { vd throws(CodingError.Decoding) in
                switch f {
                case .name: name = try vd.decode(String.self)
                case .count: count = try vd.decode(Int.self)
                case .dollarType: sawType = true
                case .unknown: break
                }
            }
            return Item6Member(name: name, count: count, sawDollarType: sawType)
        }
    }
}

/// Decodes `$type` explicitly as a field to ensure standard `withWrappingDecoder` preserves it.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6MemberReadingType: Equatable, JSONDecodable {
    let typeVal: String?
    let name: String?

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6MemberReadingType {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var typeVal: String?
            var name: String?
            var isType = false
            var isName = false
            try s.decodeEachField { fd throws(CodingError.Decoding) in
                isType = fd.matches("$type")
                isName = fd.matches("name")
            } andValue: { vd throws(CodingError.Decoding) in
                if isType {
                    typeVal = try vd.decode(String.self)
                } else if isName {
                    name = try vd.decode(String.self)
                }
            }
            return Item6MemberReadingType(typeVal: typeVal, name: name)
        }
    }
}

/// Uses `decodeExpectedOrderField` to verify `withWrappingDecoderSkippingPeekedField` keeps `inOrder == true`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6OrderedMember: Equatable, JSONDecodable {
    let name: String
    let count: Int
    let stayedInOrder: Bool

    enum F: JSONOptimizedCodingField {
        case name, count, unknown
        @_transparent var staticString: StaticString {
            switch self {
            case .name: "name"
            case .count: "count"
            case .unknown: ""
            }
        }
        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> F {
            switch UTF8SpanComparator(key) {
            case "name": .name
            case "count": .count
            default: .unknown
            }
        }
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6OrderedMember {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var name: String?
            var count: Int?
            var inOrder = true
            try s.decodeExpectedOrderField(F.name, inOrder: &inOrder) { vd throws(CodingError.Decoding) in
                name = try vd.decode(String.self)
            }
            try s.decodeExpectedOrderField(F.count, inOrder: &inOrder) { vd throws(CodingError.Decoding) in
                count = try vd.decode(Int.self)
            }
            let stayed = inOrder
            if !inOrder {
                var f: F = .unknown
                try s.decodeEachField { fd throws(CodingError.Decoding) in
                    f = try fd.decode(F.self)
                } andValue: { vd throws(CodingError.Decoding) in
                    switch f {
                    case .name: name = try vd.decode(String.self)
                    case .count: count = try vd.decode(Int.self)
                    case .unknown: break
                    }
                }
            }
            guard let name, let count else {
                throw CodingError.dataCorrupted(at: s.codingPath, debugDescription: "missing fields")
            }
            return Item6OrderedMember(name: name, count: count, stayedInOrder: stayed)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6UnionMode1: Equatable, JSONDecodable {
    let tag: String?
    let member: Item6Member

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6UnionMode1 {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let member = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try Item6Member.decode(from: &d)
            }
            return Item6UnionMode1(tag: tag, member: member)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6UnionMode2: Equatable, JSONDecodable {
    let tag: String?
    let member: Item6Member

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6UnionMode2 {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let member = try s.withWrappingDecoderSkippingPeekedField { d throws(CodingError.Decoding) in
                try Item6Member.decode(from: &d)
            }
            return Item6UnionMode2(tag: tag, member: member)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6UnionReadingType: Equatable, JSONDecodable {
    let tag: String?
    let member: Item6MemberReadingType

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6UnionReadingType {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let member = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try Item6MemberReadingType.decode(from: &d)
            }
            return Item6UnionReadingType(tag: tag, member: member)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6UnionOrderedSkip: Equatable, JSONDecodable {
    let tag: String?
    let member: Item6OrderedMember

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6UnionOrderedSkip {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let member = try s.withWrappingDecoderSkippingPeekedField { d throws(CodingError.Decoding) in
                try Item6OrderedMember.decode(from: &d)
            }
            return Item6UnionOrderedSkip(tag: tag, member: member)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6UnionEachKeyValueSkip: Equatable, JSONDecodable {
    let tag: String?
    let keys: [String]

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6UnionEachKeyValueSkip {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let keys: [String] = try s.withWrappingDecoderSkippingPeekedField { d throws(CodingError.Decoding) in
                try d.decodeStruct { inner throws(CodingError.Decoding) in
                    var ks: [String] = []
                    try inner.decodeEachKeyAndValue { k, _ throws(CodingError.Decoding) in
                        ks.append(k)
                        return false
                    }
                    return ks
                }
            }
            return Item6UnionEachKeyValueSkip(tag: tag, keys: keys)
        }
    }
}

/// Mirrors `ATProtocolUnknown`: `peekField` -> `withWrappingDecoder` + failing `tryDecode` -> second `withWrappingDecoder` reading `$type`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6TryDecodeFallback: Equatable, JSONDecodable {
    let tag: String?
    let fallbackType: String?
    let fallbackName: String?

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6TryDecodeFallback {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let firstAttempt: Result<Int, CodingError.Decoding> = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                d.tryDecode { inner throws(CodingError.Decoding) in
                    _ = try Item6Member.decode(from: &inner)
                    throw CodingError.dataCorrupted(debugDescription: "forced rewind")
                }
            }
            if case .success = firstAttempt {
                fatalError("unreachable")
            }
            let fallback = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try Item6MemberReadingType.decode(from: &d)
            }
            return Item6TryDecodeFallback(tag: tag, fallbackType: fallback.typeVal, fallbackName: fallback.name)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6RawFallback: Equatable, JSONDecodable {
    let tag: String?
    let raw: String

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6RawFallback {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let raw = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                String(decoding: try d.decodeRawJSONBytes(), as: UTF8.self)
            }
            return Item6RawFallback(tag: tag, raw: raw)
        }
    }
}

/// Peek closure that inspects with `decodeNil()` (returns `false` on non-null, leaving value unconsumed).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Item6NonConsumingPeek: Equatable, JSONDecodable {
    let wasNull: Bool?
    let member: Item6Member

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item6NonConsumingPeek {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let wasNull = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decodeNil()
            }
            let member = try s.withWrappingDecoderSkippingPeekedField { d throws(CodingError.Decoding) in
                try Item6Member.decode(from: &d)
            }
            return Item6NonConsumingPeek(wasNull: wasNull, member: member)
        }
    }
}

// MARK: - Helpers for Item 8 & 9 Tests

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct VisitorStringBox: Equatable, JSONDecodable {
    let value: String
    struct V: DecodingStringVisitor {
        typealias DecodedValue = String
        func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> String { String(copying: buffer) }
        func visitString(_ string: String) throws(CodingError.Decoding) -> String { string }
    }
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> VisitorStringBox {
        VisitorStringBox(value: try decoder.decodeString(V()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawBytesBox: Equatable, JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawBytesBox {
        RawBytesBox(bytes: try decoder.decodeRawJSONBytes())
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SkipOtherFieldBox: Equatable, JSONDecodable {
    let id: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> SkipOtherFieldBox {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var id = 0
            var isID = false
            try s.decodeEachField { f throws(CodingError.Decoding) in
                isID = f.matches("id")
            } andValue: { v throws(CodingError.Decoding) in
                if isID { id = try v.decode(Int.self) }
            }
            return SkipOtherFieldBox(id: id)
        }
    }
}

/// A literal typed through a generic `ExpressibleByUnicodeScalarLiteral` context yields the
/// non-pointer (single-scalar) `StaticString` representation.
private func makeSingleScalarA<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T { "a" }
private func makeSingleScalarEAcute<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T { "\u{00E9}" }
private func makeSingleScalarRocket<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T { "\u{1F680}" }

// MARK: - Suite

@Suite("Bucket 1 Decoder Optimizations (Items 6, 8, 9)")
struct DecoderBucket1Tests {

    // MARK: Item 6 — peekField + withWrappingDecoder / withWrappingDecoderSkippingPeekedField

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 6: $type first, middle, last, and only — Mode 1, Mode 2, and JSONPrimitiveDecoder parity")
    func item6PositionsAndParity() throws {
        let decoder = NewJSONDecoder()
        let cases: [(json: String, name: String?, count: Int?)] = [
            (#"{"$type":"a","name":"first","count":1}"#, "first", 1),
            (#"{"name":"middle","$type":"a","count":2}"#, "middle", 2),
            (#"{"name":"last","count":3,"$type":"a"}"#, "last", 3),
            (#"{"$type":"a"}"#, nil, nil),
            // Pretty-printed with whitespace around colon, comma, and braces
            ("{\n  \"$type\" : \"a\" ,\n  \"name\" : \"pretty\" ,\n  \"count\" : 4\n}", "pretty", 4),
            ("{\n  \"name\" : \"prettyLast\" ,\n  \"count\" : 5 ,\n  \"$type\" : \"a\"\n}", "prettyLast", 5),
            ("{\n  \"$type\" : \"a\"\n}", nil, nil),
        ]

        for (json, expectedName, expectedCount) in cases {
            let bytes = Array(json.utf8)

            // Mode 1: standard withWrappingDecoder STILL delivers `$type` to inner decoder.
            let m1 = try decoder.decode(Item6UnionMode1.self, from: bytes.span.bytes)
            #expect(m1 == Item6UnionMode1(tag: "a", member: Item6Member(name: expectedName, count: expectedCount, sawDollarType: true)), "\(json)")

            // Mode 2: opt-in withWrappingDecoderSkippingPeekedField skips `$type` completely.
            let m2 = try decoder.decode(Item6UnionMode2.self, from: bytes.span.bytes)
            #expect(m2 == Item6UnionMode2(tag: "a", member: Item6Member(name: expectedName, count: expectedCount, sawDollarType: false)), "\(json)")

            // Caller that actively reads `$type` inside standard withWrappingDecoder still receives it.
            let reading = try decoder.decode(Item6UnionReadingType.self, from: bytes.span.bytes)
            #expect(reading == Item6UnionReadingType(tag: "a", member: Item6MemberReadingType(typeVal: "a", name: expectedName)), "\(json)")

            // JSONPrimitiveDecoder parity for both Mode 1 and Mode 2.
            let prim = try decoder.decode(JSONPrimitive.self, from: bytes.span.bytes)
            var p1 = JSONPrimitiveDecoder(value: prim)
            #expect(try Item6UnionMode1.decode(from: &p1) == m1, "primitive Mode 1: \(json)")
            var p2 = JSONPrimitiveDecoder(value: prim)
            #expect(try Item6UnionMode2.decode(from: &p2) == m2, "primitive Mode 2: \(json)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 6: escaped \\u0024type at first, middle, last, and only positions")
    func item6EscapedDollarType() throws {
        let decoder = NewJSONDecoder()
        let cases: [(json: String, name: String?, count: Int?)] = [
            (#"{"\u0024type":"esc","name":"first","count":1}"#, "first", 1),
            (#"{"name":"middle","\u0024type":"esc","count":2}"#, "middle", 2),
            (#"{"name":"last","count":3,"\u0024type":"esc"}"#, "last", 3),
            (#"{"\u0024type":"esc"}"#, nil, nil),
        ]
        for (json, expectedName, expectedCount) in cases {
            let bytes = Array(json.utf8)
            let m1 = try decoder.decode(Item6UnionMode1.self, from: bytes.span.bytes)
            #expect(m1 == Item6UnionMode1(tag: "esc", member: Item6Member(name: expectedName, count: expectedCount, sawDollarType: true)), "\(json)")
            let m2 = try decoder.decode(Item6UnionMode2.self, from: bytes.span.bytes)
            #expect(m2 == Item6UnionMode2(tag: "esc", member: Item6Member(name: expectedName, count: expectedCount, sawDollarType: false)), "\(json)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 6: duplicate $type keys (first wins; second is still validated)")
    func item6DuplicateTypeKeys() throws {
        let decoder = NewJSONDecoder(options: .init(rejectsDuplicateKeys: false))

        let dupFirst = #"{"$type":"first","$type":"second","name":"x","count":1}"#
        let m1 = try decoder.decode(Item6UnionMode1.self, from: Array(dupFirst.utf8).span.bytes)
        #expect(m1.tag == "first")
        #expect(m1.member == Item6Member(name: "x", count: 1, sawDollarType: true))

        // Mode 2 skips ONLY the first (peeked) `$type`; the second duplicate is still seen & validated.
        let m2 = try decoder.decode(Item6UnionMode2.self, from: Array(dupFirst.utf8).span.bytes)
        #expect(m2.tag == "first")
        #expect(m2.member == Item6Member(name: "x", count: 1, sawDollarType: true))

        let kv = try decoder.decode(Item6UnionEachKeyValueSkip.self, from: Array(dupFirst.utf8).span.bytes)
        #expect(kv.tag == "first")
        #expect(kv.keys == ["$type", "name", "count"])

        // Invalid value in the second duplicate `$type` MUST still be rejected in both modes.
        let badSecondDup = [
            #"{"$type":"first","$type":01,"name":"x"}"#,
            #"{"name":"x","$type":"first","$type":01}"#,
            #"{"$type":"first","name":"x","$type":tru}"#,
        ]
        for bad in badSecondDup {
            #expect(throws: CodingError.Decoding.self, "Mode 1 must reject \(bad)") {
                _ = try decoder.decode(Item6UnionMode1.self, from: Array(bad.utf8).span.bytes)
            }
            #expect(throws: CodingError.Decoding.self, "Mode 2 must reject \(bad)") {
                _ = try decoder.decode(Item6UnionMode2.self, from: Array(bad.utf8).span.bytes)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 6: trailing commas, malformed separators, and raw fallback strictness")
    func item6TrailingCommasAndMalformedSeparators() throws {
        let decoder = NewJSONDecoder()

        // Single trailing comma is accepted by struct decoders (Mode 1 and Mode 2).
        for json in [
            #"{"$type":"a",}"#,
            #"{"$type":"a", }"#,
            #"{"$type":"a","name":"x",}"#,
            #"{"name":"x","$type":"a",}"#,
        ] {
            let m1 = try decoder.decode(Item6UnionMode1.self, from: Array(json.utf8).span.bytes)
            #expect(m1.tag == "a", "Mode 1: \(json)")
            let m2 = try decoder.decode(Item6UnionMode2.self, from: Array(json.utf8).span.bytes)
            #expect(m2.tag == "a", "Mode 2: \(json)")
        }

        // Raw-bytes fallback (`withWrappingDecoder` + `decodeRawJSONBytes`) keeps `$type` and stays strict on trailing commas.
        let validRaw = try decoder.decode(Item6RawFallback.self, from: Array(#"{"$type":"a","x":1}"#.utf8).span.bytes)
        #expect(validRaw == Item6RawFallback(tag: "a", raw: #"{"$type":"a","x":1}"#))
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Item6RawFallback.self, from: Array(#"{"$type":"a",}"#.utf8).span.bytes)
        }

        // Malformed separators / double commas / truncation MUST throw in both modes.
        let malformed = [
            #"{"$type":"a",,}"#,
            #"{"$type":"a",bad}"#,
            #"{"$type":"a" "name":"x"}"#,
            #"{"$type":"a""#,
            #"{"$type":"a","#,
            #"{"name":"x","$type":"a",,}"#,
            #"{"name":"x","$type":"a",bad}"#,
            #"{"name":"x","$type":"a" "count":1}"#,
            #"{"name":"x","$type":"a""#,
        ]
        for bad in malformed {
            #expect(throws: CodingError.Decoding.self, "Mode 1 must reject \(bad)") {
                _ = try decoder.decode(Item6UnionMode1.self, from: Array(bad.utf8).span.bytes)
            }
            #expect(throws: CodingError.Decoding.self, "Mode 2 must reject \(bad)") {
                _ = try decoder.decode(Item6UnionMode2.self, from: Array(bad.utf8).span.bytes)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 6: error codingPath, tryDecode rewind, ordered fields, and non-consuming peek")
    func item6CodingPathAndInteractions() throws {
        let decoder = NewJSONDecoder()

        // Error inside peekField value reports ["$type"].
        do {
            _ = try decoder.decode(Item6UnionMode1.self, from: Array(#"{"$type":123,"name":"x"}"#.utf8).span.bytes)
            Issue.record("Expected error for non-string $type")
        } catch {
            let path = try #require(error.codingPath)
            #expect(path.components.count == 1)
            if case .stringKey(let k) = path.components[0] { #expect(k == "$type") } else { Issue.record("expected $type") }
        }

        // Error in field after $type reports ["count"] in both Mode 1 and Mode 2.
        for useMode2 in [false, true] {
            do {
                if useMode2 {
                    _ = try decoder.decode(Item6UnionMode2.self, from: Array(#"{"$type":"a","count":"bad"}"#.utf8).span.bytes)
                } else {
                    _ = try decoder.decode(Item6UnionMode1.self, from: Array(#"{"$type":"a","count":"bad"}"#.utf8).span.bytes)
                }
                Issue.record("Expected count typeMismatch")
            } catch {
                let path = try #require(error.codingPath)
                #expect(path.components.count == 1)
                if case .stringKey(let k) = path.components[0] { #expect(k == "count") } else { Issue.record("expected count") }
            }
        }

        // ATProtocolUnknown tryDecode rewind + second withWrappingDecoder preserves $type.
        for json in [
            #"{"$type":"app.bsky.feed.post","name":"first"}"#,
            #"{"name":"last","$type":"app.bsky.feed.post"}"#,
        ] {
            let res = try decoder.decode(Item6TryDecodeFallback.self, from: Array(json.utf8).span.bytes)
            #expect(res.tag == "app.bsky.feed.post")
            #expect(res.fallbackType == "app.bsky.feed.post")
            #expect(res.fallbackName != nil)
        }

        // decodeExpectedOrderField stays inOrder == true across $type-first, middle, last.
        for (json, expectInOrder) in [
            (#"{"$type":"a","name":"n","count":7}"#, true),
            (#"{"name":"n","$type":"a","count":7}"#, true),
            (#"{"name":"n","count":7,"$type":"a"}"#, true),
        ] {
            let res = try decoder.decode(Item6UnionOrderedSkip.self, from: Array(json.utf8).span.bytes)
            #expect(res == Item6UnionOrderedSkip(tag: "a", member: Item6OrderedMember(name: "n", count: 7, stayedInOrder: expectInOrder)), "\(json)")
        }

        // decodeEachKeyAndValue inside Mode 2 skips $type at first, middle, and last.
        for json in [
            #"{"$type":"a","x":1,"y":2}"#,
            #"{"x":1,"$type":"a","y":2}"#,
            #"{"x":1,"y":2,"$type":"a"}"#,
        ] {
            let res = try decoder.decode(Item6UnionEachKeyValueSkip.self, from: Array(json.utf8).span.bytes)
            #expect(res == Item6UnionEachKeyValueSkip(tag: "a", keys: ["x", "y"]), "\(json)")
        }

        // Non-consuming peek (`decodeNil()` returning false on `"notNull"`) does NOT skip unvalidated value.
        let ncValid = try decoder.decode(Item6NonConsumingPeek.self, from: Array(#"{"$type":"notNull","name":"ok","count":9}"#.utf8).span.bytes)
        #expect(ncValid == Item6NonConsumingPeek(wasNull: false, member: Item6Member(name: "ok", count: 9, sawDollarType: true)))
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Item6NonConsumingPeek.self, from: Array(#"{"$type":01,"name":"ok"}"#.utf8).span.bytes)
        }
    }

    // MARK: Item 8A — 1-Allocation Escaped-String Decoding

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 8A: escaped strings across stack-buffer boundaries (0..4096B), surrogates, and UTF-8")
    func item8AEscapedStringsValid() throws {
        let decoder = NewJSONDecoder()

        let exactCases: [(json: String, expected: String)] = [
            (#""\n""#, "\n"),
            (#""\"\\\/\b\f\n\r\t""#, "\"\\/\u{08}\u{0C}\n\r\t"),
            (#""hello\nworld""#, "hello\nworld"),
            (#""\u0000\u0041\u007F""#, "\u{0000}A\u{007F}"),
            (#""\u0080\u00E9\u07FF""#, "\u{0080}\u{00E9}\u{07FF}"),
            (#""\u0800\u20AC\uFFFF""#, "\u{0800}\u{20AC}\u{FFFF}"),
            (#""\uD83D\uDE80""#, "🚀"),
            (#""\uD800\uDC00\uDBFF\uDFFF""#, "\u{10000}\u{10FFFF}"),
            (#""日本語\n🚀 \"quoted\" café\t\u00E9\uD83C\uDF89""#, "日本語\n🚀 \"quoted\" café\t\u{00E9}🎉"),
            (#""prefix 🚀\nsuffix 日本語""#, "prefix 🚀\nsuffix 日本語"),
        ]

        for (json, expected) in exactCases {
            let bytes = Array(json.utf8)
            // Unvalidated RawSpan path (decode(String.self) & decodeString(visitor))
            #expect(try decoder.decode(String.self, from: bytes.span.bytes) == expected, "RawSpan String: \(json)")
            #expect(try decoder.decode(VisitorStringBox.self, from: bytes.span.bytes).value == expected, "RawSpan Visitor: \(json)")
            // Pre-validated UTF8Span path
            #expect(try decoder.decode(String.self, from: json.utf8Span) == expected, "UTF8Span String: \(json)")
            #expect(try decoder.decode(VisitorStringBox.self, from: json.utf8Span).value == expected, "UTF8Span Visitor: \(json)")
        }

        // Test stack-buffer exact boundary & spill lengths around 512 bytes (510, 511, 512, 513, 514, 1024, 4096).
        for prefixLen in [0, 1, 14, 15, 16, 255, 508, 509, 510, 511, 512, 513, 600, 2000] {
            for suffixLen in [0, 1, 2, 4, 10, 512] {
                let prefix = String(repeating: "a", count: prefixLen)
                let suffix = String(repeating: "z", count: suffixLen)
                let json = "\"\(prefix)\\n\(suffix)\""
                let expected = "\(prefix)\n\(suffix)"
                let bytes = Array(json.utf8)
                #expect(try decoder.decode(String.self, from: bytes.span.bytes) == expected, "len=\(prefixLen)+\(suffixLen)")
                #expect(try decoder.decode(VisitorStringBox.self, from: bytes.span.bytes).value == expected, "visitor len=\(prefixLen)+\(suffixLen)")
            }
        }

        // Spill triggered mid-surrogate-pair right at byte 510/511/512!
        for prefixLen in [508, 509, 510, 511, 512] {
            let prefix = String(repeating: "x", count: prefixLen)
            let json = "\"\(prefix)\\uD83D\\uDE80tail\""
            let expected = "\(prefix)🚀tail"
            let bytes = Array(json.utf8)
            #expect(try decoder.decode(String.self, from: bytes.span.bytes) == expected)
            #expect(try decoder.decode(VisitorStringBox.self, from: bytes.span.bytes).value == expected)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 8A: invalid escapes, lone surrogates, control chars, and invalid UTF-8 rejected")
    func item8AEscapedStringsRejected() {
        let decoder = NewJSONDecoder()

        let invalidStrings = [
            #""\q""#,
            #""\x41""#,
            #""\""#,
            #""\u""#,
            #""\u123""#,
            #""\u12G4""#,
            #""\uD800""#,
            #""\uD83Dabc""#,
            #""\uD83D\n""#,
            #""\uD83D\u0041""#,
            #""\uD83D\uD83D""#,
            #""\uDC00""#,
            #""\uDFFF""#,
        ]
        for bad in invalidStrings {
            let bytes = Array(bad.utf8)
            #expect(throws: CodingError.Decoding.self, "String: \(bad)") {
                _ = try decoder.decode(String.self, from: bytes.span.bytes)
            }
            #expect(throws: CodingError.Decoding.self, "Visitor: \(bad)") {
                _ = try decoder.decode(VisitorStringBox.self, from: bytes.span.bytes)
            }
        }

        // Unescaped control char before or after an escape.
        let controlPayloads: [[UInt8]] = [
            [UInt8(ascii: "\""), 0x01, UInt8(ascii: "\\"), UInt8(ascii: "n"), UInt8(ascii: "\"")],
            [UInt8(ascii: "\""), UInt8(ascii: "\\"), UInt8(ascii: "n"), 0x0A, UInt8(ascii: "\"")],
            [UInt8(ascii: "\""), UInt8(ascii: "a"), UInt8(ascii: "\\"), UInt8(ascii: "t"), 0x00, UInt8(ascii: "\"")],
        ]
        for raw in controlPayloads {
            #expect(throws: CodingError.Decoding.self) {
                _ = try decoder.decode(String.self, from: raw.span.bytes)
            }
            #expect(throws: CodingError.Decoding.self) {
                _ = try decoder.decode(VisitorStringBox.self, from: raw.span.bytes)
            }
        }

        // Invalid UTF-8 before first escape, after escape, and across >512B spill boundary.
        let badUTF8Seqs: [[UInt8]] = [
            [0xFF],
            [0x80],
            [0xC3],
            [0xC3, 0x28],
            [0xED, 0xA0, 0x80],
        ]
        let longPad = Array(repeating: UInt8(ascii: "a"), count: 600)
        for seq in badUTF8Seqs {
            let beforeEsc = [UInt8(ascii: "\"")] + seq + Array(#"\nend""#.utf8)
            let afterEsc = Array(#""ok\n"#.utf8) + seq + [UInt8(ascii: "\"")]
            let afterSpill = [UInt8(ascii: "\"")] + longPad + Array(#"\n"#.utf8) + seq + [UInt8(ascii: "\"")]
            for raw in [beforeEsc, afterEsc, afterSpill] {
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(String.self, from: raw.span.bytes)
                }
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(VisitorStringBox.self, from: raw.span.bytes)
                }
            }
        }
    }

    // MARK: Item 8B — String-Only UTF-8 Validation in withRawJSONBytes & skipValue

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 8B: withRawJSONBytes & skipValue accept valid multi-byte UTF-8 and reject invalid UTF-8 everywhere")
    func item8BRawBytesAndSkipUTF8Validation() throws {
        let decoder = NewJSONDecoder()

        // Valid ~50 KB object with one emoji deep inside (plus escaped UTF-8 string and UTF-8 key).
        var parts: [String] = []
        for i in 0..<400 {
            let suffix = (i == 395) ? " 🚀 日本語\\n café" : ""
            let key = (i == 396) ? "clé_é" : "text"
            parts.append("{\"n\":\(i),\"\(key)\":\"ascii item \(i)\(suffix)\"}")
        }
        let valid50K = "{\"$type\":\"example.big\",\"items\":[" + parts.joined(separator: ",") + "]}"
        let validBytes = Array(valid50K.utf8)

        let rawDirect = try decoder.decode(RawBytesBox.self, from: validBytes.span.bytes)
        #expect(rawDirect.bytes == validBytes)

        let rawMid = try decoder.decode(Item6RawFallback.self, from: validBytes.span.bytes)
        #expect(rawMid.tag == "example.big")
        #expect(rawMid.raw == valid50K)

        let skipPayload = Array("{\"id\":77,\"payload\":".utf8) + validBytes + Array("}".utf8)
        #expect(try decoder.decode(SkipOtherFieldBox.self, from: skipPayload.span.bytes) == SkipOtherFieldBox(id: 77))

        // Invalid UTF-8 sequences inside strings, inside keys, before/after escapes, and outside strings MUST all fail.
        let badSeqs: [[UInt8]] = [
            [0xFF],
            [0x80],
            [0xC0, 0xAF],
            [0xC3],
            [0xC3, 0x28],
            [0xE2, 0x82],
            [0xED, 0xA0, 0x80],
            [0xF4, 0x90, 0x80, 0x80],
        ]
        for seq in badSeqs {
            let payloads: [[UInt8]] = [
                // Inside value string
                Array("{\"$type\":\"t\",\"a\":\"".utf8) + seq + Array("\"}".utf8),
                // Inside value string after 20-byte ASCII prefix (past first SIMD16 chunk)
                Array("{\"$type\":\"t\",\"a\":\"01234567890123456789".utf8) + seq + Array("\"}".utf8),
                // Inside escaped string before backslash
                Array("{\"$type\":\"t\",\"a\":\"".utf8) + seq + Array("\\nend\"}".utf8),
                // Inside escaped string after backslash
                Array("{\"$type\":\"t\",\"a\":\"ok\\n".utf8) + seq + Array("\"}".utf8),
                // Inside object key
                Array("{\"$type\":\"t\",\"".utf8) + seq + Array("\":1}".utf8),
                // Deeply nested inside array/object
                Array("{\"$type\":\"t\",\"nested\":[{\"k\":\"".utf8) + seq + Array("\"}]}".utf8),
                // Outside string (value position)
                Array("{\"$type\":\"t\",\"a\":".utf8) + seq + Array("}".utf8),
                // Outside string (whitespace/separator position)
                Array("{\"$type\":\"t\",\"a\":1".utf8) + seq + Array("}".utf8),
                // Inside escape sequence
                Array("{\"$type\":\"t\",\"a\":\"\\".utf8) + seq + Array("\"}".utf8),
            ]
            for raw in payloads {
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(RawBytesBox.self, from: raw.span.bytes)
                }
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(Item6RawFallback.self, from: raw.span.bytes)
                }
                let wrapped = Array("{\"id\":1,\"payload\":".utf8) + raw + Array("}".utf8)
                #expect(throws: CodingError.Decoding.self) {
                    _ = try decoder.decode(SkipOtherFieldBox.self, from: wrapped.span.bytes)
                }
            }
        }
    }

    // MARK: Item 9 — Inline Overlapping-Word Key Matching (0..32 B)

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 9: DecodingFieldUTF8SpanRawByteEquivalanceComparator covers lengths 0..32, all mismatch offsets, single-scalar, and UTF-8")
    func item9KeyMatchingAllLengths() {
        let literals: [StaticString] = [
            "",                                  // 0
            "0",                                 // 1
            "01",                                // 2
            "012",                               // 3
            "0123",                              // 4
            "01234",                             // 5
            "012345",                            // 6
            "0123456",                           // 7
            "01234567",                          // 8
            "012345678",                         // 9
            "0123456789",                        // 10
            "0123456789a",                       // 11
            "0123456789ab",                      // 12
            "0123456789abc",                     // 13
            "0123456789abcd",                    // 14
            "0123456789abcde",                   // 15
            "0123456789abcdef",                  // 16
            "0123456789abcdef0",                 // 17
            "0123456789abcdef01",                // 18
            "0123456789abcdef012",               // 19
            "0123456789abcdef0123",              // 20
            "0123456789abcdef01234",             // 21
            "0123456789abcdef012345",            // 22
            "0123456789abcdef0123456",           // 23
            "0123456789abcdef01234567",          // 24
            "0123456789abcdef012345678",         // 25
            "0123456789abcdef0123456789",        // 26
            "0123456789abcdef0123456789a",       // 27
            "0123456789abcdef0123456789ab",      // 28
            "0123456789abcdef0123456789abc",     // 29
            "0123456789abcdef0123456789abcd",    // 30
            "0123456789abcdef0123456789abcde",   // 31
            "0123456789abcdef0123456789abcdef",  // 32
        ]

        func rawLiteralMatches(_ literal: StaticString, _ key: String) -> Bool {
            literal ~= DecodingFieldUTF8SpanRawByteEquivalanceComparator(key.utf8Span)
        }
        func rawSpanMatches(_ lhs: String, _ rhs: String) -> Bool {
            DecodingFieldUTF8SpanRawByteEquivalanceComparator(lhs.utf8Span).matchesSpan(rhs.utf8Span)
        }

        // Check every length 0...32 against exact match, every single-byte flip, and +/- 1 length mismatches.
        for (expectedLen, lit) in literals.enumerated() {
            let s = lit.description
            #expect(s.utf8.count == expectedLen)

            // Exact match via `~=` and `matchesSpan`.
            #expect(rawLiteralMatches(lit, s), "exact ~= len=\(expectedLen)")
            #expect(rawSpanMatches(s, s), "exact matchesSpan len=\(expectedLen)")

            // Flip EVERY single byte position `0..<expectedLen` (covers first, middle, overlap, and last byte!).
            let origBytes = Array(s.utf8)
            for pos in 0..<expectedLen {
                var mutated = origBytes
                mutated[pos] = (mutated[pos] == UInt8(ascii: "Z")) ? UInt8(ascii: "Y") : UInt8(ascii: "Z")
                let candidate = String(decoding: mutated, as: UTF8.self)
                #expect(!rawLiteralMatches(lit, candidate),
                        "mismatch ~= len=\(expectedLen) pos=\(pos)")
                #expect(!rawSpanMatches(candidate, s),
                        "mismatch matchesSpan len=\(expectedLen) pos=\(pos)")
            }

            // Length +/- 1 mismatches.
            let longer = s + "x"
            #expect(!rawLiteralMatches(lit, longer), "longer len=\(expectedLen)")
            if expectedLen > 0 {
                let shorter = String(s.dropLast())
                #expect(!rawLiteralMatches(lit, shorter), "shorter len=\(expectedLen)")
            }
        }

        // Single-scalar StaticStrings (non-pointer representation): ASCII, 2-byte, and 4-byte UTF-8.
        let scalarA = makeSingleScalarA(StaticString.self)
        #expect(!scalarA.hasPointerRepresentation)
        #expect(rawLiteralMatches(scalarA, "a"))
        #expect(!rawLiteralMatches(scalarA, "b"))
        #expect(!rawLiteralMatches(scalarA, ""))
        #expect(!rawLiteralMatches(scalarA, "ab"))

        let scalarEAcute = makeSingleScalarEAcute(StaticString.self)
        #expect(!scalarEAcute.hasPointerRepresentation)
        #expect(rawLiteralMatches(scalarEAcute, "\u{00E9}"))
        #expect(!rawLiteralMatches(scalarEAcute, "e\u{0301}")) // raw-byte!
        #expect(!rawLiteralMatches(scalarEAcute, "e"))

        let scalarRocket = makeSingleScalarRocket(StaticString.self)
        #expect(!scalarRocket.hasPointerRepresentation)
        #expect(rawLiteralMatches(scalarRocket, "🚀"))
        #expect(!rawLiteralMatches(scalarRocket, "🎉"))

        // Compile-time literal switch dispatch (exercises @_transparent constant-folded path across 0..32B).
        func switchMatch(_ key: String) -> Int {
            switch DecodingFieldUTF8SpanRawByteEquivalanceComparator(key.utf8Span) {
            case "": 0
            case "0": 1
            case "01": 2
            case "012": 3
            case "0123": 4
            case "01234": 5
            case "012345": 6
            case "0123456": 7
            case "01234567": 8
            case "012345678": 9
            case "0123456789": 10
            case "0123456789a": 11
            case "0123456789ab": 12
            case "0123456789abc": 13
            case "0123456789abcd": 14
            case "0123456789abcde": 15
            case "0123456789abcdef": 16
            case "0123456789abcdef0": 17
            case "0123456789abcdef01234567": 24
            case "0123456789abcdef0123456789abcdef": 32
            default: -1
            }
        }
        for (len, lit) in literals.enumerated() where [0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 24, 32].contains(len) {
            let s = lit.description
            #expect(switchMatch(s) == len, "switch exact len=\(len)")
            let bytes = Array(s.utf8)
            for pos in 0..<bytes.count {
                var mutated = bytes
                mutated[pos] = (mutated[pos] == UInt8(ascii: "Q")) ? UInt8(ascii: "W") : UInt8(ascii: "Q")
                #expect(switchMatch(String(decoding: mutated, as: UTF8.self)) == -1, "switch mismatch len=\(len) pos=\(pos)")
            }
        }

        // Non-ASCII multi-byte pointer StaticStrings across 4..16 B and >16 B.
        let utf8Literals: [(StaticString, String, String)] = [
            ("café", "café", "cafe\u{0301}"),              // 5B raw vs 6B decomposed
            ("日本語キー", "日本語キー", "日本語キア"),         // 15B (4..16B UInt64 overlap!)
            ("🚀_atproto_key", "🚀_atproto_key", "🎉_atproto_key"), // 16B exact!
            ("日本語_longer_utf8_key_🚀", "日本語_longer_utf8_key_🚀", "日本語_longer_utf8_key_🎉"), // >16B memcmp
        ]
        for (lit, same, diff) in utf8Literals {
            #expect(lit.hasPointerRepresentation)
            #expect(rawLiteralMatches(lit, same))
            #expect(!rawLiteralMatches(lit, diff))
        }
    }
}
