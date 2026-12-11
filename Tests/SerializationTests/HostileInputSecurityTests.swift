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

// Hostile-input and memory-safety regressions from a security review modelled on the
// orjson advisories (persistent key caches, unchecked buffer growth, unbounded recursion).
//
// 1. CBOR encode: a caller that catches a failed map entry, array element or nested container
//    and keeps encoding must not leave partial bytes behind. Before the fix the DAG-CBOR
//    canonical reorder copied whole uninitialized scratch memory into the output.
// 2. CBOR encode: `_beginCanonicalMap` must always reserve the header it writes, whatever the
//    payload hint, and `encodeTaggedBytes` counts toward the depth limit like `encodeTag`.
// 3. CBOR decode: declared container counts are hints, so nested headers cannot reserve
//    depth x count x stride bytes up front, and the tree decoder's key filter is linear.
// 4. Seeded fuzzing: generated DAG-CBOR documents, every truncation, random mutations and a
//    corpus of hostile headers must be refused or round-trip exactly, never crash. Run this
//    suite under `swift test --sanitize=address` to also catch out-of-bounds access.
// 5. JSON decode: `maximumRecursionDepth` is a caller option, honoured by the parser, the
//    skip path and JSONPrimitiveDecoder, and objects that repeat a key are refused by default
//    (`rejectsDuplicateKeys`), including objects the decoded type skips.

import Testing
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
import SIMDSerialization

// MARK: - Deterministic RNG

private struct HostileXorShift64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

/// Reference type so encode closures can draw from one deterministic stream.
private final class HostileFuzzSource {
    var rng: HostileXorShift64
    init(seed: UInt64) { rng = HostileXorShift64(state: seed) }

    func int(_ n: Int) -> Int { Int.random(in: 0..<n, using: &rng) }
    func chance(_ oneIn: Int) -> Bool { int(oneIn) == 0 }
    func bytes(_ n: Int) -> [UInt8] { (0..<n).map { _ in UInt8(truncatingIfNeeded: rng.next()) } }
    func word() -> UInt64 { rng.next() }
}

// MARK: - Helpers

private final class HostileStackBox<T>: @unchecked Sendable {
    var value: T?
}

