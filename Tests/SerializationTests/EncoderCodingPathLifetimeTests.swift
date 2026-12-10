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
#if FOUNDATION_FRAMEWORK
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
@testable import SIMDSerialization

// MARK: - Helpers to prevent lifetime hoisting / dead-store elimination

@inline(never)
private func makeTemporaryHeapASCIIKey(_ seed: Int) -> String {
    var s = "temp-ascii-key-"
    s.append(String(repeating: "a", count: 48))
    s.append("-\(seed)")
    return s
}

@inline(never)
private func makeTemporaryHeapNonASCIIKey(_ seed: Int) -> String {
    var s = "café-🚀-temp-"
    s.append(String(repeating: "é", count: 24))
    s.append("-日本語-\(seed)")
    return s
}

@inline(never)
private func makeTemporarySmallASCIIKey(_ seed: Int) -> String {
    "k_\(seed)"
}

@inline(never)
private func makeTemporarySmallNonASCIIKey(_ seed: Int) -> String {
    "é\(seed)🚀"
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@inline(never)
private func churnStackAndHeap() -> UInt8 {
    // Clobber stack space previously used by popped frames (e.g. small String / InlineArray).
    var stackNoise = InlineArray<512, UInt8>(repeating: 0x5A)
    var acc: UInt8 = 0
    for i in 0..<512 {
        stackNoise[i] = UInt8(truncatingIfNeeded: i &+ 0x5A)
        acc &+= stackNoise[i]
    }
    // Allocate and overwrite heap slabs matching typical Swift String storage sizes.
    var slabs: [[UInt8]] = []
    slabs.reserveCapacity(32)
    for size in [32, 48, 64, 80, 96, 112, 128, 160] {
        for _ in 0..<4 {
            slabs.append([UInt8](repeating: 0x5A, count: size))
        }
    }
    for slab in slabs {
        acc &+= slab[0]
    }
    return acc
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@inline(never)
private func encodeKeyFromStackBuffer(
    _ keyText: String,
    to keyEncoder: inout JSONDirectEncoder.DictionaryKeyEncoder
) throws(CodingError.Encoding) {
    let utf8 = Array(keyText.utf8)
    precondition(utf8.count <= 64)
    var buf = InlineArray<64, UInt8>(repeating: 0)
    for i in 0..<utf8.count {
        buf[i] = utf8[i]
    }
    let slice = buf.span.extracting(0..<utf8.count)
    let utf8Span = UTF8Span(unchecked: slice, isKnownASCII: false)
    try keyEncoder.encodeString(utf8Span)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@inline(never)
private func encodeKeyFromTemporaryHeapUTF8Span(
    _ keyText: String,
    to keyEncoder: inout JSONDirectEncoder.DictionaryKeyEncoder
) throws(CodingError.Encoding) {
    let bytes = Array(keyText.utf8)
    let utf8Span = UTF8Span(unchecked: bytes.span, isKnownASCII: false)
    try keyEncoder.encodeString(utf8Span)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EncodeKeyThenFail: JSONEncodable {
    let encodeKeyBody: (inout JSONDirectEncoder.DictionaryKeyEncoder) throws(CodingError.Encoding) -> Void
    let failNested: Bool

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
            try dict.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                try encodeKeyBody(&keyEncoder)
            }, valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                _ = churnStackAndHeap()
                if failNested {
                    try valueEncoder.encodeArray { array throws(CodingError.Encoding) in
                        try array.encode(1.0)
                        try array.encode(Double.nan)
                    }
                } else {
                    try valueEncoder.encode(Double.nan)
                }
            })
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EncodeKeyWithEncodableValue: JSONEncodable {
    struct LegacyPayload: Encodable {
        let ok: Int
    }

    let encodeKeyBody: (inout JSONDirectEncoder.DictionaryKeyEncoder) throws(CodingError.Encoding) -> Void

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
            try dict.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                try encodeKeyBody(&keyEncoder)
            }, valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                _ = churnStackAndHeap()
                // Happy path: JSONDirectEncoder.encode<T: Encodable> reads self.codingPath.toCodingKeys()!
                try valueEncoder.encode(LegacyPayload(ok: 42))
            })
        }
    }
}

private struct LosslessLongKey: Hashable, LosslessStringConvertible {
    let id: Int
    let nonASCII: Bool

