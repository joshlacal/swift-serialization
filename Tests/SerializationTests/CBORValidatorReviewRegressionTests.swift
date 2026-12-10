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
import SIMDSerialization

// Regressions found reviewing the 0.2.0 CBOR engine:
//
// 1. A DAG-CBOR map with a non-ASCII key re-validated every value it contained when
//    it closed, so nested maps cost twice as much per nesting level.
// 2. In the general RFC 8949 profile the validator read one item per map pair
//    instead of two, and never read the item wrapped by a tag.
// 3. A DAG-CBOR decoder with floats switched on accepted half and single precision floats,
//    NaN and infinity, none of which DAG-CBOR allows.

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct NameOnlyRecord: Equatable {
    let name: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawItem: CBOREncodable {
    let bytes: [UInt8]

    func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeRawCBOR(bytes.span.bytes)
    }
}

@Suite("CBOR validator review regressions")
struct CBORValidatorReviewRegressionTests {
    // "é" precomposed (2 bytes) and decomposed (3 bytes): canonically equivalent, different bytes.
    static let nfc: [UInt8] = [0xC3, 0xA9]
    static let nfd: [UInt8] = [0x65, 0xCC, 0x81]

    /// Depth at which the old validator needed seconds (it doubled per level); a linear one needs microseconds.
    static let chainDepth = 26
    static let chainTimeLimit: Duration = .seconds(1)

    private static func text(_ utf8: [UInt8]) -> [UInt8] {
        precondition(utf8.count < 24)
        return [0x60 | UInt8(utf8.count)] + utf8
    }

    /// `depth` single-key maps nested inside each other; the innermost value is unsigned 0.
    private static func chain(depth: Int, key: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        for _ in 0 ..< depth {
            out.append(0xA1)
            out += text(key)
        }
        out.append(0x00)
        return out
    }

    /// Each level is `{"a": <next level>, "é": 0}`: the nested value comes before the non-ASCII key.
    private static func chainBeforeNonASCIIKey(depth: Int) -> [UInt8] {
        var out: [UInt8] = []
        for _ in 0 ..< depth {
            out.append(0xA2)
            out += text([0x61])
        }
        out.append(0x00)
        for _ in 0 ..< depth {
            out += text(nfc)
            out.append(0x00)
        }
        return out
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private static func rfcValidate(_ bytes: [UInt8], _ options: NewCBORDecoder.Options = .rfc8949) throws -> Int {
        try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes, options: options)
    }