/// JSON nesting is refused at depth 512, and debug-build frames for that many levels overflow a
/// test worker's default stack, so deep JSON inputs run on a thread with a large stack.
private func hostileOnLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = HostileStackBox<T>()
    let done = DispatchSemaphore(value: 0)
    let thread = Thread {
        box.value = body()
        done.signal()
    }
    thread.stackSize = 256 << 20
    thread.start()
    done.wait()
    return box.value!
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func dagBytes(_ value: some CBOREncodable) throws(CodingError.Encoding) -> [UInt8] {
    let out = try NewCBOREncoder(options: .dagCBOR).encode(value)
    return out.span.withUnsafeBufferPointer { Array($0) }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func dagDecode(_ bytes: [UInt8]) -> CBORPrimitive? {
    try? NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: bytes.span.bytes)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func dagValidates(_ bytes: [UInt8]) -> Bool {
    (try? NewCBORDecoder.validateDAGCBOR(bytes.span.bytes)) == bytes.count
}

private func hex(_ bytes: [UInt8]) -> String {
    let digits: [Character] = Array("0123456789abcdef")
    var out = ""
    for b in bytes.prefix(96) {
        out.append(digits[Int(b >> 4)])
        out.append(digits[Int(b & 0x0F)])
    }
    if bytes.count > 96 { out += "... (\(bytes.count) bytes)" }
    return out
}

/// Fixed-width decimal without Foundation, so keys of one length stay in DAG order.
private func zeroPadded(_ value: Int, width: Int) -> String {
    let s = String(value)
    return String(repeating: "0", count: Swift.max(0, width - s.count)) + s
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct HostileNameOnly: Equatable {
    let name: String
}

// MARK: - DAG-CBOR value generator

private enum HostileDAGGen {
    static let integerEdges: [UInt64] = [
        0, 1, 23, 24, 255, 256, 65_535, 65_536, 4_294_967_295, 4_294_967_296, UInt64(Int64.max), UInt64.max,
    ]
    static let textPool: [String] = [
        "", "a", "name", "\u{E9}", "\u{65}\u{301}", "\u{65E5}\u{672C}", "\u{1F680}", "\u{0}", "\"", "\\",
        String(repeating: "x", count: 30), String(repeating: "y", count: 300),
    ]

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    static func integer(_ f: HostileFuzzSource) -> UInt64 {
        f.chance(2) ? integerEdges[f.int(integerEdges.count)] : f.word() >> UInt64(f.int(64))
    }

    /// Distinct text keys for a map with `count` entries. Some are long so a reordered map body
    /// exceeds the encoder's 1 KiB stack scratch and takes the heap path.
    static func keys(_ count: Int, _ f: HostileFuzzSource) -> [String] {
        (0..<count).map { i in "k\(i)" + (f.chance(8) ? String(repeating: "z", count: 700) : "") }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    static func value(_ f: HostileFuzzSource, depth: Int) -> CBORPrimitive {
        switch f.int(depth >= 5 ? 7 : 9) {
        case 0: return .unsigned(integer(f))
        case 1: return .negative(integer(f))
        case 2: return .byteString(f.bytes(f.chance(10) ? 300 : f.int(40)))
        case 3: return .textString(textPool[f.int(textPool.count)])
        case 4: return .bool(f.chance(2))
        case 5: return .null
        case 6: return .tagged(tag: 42, value: .byteString([0x00] + f.bytes(1 + f.int(40))))
        case 7: return .array((0..<f.int(6)).map { _ in value(f, depth: depth + 1) })
        default:
            let ks = keys(f.int(6), f)
            return .map(ks.map { (key: CBORPrimitive.textString($0), value: value(f, depth: depth + 1)) })
        }
    }
}

// MARK: - Encoder that injects caught failures

/// Encodes `value` like `CBORPrimitive.encode(to:)`, but between real elements and entries it
/// starts encodes that fail part-way and catches them. The output must equal the clean encoding.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct CaughtFailureEncoding: CBOREncodable {
    let value: CBORPrimitive
    let source: HostileFuzzSource

    func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
        let source = self.source
        switch value {
        case .array(let items):
            try encoder.encodeArray(elementCount: nil) { a throws(CodingError.Encoding) in
                for index in 0...items.count {
                    while source.chance(3) {
                        let kind = source.int(5)
                        if kind == 4 {
                            do { try a.encode(Double.nan) } catch {}
                            continue
                        }
                        do {
                            try a.encodeElement { e throws(CodingError.Encoding) in
                                switch kind {
                                case 0:
                                    // DAG-CBOR refuses floats before writing anything.
                                    try e.encode(Double.nan)
                                case 1:
                                    try e.encodeArray(elementCount: nil) { inner throws(CodingError.Encoding) in
                                        try inner.encode(1 as Int)
                                        try inner.encode(String(repeating: "p", count: 40))
                                        try inner.encode(1.5 as Double)
                                    }
                                case 2:
                                    // Duplicate keys: refused when the nested map closes.
                                    try e.encodeDictionary(elementCount: nil) { m throws(CodingError.Encoding) in
                                        try m.encode(key: "b", value: 1 as Int)
                                        try m.encode(key: "a", value: 2 as Int)
                                        try m.encode(key: "a", value: 3 as Int)
                                    }
                                default:
                                    // A declared count needing a 9-byte header, then a refused item.
                                    try e.encodeArray(elementCount: 1 << 32) { inner throws(CodingError.Encoding) in
                                        try inner.encode(true)
                                        try inner.encode(Double.infinity)
                                    }
                                }
                            }
                        } catch {}
                    }
                    guard index < items.count else { break }
                    let item = items[index]
                    try a.encodeElement { e throws(CodingError.Encoding) in
                        try CaughtFailureEncoding(value: item, source: source).encode(to: &e)
                    }
                }
            }
        case .map(let pairs):
            var textPairs: [(key: String, value: CBORPrimitive)] = []
            for pair in pairs {
                if case .textString(let key) = pair.key { textPairs.append((key: key, value: pair.value)) }
            }
            // Write entries out of order half the time so the canonical reorder runs.
            if source.chance(2) { textPairs.reverse() }
            let realKeys = textPairs.map(\.key)
            try encoder.encodeDictionary(elementCount: nil) { d throws(CodingError.Encoding) in
                for index in 0...textPairs.count {
                    while source.chance(3) {
                        let kind = source.int(4)
                        // Reusing a real key checks that a dropped entry leaves no record behind.
                        let failingKey: String
                        if !realKeys.isEmpty && source.chance(2) {
                            failingKey = realKeys[source.int(realKeys.count)]
                        } else {
                            failingKey = String(repeating: "f", count: source.chance(2) ? 700 : 3)
                        }
                        do {
                            if kind == 3 {
                                try d.encodeKey { k throws(CodingError.Encoding) in
                                    try k.encodeString(failingKey)
                                } valueEncoder: { v throws(CodingError.Encoding) in
                                    try v.encode(Double.nan)
                                }
                            } else {
                                try d.encode(key: failingKey) { v throws(CodingError.Encoding) in
                                    switch kind {
                                    case 0:
                                        try v.encode(Double.nan)
                                    case 1:
                                        try v.encodeArray(elementCount: nil) { inner throws(CodingError.Encoding) in
                                            try inner.encode(7 as Int)
                                            try inner.encode(-1.0 as Double)
                                        }
                                    default:
                                        try v.encodeDictionary(elementCount: nil) { m throws(CodingError.Encoding) in
                                            try m.encode(key: "y", value: 1 as Int)
                                            try m.encode(key: "x", value: 2 as Int)
                                            try m.encode(key: "y", value: 3 as Int)
                                        }
                                    }
                                }
                            }
                        } catch {}
                    }
                    guard index < textPairs.count else { break }
                    let pair = textPairs[index]
                    try d.encode(key: pair.key) { v throws(CodingError.Encoding) in
                        try CaughtFailureEncoding(value: pair.value, source: source).encode(to: &v)
                    }
                }
            }
        default:
            try value.encode(to: &encoder)
        }
    }
}

/// Wraps a CID-shaped link in `depth` single-element arrays.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct NestedTaggedBytes: CBOREncodable {
    let depth: Int

    func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
        if depth == 0 {
            let cid: [UInt8] = [0x01, 0x71, 0x12, 0x20] + [UInt8](repeating: 0xAB, count: 32)
            try encoder.encodeTaggedBytes(tag: 42, prefixByte: 0x00, cid)
            return
        }
        let next = NestedTaggedBytes(depth: depth - 1)
        try encoder.encodeArray(elementCount: 1) { a throws(CodingError.Encoding) in
            try a.encode(next)
        }
    }
}