    init(id: Int, nonASCII: Bool) {
        self.id = id
        self.nonASCII = nonASCII
    }

    init?(_ description: String) {
        nil
    }

    var description: String {
        if nonASCII {
            return makeTemporaryHeapNonASCIIKey(id)
        } else {
            return makeTemporaryHeapASCIIKey(id)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct StrategyDictEncoder: JSONEncodable {
    let dict: [LosslessLongKey: Double]

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        let strategy = DictionaryCodingStrategy(
            key: LosslessStringCodingStrategy<LosslessLongKey>(),
            value: PassthroughCodingStrategy<Double>()
        )
        try strategy.encode(dict, to: &encoder)
    }
}

private func unicodeScalarStaticString<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T {
    "é"
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ScalarEncodingField: StaticStringEncodingField {
    var staticString: StaticString { unicodeScalarStaticString(StaticString.self) }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func extractStringKeys(_ path: CodingPath?) -> [String] {
    guard let path else { return [] }
    return path.components.compactMap { component in
        if case .stringKey(let key) = component { return key }
        return nil
    }
}

#if FOUNDATION_FRAMEWORK
/// A custom `NSString` subclass whose storage is strictly UTF-16 code units with no contiguous
/// UTF-8 representation (`String.utf8.withContiguousStorageIfAvailable` returns `nil`), forcing
/// `String.utf8Span` onto its foreign-string transcoding path.
private final class ForeignUTF16NSString: NSString {
    private var units: [UInt16] = []

    override init() {
        super.init()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    static func make(_ string: String) -> ForeignUTF16NSString {
        let obj = ForeignUTF16NSString()
        obj.units = Array(string.utf16)
        return obj
    }

    override var length: Int { units.count }

    override func character(at index: Int) -> unichar {
        units[index]
    }
}
#endif

@Suite("Encoder coding path lifetime")
struct EncoderCodingPathLifetimeTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:String) with temporary large ASCII key survives mid-encode error")
    func keyEncoderTemporaryLargeASCIIKey() {
        let expected = makeTemporaryHeapASCIIKey(7)
        let box = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
            try keyEncoder.encodeString(makeTemporaryHeapASCIIKey(7))
        }, failNested: false)

        do {
            _ = try NewJSONEncoder().encode(box)
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [expected])
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:String) with temporary large non-ASCII key survives mid-encode error")
    func keyEncoderTemporaryLargeNonASCIIKey() {
        let expected = makeTemporaryHeapNonASCIIKey(9)
        let box = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
            try keyEncoder.encodeString(makeTemporaryHeapNonASCIIKey(9))
        }, failNested: true)