    // MARK: - 1. Nested maps with non-ASCII keys

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func validatingNestedNonASCIIKeyMapsDoesNotRevisitValuesPerLevel() throws {
        let bytes = Self.chain(depth: Self.chainDepth, key: Self.nfc)
        var consumed = 0
        let elapsed = try ContinuousClock().measure {
            consumed = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes)
        }
        #expect(consumed == bytes.count)
        #expect(elapsed < Self.chainTimeLimit, "validating \(bytes.count) bytes took \(elapsed)")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func validatingNestedMapsBeforeANonASCIIKeyDoesNotRevisitValuesPerLevel() throws {
        let bytes = Self.chainBeforeNonASCIIKey(depth: Self.chainDepth)
        var consumed = 0
        let elapsed = try ContinuousClock().measure {
            consumed = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes)
        }
        #expect(consumed == bytes.count)
        #expect(elapsed < Self.chainTimeLimit, "validating \(bytes.count) bytes took \(elapsed)")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func decodingNestedNonASCIIKeyMapsDoesNotRevisitValuesPerLevel() throws {
        let bytes = Self.chain(depth: Self.chainDepth, key: Self.nfc)
        var decoded: CBORPrimitive?
        let elapsed = try ContinuousClock().measure {
            decoded = try NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: bytes.span.bytes)
        }
        var expected = CBORPrimitive.unsigned(0)
        for _ in 0 ..< Self.chainDepth {
            expected = .map([(.textString("é"), expected)])
        }
        #expect(decoded == expected)
        #expect(elapsed < Self.chainTimeLimit, "decoding \(bytes.count) bytes took \(elapsed)")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func skippingAnUnknownFieldOfNestedNonASCIIKeyMapsDoesNotRevisitValuesPerLevel() throws {
        // {"é": <chain>, "name": "x"}; "é" (2 bytes) sorts before "name" (4 bytes).
        var bytes: [UInt8] = [0xA2]
        bytes += Self.text(Self.nfc) + Self.chain(depth: Self.chainDepth, key: Self.nfc)
        bytes += Self.text(Array("name".utf8)) + Self.text(Array("x".utf8))
        var decoded: NameOnlyRecord?
        let elapsed = try ContinuousClock().measure {
            decoded = try NewCBORDecoder(options: .dagCBOR).decode(NameOnlyRecord.self, from: bytes.span.bytes)
        }
        #expect(decoded == NameOnlyRecord(name: "x"))
        #expect(elapsed < Self.chainTimeLimit, "decoding \(bytes.count) bytes took \(elapsed)")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func canonicallyEquivalentKeysAreStillRejectedAtEveryNestingLevel() throws {
        // {"é": 1, "e\u{301}": 2}
        let colliding: [UInt8] = [0xA2] + Self.text(Self.nfc) + [0x01] + Self.text(Self.nfd) + [0x02]
        let wrappers: [([UInt8]) -> [UInt8]] = [
            { $0 }, // top level
            { [0x81] + $0 }, // inside an array
            { [0xA1, 0x61, 0x61, 0x81] + $0 }, // inside an array inside an ASCII-key map
            { [0xA1] + Self.text(Self.nfc) + $0 }, // as the value of a non-ASCII key
            { [0xA2, 0x61, 0x61] + $0 + [0x61, 0x62, 0x00] }, // followed by a sibling entry
            { [0x82, 0xA1] + Self.text(Self.nfc) + [0x00] + $0 }, // after a clean non-ASCII map
        ]
        for wrap in wrappers {
            let bytes = wrap(colliding)
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) }
            #expect(throws: (any Error).self) {
                _ = try NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: bytes.span.bytes)
            }
        }

        // More than 16 keys in the nested map: 17 ASCII letters plus the Kelvin sign, which equals "K".
        var wide: [UInt8] = [0xB2]
        for scalar in UInt8(ascii: "A") ... UInt8(ascii: "Q") {
            wide += [0x61, scalar, 0x01]
        }
        wide += Self.text(Array("\u{212A}".utf8)) + [0x01]
        let nestedWide: [UInt8] = [0x81] + wide
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(nestedWide.span.bytes) }
        #expect(throws: (any Error).self) {
            _ = try NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: nestedWide.span.bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func distinctNonASCIIKeysAreAcceptedAtEveryNestingLevel() throws {
        // {"é": [{"é": h'00', "ü": {"é": 0}}], "ü": 42(h'0001')}: byte strings, arrays, a link, nested maps.
        let u: [UInt8] = [0xC3, 0xBC]
        var bytes: [UInt8] = [0xA2]
        bytes += Self.text(Self.nfc) + [0x81, 0xA2]
        bytes += Self.text(Self.nfc) + [0x41, 0x00]
        bytes += Self.text(u) + [0xA1] + Self.text(Self.nfc) + [0x00]
        bytes += Self.text(u) + [0xD8, 0x2A, 0x42, 0x00, 0x01]
        #expect(try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) == bytes.count)
        let decoded = try NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: bytes.span.bytes)
        let reencoded = try NewCBOREncoder(options: .dagCBOR).encode(decoded) { span in
            span.withUnsafeBytes { Array($0) }
        }
        #expect(reencoded == bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func nestingDeeperThanTheInlineFrameBufferStillValidates() throws {
        var unlimited = NewCBORDecoder.Options.dagCBOR
        unlimited.maximumRecursionDepth = .max
        for depth in [1, 29, 30, 31, 32, 59, 60, 61, 64, 65, 66, 130, 131, 500] {
            let arrays = [UInt8](repeating: 0x81, count: depth) + [0x00]
            #expect(try NewCBORDecoder.validateDAGCBOR(arrays.span.bytes, options: unlimited) == arrays.count)
            let maps = Self.chain(depth: depth, key: [0x61])
            #expect(try NewCBORDecoder.validateDAGCBOR(maps.span.bytes, options: unlimited) == maps.count)
            let nonASCIIMaps = Self.chain(depth: depth, key: Self.nfc)
            #expect(try NewCBORDecoder.validateDAGCBOR(nonASCIIMaps.span.bytes, options: unlimited) == nonASCIIMaps.count)
        }
        // The default limit of 64 still applies, and an ordering error below the inline buffer is still found.
        let tooDeep = [UInt8](repeating: 0x81, count: 65) + [0x00]
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(tooDeep.span.bytes) }
        let unsortedAtDepth30 = [UInt8](repeating: 0x81, count: 30) + [0xA2, 0x61, 0x62, 0x00, 0x61, 0x61, 0x00]
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(unsortedAtDepth30.span.bytes) }
    }

    // MARK: - 2. General RFC 8949 profile

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func generalProfileValidatorConsumesKeyAndValueOfEveryMapPair() throws {
        let complete: [[UInt8]] = [
            [0xA1, 0x61, 0x61, 0x01], // {"a": 1}
            [0xA2, 0x61, 0x61, 0x01, 0x61, 0x62, 0x02], // {"a": 1, "b": 2}
            [0xA2, 0x01, 0x02, 0x03, 0x04], // {1: 2, 3: 4}
            [0xA1, 0x61, 0x61, 0xA1, 0x61, 0x62, 0x02], // {"a": {"b": 2}}
            [0xA1, 0xA1, 0x01, 0x02, 0x82, 0x03, 0x04], // {{1: 2}: [3, 4]}
            [0x82, 0xA1, 0x61, 0x61, 0x01, 0x05], // [{"a": 1}, 5]
            [0xBF, 0x61, 0x61, 0xA1, 0x01, 0x02, 0xFF], // {_ "a": {1: 2}}
        ]
        for bytes in complete {
            #expect(try Self.rfcValidate(bytes) == bytes.count, "\(bytes)")
        }
        let truncated: [[UInt8]] = [
            [0xA1, 0x61, 0x61], // one pair declared, value missing
            [0xA2, 0x61, 0x61, 0x01], // two pairs declared, one present
            [0xA2, 0x61, 0x61, 0x01, 0x61, 0x62], // second value missing
            [0x82, 0xA1, 0x61, 0x61, 0x01], // array's second element missing
        ]
        for bytes in truncated {
            #expect(throws: (any Error).self, "\(bytes)") { _ = try Self.rfcValidate(bytes) }
        }
        // Trailing data after a complete map is still reported.
        #expect(throws: (any Error).self) { _ = try Self.rfcValidate([0xA1, 0x61, 0x61, 0x01, 0x00]) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func generalProfileValidatorConsumesTheItemWrappedByATag() throws {
        var onlyTagOne = NewCBORDecoder.Options.rfc8949
        onlyTagOne.tagPolicy = .only(1)
        let complete: [[UInt8]] = [
            [0xC1, 0x00], // 1(0)
            [0xC1, 0xC1, 0x00], // 1(1(0))
            [0x82, 0xC1, 0x05, 0x06], // [1(5), 6]
            [0xC1, 0xA1, 0x61, 0x61, 0x01], // 1({"a": 1})
            [0xA1, 0xC1, 0x00, 0xC1, 0x82, 0x01, 0x02], // {1(0): 1([1, 2])}
            [0x9F, 0xC1, 0x00, 0xFF], // [_ 1(0)]
        ]
        for options in [NewCBORDecoder.Options.rfc8949, onlyTagOne] {
            for bytes in complete {
                #expect(try Self.rfcValidate(bytes, options) == bytes.count, "\(bytes)")
            }
            let truncated: [[UInt8]] = [
                [0xC1], // tag with nothing after it
                [0xC1, 0xC1], // nested tag with nothing after it
                [0x82, 0xC1, 0x05], // array's second element missing after a tagged first
                [0xC1, 0x61], // tagged text string cut short
            ]
            for bytes in truncated {
                #expect(throws: (any Error).self, "\(bytes)") { _ = try Self.rfcValidate(bytes, options) }
            }
        }
        // The tag counts as one nesting level around its content.
        var twoLevels = NewCBORDecoder.Options.rfc8949
        twoLevels.maximumRecursionDepth = 2
        #expect(try Self.rfcValidate([0xC1, 0x81, 0x00], twoLevels) == 3)
        #expect(throws: (any Error).self) { _ = try Self.rfcValidate([0xC1, 0x81, 0x81, 0x00], twoLevels) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func generalProfileRawItemsMustBeCompleteBeforeTheyAreForwarded() throws {
        func encode(_ bytes: [UInt8]) throws -> [UInt8] {
            try NewCBOREncoder(options: .rfc8949).encode(RawItem(bytes: bytes)) { span in
                span.withUnsafeBytes { Array($0) }
            }
        }
        for complete in [[0xA2, 0x61, 0x61, 0x01, 0x61, 0x62, 0x02], [0xC1, 0x00], [0xC1, 0xA1, 0x01, 0x02]] as [[UInt8]] {
            #expect(try encode(complete) == complete, "\(complete)")
        }
        for truncated in [[0xA1, 0x61, 0x61], [0xC1], [0xA2, 0x61, 0x61, 0x01]] as [[UInt8]] {
            #expect(throws: (any Error).self, "\(truncated)") { _ = try encode(truncated) }
        }
    }

    // MARK: - 3. Floats under the DAG-CBOR profile

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func dagProfileWithFloatsEnabledAcceptsOnlyFinite64BitFloats() throws {
        var dagWithFloats = NewCBORDecoder.Options.dagCBOR
        dagWithFloats.disallowFloats = false
        let onePointFive: [UInt8] = [0xFB, 0x3F, 0xF8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00]
        #expect(try NewCBORDecoder.validateDAGCBOR(onePointFive.span.bytes, options: dagWithFloats) == 9)
        #expect(try NewCBORDecoder(options: dagWithFloats).decode(Double.self, from: onePointFive.span.bytes) == 1.5)
        #expect(try NewCBORDecoder(options: dagWithFloats).decode(CBORPrimitive.self, from: onePointFive.span.bytes) == .float(1.5))

        let notAllowed: [[UInt8]] = [
            [0xF9, 0x3E, 0x00], // 1.5 as a half
            [0xFA, 0x3F, 0xC0, 0x00, 0x00], // 1.5 as a single
            [0xFB, 0x7F, 0xF8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], // NaN
            [0xFB, 0x7F, 0xF0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], // +infinity
            [0xFB, 0xFF, 0xF0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00], // -infinity
        ]
        for bytes in notAllowed {
            #expect(throws: (any Error).self, "\(bytes)") {
                _ = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes, options: dagWithFloats)
            }
            #expect(throws: (any Error).self, "\(bytes)") {
                _ = try NewCBORDecoder(options: dagWithFloats).decode(Double.self, from: bytes.span.bytes)
            }
            #expect(throws: (any Error).self, "\(bytes)") {
                _ = try NewCBORDecoder(options: dagWithFloats).decode(CBORPrimitive.self, from: bytes.span.bytes)
            }
            // The general profile still reads every float width.
            #expect(try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes, options: .rfc8949) == bytes.count)
            _ = try NewCBORDecoder(options: .rfc8949).decode(Double.self, from: bytes.span.bytes)
        }
    }
}