// MARK: - CBOR encoder regressions

@Suite("CBOR encoder hostile-use regressions")
struct CBOREncoderHostileUseTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func caughtMapEntryFailureLeavesNoBytes() throws {
        // A key long enough that leftover bytes would be obvious, refused value, then a key that
        // sorts first so the canonical reorder runs.
        let longKey = String(repeating: "z", count: 600)
        let out = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
            try enc.encodeDictionary(elementCount: nil) { d throws(CodingError.Encoding) in
                try d.encode(key: "b", value: 1 as Int)
                do {
                    try d.encode(key: longKey) { v throws(CodingError.Encoding) in
                        try v.encode(Double.nan)
                    }
                } catch {}
                try d.encode(key: "a", value: 2 as Int)
            }
        }
        let bytes = out.span.withUnsafeBufferPointer { Array($0) }
        #expect(bytes == [0xA2, 0x61, 0x61, 0x02, 0x61, 0x62, 0x01], "got \(hex(bytes))")
        #expect(dagValidates(bytes))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func caughtKeyEncoderFailureLeavesNoBytes() throws {
        let out = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
            try enc.encodeDictionary(elementCount: nil) { d throws(CodingError.Encoding) in
                try d.encode(key: "b", value: 1 as Int)
                do {
                    try d.encodeKey { k throws(CodingError.Encoding) in
                        try k.encodeString(String(repeating: "q", count: 2_000))
                    } valueEncoder: { v throws(CodingError.Encoding) in
                        try v.encode(Double.nan)
                    }
                } catch {}
                try d.encode(key: "a", value: 2 as Int)
            }
        }
        let bytes = out.span.withUnsafeBufferPointer { Array($0) }
        #expect(bytes == [0xA2, 0x61, 0x61, 0x02, 0x61, 0x62, 0x01], "got \(hex(bytes))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func caughtNestedContainerFailureLeavesNoHeader() throws {
        // Both profiles, with floats refused so the inner failure happens after the nested
        // header (9 bytes for the declared count) and one element are already written.
        let profiles = [NewCBOREncoder.Options.dagCBOR, NewCBOREncoder.Options(profile: .rfc8949, disallowFloats: true)]
        for options in profiles {
            let out = try NewCBOREncoder(options: options).withEncoder { enc throws(CodingError.Encoding) in
                try enc.encodeArray(elementCount: 1) { a throws(CodingError.Encoding) in
                    do {
                        try a.encodeElement { e throws(CodingError.Encoding) in
                            try e.encodeArray(elementCount: 1 << 32) { inner throws(CodingError.Encoding) in
                                try inner.encode(true)
                                try inner.encodeElement { ie throws(CodingError.Encoding) in
                                    try ie.encodeArray(elementCount: nil) { deeper throws(CodingError.Encoding) in
                                        try deeper.encode(String(repeating: "d", count: 40))
                                        try deeper.encode(Double.nan)
                                    }
                                }
                            }
                        }
                    } catch {}
                    try a.encode(5 as Int)
                }
            }
            let bytes = out.span.withUnsafeBufferPointer { Array($0) }
            #expect(bytes == [0x81, 0x05], "got \(hex(bytes))")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func canonicalMapCapacityHintCannotShrinkTheHeaderReservation() throws {
        // Fill the buffer to exactly its capacity, then ask for a header with a hint that would
        // wrap the reservation negative. Before the fix the 9-byte header was written past the
        // end of the allocation (or through a nil pointer on an empty buffer).
        for prefix in [0, 1, 509, 1_000] {
            let out = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
                if prefix > 0 {
                    try enc.encodeBytes([UInt8](repeating: 0, count: prefix))
                }
                try enc._withCanonicalMap(count: 1 << 32, estimatedCapacity: .max) { _ throws(CodingError.Encoding) in }
            }
            let bytes = out.span.withUnsafeBufferPointer { Array($0) }
            let header: [UInt8] = [0xBB, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00]
            #expect(Array(bytes.suffix(9)) == header, "prefix \(prefix): got \(hex(Array(bytes.suffix(16))))")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func taggedBytesCountTowardTheDepthLimitLikeTheDecoder() throws {
        let ok = try dagBytes(NestedTaggedBytes(depth: 63))
        #expect(dagValidates(ok))
        #expect(dagDecode(ok) != nil)
        #expect(throws: CodingError.Encoding.self) {
            _ = try dagBytes(NestedTaggedBytes(depth: 64))
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Seeded: caught failures anywhere in a document leave exactly the clean encoding")
    func caughtFailuresMatchCleanEncoding() throws {
        let f = HostileFuzzSource(seed: 0x9E37_79B9_7F4A_7C15)
        var mismatches: [String] = []
        var injected = 0
        for _ in 0..<1_500 {
            let value = HostileDAGGen.value(f, depth: 0)
            let expected = try dagBytes(value)
            let before = f.word()
            let noisy = try dagBytes(CaughtFailureEncoding(value: value, source: f))
            if f.word() != before { injected += 1 }
            if noisy != expected && mismatches.count < 5 {
                mismatches.append("expected \(hex(expected))\n     got \(hex(noisy))")
            }
            if !dagValidates(noisy) && mismatches.count < 5 {
                mismatches.append("output does not validate: \(hex(noisy))")
            }
        }
        #expect(mismatches.isEmpty, "\(mismatches.joined(separator: "\n"))")
        #expect(injected > 0)
    }
}