        do {
            _ = try NewJSONEncoder().encode(box)
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [expected])
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:String) with small inline ASCII and non-ASCII keys survives mid-encode error")
    func keyEncoderSmallInlineStrings() {
        let smallASCII = makeTemporarySmallASCIIKey(42)
        let smallNonASCII = makeTemporarySmallNonASCIIKey(3)
        // Even a persistent small String stored in an outer `let` has inline bytes copied into
        // encodeString's parameter slot; verify both persistent and temporary small strings.
        for expected in [smallASCII, smallNonASCII, "short", "café"] {
            let box = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
                try keyEncoder.encodeString(expected)
            }, failNested: true)

            do {
                _ = try NewJSONEncoder().encode(box)
                Issue.record("Expected NaN encoding error for key \(expected)")
            } catch {
                #expect(extractStringKeys(error.codingPath) == [expected])
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:UTF8Span) from temporary heap buffer survives mid-encode error")
    func keyEncoderTemporaryHeapUTF8Span() {
        let heapExpected = makeTemporaryHeapNonASCIIKey(11)
        let heapBox = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
            try encodeKeyFromTemporaryHeapUTF8Span(heapExpected, to: &keyEncoder)
        }, failNested: false)

        do {
            _ = try NewJSONEncoder().encode(heapBox)
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [heapExpected])
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:UTF8Span) from stack buffer survives mid-encode error")
    func keyEncoderTemporaryStackUTF8Span() {
        let stackExpected = "stack-buffer-key-café-🚀-1234567890"
        let stackBox = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
            try encodeKeyFromStackBuffer(stackExpected, to: &keyEncoder)
        }, failNested: true)

        do {
            _ = try NewJSONEncoder().encode(stackBox)
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [stackExpected])
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:String) happy-path Encodable value reads valid codingPath")
    func keyEncoderHappyPathEncodable() throws {
        let box = EncodeKeyWithEncodableValue { keyEncoder throws(CodingError.Encoding) in
            try keyEncoder.encodeString(makeTemporaryHeapASCIIKey(13))
        }
        let bytes: [UInt8] = try NewJSONEncoder().encode(box) { raw in raw.withUnsafeBytes { Array($0) } }
        let json = String(decoding: bytes, as: UTF8.self)
        #expect(json.contains(makeTemporaryHeapASCIIKey(13)))
        #expect(json.contains(#""ok":42"#))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryCodingStrategy with LosslessStringCodingStrategy preserves codingPath on mid-encode error")
    func losslessStringCodingStrategyKeyLifetime() {
        for nonASCII in [false, true] {
            let key = LosslessLongKey(id: 99, nonASCII: nonASCII)
            let expected = key.description
            let wrapper = StrategyDictEncoder(dict: [key: .nan])
            do {
                _ = try NewJSONEncoder().encode(wrapper)
                Issue.record("Expected NaN encoding error")
            } catch {
                #expect(extractStringKeys(error.codingPath) == [expected])
            }
        }
    }

#if FOUNDATION_FRAMEWORK
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:String) with persistent bridged NSString (including non-contiguous UTF-16 subclass) survives mid-encode error")
    func keyEncoderPersistentBridgedNSString() {
        // Keep every backing NSString AND bridged String alive across the entire encode call.
        // Even when the caller retains the NSString/String, a foreign UTF-16 NSString has no
        // native UTF-8 buffer, so String.utf8Span's backing storage does not outlive encodeString.
        let expectedForeign = "foreign-café-🚀-utf16-key-日本語-0123456789abcdef"
        let foreignNS = ForeignUTF16NSString.make(expectedForeign)
        let foreignBridged: String = foreignNS as String
        #expect(foreignBridged.utf8.withContiguousStorageIfAvailable { _ in true } == nil)

        let utf16Units: [UInt16] = Array("café-🚀-bridged-utf16-key-日本語-0123456789abcdef".utf16)
        let persistentUTF16NS = NSString(characters: utf16Units, length: utf16Units.count)
        let persistentUTF16Bridged: String = persistentUTF16NS as String

        let persistentASCIINS = NSString(format: "bridged-ascii-key-%d-xxxxxxxxxxxxxxxxxxxxxxxxxxxx", 5)
        let persistentASCIIBridged: String = persistentASCIINS as String

        let persistentMutable = NSMutableString(string: "mutable-bridged-café-🚀-key-")
        persistentMutable.append("0123456789abcdef0123456789")
        let persistentMutableBridged: String = persistentMutable as String

        let smallUTF16Units: [UInt16] = Array("é🚀".utf16)
        let smallUTF16NS = NSString(characters: smallUTF16Units, length: smallUTF16Units.count)
        let smallUTF16Bridged: String = smallUTF16NS as String

        let taggedASCII = NSString(format: "k_%d", 42)
        let taggedASCIIBridged: String = taggedASCII as String

        let cases: [(String, () -> String)] = [
            (expectedForeign, { foreignBridged }),
            (String(persistentUTF16Bridged), { persistentUTF16Bridged }),
            (String(persistentASCIIBridged), { persistentASCIIBridged }),
            (String(persistentMutableBridged), { persistentMutableBridged }),
            (String(persistentMutableBridged), { persistentMutable as String }),
            (String(smallUTF16Bridged), { smallUTF16Bridged }),
            (String(taggedASCIIBridged), { taggedASCIIBridged }),
        ]

        withExtendedLifetime((foreignNS, persistentUTF16NS, persistentASCIINS, persistentMutable, smallUTF16NS, taggedASCII, cases)) {
            for (expected, makeKey) in cases {
                let box = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
                    do {
                        try autoreleasepool {
                            try keyEncoder.encodeString(makeKey())
                        }
                    } catch let e as CodingError.Encoding {
                        throw e
                    } catch {
                        Issue.record("Unexpected error: \(error)")
                    }
                }, failNested: true)

                do {
                    _ = try NewJSONEncoder().encode(box)
                    Issue.record("Expected NaN encoding error for bridged key \(expected)")
                } catch let error as CodingError.Encoding {
                    #expect(extractStringKeys(error.codingPath) == [expected])
                } catch {
                    Issue.record("Unexpected error type: \(error)")
                }
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder.encodeString(_:String) with temporary bridged NSString survives mid-encode error")
    func keyEncoderTemporaryBridgedNSString() {
        let expected = "café-🚀-bridged-utf16-key-日本語-0123456789abcdef"
        let utf16Units: [UInt16] = Array(expected.utf16)
        let box = EncodeKeyThenFail(encodeKeyBody: { keyEncoder throws(CodingError.Encoding) in
            let ns = NSString(characters: utf16Units, length: utf16Units.count)
            try keyEncoder.encodeString(ns as String)
        }, failNested: false)

        do {
            _ = try NewJSONEncoder().encode(box)
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [expected])
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryEncoder.encode(key:String, valueEncoder:) with bridged NSString (including foreign UTF-16 subclass) and temporary String")
    func dictionaryEncoderDirectStringKeyLifetime() {
        let expectedForeign = "direct-foreign-café-🚀-utf16-key-日本語-0123456789"
        let expectedTemp = makeTemporaryHeapNonASCIIKey(55)

        struct DirectFail: JSONEncodable {
            let expectedForeign: String
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
                    let bridged: String = ForeignUTF16NSString.make(expectedForeign) as String
                    try dict.encode(key: bridged) { valueEncoder throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        try valueEncoder.encode(Double.nan)
                    }
                }
            }
        }

        struct DirectTempFail: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
                    try dict.encode(key: makeTemporaryHeapNonASCIIKey(55)) { valueEncoder throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        try valueEncoder.encode(Double.nan)
                    }
                }
            }
        }

        do {
            _ = try NewJSONEncoder().encode(DirectFail(expectedForeign: expectedForeign))
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [expectedForeign])
        }

        do {
            _ = try NewJSONEncoder().encode(DirectTempFail())
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == [expectedTemp])
        }
    }
