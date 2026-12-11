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

/// Decodes only `"a"`; every other member goes through `ParserState.skipValue()`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct OnlyA: Equatable, JSONDecodable {
    let a: Int

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> OnlyA {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var a: Int?
            var isA = false
            try s.decodeEachField { f throws(CodingError.Decoding) in
                isA = f.matches("a")
            } andValue: { v throws(CodingError.Decoding) in
                if isA { a = try v.decode(Int.self) }
            }
            guard let a else { throw CodingError.dataCorrupted(debugDescription: "missing a") }
            return OnlyA(a: a)
        }
    }
}

/// `$type`-tagged union decoded with `peekField`, mirroring the Petrel union pattern.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private enum Tagged: Equatable, JSONDecodable {
    case first(Int)
    case second(Int)

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Tagged {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            guard let tag = try s.peekField(key: "$type", decodeValue: { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }) else {
                throw CodingError.dataCorrupted(debugDescription: "missing $type")
            }
            let body = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try OnlyA.decode(from: &d)
            }
            switch tag {
            case "first": return .first(body.a)
            case "second": return .second(body.a)
            default: throw CodingError.dataCorrupted(debugDescription: "bad tag")
            }
        }
    }
}

@Suite("skipValue strictness and peekField contract")
struct SkipValueStrictnessTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decode<T: JSONDecodable>(
        _: T.Type, _ bytes: [UInt8], options: NewJSONDecoder.Options = .init()
    ) throws(CodingError.Decoding) -> T {
        try NewJSONDecoder(options: options).decode(T.self, from: Data(bytes).bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Skipped values follow the same comma grammar as decoded values")
    func skippedCommaGrammarMatchesDecodedPath() throws {
        // Single trailing commas are accepted on every decoding path (upstream behaviour),
        // so skipping a member must not change acceptance.
        for json in [
            #"{"a":1,"x":[1,2,]}"#,
            #"{"a":1,"x":{"k":1,}}"#,
            #"{"x":[[1,],2],"a":1}"#,
            #"{"x":{"k":{"j":[],},},"a":1,}"#,
        ] {
            #expect(try decode(OnlyA.self, Array(json.utf8)) == OnlyA(a: 1), "\(json)")
        }
        #expect(try decode([String: [Int]].self, Array(#"{"x":[1,2,]}"#.utf8)) == ["x": [1, 2]])
        // Leading, doubled, and lone commas are never valid, skipped or not.
        for json in [
            #"{"a":1,"x":[1,,2]}"#,
            #"{"a":1,"x":[,]}"#,
            #"{"a":1,"x":{,}}"#,
            #"{"a":1,"x":{"k":1,,}}"#,
            #"{"a":1,"x":[1,2,,]}"#,
        ] {
            #expect(throws: CodingError.Decoding.self, "\(json)") {
                _ = try decode(OnlyA.self, Array(json.utf8))
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("A non-key token after a comma is rejected, not consumed as a quote")
    func garbageAfterCommaRejected() {
        for json in [#"{"a":1,x":2}"#, #"{"a":1,5}"#, #"{"a":1, x"b":2}"#] {
            #expect(throws: CodingError.Decoding.self, "\(json)") {
                _ = try decode(OnlyA.self, Array(json.utf8))
            }
            #expect(throws: CodingError.Decoding.self, "\(json) via decodeEachKeyAndValue") {
                _ = try decode([String: Int].self, Array(json.utf8))
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Skipped strings with invalid UTF-8 are rejected for unvalidated input")
    func skippedInvalidUTF8Rejected() throws {
        let bad: [[UInt8]] = [[0xFF], [0xC3], [0xC3, 0x28], [0xED, 0xA0, 0x80], [0xF8, 0x88, 0x80, 0x80, 0x80]]
        for seq in bad {
            let scalar = Array(#"{"a":1,"x":""#.utf8) + seq + Array(#""}"#.utf8)
            #expect(throws: CodingError.Decoding.self, "\(seq)") { _ = try decode(OnlyA.self, scalar) }
            let nested = Array(#"{"x":{"k":[""#.utf8) + seq + Array(#""]},"a":1}"#.utf8)
            #expect(throws: CodingError.Decoding.self, "\(seq)") { _ = try decode(OnlyA.self, nested) }
            let badKey = Array(#"{"x":{""#.utf8) + seq + Array(#"":1},"a":1}"#.utf8)
            #expect(throws: CodingError.Decoding.self, "\(seq)") { _ = try decode(OnlyA.self, badKey) }
        }
        // Positive control: valid multi-byte UTF-8 in skipped values still decodes.
        let ok = Array(#"{"x":["héllo €","𝄞"],"a":5}"#.utf8)
        #expect(try decode(OnlyA.self, ok) == OnlyA(a: 5))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("peekField: first matching key wins on duplicates")
    func peekFieldFirstMatchWins() throws {
        #expect(try decode(Tagged.self, Array(#"{"$type":"first","$type":"second","a":1}"#.utf8), options: .init(rejectsDuplicateKeys: false)) == .first(1))
        #expect(try decode(Tagged.self, Array(#"{"a":2,"$type":"second","$type":"first"}"#.utf8), options: .init(rejectsDuplicateKeys: false)) == .second(2))
        // Escaped spelling of the key participates in first-match ordering too.
        #expect(try decode(Tagged.self, Array(#"{"$type":"second","$type":"first","a":3}"#.utf8), options: .init(rejectsDuplicateKeys: false)) == .second(3))
        #expect(try decode(Tagged.self, Array(#"{"$type":"first","$type":"second","a":4}"#.utf8), options: .init(rejectsDuplicateKeys: false)) == .first(4))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("peekField: malformed values before the tag are rejected once the object is decoded")
    func peekFieldMalformedPrefixRejected() {
        let payloads: [[UInt8]] = [
            Array(#"{"bad":01,"$type":"first","a":1}"#.utf8),
            Array(#"{"bad":1.,"$type":"first","a":1}"#.utf8),
            Array(#"{"bad":"\q","$type":"first","a":1}"#.utf8),
            Array(#"{"bad":"\u12G4","$type":"first","a":1}"#.utf8),
            Array(#"{"bad":[1,,],"$type":"first","a":1}"#.utf8),
            Array(#"{"bad":{"k":tru},"$type":"first","a":1}"#.utf8),
            Array(#"{"bad":""#.utf8) + [0x01] + Array(#"","$type":"first","a":1}"#.utf8),
            Array(#"{"bad":""#.utf8) + [0xFF] + Array(#"","$type":"first","a":1}"#.utf8),
        ]
        for payload in payloads {
            #expect(throws: CodingError.Decoding.self, "\(String(decoding: payload, as: UTF8.self))") {
                _ = try decode(Tagged.self, payload)
            }
        }
    }
}
