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
import NewCodable

private struct PeekAlpha: Equatable, JSONDecodable {
    let name: String
    let count: Int

    enum CodingFields: JSONOptimizedCodingField {
        case name, count, dollarType, unknown(String)
        @_transparent var staticString: StaticString {
            switch self {
            case .name: "name"
            case .count: "count"
            case .dollarType: "$type"
            case .unknown: fatalError()
            }
        }
        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CodingFields {
            switch UTF8SpanComparator(key) {
            case "name": .name
            case "count": .count
            case "$type": .dollarType
            default: .unknown(String(copying: key))
            }
        }
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> PeekAlpha {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var name: String?
            var count: Int?
            var field: CodingFields?
            try s.decodeEachField { f throws(CodingError.Decoding) in
                field = try f.decode(CodingFields.self)
            } andValue: { v throws(CodingError.Decoding) in
                switch field! {
                case .name: name = try v.decode(String.self)
                case .count: count = try v.decode(Int.self)
                case .dollarType: break
                case .unknown: break
                }
            }
            guard let name, let count else {
                throw CodingError.dataCorrupted(debugDescription: "missing required fields")
            }
            return PeekAlpha(name: name, count: count)
        }
    }
}

private enum PeekUnion: Equatable, JSONDecodable {
    case alpha(PeekAlpha)
    case unknown(String, Int)

    enum Tag {
        case alpha
        case unknown(String)
    }

    struct TagVisitor: DecodingStringVisitor {
        typealias DecodedValue = Tag
        func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> Tag {
            switch DecodingFieldUTF8SpanRawByteEquivalanceComparator(buffer) {
            case "example.alpha": .alpha
            default: .unknown(String(copying: buffer))
            }
        }
    }

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> PeekUnion {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            guard let tag = try s.peekField(key: "$type", decodeValue: { d throws(CodingError.Decoding) in
                try d.decodeString(TagVisitor())
            }) else {
                throw CodingError.dataCorrupted(debugDescription: "missing $type")
            }
            return try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                switch tag {
                case .alpha:
                    return .alpha(try PeekAlpha.decode(from: &d))
                case .unknown(let t):
                    let prim = try d.decodeJSONPrimitive()
                    if case let .dictionary(pairs) = prim {
                        return .unknown(t, pairs.count)
                    }
                    return .unknown(t, 0)
                }
            }
        }
    }
}

/// Collects an object's keys through `decodeAny`, to exercise visitor-based decoding
/// inside `withWrappingDecoder`.
private struct KeyListVisitor: JSONDecodingVisitor {
    typealias DecodedValue = [String]
    var prefersArbitraryPrecisionNumbers: Bool { false }

    func visit(decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> [String] {
        var keys: [String] = []
        try decoder.decodeEachKeyAndValue { key, _ throws(CodingError.Decoding) in
            keys.append(key)
        }
        return keys
    }

    func visit(decoder: inout some JSONArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> [String] { ["<array>"] }
    func visit(_ integer: Int64) throws(CodingError.Decoding) -> [String] { ["<number>"] }
    func visit(_ integer: UInt64) throws(CodingError.Decoding) -> [String] { ["<number>"] }
    func visit(_ double: Double) throws(CodingError.Decoding) -> [String] { ["<number>"] }
    func visit(_ bool: Bool) throws(CodingError.Decoding) -> [String] { ["<bool>"] }
    func visitUTF8Bytes(_ span: UTF8Span) throws(CodingError.Decoding) -> [String] { ["<string>"] }
    func visitArbitraryPrecisionNumber(_ span: UTF8Span) throws(CodingError.Decoding) -> [String] { ["<number>"] }
    func visitArbitraryPrecisionNumber(_ string: String) throws(CodingError.Decoding) -> [String] { ["<number>"] }
    func visitNone() throws(CodingError.Decoding) -> [String] { ["<null>"] }
}

/// Peeks the `$type` tag as a string, then reads the whole object through a visitor.
private struct PeekedKeys: Equatable, JSONDecodable {
    let tag: String?
    let keys: [String]

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> PeekedKeys {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type", decodeValue: { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            })
            let keys = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try d.decodeAny(KeyListVisitor())
            }
            return PeekedKeys(tag: tag, keys: keys)
        }
    }
}

private func decodeWithBothDecoders<T: JSONDecodable>(_ type: T.Type, _ json: String) throws -> (parser: T, primitive: T) {
    let parser = try NewJSONDecoder().decode(T.self, from: Data(json.utf8).bytes)
    let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(json.utf8).bytes)
    var primDecoder = JSONPrimitiveDecoder(value: prim)
    return (parser, try T.decode(from: &primDecoder))
}

@Suite("JSONDictionaryDecoder.peekField")
struct PeekFieldTests {
    @Test("Matches $type first, middle, and last")
    func typePositions() throws {
        let payloads = [
            #"{"$type":"example.alpha","name":"first","count":1}"#,
            #"{"name":"middle","$type":"example.alpha","count":2}"#,
            #"{"name":"last","count":3,"$type":"example.alpha"}"#,
        ]
        for (i, json) in payloads.enumerated() {
            let decoded = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
            let expectedName = ["first", "middle", "last"][i]
            #expect(decoded == .alpha(PeekAlpha(name: expectedName, count: i + 1)))
        }
    }

