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

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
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

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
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

@Suite("JSONDictionaryDecoder.peekField")
struct PeekFieldTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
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

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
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

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Supports escaped key name \\u0024type")
    func escapedTypeKey() throws {
        let json = #"{"name":"escaped","count":7,"\u0024type":"example.alpha"}"#
        let decoded = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
        #expect(decoded == .alpha(PeekAlpha(name: "escaped", count: 7)))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Unknown $type preserves all keys including $type")
    func unknownPreservesAllKeys() throws {
        let json = #"{"a":1,"b":"two","$type":"example.other"}"#
        let decoded = try NewJSONDecoder().decode(PeekUnion.self, from: Data(json.utf8).bytes)
        #expect(decoded == .unknown("example.other", 3))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Missing $type and empty object fail cleanly")
    func missingTypeFails() {
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{"name":"x","count":1}"#.utf8).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{}"#.utf8).bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Rejects mismatched nested brackets during lookahead")
    func malformedNestedContainerRejected() {
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekUnion.self, from: Data(#"{"bad":[1,2},"$type":"example.alpha"}"#.utf8).bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitiveDecoder parity")
    func primitiveDecoderParity() throws {
        let json = #"{"name":"prim","count":9,"$type":"example.alpha"}"#
        let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: Data(json.utf8).bytes)
        var primDecoder = JSONPrimitiveDecoder(value: prim)
        let decoded = try PeekUnion.decode(from: &primDecoder)
        #expect(decoded == .alpha(PeekAlpha(name: "prim", count: 9)))
    }
}