#endif

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryEncoder clears key pointer after encode(key:valueEncoder:) returns so subsequent codingPath reads cannot dangle")
    func dictionaryEncoderClearsKeyAfterReturn() throws {
        struct PostReturnPathRead: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
                    // 1. Temporary heap String key
                    try dict.encode(key: makeTemporaryHeapASCIIKey(1), value: 1)
                    _ = churnStackAndHeap()
                    #expect(extractStringKeys(dict.codingPath) == [])

                    // 2. Temporary Int key via withCodingStringUTF8Span (withUnsafeTemporaryAllocation)
                    try 1234567890123456789.withCodingStringUTF8Span { span throws(CodingError.Encoding) in
                        try dict.encode(key: span, value: 2)
                    }
                    _ = churnStackAndHeap()
                    #expect(extractStringKeys(dict.codingPath) == [])

                    // 3. Single-scalar StaticString EncodingField (stack InlineArray<4, UInt8>)
                    try dict.encode(field: ScalarEncodingField(), value: 3)
                    _ = churnStackAndHeap()
                    #expect(extractStringKeys(dict.codingPath) == [])

                    // 4. Subsequent encodeKey reading keyEncoder.codingPath before writing its own key
                    try dict.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        #expect(extractStringKeys(keyEncoder.codingPath) == [])
                        try keyEncoder.encodeString(makeTemporaryHeapNonASCIIKey(2))
                    }, valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        #expect(extractStringKeys(valueEncoder.codingPath) == [makeTemporaryHeapNonASCIIKey(2)])
                        try valueEncoder.encode(4)
                    })

                    // 5. After encodeKey finishes, key is cleared again
                    _ = churnStackAndHeap()
                    #expect(extractStringKeys(dict.codingPath) == [])
                }
            }
        }

        let bytes: [UInt8] = try NewJSONEncoder().encode(PostReturnPathRead()) { raw in raw.withUnsafeBytes { Array($0) } }
        #expect(!bytes.isEmpty)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryKeyEncoder integer keys preserve decimal key in codingPath on mid-encode error")
    func keyEncoderIntegerKeysCodingPath() {
        struct IntKeyFail: JSONEncodable {
            let useUInt128: Bool
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
                    try dict.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                        if useUInt128 {
                            try keyEncoder.encode(UInt128.max)
                        } else {
                            try keyEncoder.encode(-42)
                        }
                    }, valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        try valueEncoder.encode(Double.nan)
                    })
                }
            }
        }

        do {
            _ = try NewJSONEncoder().encode(IntKeyFail(useUInt128: false))
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == ["-42"])
        }

        do {
            _ = try NewJSONEncoder().encode(IntKeyFail(useUInt128: true))
            Issue.record("Expected NaN encoding error")
        } catch {
            #expect(extractStringKeys(error.codingPath) == ["340282366920938463463374607431768211455"])
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Empty string dictionary keys appear in codingPath for both DictionaryEncoder and DictionaryKeyEncoder")
    func emptyStringDictionaryKeyCodingPath() {
        struct DirectEmptyKeyFail: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
                    try dict.encode(key: "") { valueEncoder throws(CodingError.Encoding) in
                        try valueEncoder.encode(Double.nan)
                    }
                }
            }
        }

        struct KeyEncoderEmptyKeyFail: JSONEncodable {
            let viaSpan: Bool
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
                    try dict.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                        if viaSpan {
                            let empty = ""
                            try keyEncoder.encodeString(empty.utf8Span)
                        } else {
                            try keyEncoder.encodeString("")
                        }
                    }, valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        try valueEncoder.encode(Double.nan)
                    })
                }
            }
        }

        func expectEmptyKeyError<T: JSONEncodable>(_ value: T) {
            do {
                let _: GrowableEncodingBytes = try NewJSONEncoder().encode(value)
                Issue.record("Expected NaN encoding error")
            } catch {
                #expect(extractStringKeys(error.codingPath) == [""])
            }
        }

        expectEmptyKeyError(DirectEmptyKeyFail())
        expectEmptyKeyError(KeyEncoderEmptyKeyFail(viaSpan: false))
        expectEmptyKeyError(KeyEncoderEmptyKeyFail(viaSpan: true))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Nested mixed DictionaryKeyEncoder, DictionaryEncoder, and ArrayEncoder preserve full codingPath on error")
    func nestedMixedCodingPath() {
        let outerKey = makeTemporaryHeapNonASCIIKey(101)
        let midKey = makeTemporaryHeapASCIIKey(102)
        let innerKey = "short_leaf_é"

        struct DeepMixedFail: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { outer throws(CodingError.Encoding) in
                    try outer.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                        try keyEncoder.encodeString(makeTemporaryHeapNonASCIIKey(101))
                    }, valueEncoder: { outerVal throws(CodingError.Encoding) in
                        _ = churnStackAndHeap()
                        try outerVal.encodeDictionary { mid throws(CodingError.Encoding) in
                            try mid.encode(key: makeTemporaryHeapASCIIKey(102)) { midVal throws(CodingError.Encoding) in
                                _ = churnStackAndHeap()
                                try midVal.encodeArray { arr throws(CodingError.Encoding) in
                                    try arr.encode(1)
                                    try arr.encodeElement { elem throws(CodingError.Encoding) in
                                        try elem.encodeDictionary { inner throws(CodingError.Encoding) in
                                            try inner.encodeKey(keyEncoder: { keyEncoder throws(CodingError.Encoding) in
                                                try keyEncoder.encodeString("short_leaf_é")
                                            }, valueEncoder: { innerVal throws(CodingError.Encoding) in
                                                _ = churnStackAndHeap()
                                                try innerVal.encode(Double.infinity)
                                            })
                                        }
                                    }
                                }
                            }
                        }
                    })
                }
            }
        }

        do {
            _ = try NewJSONEncoder().encode(DeepMixedFail())
            Issue.record("Expected infinity encoding error")
        } catch {
            let components = error.codingPath?.components ?? []
            #expect(components.count == 4)
            #expect(extractStringKeys(error.codingPath) == [outerKey, midKey, innerKey])
            if components.count == 4, case .index(let idx) = components[2] {
                #expect(idx == 1)
            } else {
                Issue.record("Expected array index 1 at component 2, got \(components)")
            }
        }
    }
}