    @Test("Ignores prefix collisions, nested $type keys, and braces/quotes inside strings")
    func nestedTrapsAndPrefixCollisions() throws {
        let json = """
        {
          "$typeExtra": "wrong.prefix",
          "nestedObj": {"$type": "nested.fake", "arr": [1, 2, {"$type": "deep.fake"}]},
          "trickyString": "hello { [ \\"$type\\": \\"fake\\" ] } \\\\ end",
          "name": "real",
          "nums": [1, -2.5e10, true, false, null],
          "count": 42,
          "$type": "example.alpha"
        }
        """
        let decoded = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
        #expect(decoded == .alpha(PeekAlpha(name: "real", count: 42)))
    }

    @Test("Supports escaped key name \\u0024type")
    func escapedTypeKey() throws {
        let json = #"{"name":"escaped","count":7,"\u0024type":"example.alpha"}"#
        let decoded = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
        #expect(decoded == .alpha(PeekAlpha(name: "escaped", count: 7)))
    }

    @Test("Unknown $type preserves all keys including $type")
    func unknownPreservesAllKeys() throws {
        let json = #"{"a":1,"b":"two","$type":"example.other"}"#
        let decoded = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
        #expect(decoded == .unknown("example.other", 3))
    }

    @Test("Missing $type and empty object fail cleanly")
    func missingTypeFails() {
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{"name":"x","count":1}"#.utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{}"#.utf8).bytes)
        }
    }

    @Test("Rejects mismatched nested brackets during lookahead")
    func malformedNestedContainerRejected() {
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{"bad":[1,2},"$type":"example.alpha"}"#.utf8).bytes)
        }
    }

    @Test("JSONPrimitiveDecoder parity")
    func primitiveDecoderParity() throws {
        let json = #"{"name":"prim","count":9,"$type":"example.alpha"}"#
        let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(json.utf8).bytes)
        var primDecoder = JSONPrimitiveDecoder(value: prim)
        let decoded = try PeekUnion.decode(from: &primDecoder)
        #expect(decoded == .alpha(PeekAlpha(name: "prim", count: 9)))
    }

    @Test("decodeAny with a custom visitor reads the whole object inside withWrappingDecoder")
    func decodeAnyInsideWrappingDecoder() throws {
        let tagged = try decodeWithBothDecoders(PeekedKeys.self, #"{"a":1,"$type":"t","b":[1,{"c":2}]}"#)
        #expect(tagged.parser == PeekedKeys(tag: "t", keys: ["a", "$type", "b"]))
        #expect(tagged.primitive == tagged.parser)

        let empty = try decodeWithBothDecoders(PeekedKeys.self, #"{}"#)
        #expect(empty.parser == PeekedKeys(tag: nil, keys: []))
        #expect(empty.primitive == empty.parser)
    }

    @Test("A missing key returns nil and leaves the object fully decodable")
    func missingKeyLeavesDecoderUntouched() throws {
        let decoded = try decodeWithBothDecoders(PeekedKeys.self, #"{"a":{"$type":"nested"},"b":"two"}"#)
        #expect(decoded.parser == PeekedKeys(tag: nil, keys: ["a", "b"]))
        #expect(decoded.primitive == decoded.parser)
    }

    @Test("The first occurrence of a duplicated key is used")
    func firstDuplicateKeyWins() throws {
        let decoded = try decodeWithBothDecoders(PeekedKeys.self, #"{"$type":"first","a":1,"$type":"second"}"#)
        #expect(decoded.parser.tag == "first")
        #expect(decoded.primitive.tag == "first")
    }

    @Test("An error in the peeked value reports the field's coding path")
    func peekedValueErrorCodingPath() throws {
        // `PeekedKeys` decodes the tag as a string, so a number is a type mismatch at `$type`.
        let nested = #"{"outer":{"name":"x","$type":123}}"#
        struct Outer: JSONDecodable {
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Outer {
                try decoder.decodeStruct { s throws(CodingError.Decoding) in
                    try s.decodeEachKeyAndValue { _, v throws(CodingError.Decoding) in
                        _ = try v.decode(PeekedKeys.self)
                    }
                    return Outer()
                }
            }
        }
        let error = try #require(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(Outer.self, from: Data(nested.utf8).bytes)
        }
        let path = try #require(error.codingPath).description
        #expect(path == "outer.$type")
    }

    @Test("Invalid JSON in a value skipped by the lookahead is still rejected")
    func invalidJSONInSkippedValue() throws {
        // Key present: the lookahead finds `$type`, and decoding the object reports the syntax error.
        for json in [
            #"{"bad":{ unquoted !@# garbage },"$type":"example.alpha","name":"x","count":1}"#,
            #"{"bad":[1 2],"$type":"example.alpha","name":"x","count":1}"#,
        ] {
            let error = try #require(throws: CodingError.Decoding.self) {
                _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
            }
            #expect(!String(describing: error).contains("missing $type"), "\(json) -> \(error)")
            let path = try #require(error.codingPath).description
            #expect(path.hasPrefix("bad"), "\(json) -> \(path)")
        }

        // Key absent: `peekField` returns nil, and decoding the object still reports the syntax error.
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekedKeys.self, from: Data(#"{"bad":{ unquoted !@# garbage },"name":"x"}"#.utf8).bytes)
        }
    }

    @Test("A structural error found by the lookahead reports the skipped field's coding path")
    func lookaheadErrorCodingPath() throws {
        let error = try #require(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{"bad":[1,2},"$type":"example.alpha"}"#.utf8).bytes)
        }
        let path = try #require(error.codingPath).description
        #expect(path == "bad")
    }
}
