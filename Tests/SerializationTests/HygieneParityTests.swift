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

// MARK: - Duplicate-Key First-Wins Fixtures

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct SingleFieldDupFixture: Equatable {
    let a: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SingleFieldDecodableFixture: Decodable, Equatable {
    let a: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct OptionalDupFixture: Equatable {
    let a: Int?
    let b: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct OptionalDecodableFixture: Decodable, Equatable {
    let a: Int?
    let b: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct Wide66PropsFixture: Equatable {
    let p00: Int; let p01: Int; let p02: Int; let p03: Int; let p04: Int; let p05: Int; let p06: Int; let p07: Int
    let p08: Int; let p09: Int; let p10: Int; let p11: Int; let p12: Int; let p13: Int; let p14: Int; let p15: Int
    let p16: Int; let p17: Int; let p18: Int; let p19: Int; let p20: Int; let p21: Int; let p22: Int; let p23: Int
    let p24: Int; let p25: Int; let p26: Int; let p27: Int; let p28: Int; let p29: Int; let p30: Int; let p31: Int
    let p32: Int; let p33: Int; let p34: Int; let p35: Int; let p36: Int; let p37: Int; let p38: Int; let p39: Int
    let p40: Int; let p41: Int; let p42: Int; let p43: Int; let p44: Int; let p45: Int; let p46: Int; let p47: Int
    let p48: Int; let p49: Int; let p50: Int; let p51: Int; let p52: Int; let p53: Int; let p54: Int; let p55: Int
    let p56: Int; let p57: Int; let p58: Int; let p59: Int; let p60: Int; let p61: Int; let p62: Int; let p63: Int
    let p64: Int; let p65: Int
}

// MARK: - SortedKeys Fixtures

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct PureStaticInner: Equatable {
    let z: Int
    let a: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct PureStaticOuter: Equatable {
    let zeta: Int
    @CodingKey("a\"quote")
    let quoteKey: Bool
    let child: PureStaticInner
    let list: [PureStaticInner]
    let alpha: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct MixedWithDict: Equatable {
    let z: Int
    let dynamic: [String: Int]
    let a: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawJSONEmitter: JSONEncodable {
    let raw: String

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeStructFields(count: 2) { s throws(CodingError.Encoding) in
            try s.encode(key: "z") { e throws(CodingError.Encoding) in
                try e.encodeUncheckedRawJSON(Array(raw.utf8).span.bytes)
            }
            try s.encode(key: "a", value: 1)
        }
    }
}

// MARK: - Array Specialization Fixtures

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CommonCodable
private struct HomogeneousArraysStruct: Equatable {
    let u32: [UInt32]
    let uints: [UInt]
    let i16: [Int16]
    let u16: [UInt16]
    let i8: [Int8]
    let bools: [Bool]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct CommonHomogeneousArraysStruct: Equatable {
    let u32: [UInt32]
    let uints: [UInt]
    let i16: [Int16]
    let u16: [UInt16]
    let i8: [Int8]
    let bools: [Bool]
}

// MARK: - Helpers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ColdGenericBox<T: JSONDecodable>: JSONDecodable {
    let value: T
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        Self(value: try T.decode(from: &decoder))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeColdGeneric<T: JSONDecodable>(
    _ type: T.Type,
    from bytes: RawSpan,
    options: NewJSONDecoder.Options = .init()
) throws(CodingError.Decoding) -> T {
    try NewJSONDecoder(options: options).decode(ColdGenericBox<T>.self, from: bytes).value
}

/// Decoder options that accept repeated keys and keep the first occurrence, for the
/// first-wins parity tests (the default refuses repeated keys).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private var firstWinsOptions: NewJSONDecoder.Options {
    .init(rejectsDuplicateKeys: false)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeViaAdaptor<T: Decodable>(_ type: T.Type, from json: String, options: NewJSONDecoder.Options = .init()) throws -> T {
    let prim = try NewJSONDecoder(options: options).decode(JSONPrimitive.self, from: Array(json.utf8).span.bytes)
    let adaptor = AdaptorDecoder(value: prim, decoderContext: .init(userInfo: [:], options: .init()), codingPath: [])
    return try T(from: adaptor)
}

// MARK: - Suite

@Suite("0.2.0 Hygiene & Parity Tests")
struct HygieneParityTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Duplicate-key first-wins parity across NewJSONDecoder, JSONPrimitiveDecoder, cold JSONDecoderProtocol, and AdaptorDecoder")
    func duplicateKeyFirstWinsParity() throws {
        // 1. {"a":1,"a":2} -> a == 1 and {"a":1,"a":"not_an_int"} -> a == 1
        for json in [#"{"a":1,"a":2}"#, #"{"a":1,"a":"not_an_int"}"#] {
            let bytes = Array(json.utf8)

            // Fast concrete JSONParserDecoder path
            let fast = try NewJSONDecoder(options: firstWinsOptions).decode(SingleFieldDupFixture.self, from: bytes.span.bytes)
            #expect(fast.a == 1)

            // Cold generic JSONDecoderProtocol path on JSONParserDecoder
            let coldParser = try decodeColdGeneric(SingleFieldDupFixture.self, from: bytes.span.bytes, options: firstWinsOptions)
            #expect(coldParser.a == 1)

            // JSONPrimitiveDecoder path
            let prim = try NewJSONDecoder(options: firstWinsOptions).decode(JSONPrimitive.self, from: bytes.span.bytes)
            var primDec = JSONPrimitiveDecoder(value: prim, options: firstWinsOptions)
            let fromPrim = try SingleFieldDupFixture.decode(from: &primDec)
            #expect(fromPrim.a == 1)

            // AdaptorDecoder path
            let fromAdaptor = try decodeViaAdaptor(SingleFieldDecodableFixture.self, from: json, options: firstWinsOptions)
            #expect(fromAdaptor.a == 1)
        }

        // 2. Malformed syntax in duplicate still throws across all decoders
        let malformed = #"{"a":1,"a":tru}"#
        let badBytes = Array(malformed.utf8)
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder(options: firstWinsOptions).decode(SingleFieldDupFixture.self, from: badBytes.span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeColdGeneric(SingleFieldDupFixture.self, from: badBytes.span.bytes, options: firstWinsOptions)
        }
        #expect(throws: CodingError.Decoding.self) {
            let prim = try NewJSONDecoder(options: firstWinsOptions).decode(JSONPrimitive.self, from: badBytes.span.bytes)
            var primDec = JSONPrimitiveDecoder(value: prim, options: firstWinsOptions)
            _ = try SingleFieldDupFixture.decode(from: &primDec)
        }
        #expect(throws: (any Error).self) {
            _ = try decodeViaAdaptor(SingleFieldDecodableFixture.self, from: malformed, options: firstWinsOptions)
        }

        // 3. Leading null on optional property is preserved on duplicate non-null value
        for json in [#"{"a":null,"a":2,"b":"ok"}"#, #"{"b":"ok","a":null,"a":"bad"}"#] {
            let bytes = Array(json.utf8)
            let fast = try NewJSONDecoder(options: firstWinsOptions).decode(OptionalDupFixture.self, from: bytes.span.bytes)
            #expect(fast == OptionalDupFixture(a: nil, b: "ok"))

            let cold = try decodeColdGeneric(OptionalDupFixture.self, from: bytes.span.bytes, options: firstWinsOptions)
            #expect(cold == OptionalDupFixture(a: nil, b: "ok"))

            let prim = try NewJSONDecoder(options: firstWinsOptions).decode(JSONPrimitive.self, from: bytes.span.bytes)
            var primDec = JSONPrimitiveDecoder(value: prim, options: firstWinsOptions)
            #expect(try OptionalDupFixture.decode(from: &primDec) == OptionalDupFixture(a: nil, b: "ok"))

            #expect(try decodeViaAdaptor(OptionalDecodableFixture.self, from: json, options: firstWinsOptions) == OptionalDecodableFixture(a: nil, b: "ok"))
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Multi-word _seen0/_seen1 bitmask enforces first-wins for >64-property structs")
    func multiWordSeenBitmask() throws {
        var pairs: [String] = []
        for i in 0..<66 {
            let name = String(format: "p%02d", i)
            pairs.append("\"\(name)\":\(i)")
        }
        // Duplicate p00 (bit 0 of _seen0), p63 (bit 63 of _seen0), p64 (bit 0 of _seen1), p65 (bit 1 of _seen1)
        pairs.append(#""p00":"not_int""#)
        pairs.append(#""p63":9999"#)
        pairs.append(#""p64":"also_not_int""#)
        pairs.append(#""p65":8888"#)
        let json = "{" + pairs.joined(separator: ",") + "}"
        let bytes = Array(json.utf8)

        let decodedFast = try NewJSONDecoder(options: firstWinsOptions).decode(Wide66PropsFixture.self, from: bytes.span.bytes)
        #expect(decodedFast.p00 == 0)
        #expect(decodedFast.p63 == 63)
        #expect(decodedFast.p64 == 64)
        #expect(decodedFast.p65 == 65)

        let decodedCold = try decodeColdGeneric(Wide66PropsFixture.self, from: bytes.span.bytes, options: firstWinsOptions)
        #expect(decodedCold == decodedFast)

        let prim = try NewJSONDecoder(options: firstWinsOptions).decode(JSONPrimitive.self, from: bytes.span.bytes)
        var primDec = JSONPrimitiveDecoder(value: prim, options: firstWinsOptions)
        let decodedPrim = try Wide66PropsFixture.decode(from: &primDec)
        #expect(decodedPrim == decodedFast)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("sortedKeys single-pass for pure static structs and error propagation on invalid raw JSON")
    func sortedKeysSinglePassAndErrorPropagation() throws {
        let obj = PureStaticOuter(
            zeta: 9,
            quoteKey: true,
            child: PureStaticInner(z: 2, a: "in"),
            list: [PureStaticInner(z: 4, a: "x")],
            alpha: "hi"
        )
        // Lexicographical UTF-8 key order: "a\"quote" < "alpha" < "child" < "list" < "zeta"
        let expected = #"{"a\"quote":true,"alpha":"hi","child":{"a":"in","z":2},"list":[{"a":"x","z":4}],"zeta":9}"#

        let sortOpts = NewJSONEncoder.Options(sortedKeys: true)
        let closureOut: String = try NewJSONEncoder(options: sortOpts).encode(obj) { span throws(CodingError.Encoding) in
            span.withUnsafeBytes { String(decoding: $0, as: UTF8.self) }
        }
        #expect(closureOut == expected)

        let ownedOut = try NewJSONEncoder(options: sortOpts).encode(obj)
        let ownedStr = ownedOut.span.bytes.withUnsafeBytes { String(decoding: $0, as: UTF8.self) }
        #expect(ownedStr == expected)

        // Verify pure static struct graph keeps hasPotentiallyUnsortedObject == false
        var opts = sortOpts
        var rootNode = JSONDirectEncoder.CodingPathNode.root
        let hasUnsorted = try withUnsafePointer(to: &opts) { optsPtr throws(CodingError.Encoding) in
            try withUnsafeMutablePointer(to: &rootNode) { rootPtr throws(CodingError.Encoding) in
                var state = JSONDirectEncoder.State(optionsPtr: optsPtr, topCodingPathNode: rootPtr)
                try withUnsafeMutablePointer(to: &state) { statePtr throws(CodingError.Encoding) in
                    var inner = JSONDirectEncoder(statePtr: statePtr)
                    try obj.encode(to: &inner)
                }
                return state.hasPotentiallyUnsortedObject
            }
        }
        #expect(hasUnsorted == false)

        // Dynamic dictionary still triggers post-pass sorting
        let mixed = MixedWithDict(z: 3, dynamic: ["b": 2, "a": 1], a: "ok")
        let mixedStr: String = try NewJSONEncoder(options: sortOpts).encode(mixed) { span throws(CodingError.Encoding) in
            span.withUnsafeBytes { String(decoding: $0, as: UTF8.self) }
        }
        #expect(mixedStr == #"{"a":"ok","dynamic":{"a":1,"b":2},"z":3}"#)

        // Invalid raw JSON in encodeUncheckedRawJSON must throw under sortedKeys: true (never return unsorted bytes)
        let overDeep = String(repeating: "[", count: 550) + String(repeating: "]", count: 550)
        for badRaw in [#"{bad"#, #"{}"# + " trailing", #"{"k":}"#, #""unclosed"#, overDeep] {
            for pretty in [false, true] {
                let opts = NewJSONEncoder.Options(pretty: pretty, sortedKeys: true)
                #expect(throws: CodingError.Encoding.self) {
                    _ = try NewJSONEncoder(options: opts).encode(RawJSONEmitter(raw: badRaw)) { _ in () }
                }
                #expect(throws: CodingError.Encoding.self) {
                    _ = try NewJSONEncoder(options: opts).encode(RawJSONEmitter(raw: badRaw))
                }
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Homogeneous array decode specializations for [UInt32], [UInt], [Int16], [UInt16], [Int8], and [Bool]")
    func homogeneousArraySpecializations() throws {
        // 1. Empty arrays
        let empty = HomogeneousArraysStruct(u32: [], uints: [], i16: [], u16: [], i8: [], bools: [])
        let emptyBytes = try NewJSONEncoder().encode(empty)
        #expect(try NewJSONDecoder().decode(HomogeneousArraysStruct.self, from: emptyBytes.span.bytes) == empty)

        // 2. Small (<=31) and large (>64, multiple 32-element flushes) + boundary values
        let u32Arr: [UInt32] = (0..<80).map { UInt32($0) } + [0, UInt32.max]
        let uintArr: [UInt] = (0..<70).map { UInt($0 * 17) } + [0, UInt.max]
        let i16Arr: [Int16] = [Int16.min, -1, 0, 1, Int16.max] + (0..<70).map { Int16($0 - 35) }
        let u16Arr: [UInt16] = [0, 1, UInt16.max] + (0..<70).map { UInt16($0 * 100) }
        let i8Arr: [Int8] = [Int8.min, -12, 0, 42, Int8.max] + (0..<70).map { Int8(truncatingIfNeeded: $0) }
        let boolArr: [Bool] = (0..<95).map { ($0 % 3) == 0 }

        let sample = HomogeneousArraysStruct(
            u32: u32Arr,
            uints: uintArr,
            i16: i16Arr,
            u16: u16Arr,
            i8: i8Arr,
            bools: boolArr
        )
        let commonSample = CommonHomogeneousArraysStruct(
            u32: u32Arr,
            uints: uintArr,
            i16: i16Arr,
            u16: u16Arr,
            i8: i8Arr,
            bools: boolArr
        )
        for pretty in [false, true] {
            let encoded = try NewJSONEncoder(options: .init(pretty: pretty)).encode(sample)
            let decodedJSON = try NewJSONDecoder().decode(HomogeneousArraysStruct.self, from: encoded.span.bytes)
            #expect(decodedJSON == sample)

            // Also verify CommonDecodable array specialization path
            let decodedCommon = try NewJSONDecoder().decode(CommonHomogeneousArraysStruct.self, from: encoded.span.bytes)
            #expect(decodedCommon == commonSample)
        }

        // Top-level direct array decode & rejection of out-of-range / wrong-type elements
        #expect(try NewJSONDecoder().decode([UInt32].self, from: Array("[1,4294967295]".utf8).span.bytes) == [1, UInt32.max])
        #expect(try NewJSONDecoder().decode([UInt].self, from: Array("[0,42]".utf8).span.bytes) == [0, 42])
        #expect(try NewJSONDecoder().decode([Int16].self, from: Array("[-32768,32767]".utf8).span.bytes) == [Int16.min, Int16.max])
        #expect(try NewJSONDecoder().decode([UInt16].self, from: Array("[0,65535]".utf8).span.bytes) == [0, UInt16.max])
        #expect(try NewJSONDecoder().decode([Int8].self, from: Array("[-128,127]".utf8).span.bytes) == [Int8.min, Int8.max])
        #expect(try NewJSONDecoder().decode([Bool].self, from: Array("[true,false,true]".utf8).span.bytes) == [true, false, true])

        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([UInt32].self, from: Array("[4294967296]".utf8).span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([UInt].self, from: Array("[-1]".utf8).span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([Int16].self, from: Array("[32768]".utf8).span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([UInt16].self, from: Array("[65536]".utf8).span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([Int8].self, from: Array("[128]".utf8).span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([Bool].self, from: Array("[true,1]".utf8).span.bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([Bool].self, from: Array("[true,tru]".utf8).span.bytes)
        }
    }
}
