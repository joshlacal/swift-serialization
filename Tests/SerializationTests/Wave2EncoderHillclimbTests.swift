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

// MARK: - Deterministic PRNG

private struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { self.state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z &>> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z &>> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z &>> 31)
    }
}

// MARK: - Helpers & Fixtures

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeJSON<T: JSONEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init()
) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in
        raw.withUnsafeBytes { Array($0) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeCommon<T: CommonEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init()
) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in
        raw.withUnsafeBytes { Array($0) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EmptyZeroByteEmitter: JSONEncodable, CommonEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {}
    func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {}
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct FloatArrayFieldStruct: Equatable {
    let tag: String
    let doubles: [Double]
    let floats: [Float]
    let optDouble: Double?
    let optFloat: Float?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct PrimitiveCollectionsStruct: Equatable {
    let d: [Double]
    let f: [Float]
    let u64: [UInt64]
    let optU64: [UInt64]?
    let i64: [Int64]
    let i: [Int]
    let u32: [UInt32]
    let i32: [Int32]
    let u8: [UInt8]
    let s: [String]
    let dict: [String: String]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct CommonCollectionsStruct: Equatable {
    let d: [Double]
    let u64: [UInt64]
    let i64: [Int64]
    let s: [String]
    let dict: [String: String]
    let flag: Bool
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private enum HybridLang: String, Codable, JSONEncodable, Equatable {
    case en, ja, fr
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PureEncodableOnly: Encodable {
    let label: String
    let shouldFail: Bool
    var capturedPath: [String] = []

    enum CodingKeys: String, CodingKey { case label }
    func encode(to encoder: Encoder) throws {
        if shouldFail {
            let keys = encoder.codingPath.map(\.stringValue).joined(separator: ".")
            throw EncodingError.invalidValue(label, .init(codingPath: encoder.codingPath, debugDescription: "path=\(keys)"))
        }
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(label, forKey: .label)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct HybridCommonWrapper: CommonEncodable {
    let lang: HybridLang
    let pure: PureEncodableOnly

    enum Field: StaticStringEncodingField {
        case lang, pure
        var staticString: StaticString {
            switch self {
            case .lang: "lang"
            case .pure: "pure"
            }
        }
    }

    func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeStructFields(count: 2) { s throws(CodingError.Encoding) in
            try s.encode(field: Field.lang, value: lang)
            try s.encode(field: Field.pure, value: pure)
        }
    }
}

private final class Wave2StackBox<T>: @unchecked Sendable {
    var value: T?
}

private func runOnLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = Wave2StackBox<T>()
    let done = DispatchSemaphore(value: 0)
    let thread = Thread {
        box.value = body()
        done.signal()
    }
    thread.stackSize = 32 << 20
    thread.start()
    done.wait()
    return box.value!
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct DeepArrayWrapper: JSONEncodable {
    let depth: Int
    let leafKind: Int // 0=[UInt64], 1=[Double], 2=[String:String], 3=enumCase

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        if depth == 0 {
            switch leafKind {
            case 0:
                try encoder.encode([UInt64(1), 2, 3])
            case 1:
                try encoder.encode([1.5, 2.5])
            case 2:
                try encoder.encode(["k": "v"])
            default:
                let name = "leaf"
                try encoder.encodeEnumCase(name.utf8Span)
            }
            return
        }
        try encoder.encodeArray { arr throws(CodingError.Encoding) in
            try arr.encode(DeepArrayWrapper(depth: depth - 1, leafKind: leafKind))
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ThrowAfterPayload: JSONEncodable, CommonEncodable {
    let prefixLen: Int

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeArray { arr throws(CodingError.Encoding) in
            try arr.encode(String(repeating: "a", count: prefixLen))
            try arr.encode(Double.nan)
        }
    }

    func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: 2) { arr throws(CodingError.Encoding) in
            try arr.encode(String(repeating: "a", count: prefixLen))
            try arr.encode(Double.nan)
        }
    }
}

@Suite("Wave 1E Encoder Hill-Climb Optimizations")
struct Wave2EncoderHillclimbTests {

    // MARK: - 1. Schubfach Double & Float Formatter

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Schubfach Double: exact boundaries + 50,000 seeded random bit patterns roundtrip bit-identically")
    func schubfachDoubleBitExact() throws {
        // Explicit formatting expectations
        #expect(try encodeJSON(0.0 as Double) == "0")
        #expect(try encodeJSON(-0.0 as Double) == "-0")
        #expect(try encodeJSON(1.0 as Double) == "1")
        #expect(try encodeJSON(-42.0 as Double) == "-42")
        #expect(try encodeJSON(0.0001 as Double) == "0.0001")
        #expect(try encodeJSON(1e-5 as Double) == "1e-05")
        #expect(try encodeJSON(1e15 as Double) == "1000000000000000")
        #expect(try encodeJSON(1e16 as Double) == "1e+16")
        #expect(try encodeJSON(Double.greatestFiniteMagnitude) == "1.7976931348623157e+308")
        #expect(try encodeJSON(-Double.greatestFiniteMagnitude) == "-1.7976931348623157e+308")
        #expect(try encodeJSON(Double.leastNonzeroMagnitude) == "5e-324")
        #expect(try encodeJSON(-Double.leastNonzeroMagnitude) == "-5e-324")

        var candidates: [UInt64] = [
            0, 1 << 63, 1, (1 << 63) | 1, 2, 3, 5, 10,
            0x000F_FFFF_FFFF_FFFF, 0x0010_0000_0000_0000, 0x0010_0000_0000_0001,
            0x3FF0_0000_0000_0000, 0x3FF0_0000_0000_0001, 0x3FEF_FFFF_FFFF_FFFF,
            0x7FEF_FFFF_FFFF_FFFF, 0x7FEF_FFFF_FFFF_FFFE,
            Double(9.999999999999999e-5).bitPattern,
            Double(9.999999999999998e+15).bitPattern,
            Double(-65.613616999999977).bitPattern,
            Double(43.420273).bitPattern,
            Double(-122.4194155).bitPattern,
        ]
        // Powers of 2 and ULP neighbors across all 2047 finite exponents
        let doubleMants: [UInt64] = [0, 1, (1 << 52) - 1]
        for exp in UInt64(0)..<0x7FF {
            let base = exp << 52
            for mant in doubleMants {
                candidates.append(base | mant)
            }
        }
        // 50,000 deterministic random finite bit patterns
        var rng = SplitMix64(seed: 0xC0FFEE_64)
        for _ in 0..<50_000 {
            let raw = rng.next()
            if (raw & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000 {
                candidates.append(raw)
            }
        }

        var buf = [UInt8](repeating: 0, count: 40)
        for bits in candidates {
            let value = Double(bitPattern: bits)
            let len: Int = buf.withUnsafeMutableBytes { raw in
                JSONFloatFormatter.writeFiniteDouble(value, into: raw.baseAddress.unsafelyUnwrapped)
            }
            #expect(len >= 1 && len <= 24)
            let str = String(decoding: buf.prefix(len), as: UTF8.self)
            #expect(!str.hasSuffix(".0"), "Unexpected .0 suffix for \(bits): \(str)")
            #expect(!str.hasSuffix("."), "Unexpected trailing dot for \(bits): \(str)")
            let parsed = Double(str)
            #expect(parsed?.bitPattern == bits, "Bit mismatch for \(bits) (\(value)): formatted '\(str)'")
        }

        // Also roundtrip a batch through NewJSONEncoder + NewJSONDecoder
        let sample = candidates.prefix(2_000).map { Double(bitPattern: $0) }
        let json = try encodeJSON(sample)
        let decoded = try NewJSONDecoder().decode([Double].self, from: Data(json.utf8).bytes)
        #expect(decoded.count == sample.count)
        for i in sample.indices {
            #expect(decoded[i].bitPattern == sample[i].bitPattern)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Schubfach Float: exact boundaries + 50,000 seeded random bit patterns roundtrip bit-identically")
    func schubfachFloatBitExact() throws {
        #expect(try encodeJSON(0.0 as Float) == "0")
        #expect(try encodeJSON(-0.0 as Float) == "-0")
        #expect(try encodeJSON(1.0 as Float) == "1")
        #expect(try encodeJSON(1e7 as Float) == "10000000")
        #expect(try encodeJSON(1e8 as Float) == "1e+08")
        #expect(try encodeJSON(1e-4 as Float) == "0.0001")
        #expect(try encodeJSON(1e-5 as Float) == "1e-05")

        var candidates: [UInt32] = [
            0, 1 << 31, 1, (1 << 31) | 1,
            Float.leastNonzeroMagnitude.bitPattern,
            Float.leastNormalMagnitude.bitPattern,
            Float.greatestFiniteMagnitude.bitPattern,
            (-Float.greatestFiniteMagnitude).bitPattern,
        ]
        let floatMants: [UInt32] = [0, 1, (1 << 23) - 1]
        for exp in UInt32(0)..<0xFF {
            let base = exp << 23
            for mant in floatMants {
                candidates.append(base | mant)
            }
        }
        var rng = SplitMix64(seed: 0xC0FFEE_32)
        for _ in 0..<50_000 {
            let raw = UInt32(truncatingIfNeeded: rng.next())
            if (raw & 0x7F80_0000) != 0x7F80_0000 {
                candidates.append(raw)
            }
        }

        var buf = [UInt8](repeating: 0, count: 40)
        for bits in candidates {
            let value = Float(bitPattern: bits)
            let len: Int = buf.withUnsafeMutableBytes { raw in
                JSONFloatFormatter.writeFiniteFloat(value, into: raw.baseAddress.unsafelyUnwrapped)
            }
            #expect(len >= 1 && len <= 16)
            let str = String(decoding: buf.prefix(len), as: UTF8.self)
            #expect(!str.hasSuffix(".0"))
            #expect(!str.hasSuffix("."))
            let parsed = Float(str)
            #expect(parsed?.bitPattern == bits, "Float bit mismatch for \(bits): '\(str)'")
        }

        let sample = candidates.prefix(2_000).map { Float(bitPattern: $0) }
        let json = try encodeJSON(sample)
        let decoded = try NewJSONDecoder().decode([Float].self, from: Data(json.utf8).bytes)
        #expect(decoded.count == sample.count)
        for i in sample.indices {
            #expect(decoded[i].bitPattern == sample[i].bitPattern)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Non-conforming floats preserve exact codingPath in arrays & struct fields and escape strategy strings")
    func nonConformingFloatsAndCodingPath() throws {
        // 1. Inside [Double] struct field: expects ["doubles", 2]
        do {
            let s = FloatArrayFieldStruct(tag: "ok", doubles: [1.5, 2.5, .nan, 4.5], floats: [], optDouble: nil, optFloat: nil)
            _ = try encodeJSON(s)
            Issue.record("Expected NaN inside doubles field to throw")
        } catch {
            let comps = error.codingPath?.components ?? []
            #expect(comps.count == 2)
            if comps.count == 2 {
                if case .stringKey(let k) = comps[0] { #expect(k == "doubles") } else { Issue.record("Expected key 'doubles'") }
                if case .index(let idx) = comps[1] { #expect(idx == 2) } else { Issue.record("Expected index 2") }
            }
        }

        // 2. Inside [Float] struct field: expects ["floats", 1]
        do {
            let s = FloatArrayFieldStruct(tag: "ok", doubles: [], floats: [1.0, -.infinity], optDouble: nil, optFloat: nil)
            _ = try encodeJSON(s)
            Issue.record("Expected -infinity inside floats field to throw")
        } catch {
            let comps = error.codingPath?.components ?? []
            #expect(comps.count == 2)
            if comps.count == 2 {
                if case .stringKey(let k) = comps[0] { #expect(k == "floats") } else { Issue.record("Expected key 'floats'") }
                if case .index(let idx) = comps[1] { #expect(idx == 1) } else { Issue.record("Expected index 1") }
            }
        }

        // 3. Optional scalar field: expects ["optDouble"] and ["optFloat"]
        do {
            let s = FloatArrayFieldStruct(tag: "ok", doubles: [], floats: [], optDouble: .infinity, optFloat: nil)
            _ = try encodeJSON(s)
            Issue.record("Expected +infinity on optDouble to throw")
        } catch {
            let comps = error.codingPath?.components ?? []
            #expect(comps.count == 1)
            if comps.count == 1 {
                if case .stringKey(let k) = comps[0] { #expect(k == "optDouble") } else { Issue.record("Expected optDouble") }
            }
        }

        // 4. convertToString with quotes/slashes/control chars produces valid escaped JSON
        let opts = NewJSONEncoder.Options(
            nonConformingFloatEncodingStrategy: .convertToString(
                positiveInfinity: "+INF\"/\\",
                negativeInfinity: "-INF\n",
                nan: "NaN\t\"x\""
            )
        )
        let s = FloatArrayFieldStruct(
            tag: "nc",
            doubles: [.infinity, -.infinity, .nan],
            floats: [.nan, .infinity],
            optDouble: .nan,
            optFloat: -.infinity
        )
        let json = try encodeJSON(s, options: opts)
        let decOpts = NewJSONDecoder.Options(
            nonConformingFloatDecodingStrategy: .convertFromString(
                positiveInfinity: "+INF\"/\\",
                negativeInfinity: "-INF\n",
                nan: "NaN\t\"x\""
            )
        )
        let decoded = try NewJSONDecoder(options: decOpts).decode(FloatArrayFieldStruct.self, from: Data(json.utf8).bytes)
        #expect(decoded.doubles[0] == .infinity)
        #expect(decoded.doubles[1] == -.infinity)
        #expect(decoded.doubles[2].isNaN)
        #expect(decoded.floats[0].isNaN)
        #expect(decoded.floats[1] == .infinity)
        #expect(decoded.optDouble?.isNaN == true)
        #expect(decoded.optFloat == -.infinity)
    }

    // MARK: - 2. Divisionless Integer Formatting

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Divisionless 8-digit/4-digit itoa matches String(value) across all boundaries and random 64-bit values")
    func divisionlessItoaEdgeCases() throws {
        let u64Cases: [UInt64] = [
            0, 1, 9, 10, 11, 99, 100, 101, 999, 1_000, 9_999, 10_000,
            99_999, 100_000, 9_999_999, 10_000_000, 99_999_999, 100_000_000,
            999_999_999, 1_000_000_000, 9_999_999_999_999_999, 10_000_000_000_000_000,
            99_999_999_999_999_999, 100_000_000_000_000_000, 1_000_000_000_000_000_000,
            UInt64.max - 1, UInt64.max,
        ]
        for v in u64Cases {
            #expect(try encodeJSON(v) == String(v))
        }
        let i64Cases: [Int64] = [
            Int64.min, Int64.min + 1, -10_000_000_000_000_000, -100_000_000, -10_000, -100, -10, -1,
            0, 1, 10, 100, 10_000, 100_000_000, 10_000_000_000_000_000, Int64.max - 1, Int64.max,
        ]
        for v in i64Cases {
            #expect(try encodeJSON(v) == String(v))
        }
        for v in [UInt128.zero, 1, UInt128(UInt64.max), UInt128(UInt64.max) + 1, UInt128(10_000_000_000_000_000_000), UInt128.max] {
            #expect(try encodeJSON(v) == String(v))
        }
        for v in [Int128.min, Int128.min + 1, -1, 0, 1, Int128.max] {
            #expect(try encodeJSON(v) == String(v))
        }
        var rng = SplitMix64(seed: 0x170A)
        for _ in 0..<2_000 {
            let v = rng.next()
            #expect(try encodeJSON(v) == String(v))
            let sv = Int64(bitPattern: v)
            #expect(try encodeJSON(sv) == String(sv))
        }
    }

    // MARK: - 3. Single-Pass SIMD16 String Escaping & Mask Draining

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 single-pass & mask-draining escaping across lengths 0..140, chunked >1024B, slashes, and control chars")
    func simdStringEscapingBoundaries() throws {
        let dec = NewJSONDecoder()
        for withoutSlashes in [false, true] {
            let opts = NewJSONEncoder.Options(withoutEscapingSlashes: withoutSlashes)

            // Every length 0...140 clean + single escape at start/mid/end
            for len in 0...140 {
                let clean = String(repeating: "x", count: len)
                let encClean = try encodeJSON(clean, options: opts)
                #expect(encClean == "\"\(clean)\"")
                #expect(try dec.decode(String.self, from: Data(encClean.utf8).bytes) == clean)

                if len > 0 {
                    for pos in [0, len / 2, len - 1] {
                        var bytes = [UInt8](repeating: UInt8(ascii: "a"), count: len)
                        bytes[pos] = UInt8(ascii: "/")
                        let sSlash = String(decoding: bytes, as: UTF8.self)
                        let encSlash = try encodeJSON(sSlash, options: opts)
                        #expect(encSlash.contains("\\/") == !withoutSlashes)
                        #expect(try dec.decode(String.self, from: Data(encSlash.utf8).bytes) == sSlash)

                        bytes[pos] = UInt8(ascii: "\"")
                        let sQuote = String(decoding: bytes, as: UTF8.self)
                        let encQuote = try encodeJSON(sQuote, options: opts)
                        #expect(try dec.decode(String.self, from: Data(encQuote.utf8).bytes) == sQuote)
                    }
                }
            }

            // All 32 control chars + dense multi-escapes inside single 16B vectors + >1024B chunk boundary
            var allControls = ""
            for b in UInt8(0)...0x1F {
                allControls.unicodeScalars.append(Unicode.Scalar(b))
            }
            allControls += "\"\\/<a href=\"https://catbird.blue/x/y\">hello\u{1F600}</a>"
            let encCtrl = try encodeJSON(allControls, options: opts)
            #expect(try dec.decode(String.self, from: Data(encCtrl.utf8).bytes) == allControls)

            // >1024B all-escape stress test (triggers multi-chunk 1024B slow path)
            for count in [1023, 1024, 1025, 2500] {
                let dense = String(repeating: "\u{0001}\"/\\\n", count: count / 4 + 1)
                let encDense = try encodeJSON(dense, options: opts)
                #expect(try dec.decode(String.self, from: Data(encDense.utf8).bytes) == dense)
            }
        }
    }

    // MARK: - 4. Tight Primitive Collections, Pretty Parity & Depth 512/513

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Tight primitive arrays & [String: String] roundtrip in compact and pretty modes (JSON & Common)")
    func tightCollectionsCompactAndPretty() throws {
        let sample = PrimitiveCollectionsStruct(
            d: [-122.4194155, 0.0, -0.0, 43.420273, 1e20],
            f: [1.5, -0.25, 0.0],
            u64: [0, 1, 99, 100, 123456789, UInt64.max],
            optU64: [42, 999999999],
            i64: [Int64.min, -42, 0, 42, Int64.max],
            i: [-1000, 0, 1000],
            u32: [0, 65535, UInt32.max],
            i32: [Int32.min, 0, Int32.max],
            u8: [0, 1, 99, 100, 255],
            s: ["", "clean", "esc\"/\\\n\t"],
            dict: ["a": "1", "b/c": "x\"y", "empty": ""]
        )
        let emptySample = PrimitiveCollectionsStruct(
            d: [], f: [], u64: [], optU64: nil, i64: [], i: [], u32: [], i32: [], u8: [], s: [], dict: [:]
        )

        let dec = NewJSONDecoder()
        for pretty in [false, true] {
            let opts = NewJSONEncoder.Options(pretty: pretty)
            for item in [sample, emptySample] {
                let json = try encodeJSON(item, options: opts)
                let roundtripped = try dec.decode(PrimitiveCollectionsStruct.self, from: Data(json.utf8).bytes)
                #expect(roundtripped == item)
            }
            let commonVal = CommonCollectionsStruct(
                d: [1.25, -3.5],
                u64: [1, 2, 3],
                i64: [-1, 0, 1],
                s: ["hi", "a/b"],
                dict: ["k": "v"],
                flag: true
            )
            let commonJSON = try encodeCommon(commonVal, options: opts)
            let decodedCommon = try dec.decode(CommonCollectionsStruct.self, from: Data(commonJSON.utf8).bytes)
            #expect(decodedCommon == commonVal)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Depth 512/513 guard holds for tight primitive arrays, [String: String], and compact encodeEnumCase")
    func depthGuardOnFastPaths() throws {
        // Depth 511 outer arrays + 1 leaf container = depth 511 < 512 -> succeeds; 512 throws
        for leafKind in [0, 1, 2] {
            let ok: Result<String, CodingError.Encoding> = runOnLargeStack {
                do throws(CodingError.Encoding) {
                    return .success(try encodeJSON(DeepArrayWrapper(depth: 511, leafKind: leafKind)))
                } catch {
                    return .failure(error)
                }
            }
            switch ok {
            case .success(let str):
                #expect(!str.isEmpty)
            case .failure(let err):
                Issue.record("Expected depth-511 leafKind=\(leafKind) to succeed, got \(err)")
            }

            let fail: Result<String, CodingError.Encoding> = runOnLargeStack {
                do throws(CodingError.Encoding) {
                    return .success(try encodeJSON(DeepArrayWrapper(depth: 512, leafKind: leafKind)))
                } catch {
                    return .failure(error)
                }
            }
            if case .success = fail {
                Issue.record("Expected depth-512 leafKind=\(leafKind) to throw CodingError.Encoding")
            }
        }
        // Enum case nests 2 objects ({"leaf":{}}): depth 510 succeeds, depth 511 throws
        let okEnum: Result<String, CodingError.Encoding> = runOnLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodeJSON(DeepArrayWrapper(depth: 510, leafKind: 3)))
            } catch {
                return .failure(error)
            }
        }
        switch okEnum {
        case .success(let str):
            #expect(str.contains("\"leaf\":{}"))
        case .failure(let err):
            Issue.record("Expected depth-510 enum case to succeed, got \(err)")
        }

        let failEnum: Result<String, CodingError.Encoding> = runOnLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodeJSON(DeepArrayWrapper(depth: 511, leafKind: 3)))
            } catch {
                return .failure(error)
            }
        }
        if case .success = failEnum {
            Issue.record("Expected depth-511 enum case to throw CodingError.Encoding")
        }
    }

    // MARK: - 5. Hybrid CommonEncodable + JSONEncodable + Lazy AdaptorEncoder

    #if !hasFeature(Embedded)
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Hybrid CommonEncodable dispatches JSONEncodable directly and materializes lazy AdaptorEncoder codingPath on error")
    func hybridAdaptorEncoderAndLazyCodingPath() throws {
        let ok = HybridCommonWrapper(lang: .ja, pure: PureEncodableOnly(label: "hello", shouldFail: false))
        let json = try encodeCommon(ok)
        #expect(json == #"{"lang":"ja","pure":{"label":"hello"}}"#)

        let failing = HybridCommonWrapper(lang: .en, pure: PureEncodableOnly(label: "boom", shouldFail: true))
        do {
            _ = try encodeCommon(failing)
            Issue.record("Expected PureEncodableOnly to throw")
        } catch {
            #expect(error.debugDescription.contains("path=pure"))
        }
    }
    #endif

    // MARK: - 6. Stack-First 512B Closure Encode Boundaries & Spill

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Stack-first closure encode handles 0, 1, 511, 512 (stack), 513 (spill), and 4096 bytes + error cleanup")
    func stackFirstClosureEncodeBoundaries() throws {
        let dec = NewJSONDecoder()

        // 0 bytes (empty emitter)
        #expect(try encodeJSON(EmptyZeroByteEmitter()).isEmpty)
        #expect(try encodeCommon(EmptyZeroByteEmitter()).isEmpty)

        // Exact string payload lengths hitting 1, 511, 512, 513, 1024, 4096 total encoded JSON bytes
        // Quoted clean ASCII string of length N encodes to N + 2 bytes.
        for totalBytes in [2, 3, 510, 511, 512, 513, 514, 1024, 4096] {
            let s = String(repeating: "z", count: totalBytes - 2)
            for initCap in [0, 64, 512, 1024] {
                let opts = NewJSONEncoder.Options(initialCapacity: initCap)
                let encJSON = try encodeJSON(s, options: opts)
                #expect(encJSON.utf8.count == totalBytes)
                #expect(try dec.decode(String.self, from: Data(encJSON.utf8).bytes) == s)

                let encCommon = try encodeCommon(s, options: opts)
                #expect(encCommon.utf8.count == totalBytes)
                #expect(encCommon == encJSON)
            }
        }

        // Error thrown BEFORE spill (<= 512B stack-backed) and AFTER spill (> 512B heap-backed)
        for prefixLen in [16, 490, 600, 2000] {
            #expect(throws: CodingError.Encoding.self) {
                _ = try encodeJSON(ThrowAfterPayload(prefixLen: prefixLen))
            }
            #expect(throws: CodingError.Encoding.self) {
                _ = try encodeCommon(ThrowAfterPayload(prefixLen: prefixLen))
            }
        }

        // Error thrown from inside resultSpanClosure (both stack-backed and spilled)
        for totalBytes in [64, 512, 513, 1500] {
            let s = String(repeating: "q", count: totalBytes - 2)
            #expect(throws: CodingError.Encoding.self) {
                let _: Int = try NewJSONEncoder().encode(s) { raw throws(CodingError.Encoding) in
                    #expect(raw.byteCount == totalBytes)
                    throw CodingError.invalidEncodedValue(valueDescription: "closure abort")
                }
            }
        }
    }

    // MARK: - 7. Wave 3E: Direct Compact InlineArray Encoders & Lazy ArrayEncoder CodingPath

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private struct MixedArrayEncoderCodingPathFixture: JSONEncodable {
        func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
            try encoder.encodeArray { arrayEncoder throws(CodingError.Encoding) in
                try arrayEncoder.encode(1.5 as Double)
                try arrayEncoder.encodeElement { elem throws(CodingError.Encoding) in
                    try elem.encode("mid")
                }
                try arrayEncoder.encode(Double.nan)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private struct DeepInlineArrayEmitter: JSONEncodable {
        let wrapperDepth: Int
        func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
            func nest(_ remaining: Int, _ enc: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                if remaining == 0 {
                    let arr: InlineArray<2, Double> = [1.25, -2.5]
                    try enc.encode(arr)
                } else {
                    try enc.encodeArray { a throws(CodingError.Encoding) in
                        try a.encodeElement { child throws(CodingError.Encoding) in
                            try nest(remaining - 1, &child)
                        }
                    }
                }
            }
            try nest(wrapperDepth, &encoder)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3E: Direct compact & pretty InlineArray encoders (lengths 0, 1, 2, 16), NaN codingPath, depth 512/513, mixed ArrayEncoder")
    func directInlineArrayEncodersAndLazyArrayPath() throws {
        var prettyOpts = NewJSONEncoder.Options()
        prettyOpts.pretty = true

        // Top-level lengths 0, 1, 2, 16 across Double, Float, Int, Int64, UInt64, UInt8 (compact + pretty)
        let d0: InlineArray<0, Double> = []
        let d1: InlineArray<1, Double> = [3.5]
        let d2: InlineArray<2, Double> = [-65.613616999999977, 43.420273000000009]
        let d16: InlineArray<16, Double> = [0, 1, -1, 0.5, 1.25, -2.5, 3.75, 100, -100, 1e10, 1e-5, 42.125, -0.0, 99.9, 0.1, 7.25]
        #expect(try encodeJSON(d0) == "[]")
        #expect(try encodeJSON(d0, options: prettyOpts) == "[]")
        #expect(try encodeJSON(d1) == "[3.5]")
        #expect(try encodeJSON(d2) == "[-65.61361699999998,43.42027300000001]" || (try NewJSONDecoder().decode([Double].self, from: Data(encodeJSON(d2).utf8).bytes)) == [-65.613616999999977, 43.420273000000009])
        let d16JSON = try encodeJSON(d16)
        let d16Pretty = try encodeJSON(d16, options: prettyOpts)
        let d16Decoded = try NewJSONDecoder().decode([Double].self, from: Data(d16JSON.utf8).bytes)
        let d16PrettyDecoded = try NewJSONDecoder().decode([Double].self, from: Data(d16Pretty.utf8).bytes)
        #expect(d16Decoded.count == 16 && d16PrettyDecoded.count == 16)
        for idx in 0..<16 {
            #expect(d16Decoded[idx].bitPattern == d16[idx].bitPattern)
            #expect(d16PrettyDecoded[idx].bitPattern == d16[idx].bitPattern)
        }

        let f0: InlineArray<0, Float> = []
        let f2: InlineArray<2, Float> = [1.5, -0.25]
        #expect(try encodeJSON(f0) == "[]")
        #expect(try encodeJSON(f2) == "[1.5,-0.25]")
        #expect(try NewJSONDecoder().decode([Float].self, from: Data(encodeJSON(f2, options: prettyOpts).utf8).bytes) == [1.5, -0.25])

        let i0: InlineArray<0, Int> = []
        let i1: InlineArray<1, Int> = [-42]
        let i16: InlineArray<16, Int> = [0, 1, -1, 10, -10, 999, -999, 10000, -10000, Int.max, Int.min, 7, 8, 9, 123456, -654321]
        #expect(try encodeJSON(i0) == "[]")
        #expect(try encodeJSON(i1) == "[-42]")
        #expect(try NewJSONDecoder().decode([Int].self, from: Data(encodeJSON(i16).utf8).bytes) == [0, 1, -1, 10, -10, 999, -999, 10000, -10000, Int.max, Int.min, 7, 8, 9, 123456, -654321])
        #expect(try NewJSONDecoder().decode([Int].self, from: Data(encodeJSON(i16, options: prettyOpts).utf8).bytes) == [0, 1, -1, 10, -10, 999, -999, 10000, -10000, Int.max, Int.min, 7, 8, 9, 123456, -654321])

        let i64: InlineArray<2, Int64> = [Int64.min, Int64.max]
        let u64: InlineArray<2, UInt64> = [0, UInt64.max]
        let u8: InlineArray<4, UInt8> = [0xDE, 0xAD, 0xBE, 0xEF]
        let u8Empty: InlineArray<0, UInt8> = []
        #expect(try encodeJSON(i64) == "[\(Int64.min),\(Int64.max)]")
        #expect(try encodeJSON(u64) == "[0,\(UInt64.max)]")
        let u8Encoded = try encodeJSON(u8)
        let u8EmptyEncoded = try encodeJSON(u8Empty)
        #expect(u8Encoded == "[222,173,190,239]")
        #expect(u8EmptyEncoded == "[]")

        // Struct preformatted fields with InlineArray (compact & pretty)
        let s = InlineArrayStructFixture(
            d0: [],
            d2: [1.5, -2.25],
            f3: [0.5, 1.0, -3.5],
            i4: [1, -2, 3, -4],
            i64_2: [Int64.min, 42],
            u64_2: [7, UInt64.max],
            b4: [1, 2, 3, 4]
        )
        let sCompact = try encodeJSON(s)
        let sPretty = try encodeJSON(s, options: prettyOpts)
        #expect(sCompact == #"{"d0":[],"d2":[1.5,-2.25],"f3":[0.5,1,-3.5],"i4":[1,-2,3,-4],"i64_2":[-9223372036854775808,42],"u64_2":[7,18446744073709551615],"b4":[1,2,3,4]}"#)
        let sDec = try NewJSONDecoder().decode(InlineArrayStructFixture.self, from: Data(sPretty.utf8).bytes)
        #expect(sDec.d2[0] == 1.5 && sDec.d2[1] == -2.25)
        #expect(sDec.i4[3] == -4 && sDec.u64_2[1] == UInt64.max && sDec.b4[3] == 4)

        // Non-conforming float inside InlineArray preserves exact codingPath index
        let badInlineD: InlineArray<3, Double> = [1.0, 2.0, .nan]
        do {
            _ = try encodeJSON(badInlineD)
            Issue.record("Expected NaN in InlineArray<3, Double> to throw")
        } catch {
            let comps = error.codingPath?.components ?? []
            #expect(comps.count == 1)
            if case .index(let idx) = comps.first { #expect(idx == 2) } else { Issue.record("Expected index 2") }
        }
        let badInlineF: InlineArray<2, Float> = [.infinity, 1.0]
        do {
            _ = try encodeJSON(badInlineF)
            Issue.record("Expected infinity in InlineArray<2, Float> to throw")
        } catch {
            let comps = error.codingPath?.components ?? []
            #expect(comps.count == 1)
            if case .index(let idx) = comps.first { #expect(idx == 0) } else { Issue.record("Expected index 0") }
        }

        // Mixed ArrayEncoder (`encode(Double)` + `encodeElement` + `encode(Double.nan)`) preserves index 2 without double-pushing node
        do {
            _ = try encodeJSON(MixedArrayEncoderCodingPathFixture())
            Issue.record("Expected NaN at index 2 in mixed ArrayEncoder to throw")
        } catch {
            let comps = error.codingPath?.components ?? []
            #expect(comps.count == 1)
            if case .index(let idx) = comps.first { #expect(idx == 2) } else { Issue.record("Expected index 2, got \(comps)") }
        }

        // Depth boundary for InlineArray: 511 outer wrappers + 1 InlineArray = depth 512 succeeds; 512 outer + 1 = 513 throws
        let ok512: Result<String, CodingError.Encoding> = runOnLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodeJSON(DeepInlineArrayEmitter(wrapperDepth: 511)))
            } catch {
                return .failure(error)
            }
        }
        switch ok512 {
        case .success(let str): #expect(str.contains("[1.25,-2.5]"))
        case .failure(let err): Issue.record("Expected depth-511 InlineArray to succeed, got \(err)")
        }
        let fail512: Result<String, CodingError.Encoding> = runOnLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodeJSON(DeepInlineArrayEmitter(wrapperDepth: 512)))
            } catch {
                return .failure(error)
            }
        }
        if case .success = fail512 {
            Issue.record("Expected depth-512 InlineArray to throw CodingError.Encoding")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 4E: CodingError _ErrorUTF8Builder exact formatting parity & Common StaticStringEncodingField escape keys")
    func codingErrorBuilderAndCommonStaticKeyParity() throws {
        // 1. typeMismatch
        let tm = CodingError.typeMismatch(expectedTypeDescription: "Int", actualValueDescription: "String")
        #expect(tm.userDebugDescription == "Expected to decode Int but found String instead")
        #expect(tm.debugDescription == "DecodingError: Type mismatch: expected Int, found String, (Expected to decode Int but found String instead)")

        // 2. keyNotFound across all CodingPath.Component kinds
        let knStr = CodingError.keyNotFound(.stringKey("user_id"))
        #expect(knStr.userDebugDescription == #"No value associated with key "user_id"."#)
        let knInt = CodingError.keyNotFound(.integerKey(-42))
        #expect(knInt.userDebugDescription == #"No value associated with key "-42"."#)
        let knIdx = CodingError.keyNotFound(.index(7))
        #expect(knIdx.userDebugDescription == #"No value associated with key "Index 7"."#)

        // 3. _throwMissingRequiredField: single literal, NUL-delimited table, embedded NUL, single-scalar StaticString
        let errSolo = #expect(throws: CodingError.Decoding.self) {
            try CodingError._throwMissingRequiredField("solo")
        }
        #expect(errSolo?.userDebugDescription == "Missing required field 'solo'")

        let errTable = #expect(throws: CodingError.Decoding.self) {
            try CodingError._throwMissingRequiredField(missingBit: 1, nulSeparatedNames: "first\0second\0third")
        }
        #expect(errTable?.userDebugDescription == "Missing required field 'second'")

        let errNul = #expect(throws: CodingError.Decoding.self) {
            try CodingError._throwMissingRequiredField("a\0b")
        }
        #expect(errNul?.userDebugDescription == "Missing required field 'a\0b'")

        let errScalar = #expect(throws: CodingError.Decoding.self) {
            try CodingError._throwMissingRequiredField("é")
        }
        #expect(errScalar?.userDebugDescription == "Missing required field 'é'")

        // 4. SourceLocation.debugDescription combinations (including negative & Int.max)
        typealias Loc = CodingError._Decoding.SourceLocation
        #expect(Loc().debugDescription == "")
        #expect(Loc(line: 1).debugDescription == "Line: 1")
        #expect(Loc(column: 5).debugDescription == "Column: 5")
        #expect(Loc(byteOffset: 99).debugDescription == "Offset: 99")
        #expect(Loc(line: 12, column: 34, byteOffset: 567).debugDescription == "Line: 12 Column: 34 Offset: 567")
        #expect(Loc(line: -1, column: 0, byteOffset: Int.max).debugDescription == "Line: -1 Column: 0 Offset: \(Int.max)")

        // 5. Full CodingError._Decoding & _Encoding debugDescription with nested CodingPath, location, underlying
        let path = CodingPath([.index(0), .stringKey("items"), .integerKey(3), .index(2), .stringKey("name")])
        let fullDec = CodingError.dataCorrupted(
            at: path,
            debugDescription: "bad value",
            underlyingError: .init(description: "root cause"),
            sourceLocation: Loc(line: 3, column: 9, byteOffset: 41)
        )
        #expect(
            fullDec.debugDescription
                == "DecodingError: Data corrupted, at path: [0].items.3[2].name, (bad value), at Line: 3 Column: 9 Offset: 41, underlying: root cause"
        )

        let fullEnc = CodingError.invalidEncodedValue(
            valueDescription: "NaN",
            at: CodingPath([.stringKey("metrics"), .index(1)]),
            debugDescription: "non-finite",
            underlyingError: .init(description: "ieee754")
        )
        #expect(
            fullEnc.debugDescription
                == "EncodingError: Invalid value: NaN, at path: metrics[1], (non-finite), underlying: ieee754"
        )

        // 6. CommonStructEncoder StaticStringEncodingField fast path with keys needing JSON escaping (compact & pretty)
        let escVal = CommonEscapedKeyFixture(quoted: "v1", slash: 2, newline: true, singleChar: 3.5)
        let compact = try encodeCommonJSON(escVal)
        #expect(compact == #"{"a\"b":"v1","c\\d":2,"e\nf":true,"é":3.5}"#)
        let decoded = try NewJSONDecoder().decode(CommonEscapedKeyFixture.self, from: Data(compact.utf8))
        #expect(decoded == escVal)

        var prettyOpts = NewJSONEncoder.Options()
        prettyOpts.pretty = true
        let pretty = try encodeCommonJSON(escVal, options: prettyOpts)
        #expect(try NewJSONDecoder().decode(CommonEscapedKeyFixture.self, from: Data(pretty.utf8)) == escVal)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeCommonJSON<T: CommonEncodable>(_ value: T, options: NewJSONEncoder.Options = .init()) throws(CodingError.Encoding) -> String {
    let data = try NewJSONEncoder(options: options).encode(value)
    return String(decoding: data, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonCodable
private struct CommonEscapedKeyFixture: Equatable {
    @CodingKey("a\"b") let quoted: String
    @CodingKey("c\\d") let slash: Int
    @CodingKey("e\nf") let newline: Bool
    @CodingKey("é") let singleChar: Double
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
private struct InlineArrayStructFixture {
    let d0: InlineArray<0, Double>
    let d2: InlineArray<2, Double>
    let f3: InlineArray<3, Float>
    let i4: InlineArray<4, Int>
    let i64_2: InlineArray<2, Int64>
    let u64_2: InlineArray<2, UInt64>
    let b4: InlineArray<4, UInt8>
}