// MARK: - CBOR decoder regressions

@Suite("CBOR decoder hostile-input regressions")
struct CBORDecoderHostileInputTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func nestedDeclaredCountsAreRefusedWithoutTrustingThem() throws {
        // 60 nested arrays each declaring 1,000,000 elements over a 200 KB tail. Each level once
        // reserved min(count, remaining bytes) elements up front, all live at the same time.
        var bytes: [UInt8] = []
        for _ in 0..<60 { bytes += [0x9A, 0x00, 0x0F, 0x42, 0x40] }
        bytes += [UInt8](repeating: 0x00, count: 200_000)
        #expect(throws: (any Error).self) {
            _ = try NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: bytes.span.bytes)
        }
        #expect(throws: (any Error).self) {
            _ = try NewCBORDecoder(options: .dagCBOR).decode([[CBORPrimitive]].self, from: bytes.span.bytes)
        }
        #expect(!dagValidates(bytes))

        // A typed array that declares far more records than it holds.
        var records: [UInt8] = [0x9A, 0x00, 0x0F, 0x42, 0x40]
        records += [UInt8](repeating: 0xA0, count: 100_000)
        #expect(throws: (any Error).self) {
            _ = try NewCBORDecoder(options: .dagCBOR).decode([HostileNameOnly].self, from: records.span.bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func treeDecoderKeyFilterIsLinear() throws {
        // {"name": "x", "k00000": 0, ..., "k49999": 0}: "name" is shorter, so it sorts first.
        let n = 50_000
        let total = n + 1
        var bytes: [UInt8] = [0xB9, UInt8(total >> 8), UInt8(total & 0xFF)]
        bytes += [0x64] + Array("name".utf8) + [0x61, 0x78]
        for i in 0..<n {
            bytes += [0x66, 0x6B] + Array(zeroPadded(i, width: 5).utf8) + [0x00]
        }
        let tree = try NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: bytes.span.bytes)
        var decoded: HostileNameOnly?
        let elapsed = try ContinuousClock().measure {
            var dec = CBORPrimitiveDecoder(value: tree, options: .dagCBOR)
            decoded = try HostileNameOnly.decode(from: &dec)
        }
        #expect(decoded == HostileNameOnly(name: "x"))
        // The quadratic filter needed ~1.25e9 string comparisons here.
        #expect(elapsed < .seconds(5), "decoding took \(elapsed)")
    }

    /// Inputs no DAG-CBOR decoder may accept.
    static func hostileDAGInputs() -> [(name: String, bytes: [UInt8])] {
        var out: [(name: String, bytes: [UInt8])] = []
        for major: UInt8 in [0x40, 0x60, 0x80, 0xA0] {
            out.append(("major \(major >> 5) length UInt64.max", [major | 27] + [UInt8](repeating: 0xFF, count: 8)))
            out.append(("major \(major >> 5) length Int64.max", [major | 27, 0x7F] + [UInt8](repeating: 0xFF, count: 7)))
            out.append(("major \(major >> 5) length 2^32", [major | 27, 0, 0, 0, 1, 0, 0, 0, 0]))
            out.append(("major \(major >> 5) length UInt32.max", [major | 26, 0xFF, 0xFF, 0xFF, 0xFF]))
            out.append(("major \(major >> 5) length 1M, short tail", [major | 26, 0x00, 0x0F, 0x42, 0x40] + [UInt8](repeating: 0, count: 1_000)))
            out.append(("major \(major >> 5) indefinite", [major | 31, 0x00, 0xFF]))
            out.append(("major \(major >> 5) reserved info 28", [major | 28]))
        }
        out.append(("100k nested arrays", [UInt8](repeating: 0x81, count: 100_000) + [0x00]))
        out.append(("100k unterminated arrays", [UInt8](repeating: 0x81, count: 100_000)))
        var maps: [UInt8] = []
        for _ in 0..<50_000 { maps += [0xA1, 0x61, 0x61] }
        out.append(("50k nested maps", maps + [0x00]))
        var tags: [UInt8] = []
        for _ in 0..<50_000 { tags += [0xD8, 0x2A] }
        out.append(("50k nested tag 42", tags + [0x42, 0x00, 0x01]))
        out.append(("10k indefinite arrays", [UInt8](repeating: 0x9F, count: 10_000)))
        out.append(("duplicate keys", [0xA2, 0x61, 0x61, 0x00, 0x61, 0x61, 0x01]))
        out.append(("unsorted keys", [0xA2, 0x61, 0x62, 0x00, 0x61, 0x61, 0x01]))
        out.append(("non-text key", [0xA1, 0x01, 0x02]))
        out.append(("non-minimal integer", [0x18, 0x05]))
        out.append(("float64", [0xFB, 0x3F, 0xF8, 0, 0, 0, 0, 0, 0]))
        out.append(("half NaN", [0xF9, 0x7E, 0x00]))
        out.append(("undefined", [0xF7]))
        out.append(("tag 42 over non-bytes", [0xD8, 0x2A, 0x61, 0x61]))
        out.append(("tag 42 without multibase prefix", [0xD8, 0x2A, 0x42, 0x01, 0x02]))
        out.append(("tag other than 42", [0xC1, 0x00]))
        out.append(("invalid UTF-8", [0x62, 0xC3, 0x28]))
        out.append(("overlong UTF-8", [0x62, 0xC0, 0xAF]))
        out.append(("encoded surrogate", [0x63, 0xED, 0xA0, 0x80]))
        out.append(("lone break", [0xFF]))
        out.append(("trailing bytes", [0x00, 0x00]))
        out.append(("empty", []))
        var nested: [UInt8] = []
        for _ in 0..<60 { nested += [0x9A, 0x00, 0x0F, 0x42, 0x40] }
        out.append(("nested declared counts", nested + [UInt8](repeating: 0x00, count: 50_000)))
        return out
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Hostile headers, deep nesting and DAG violations are refused on every decode path")
    func hostileCorpusIsRefused() {
        var accepted: [String] = []
        for (name, bytes) in Self.hostileDAGInputs() {
            if dagValidates(bytes) { accepted.append("validateDAGCBOR accepted \(name)") }
            if dagDecode(bytes) != nil { accepted.append("decode(CBORPrimitive) accepted \(name)") }
            if (try? NewCBORDecoder(options: .dagCBOR).decode([CBORPrimitive].self, from: bytes.span.bytes)) != nil {
                accepted.append("decode([CBORPrimitive]) accepted \(name)")
            }
            if (try? NewCBORDecoder(options: .dagCBOR).decode([String: CBORPrimitive].self, from: bytes.span.bytes)) != nil {
                accepted.append("decode([String: CBORPrimitive]) accepted \(name)")
            }
            if (try? NewCBORDecoder(options: .dagCBOR).decode(HostileNameOnly.self, from: bytes.span.bytes)) != nil {
                accepted.append("decode(struct) accepted \(name)")
            }
            // The general profile accepts some of these; it only has to stay memory-safe.
            _ = try? NewCBORDecoder(options: .rfc8949).decode(CBORPrimitive.self, from: bytes.span.bytes)
            _ = try? NewCBORDecoder.validateDAGCBOR(bytes.span.bytes, options: .rfc8949)
        }
        #expect(accepted.isEmpty, "\(accepted.joined(separator: "\n"))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Seeded: generated documents round-trip, every truncation is refused, mutations agree")
    func seededDocumentsTruncationsAndMutations() throws {
        let f = HostileFuzzSource(seed: 0xD1B5_4A32_D192_ED03)
        var problems: [String] = []
        func note(_ message: @autoclosure () -> String) {
            if problems.count < 8 { problems.append(message()) }
        }
        var acceptedMutations = 0
        let mutationBytes: [UInt8] = [
            0x00, 0x01, 0x17, 0x18, 0x19, 0x1A, 0x1B, 0x1C, 0x1F, 0x20, 0x40, 0x5B, 0x5F, 0x60, 0x7B, 0x7F,
            0x80, 0x9B, 0x9F, 0xA0, 0xBB, 0xBF, 0xC1, 0xD8, 0x2A, 0xF4, 0xF5, 0xF6, 0xF7, 0xF9, 0xFB, 0xFF,
            0xC3, 0xA9, 0xED, 0xA0,
        ]

        for iteration in 0..<3_000 {
            let value = HostileDAGGen.value(f, depth: 0)
            let doc = try dagBytes(value)

            // Generated documents are valid and round-trip byte for byte.
            if !dagValidates(doc) { note("valid document refused by validator: \(hex(doc))") }
            if let decoded = dagDecode(doc) {
                if (try? dagBytes(decoded)) != doc { note("round trip changed bytes: \(hex(doc))") }
            } else {
                note("valid document refused by decoder: \(hex(doc))")
            }

            // CBOR items are self-delimiting: no proper prefix is a complete document.
            if iteration < 300 {
                for cut in 0..<doc.count {
                    let prefix = Array(doc[0..<cut])
                    if dagValidates(prefix) { note("validator accepted truncation \(cut)/\(doc.count): \(hex(doc))") }
                    if dagDecode(prefix) != nil { note("decoder accepted truncation \(cut)/\(doc.count): \(hex(doc))") }
                }
            }

            // Random mutations: the validator and the decoder must agree, and anything accepted
            // must already be canonical.
            var mutated = doc
            for _ in 0..<(1 + f.int(3)) where !mutated.isEmpty {
                let i = f.int(mutated.count)
                switch f.int(5) {
                case 0: mutated.remove(at: i)
                case 1: mutated.insert(mutationBytes[f.int(mutationBytes.count)], at: i)
                case 2: mutated[i] = mutationBytes[f.int(mutationBytes.count)]
                case 3: mutated[i] ^= UInt8(1 << f.int(8))
                default: mutated.removeSubrange(i..<Swift.min(mutated.count, i + 1 + f.int(8)))
                }
            }
            let validated = dagValidates(mutated)
            let decoded = dagDecode(mutated)
            if validated != (decoded != nil) {
                note("validator \(validated) vs decoder \(decoded != nil): \(hex(mutated))")
            }
            if let decoded {
                acceptedMutations += 1
                if (try? dagBytes(decoded)) != mutated { note("accepted non-canonical mutation: \(hex(mutated))") }
            }
            _ = try? NewCBORDecoder(options: .rfc8949).decode(CBORPrimitive.self, from: mutated.span.bytes)
            _ = try? NewCBORDecoder(options: .dagCBOR).decode([String: CBORPrimitive].self, from: mutated.span.bytes)
            _ = try? NewCBORDecoder(options: .dagCBOR).decode(HostileNameOnly.self, from: mutated.span.bytes)
        }
        #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
        // Positive control: some mutations still produce valid documents.
        #expect(acceptedMutations > 0)
    }
}

// MARK: - JSON decoder hostile inputs

@Suite("JSON decoder hostile-input regressions")
struct JSONDecoderHostileInputTests {
    static func hostileJSONInputs() -> [(name: String, bytes: [UInt8])] {
        var out: [(name: String, bytes: [UInt8])] = []
        out.append(("100k open arrays", [UInt8](repeating: UInt8(ascii: "["), count: 100_000)))
        out.append(("100k nested arrays", [UInt8](repeating: UInt8(ascii: "["), count: 100_000) + [UInt8](repeating: UInt8(ascii: "]"), count: 100_000)))
        var objects: [UInt8] = []
        for _ in 0..<50_000 { objects += Array(#"{"a":"#.utf8) }
        out.append(("50k open objects", objects))
        out.append(("invalid UTF-8 in string", [0x22, 0xC3, 0x28, 0x22]))
        out.append(("overlong UTF-8 in string", [0x22, 0xC0, 0xAF, 0x22]))
        out.append(("lone surrogate escape", Array(#""\uD800""#.utf8)))
        out.append(("truncated escape", Array(#""\u12"#.utf8)))
        out.append(("unterminated string", Array(#""abc"#.utf8)))
        out.append(("control character", [0x22, 0x01, 0x22]))
        out.append(("leading zero", Array("01".utf8)))
        out.append(("bare minus", Array("-".utf8)))
        out.append(("exponent without digits", Array("1e".utf8)))
        out.append(("NaN literal", Array("NaN".utf8)))
        out.append(("trailing garbage", Array("1 2".utf8)))
        out.append(("lone comma", Array(",".utf8)))
        out.append(("empty", []))
        return out
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Hostile JSON is refused on every decode path")
    func hostileJSONIsRefused() {
        let accepted = hostileOnLargeStack { () -> [String] in
            var accepted: [String] = []
            for (name, bytes) in Self.hostileJSONInputs() {
                if (try? NewJSONDecoder().decode(JSONPrimitive.self, from: bytes.span.bytes)) != nil {
                    accepted.append("JSONPrimitive accepted \(name)")
                }
                if (try? NewJSONDecoder().decode([JSONPrimitive].self, from: bytes.span.bytes)) != nil {
                    accepted.append("[JSONPrimitive] accepted \(name)")
                }
                if (try? NewJSONDecoder().decode([String: JSONPrimitive].self, from: bytes.span.bytes)) != nil {
                    accepted.append("[String: JSONPrimitive] accepted \(name)")
                }
            }
            return accepted
        }
        #expect(accepted.isEmpty, "\(accepted.joined(separator: "\n"))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Huge numbers and long strings decode or throw without crashing")
    func hugeValuesStayMemorySafe() {
        let inputs: [[UInt8]] = [
            Array(repeating: UInt8(ascii: "9"), count: 100_000),
            Array("1e999999999999".utf8),
            Array("-1e-999999999999".utf8),
            Array("0.".utf8) + Array(repeating: UInt8(ascii: "0"), count: 100_000) + Array("1".utf8),
            [0x22] + Array(repeating: UInt8(ascii: "a"), count: 1_000_000) + [0x22],
            [0x22] + Array(repeating: Array(#"é"#.utf8), count: 50_000).flatMap { $0 } + [0x22],
        ]
        for bytes in inputs {
            _ = try? NewJSONDecoder().decode(JSONPrimitive.self, from: bytes.span.bytes)
            _ = try? NewJSONDecoder().decode(Double.self, from: bytes.span.bytes)
            _ = try? NewJSONDecoder().decode(Int64.self, from: bytes.span.bytes)
            _ = try? NewJSONDecoder().decode(String.self, from: bytes.span.bytes)
        }
    }
}

// MARK: - JSON nesting depth option and repeated keys

/// Reads only `"a"`; every other member is skipped without being decoded.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct HostileOnlyA: Equatable, JSONDecodable {
    let a: Int

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> HostileOnlyA {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var a: Int?
            var isA = false
            try s.decodeEachField { f throws(CodingError.Decoding) in
                isA = f.matches("a")
            } andValue: { v throws(CodingError.Decoding) in
                if isA { a = try v.decode(Int.self) }
            }
            guard let a else { throw CodingError.dataCorrupted(debugDescription: "missing a") }
            return HostileOnlyA(a: a)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum HostileNestedArray: JSONDecodable {
    case list([HostileNestedArray])
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> HostileNestedArray {
        .list(try decoder.decode([HostileNestedArray].self, sizeHint: 0))
    }
}

private func nestedArrays(_ depth: Int) -> String {
    String(repeating: "[", count: depth) + String(repeating: "]", count: depth)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func number(_ text: String) -> JSONPrimitive {
    .number(.init(extendedPrecisionRepresentation: text))
}

/// Decodes `json` and returns the error, or nil when it decoded.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodeError<T: JSONDecodable>(
    _ type: T.Type, _ json: String, options: NewJSONDecoder.Options = .init()
) -> CodingError.Decoding? {
    let bytes = Array(json.utf8)
    do throws(CodingError.Decoding) {
        _ = try NewJSONDecoder(options: options).decode(T.self, from: bytes.span.bytes)
        return nil
    } catch {
        return error
    }
}

@Suite("JSON decoder depth option and duplicate keys")
struct JSONDecoderDepthAndDuplicateKeyTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("The defaults are a 512 nesting limit and refusing repeated keys")
    func defaults() {
        let options = NewJSONDecoder.Options()
        #expect(options.maximumRecursionDepth == 512)
        #expect(options.rejectsDuplicateKeys)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("maximumRecursionDepth is honoured by typed decoding and by the skip path")
    func depthOptionOnTheParser() {
        for limit in [1, 3, 64] {
            let options = NewJSONDecoder.Options(maximumRecursionDepth: limit)
            #expect(decodeError(JSONPrimitive.self, nestedArrays(limit), options: options) == nil, "limit \(limit)")
            let tooDeep = decodeError(JSONPrimitive.self, nestedArrays(limit + 1), options: options)
            #expect(tooDeep != nil, "limit \(limit)")
            if let tooDeep, case .dataCorrupted = tooDeep.kind {} else {
                Issue.record("Expected dataCorrupted for depth \(limit + 1) at limit \(limit), got \(String(describing: tooDeep))")
            }
            // The same limit applies to members a struct skips: the outer object is one level.
            if limit >= 2 {
                let skippedAtLimit = #"{"x":"# + nestedArrays(limit - 1) + #","a":1}"#
                let skippedTooDeep = #"{"x":"# + nestedArrays(limit) + #","a":1}"#
                #expect(decodeError(HostileOnlyA.self, skippedAtLimit, options: options) == nil, "limit \(limit)")
                #expect(decodeError(HostileOnlyA.self, skippedTooDeep, options: options) != nil, "limit \(limit)")
            }
        }
        // A limit below 1 refuses every container but still decodes scalars.
        let none = NewJSONDecoder.Options(maximumRecursionDepth: 0)
        #expect(decodeError(JSONPrimitive.self, "[]", options: none) != nil)
        #expect(decodeError(JSONPrimitive.self, "{}", options: none) != nil)
        #expect(decodeError(Int.self, "7", options: none) == nil)
        // The default still accepts 512 levels. In a debug build 512 levels of
        // JSONPrimitive overflow a test worker's stack (512 KB on Apple platforms),
        // so this runs on a thread with a large stack; it is also why callers on
        // small stacks should pass a lower limit. Still skipped on Windows and Android.
        #if !os(Windows) && !os(Android)
        let atDefaultLimit = hostileOnLargeStack { decodeError(JSONPrimitive.self, nestedArrays(512)) }
        let pastDefaultLimit = hostileOnLargeStack { decodeError(JSONPrimitive.self, nestedArrays(513)) }
        #expect(atDefaultLimit == nil)
        #expect(pastDefaultLimit != nil)
        #endif
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitiveDecoder honours maximumRecursionDepth")
    func depthOptionOnPrimitiveDecoder() throws {
        // A JSONPrimitive target is returned as-is, so walk the tree with a recursive type.
        let deep = try NewJSONDecoder().decode(JSONPrimitive.self, from: Array(nestedArrays(40).utf8).span.bytes)
        var shallowLimit = JSONPrimitiveDecoder(value: deep, options: .init(maximumRecursionDepth: 20))
        #expect(throws: CodingError.Decoding.self) { _ = try shallowLimit.decode(HostileNestedArray.self) }
        var roomyLimit = JSONPrimitiveDecoder(value: deep, options: .init(maximumRecursionDepth: 80))
        _ = try roomyLimit.decode(HostileNestedArray.self)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Repeated keys are refused with the key's path and byte offset")
    func repeatedKeysAreRefused() {
        let cases: [(json: String, path: String, offset: Int?)] = [
            (#"{"a":1,"a":2}"#, "a", 7),
            (#"{"x":{"k":1,"k":2}}"#, "x.k", 12),
            (#"[{"a":1},{"b":1,"b":2}]"#, "[1].b", 16),
            (#"{"a":{"b":1},"a":2}"#, "a", 13),
            (#"{"x":[0,{"y":{"k":1,"k":[]}}]}"#, "x[1].y.k", nil),
            // An escape spelling the same key.
            (#"{"a":1,"\u0061":2}"#, "a", 7),
            (#"{"a\"b":1,"a\u0022b":2}"#, "a\"b", nil),
            // Canonically equivalent spellings, as a [String: Value] would merge them.
            ("{\"caf\u{E9}\":1,\"cafe\\u0301\":2}", "cafe\u{301}", nil),
            (#"{"K":1,"\u212A":2}"#, "\u{212A}", nil),
            // Past the pairwise limit, where keys go into a set.
            ("{" + (0..<20).map { "\"k\($0)\":\($0)" }.joined(separator: ",") + ",\"k5\":0}", "k5", nil),
            // Trailing commas are accepted by the parser and do not hide a repeat.
            (#"{"a":1,"a":2,}"#, "a", 7),
        ]
        for (json, path, offset) in cases {
            guard let error = decodeError(JSONPrimitive.self, json) else {
                Issue.record("Accepted a repeated key: \(json)")
                continue
            }
            if case .dataCorrupted = error.kind {} else { Issue.record("Wrong error kind for \(json): \(error.kind)") }
            #expect(error.userDebugDescription?.contains("Duplicate key") == true, "\(json)")
            #expect(error.codingPath?.description == path, "\(json): \(String(describing: error.codingPath))")
            if let offset {
                #expect(error.sourceLocation?.byteOffset == offset, "\(json)")
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Distinct keys, the same key in different objects, and keys that only look alike are accepted")
    func distinctKeysAreAccepted() {
        let accepted = [
            #"{"a":1,"b":2}"#,
            #"[{"a":1},{"a":2}]"#,
            #"{"a":{"a":{"a":1}}}"#,
            #"{"a":{"b":1},"b":2}"#,
            #"{"a":"b","b":"a"}"#,
            #"{"a":["a","a"],"b":{"a":1}}"#,
            #"{"a\"b":1,"a\\b":2}"#,
            #"{"A":1,"a":2}"#,
            #"{"":1,"x":{"":2}}"#,
            "{" + (0..<40).map { "\"k\($0)\":\($0)" }.joined(separator: ",") + "}",
        ]
        for json in accepted {
            #expect(decodeError(JSONPrimitive.self, json) == nil, "\(json)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("A repeated key inside a member the struct skips is still refused")
    func repeatedKeyInSkippedMember() {
        #expect(decodeError(HostileOnlyA.self, #"{"x":{"k":1,"j":2},"a":1}"#) == nil)
        #expect(decodeError(HostileOnlyA.self, #"{"x":{"k":1,"k":2},"a":1}"#) != nil)
        #expect(decodeError(HostileOnlyA.self, #"{"x":[{"k":1,"k":2}],"a":1}"#) != nil)
        // The field the struct reads, repeated with a different value.
        #expect(decodeError(HostileOnlyA.self, #"{"a":1,"a":2}"#) != nil)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Brace-less input and UTF8Span input are checked too")
    func otherEntryPoints() throws {
        let braceLess = NewJSONDecoder(options: .init(assumesTopLevelDictionary: true))
        do throws(CodingError.Decoding) {
            _ = try braceLess.decode([String: Int].self, from: Array(#""a":1,"a":2"#.utf8).span.bytes)
            Issue.record("Brace-less input accepted a repeated key")
        } catch {
            #expect(error.codingPath?.description == "a")
            // The offset is in the caller's input, not in the wrapped copy.
            #expect(error.sourceLocation?.byteOffset == 6)
        }
        #expect(try braceLess.decode([String: Int].self, from: Array(#""a":1,"b":2"#.utf8).span.bytes) == ["a": 1, "b": 2])

        let json = #"{"a":1,"a":2}"#
        let fromSpan: CodingError.Decoding? = json.utf8Span.span.withUnsafeBytes { raw in
            let utf8 = UTF8Span(unchecked: Span<UInt8>(_bytes: RawSpan(_unsafeBytes: raw)))
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode([String: Int].self, from: utf8)
                return nil
            } catch {
                return error
            }
        }
        #expect(fromSpan?.codingPath?.description == "a")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("rejectsDuplicateKeys false keeps the first occurrence")
    func optOutKeepsFirstOccurrence() throws {
        let firstWins = NewJSONDecoder(options: .init(rejectsDuplicateKeys: false))
        #expect(try firstWins.decode([String: Int].self, from: Array(#"{"a":1,"a":2}"#.utf8).span.bytes) == ["a": 1])
        // A repeat inside a skipped member is no longer refused either.
        #expect(try firstWins.decode(HostileOnlyA.self, from: Array(#"{"x":{"k":1,"k":2},"a":1}"#.utf8).span.bytes) == HostileOnlyA(a: 1))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitiveDecoder refuses repeated keys in a tree unless told not to")
    func primitiveDecoderRepeatedKeys() throws {
        let tree = JSONPrimitive.dictionary([(key: "a", value: number("1")), (key: "a", value: number("2"))])
        var strictDictionary = JSONPrimitiveDecoder(value: tree)
        #expect(throws: CodingError.Decoding.self) { _ = try strictDictionary.decode([String: Int].self) }
        var strictStruct = JSONPrimitiveDecoder(value: tree)
        #expect(throws: CodingError.Decoding.self) { _ = try strictStruct.decode(HostileOnlyA.self) }

        let permissive = NewJSONDecoder.Options(rejectsDuplicateKeys: false)
        var firstWinsDictionary = JSONPrimitiveDecoder(value: tree, options: permissive)
        #expect(try firstWinsDictionary.decode([String: Int].self) == ["a": 1])
        var permissiveStruct = JSONPrimitiveDecoder(value: tree, options: permissive)
        _ = try permissiveStruct.decode(HostileOnlyA.self)
    }
}
