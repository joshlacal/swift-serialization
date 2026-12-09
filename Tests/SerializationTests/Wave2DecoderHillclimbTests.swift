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
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
import NewCodable

// MARK: - Helpers

private struct SplitMix64 {
    var state: UInt64
    init(seed: UInt64) { self.state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave2AllBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(span.byteCount)
        for i in 0..<span.byteCount {
            out.append(span.unsafeLoad(fromUncheckedByteOffset: i, as: UInt8.self))
        }
        return out
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        while let byte = try iterator.next() {
            out.append(byte)
        }
        return out
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { array }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave2BytesBox: Equatable, JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave2BytesBox {
        Wave2BytesBox(bytes: try decoder.decodeBytes(visitor: Wave2AllBytesVisitor()))
    }
}

/// Wrapper that forces decoding through `CommonDecodable` (rather than `JSONDecodable`).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct CommonOnlyBox<T: CommonDecodable>: JSONDecodable {
    let value: T
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> CommonOnlyBox<T> {
        CommonOnlyBox(value: try T.decode(from: &decoder))
    }
}

/// Struct with keys spanning 1..35 bytes to exercise every `_rawBytesEqual` length bucket
/// (1B, 2..3B UInt16, 4..7B UInt32, 8..15B UInt64, 16..32B overlapping SIMD16, >32B memcmp).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct VariableLengthKeysStruct: Equatable {
    let a: Int
    let ab: Int
    let abc: Int
    let abcd: Int
    let abcdefg: Int
    let abcdefgh: Int
    let k15_abcdefghijk: Int
    let k16_abcdefghijkl: Int
    let k17_abcdefghijklm: Int
    let k24_abcdefghijklmnopqrst: Int
    let k31_abcdefghijklmnopqrstuvwxyz1: Int
    let k32_abcdefghijklmnopqrstuvwxyz12: Int
    let k33_abcdefghijklmnopqrstuvwxyz123: Int
    let k35_abcdefghijklmnopqrstuvwxyz12345: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PeekFirstOnly: JSONDecodable {
    let tag: String?
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> PeekFirstOnly {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "target") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            return PeekFirstOnly(tag: tag)
        }
    }
}

#if canImport(Darwin) || canImport(Glibc)
/// Allocates a 2-page region with a `PROT_NONE` guard page as the second page, copies `bytes`
/// flush against the end of the first page (so `bytes.count` bytes precede an unreadable page),
/// and invokes `body` with a `RawSpan` over those exact bytes. Any 1-byte overread by SIMD,
/// SWAR, or scalar loops immediately faults.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func withGuardPageBuffer<R, E: Error>(
    _ bytes: [UInt8],
    _ body: (RawSpan) throws(E) -> R
) throws(E) -> R {
    let pageSize = Int(getpagesize())
    precondition(bytes.count <= pageSize, "Guard-page test payload must fit in one page")
    #if canImport(Darwin)
    let anonFlag = MAP_ANON
    #else
    let anonFlag = MAP_ANONYMOUS
    #endif
    let base = mmap(nil, pageSize * 2, PROT_READ | PROT_WRITE, MAP_PRIVATE | anonFlag, -1, 0)
    precondition(base != MAP_FAILED && base != nil, "mmap failed")
    defer { _ = munmap(base, pageSize * 2) }

    let guardPage = base!.advanced(by: pageSize)
    precondition(mprotect(guardPage, pageSize, PROT_NONE) == 0, "mprotect(PROT_NONE) failed")

    let startPtr = base!.advanced(by: pageSize - bytes.count)
    if !bytes.isEmpty {
        bytes.withUnsafeBytes { src in
            startPtr.copyMemory(from: src.baseAddress!, byteCount: bytes.count)
        }
    }
    let rawBuf = UnsafeRawBufferPointer(start: startPtr, count: bytes.count)
    return try body(RawSpan(_unsafeBytes: rawBuf))
}
#endif

// MARK: - Test Suite

@Suite("Wave 2 Decoder Hillclimb Correctness & Safety")
struct Wave2DecoderHillclimbTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decode<T: JSONDecodable>(_: T.Type, _ json: String) throws(CodingError.Decoding) -> T {
        try NewJSONDecoder().decode(T.self, from: Data(json.utf8).bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decodeBytes<T: JSONDecodable>(_: T.Type, _ bytes: [UInt8]) throws(CodingError.Decoding) -> T {
        let span = bytes.span.bytes
        return try NewJSONDecoder().decode(T.self, from: span)
    }

    // MARK: 1. VM Guard-Page Boundary Tests (zero page-crossing overreads)

    #if canImport(Darwin) || canImport(Glibc)
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Guard page: SIMD/SWAR string, whitespace, number, literal, key, Base64, and skip paths never overread")
    func guardPageBoundaryNoOverread() throws {
        let decoder = NewJSONDecoder()

        // 1a. ASCII, non-ASCII, and escaped strings across 0...65 byte payloads flush to guard page.
        for len in 0...65 {
            let ascii = String(repeating: "x", count: len)
            let asciiBytes = Array("\"\(ascii)\"".utf8)
            let decoded = try withGuardPageBuffer(asciiBytes) { span throws(CodingError.Decoding) in
                try decoder.decode(String.self, from: span)
            }
            #expect(decoded == ascii)

            // Escaped string at every tail distance 0...34
            if len <= 34 {
                let esc = "\"" + String(repeating: "a", count: len) + "\\n\\u0041\""
                let decodedEsc = try withGuardPageBuffer(Array(esc.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(String.self, from: span)
                }
                #expect(decodedEsc == String(repeating: "a", count: len) + "\nA")

                // Non-ASCII UTF-8 ending near guard page
                let nonASCII = String(repeating: "b", count: len) + "é€🚀"
                let decodedUTF8 = try withGuardPageBuffer(Array("\"\(nonASCII)\"".utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(String.self, from: span)
                }
                #expect(decodedUTF8 == nonASCII)
            }

            // Unterminated string right at guard page throws without overreading
            let unterminated = Array(("\"" + String(repeating: "z", count: len)).utf8)
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(unterminated) { span throws(CodingError.Decoding) in
                    try decoder.decode(String.self, from: span)
                }
            }
        }

        // 1b. Leading and trailing whitespace 0...65 bytes flush to guard page.
        for wsLen in 0...65 {
            let ws = String(repeating: " ", count: wsLen)
            let leadBytes = Array((ws + "42").utf8)
            #expect(try withGuardPageBuffer(leadBytes) { span throws(CodingError.Decoding) in
                try decoder.decode(Int.self, from: span)
            } == 42)

            let trailBytes = Array(("42" + ws).utf8)
            #expect(try withGuardPageBuffer(trailBytes) { span throws(CodingError.Decoding) in
                try decoder.decode(Int.self, from: span)
            } == 42)

            // Whitespace-only input flush to guard page throws cleanly
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(ws.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(Int.self, from: span)
                }
            }
        }

        // 1c. Integers (1..20 digits) & floats right against guard page.
        let intPayloads = [
            "0", "-0", "7", "42", "255", "1234", "12345678", "1234567890123456",
            "123456789012345678", "9223372036854775807", "-9223372036854775808",
        ]
        for s in intPayloads {
            let expected = Int64(s)!
            #expect(try withGuardPageBuffer(Array(s.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(Int64.self, from: span)
            } == expected)
        }
        #expect(try withGuardPageBuffer(Array("18446744073709551615".utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(UInt64.self, from: span)
        } == UInt64.max)
        #expect(try withGuardPageBuffer(Array("255".utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(UInt8.self, from: span)
        } == 255)
        for badNum in ["-", "00", "-00", "1e", "1."] {
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(badNum.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(Int64.self, from: span)
                }
            }
        }

        let floatPayloads = [
            "0.0", "-0.0", "1.5", "-73.567256", "0.00000000000000000123",
            "3.1415926535897932384626433", "1e-300", "1.7976931348623157e308",
        ]
        for s in floatPayloads {
            #expect(try withGuardPageBuffer(Array(s.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(Double.self, from: span)
            }.bitPattern == Double(s)!.bitPattern)
        }
        for s in ["0.0", "-0.0", "3.1415927", "1.17549435e-38", "3.4028234e38", "0.00000000000000012345"] {
            #expect(try withGuardPageBuffer(Array(s.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(Float.self, from: span)
            }.bitPattern == Float(s)!.bitPattern)
        }

        // 1d. Bool / null valid and truncated literals right against guard page.
        #expect(try withGuardPageBuffer(Array("true".utf8)) { try decoder.decode(Bool.self, from: $0) } == true)
        #expect(try withGuardPageBuffer(Array("false".utf8)) { try decoder.decode(Bool.self, from: $0) } == false)
        #expect(try withGuardPageBuffer(Array("null".utf8)) { try decoder.decode(Int?.self, from: $0) } == nil)
        for trunc in ["t", "tr", "tru", "f", "fa", "fal", "fals", "n", "nu", "nul"] {
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(trunc.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(Bool?.self, from: span)
                }
            }
        }

        // 1e. Struct keys spanning 1..35 bytes (including 16..32B SIMD16 overlap) flush to guard page.
        let fullObj = """
        {"a":1,"ab":2,"abc":3,"abcd":4,"abcdefg":7,"abcdefgh":8,"k15_abcdefghijk":15,"k16_abcdefghijkl":16,"k17_abcdefghijklm":17,"k24_abcdefghijklmnopqrst":24,"k31_abcdefghijklmnopqrstuvwxyz1":31,"k32_abcdefghijklmnopqrstuvwxyz12":32,"k33_abcdefghijklmnopqrstuvwxyz123":33,"k35_abcdefghijklmnopqrstuvwxyz12345":35}
        """
        let decodedStruct = try withGuardPageBuffer(Array(fullObj.utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(VariableLengthKeysStruct.self, from: span)
        }
        #expect(decodedStruct.k16_abcdefghijkl == 16)
        #expect(decodedStruct.k17_abcdefghijklm == 17)
        #expect(decodedStruct.k31_abcdefghijklmnopqrstuvwxyz1 == 31)
        #expect(decodedStruct.k32_abcdefghijklmnopqrstuvwxyz12 == 32)
        #expect(decodedStruct.k33_abcdefghijklmnopqrstuvwxyz123 == 33)
        #expect(decodedStruct.k35_abcdefghijklmnopqrstuvwxyz12345 == 35)

        // Truncated key prefixes right at guard page throw safely
        let objBytes = Array(fullObj.utf8)
        for cut in stride(from: 1, to: objBytes.count, by: 5) {
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(objBytes.prefix(cut))) { span throws(CodingError.Decoding) in
                    try decoder.decode(VariableLengthKeysStruct.self, from: span)
                }
            }
        }

        // 1f. SIMD16 Base64 (0..51 raw bytes => 0..68 Base64 chars) flush to guard page.
        for rawLen in 0...51 {
            let raw = (0..<rawLen).map { UInt8(($0 &* 37 &+ 13) & 0xFF) }
            let b64 = Data(raw).base64EncodedString()
            let json = Array("\"\(b64)\"".utf8)
            let box = try withGuardPageBuffer(json) { span throws(CodingError.Decoding) in
                try decoder.decode(Wave2BytesBox.self, from: span)
            }
            #expect(box.bytes == raw)
        }

        // 1g. fastSkipContainer & _validateAndSkip flush to guard page across 2..70 byte containers.
        for pad in 0...50 {
            let skipPayload = "{\"skip\":[\(String(repeating: "1,", count: pad))1],\"target\":\"hit\"}"
            let peeked = try withGuardPageBuffer(Array(skipPayload.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(PeekFirstOnly.self, from: span)
            }
            #expect(peeked.tag == "hit")
        }
    }
    #endif

    // MARK: 2. Binary32 (Float) Eisel-Lemire & Double Lazy-Lo / Long-Zero Differential Fuzz

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Float32 Eisel-Lemire tier & strtof fallback match Float(String) bit-for-bit across edges and 2000 random samples")
    func float32DifferentialFuzz() throws {
        // Targeted boundary literals: subnormals, exact midpoints, near-ties, leading-zero runs, -0.0
        let edgeCases = [
            "0", "-0", "0.0", "-0.0", "0.0000000000000000000000000", "-0.0000000000000000000012345",
            "1.401298464324817e-45", "1e-45", "7.006492321624086e-46",
            "1.1754942106924411e-38", "1.1754942807573643e-38", "1.1754943508222875e-38",
            "1.0000000596046448", "1.000000059604644775390625", "1.0000001192092896",
            "16777215", "16777216", "16777217", "16777218", "16777219",
            "3.14159265", "3.14159265358979323846", "0.1234567890123456789",
            "3.4028234663852886e38", "-3.4028234663852886e38",
            "3.4028235677973366e38", "-3.4028235677973366e38",
            "8388608.5", "8388609.5", "8388610.5", "1.5e-45", "2.1e-45",
        ]
        for s in edgeCases {
            let expected = Float(s)!
            let actual = try decode(Float.self, s)
            #expect(actual.bitPattern == expected.bitPattern, "Float mismatch for \(s): got \(actual) (\(actual.bitPattern)) vs \(expected) (\(expected.bitPattern))")
        }

        // Float32 overflow to infinity and non-zero underflow to zero must both throw
        // (NewJSONDecoder rejects non-representable numbers via numberIsNotRepresentableInSwift).
        for unrep in [
            "3.4028235677973367e38", "-3.4028235677973367e38", "1e39", "-1e39", "1e300",
            "7.006492321624085e-46", "-7.006492321624085e-46", "1e-46", "-1e-46", "1e-65",
        ] {
            #expect(throws: CodingError.Decoding.self, "Expected Float unrepresentable throw for \(unrep)") {
                _ = try decode(Float.self, unrep)
            }
        }

        // Deterministic differential fuzz across 2,000 random decimal floats (including 7..22 digits,
        // leading zero fractional runs, negative signs, exponents -48...38)
        var rng = SplitMix64(seed: 0x5EED_F320_CAFE_BABE)
        for i in 0..<2000 {
            let neg = (rng.next() & 1) == 1 ? "-" : ""
            let s: String
            switch i % 5 {
            case 0:
                // 8..19 digit mantissa + exponent in -46...38
                let digitsCount = 8 + Int(rng.next() % 12)
                var digits = String(1 + Int(rng.next() % 9))
                for _ in 1..<digitsCount {
                    digits.append(Character(UnicodeScalar(48 + Int(rng.next() % 10))!))
                }
                let exp = Int(rng.next() % 85) - 46
                s = "\(neg)\(digits.prefix(1)).\(digits.dropFirst())e\(exp)"
            case 1:
                // Long leading-zero fractional run (0.000...ddd)
                let zeros = Int(rng.next() % 28)
                let mant = rng.next() % 999_999_999 + 1
                s = "\(neg)0.\(String(repeating: "0", count: zeros))\(mant)"
            case 2:
                // Integer + fractional coordinate style
                let whole = rng.next() % 1000
                let frac = rng.next() % 1_000_000_000
                s = "\(neg)\(whole).\(frac)"
            case 3:
                // Near-tie 24-bit midpoint probes
                let oddOrEven = (rng.next() & 0x7F_FFFF) | 0x80_0000
                let scaled = Double(oddOrEven) + 0.5
                let exp = Int(rng.next() % 60) - 30
                s = "\(neg)\(scaled)e\(exp)"
            default:
                // 20..26 digit truncation fallback test
                let hi = rng.next() % 9_000_000_000 + 1_000_000_000
                let lo = rng.next() % 9_000_000_000_000 + 1_000_000_000_000
                let exp = Int(rng.next() % 70) - 35
                s = "\(neg)\(hi).\(lo)e\(exp)"
            }
            guard let expected = Float(s) else { continue }
            let hasNonZeroMantissa = s.prefix(while: { $0 != "e" && $0 != "E" }).contains(where: { $0 >= "1" && $0 <= "9" })
            if !expected.isFinite || (expected == 0 && hasNonZeroMantissa) {
                #expect(throws: CodingError.Decoding.self, "Expected unrepresentable throw for \(s)") {
                    _ = try decode(Float.self, s)
                }
            } else {
                let actual = try decode(Float.self, s)
                #expect(actual.bitPattern == expected.bitPattern, "Float mismatch on \(s)")
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Double lazy-lo Eisel-Lemire & long-zero-fraction parser match Double(String) bit-for-bit across edges and 2000 random samples")
    func doubleDifferentialFuzz() throws {
        let edgeCases = [
            "0", "-0", "0.0", "-0.0",
            "0.0000000000000000000000000000000000000001",
            "-0.00000000000000000000000001234567890123456789",
            "0.12345678", "0.1234567890123456", "0.0000000012345678",
            "5e-324", "4.9406564584124654e-324",
            "2.2250738585072011e-308", "2.2250738585072012e-308", "2.2250738585072014e-308",
            "1.7976931348623157e308", "-1.7976931348623157e308",
            "9007199254740992.0", "9007199254740993.0", "9007199254740992.5",
            "1.00000000000000011102230246251565404236316680908203125",
            "-73.567256", "45.501689", "180.0", "-180.0",
        ]
        for s in edgeCases {
            let expected = Double(s)!
            let actual = try decode(Double.self, s)
            #expect(actual.bitPattern == expected.bitPattern, "Double mismatch for \(s)")
        }

        for unrep in [
            "1.7976931348623159e308", "-1.7976931348623159e308", "1e309", "-1e309", "1e999999",
            "2.47e-324", "-2.47e-324", "1e-325", "-1e-325", "1e-345",
        ] {
            #expect(throws: CodingError.Decoding.self, "Expected Double unrepresentable throw for \(unrep)") {
                _ = try decode(Double.self, unrep)
            }
        }

        var rng = SplitMix64(seed: 0x5EED_D640_CAFE_BABE)
        for i in 0..<2000 {
            let neg = (rng.next() & 1) == 1 ? "-" : ""
            let s: String
            switch i % 4 {
            case 0:
                // 15..20 significant digits spanning full exponent range -325...308
                let digitsCount = 15 + Int(rng.next() % 6)
                var digits = String(1 + Int(rng.next() % 9))
                for _ in 1..<digitsCount {
                    digits.append(Character(UnicodeScalar(48 + Int(rng.next() % 10))!))
                }
                let exp = Int(rng.next() % 634) - 325
                s = "\(neg)\(digits.prefix(1)).\(digits.dropFirst())e\(exp)"
            case 1:
                // Leading zero fractional runs (1..40 zeros) + 1..19 digits
                let zeros = Int(rng.next() % 40) + 1
                let tail = rng.next() % 9_999_999_999_999_999 + 1
                s = "\(neg)0.\(String(repeating: "0", count: zeros))\(tail)"
            case 2:
                // Short coordinate-style 1-2 integer digits + 4..12 frac digits
                let whole = rng.next() % 180
                let frac = rng.next() % 999_999_999_999
                s = "\(neg)\(whole).\(frac)"
            default:
                // 25+ digit exact fallback strings
                let a = rng.next() % 9_000_000_000_000 + 1_000_000_000_000
                let b = rng.next() % 9_000_000_000_000 + 1_000_000_000_000
                let exp = Int(rng.next() % 600) - 300
                s = "\(neg)\(a).\(b)e\(exp)"
            }
            guard let expected = Double(s) else { continue }
            let hasNonZeroMantissa = s.prefix(while: { $0 != "e" && $0 != "E" }).contains(where: { $0 >= "1" && $0 <= "9" })
            if !expected.isFinite || (expected == 0 && hasNonZeroMantissa) {
                #expect(throws: CodingError.Decoding.self, "Expected Double unrepresentable throw for \(s)") {
                    _ = try decode(Double.self, s)
                }
            } else {
                let actual = try decode(Double.self, s)
                #expect(actual.bitPattern == expected.bitPattern, "Double mismatch on \(s)")
            }
        }
        // Extreme exponents exceeding the fast-path 10_000 clamp must set `isTruncated = true`
        // and fall back to exact C-locale strtod_l / strtof_l (no silent cancellation or false throw).
        let hugeUnderflow = "1" + String(repeating: "0", count: 10_018) + "e-100000" // 10^-89982 -> must throw
        let hugeOverflow = "0." + String(repeating: "0", count: 10_000) + "1e100000" // 10^89999 -> must throw
        let hugeExactOne = "1" + String(repeating: "0", count: 100_000) + "e-100000" // exact 1.0
        let hugeFracExactOne = "0." + String(repeating: "0", count: 99_999) + "1e100000" // exact 1.0
        #expect(throws: CodingError.Decoding.self) { _ = try decode(Double.self, hugeUnderflow) }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(Float.self, hugeUnderflow) }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(Double.self, hugeOverflow) }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(Float.self, hugeOverflow) }
        #expect(try decode(Double.self, hugeExactOne) == 1.0)
        #expect(try decode(Float.self, hugeExactOne) == 1.0)
        #expect(try decode(Double.self, hugeFracExactOne) == 1.0)
        #expect(try decode(Float.self, hugeFracExactOne) == 1.0)
    }

    // MARK: 3. Unified <=64-Bit & 128-Bit Integer Edge Matrix + Int.KeyDecodingVisitor

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("All 12 integer widths handle min/max, digit boundaries, overflow, float retry, and syntax errors")
    func integerEdgeMatrixAll12Widths() throws {
        func verifySigned<T: FixedWidthInteger & SignedInteger & JSONDecodable>(_ type: T.Type, overMin: String, overMax: String) throws {
            #expect(try decode(type, "0") == 0)
            #expect(try decode(type, "-0") == 0)
            #expect(try decode(type, "-0.0") == 0)
            #expect(try decode(type, "1") == 1)
            #expect(try decode(type, "-1") == -1)
            #expect(try decode(type, String(T.min)) == T.min)
            #expect(try decode(type, String(T.max)) == T.max)
            #expect(try decode(type, "1e2") == 100)
            #expect(try decode(type, "-1e2") == -100)
            #expect(try decode(type, "120.0") == 120)
            #expect(try decode(type, "2000e-2") == 20)
            #expect(try decode(type, "99999999999999999999e-18") == 100)
            for bad in [overMin, overMax, "00", "-00", "01", "-", "-a", "-.5", "+1", "1.5", "1e-1"] {
                #expect(throws: CodingError.Decoding.self, "\(type) should reject \(bad)") {
                    _ = try decode(type, bad)
                }
            }
        }

        func verifyUnsigned<T: FixedWidthInteger & UnsignedInteger & JSONDecodable>(_ type: T.Type, overMax: String) throws {
            #expect(try decode(type, "0") == 0)
            #expect(try decode(type, "-0") == 0)
            #expect(try decode(type, "-0.0") == 0)
            #expect(try decode(type, "1") == 1)
            #expect(try decode(type, String(T.max)) == T.max)
            #expect(try decode(type, "1e2") == 100)
            #expect(try decode(type, "120.0") == 120)
            #expect(try decode(type, "2000e-2") == 20)
            for bad in ["-1", overMax, "00", "-00", "01", "-", "-a", "-.5", "+1", "1.5", "1e-1"] {
                #expect(throws: CodingError.Decoding.self, "\(type) should reject \(bad)") {
                    _ = try decode(type, bad)
                }
            }
        }

        try verifySigned(Int8.self, overMin: "-129", overMax: "128")
        try verifySigned(Int16.self, overMin: "-32769", overMax: "32768")
        try verifySigned(Int32.self, overMin: "-2147483649", overMax: "2147483648")
        try verifySigned(Int64.self, overMin: "-9223372036854775809", overMax: "9223372036854775808")
        try verifySigned(Int.self, overMin: "-9223372036854775809", overMax: "9223372036854775808")
        try verifySigned(Int128.self, overMin: "-170141183460469231731687303715884105729", overMax: "170141183460469231731687303715884105728")

        try verifyUnsigned(UInt8.self, overMax: "256")
        try verifyUnsigned(UInt16.self, overMax: "65536")
        try verifyUnsigned(UInt32.self, overMax: "4294967296")
        try verifyUnsigned(UInt64.self, overMax: "18446744073709551616")
        try verifyUnsigned(UInt.self, overMax: "18446744073709551616")
        try verifyUnsigned(UInt128.self, overMax: "340282366920938463463374607431768211456")

        // Digit-length sweep (1..19 digits) covering 1..3B scalar, 4B SWAR, 8B SWAR, 16B SWAR, 18B & 19B tail
        var acc: Int64 = 0
        for d in 1...18 {
            acc = acc * 10 + Int64((d % 9) + 1)
            #expect(try decode(Int64.self, String(acc)) == acc)
            #expect(try decode(Int64.self, String(-acc)) == -acc)
            #expect(try decode(UInt64.self, String(acc)) == UInt64(acc))
        }
        // 19-digit and 20-digit boundary values
        #expect(try decode(Int64.self, "9223372036854775806") == Int64.max - 1)
        #expect(try decode(Int64.self, "-9223372036854775807") == Int64.min + 1)
        #expect(try decode(UInt64.self, "10000000000000000000") == 10_000_000_000_000_000_000)
        #expect(try decode(UInt64.self, "18446744073709551614") == UInt64.max - 1)
        // 20-digit overflow in signed and unsigned
        #expect(throws: CodingError.Decoding.self) { _ = try decode(Int64.self, "10000000000000000000") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(UInt64.self, "18446744073709551616") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(UInt64.self, "99999999999999999999") }

        // Int8 / UInt8 exact 1..3 digit fast path
        for v in 0...255 {
            #expect(try decode(UInt8.self, String(v)) == UInt8(v))
        }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(UInt8.self, "256") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(UInt8.self, "999") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(UInt8.self, "1000") }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Int.KeyDecodingVisitor parses Int.min / Int.max without overflow and rejects invalid keys")
    func intDictionaryKeyMinMax() throws {
        let json = """
        {"\(Int.min)":"min","\(Int.max)":"max","0":"zero","-0":"negzero","+42":"plus","-1":"neg1"}
        """
        let dict = try decode([Int: String].self, json)
        #expect(dict[Int.min] == "min")
        #expect(dict[Int.max] == "max")
        #expect(dict[0] == "zero") // first-occurrence-wins over "-0"
        #expect(dict[42] == "plus")
        #expect(dict[-1] == "neg1")

        // Also verify via CommonDecodable path
        let commonDict = try decode(CommonOnlyBox<[Int: String]>.self, json).value
        #expect(commonDict == dict)

        for badKey in ["", "-", "+", "-9223372036854775809", "9223372036854775808", "12a", " 1", "1 "] {
            #expect(throws: CodingError.Decoding.self, "Expected Int key rejection for \(badKey)") {
                _ = try decode([Int: Int].self, "{\"\(badKey)\":1}")
            }
        }
    }

    // MARK: 4. Stack-Staged Primitive Arrays & InlineArray Edge/Error/CodingPath Parity

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Fast primitive arrays and String arrays match across lengths 0..100, whitespace, trailing commas, and CommonDecodable")
    func stackStagedPrimitiveArrays() throws {
        let lengths = [0, 1, 2, 15, 16, 31, 32, 33, 63, 64, 65, 100]

        for n in lengths {
            let doubles = (0..<n).map { Double($0) * 1.25 - 50.0 }
            let floats = (0..<n).map { Float($0) * 0.5 - 10.0 }
            let u8s = (0..<n).map { UInt8($0 & 0xFF) }
            let i64s = (0..<n).map { Int64($0) * 1_000_000_000 - 50_000_000_000 }
            let u64s = (0..<n).map { UInt64($0) * 1_000_000_000_000 }
            let ints = (0..<n).map { $0 - 50 }
            let i32s = (0..<n).map { Int32($0) * 1000 - 50_000 }
            let strings = (0..<n).map { "item_\($0)" }

            let dCompact = "[" + doubles.map { String($0) }.joined(separator: ",") + "]"
            let dPretty = n == 0 ? "[ \n\t ]" : "[ \n " + doubles.map { String($0) }.joined(separator: " , \n ") + " , ]"
            #expect(try decode([Double].self, dCompact) == doubles)
            #expect(try decode([Double].self, dPretty) == doubles)
            #expect(try decode(CommonOnlyBox<[Double]>.self, dCompact).value == doubles)

            let fCompact = "[" + floats.map { String($0) }.joined(separator: ",") + "]"
            #expect(try decode([Float].self, fCompact) == floats)
            #expect(try decode(CommonOnlyBox<[Float]>.self, fCompact).value == floats)

            let u8Compact = "[" + u8s.map { String($0) }.joined(separator: ",") + "]"
            let u8Pretty = n == 0 ? "[]" : "[ " + u8s.map { String($0) }.joined(separator: ", ") + ", ]"
            #expect(try decode([UInt8].self, u8Compact) == u8s)
            #expect(try decode([UInt8].self, u8Pretty) == u8s)
            #expect(try decode(CommonOnlyBox<[UInt8]>.self, u8Compact).value == u8s)

            let i64Compact = "[" + i64s.map { String($0) }.joined(separator: ",") + "]"
            #expect(try decode([Int64].self, i64Compact) == i64s)
            #expect(try decode(CommonOnlyBox<[Int64]>.self, i64Compact).value == i64s)

            let u64Compact = "[" + u64s.map { String($0) }.joined(separator: ",") + "]"
            #expect(try decode([UInt64].self, u64Compact) == u64s)
            #expect(try decode(CommonOnlyBox<[UInt64]>.self, u64Compact).value == u64s)

            let intCompact = "[" + ints.map { String($0) }.joined(separator: ",") + "]"
            #expect(try decode([Int].self, intCompact) == ints)
            #expect(try decode(CommonOnlyBox<[Int]>.self, intCompact).value == ints)

            let i32Compact = "[" + i32s.map { String($0) }.joined(separator: ",") + "]"
            #expect(try decode([Int32].self, i32Compact) == i32s)
            #expect(try decode(CommonOnlyBox<[Int32]>.self, i32Compact).value == i32s)

            let strCompact = "[" + strings.map { "\"\($0)\"" }.joined(separator: ",") + "]"
            let strPretty = n == 0 ? "[ ]" : "[ " + strings.map { "\"\($0)\"" }.joined(separator: " , ") + " , ]"
            #expect(try decode([String].self, strCompact) == strings)
            #expect(try decode([String].self, strPretty) == strings)
            #expect(try decode(CommonOnlyBox<[String]>.self, strCompact).value == strings)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Fast primitive arrays report exact codingPath across stack/heap staging boundaries and reject invalid syntax")
    func stackStagedArrayErrorsAndCodingPath() {
        // Verify exact codingPath at indices 0, 1, 31, 32, 33 (spanning the 32-element flush boundary)
        for badIdx in [0, 1, 31, 32, 33] {
            let elems = (0..<36).map { $0 == badIdx ? "\"oops\"" : "\($0)" }
            let json = "{\"arr\":[\(elems.joined(separator: ","))]}"
            do {
                _ = try decode([String: [Double]].self, json)
                Issue.record("Expected Double error at index \(badIdx)")
            } catch let err {
                #expect(err.codingPath?.description == "arr[\(badIdx)]", "Double path at \(badIdx): \(String(describing: err.codingPath))")
            }

            do {
                _ = try decode([String: [Int]].self, json)
                Issue.record("Expected Int error at index \(badIdx)")
            } catch let err {
                #expect(err.codingPath?.description == "arr[\(badIdx)]", "Int path at \(badIdx): \(String(describing: err.codingPath))")
            }

            // Overflow inside [UInt8] and [Int32] at badIdx
            let ovfU8 = (0..<36).map { $0 == badIdx ? "256" : "1" }
            do {
                _ = try decode([String: [UInt8]].self, "{\"u8\":[\(ovfU8.joined(separator: ","))]}")
                Issue.record("Expected UInt8 overflow at \(badIdx)")
            } catch let err {
                #expect(err.codingPath?.description == "u8[\(badIdx)]", "UInt8 path at \(badIdx): \(String(describing: err.codingPath))")
            }

            let ovfI32 = (0..<36).map { $0 == badIdx ? "2147483648" : "1" }
            do {
                _ = try decode([String: [Int32]].self, "{\"i32\":[\(ovfI32.joined(separator: ","))]}")
                Issue.record("Expected Int32 overflow at \(badIdx)")
            } catch let err {
                #expect(err.codingPath?.description == "i32[\(badIdx)]", "Int32 path at \(badIdx): \(String(describing: err.codingPath))")
            }

            // Type mismatch inside [String] at badIdx
            let badStr = (0..<36).map { $0 == badIdx ? "123" : "\"ok\"" }
            do {
                _ = try decode([String: [String]].self, "{\"s\":[\(badStr.joined(separator: ","))]}")
                Issue.record("Expected String typeMismatch at \(badIdx)")
            } catch let err {
                #expect(err.codingPath?.description == "s[\(badIdx)]", "String path at \(badIdx): \(String(describing: err.codingPath))")
            }
        }

        // Separator error reports index of preceding element (matches _decodeArray)
        do {
            _ = try decode([String: [Int]].self, "{\"arr\":[1,2 3]}")
            Issue.record("Expected separator error")
        } catch let err {
            #expect(err.codingPath?.description == "arr[1]")
        }

        // Malformed array syntax
        for bad in ["[,]", "[1,,2]", "[1,", "[1 2]", "[1,2", "123"] {
            #expect(throws: CodingError.Decoding.self) { _ = try decode([Double].self, bad) }
            #expect(throws: CodingError.Decoding.self) { _ = try decode([Int].self, bad) }
            #expect(throws: CodingError.Decoding.self) { _ = try decode([UInt8].self, bad) }
            #expect(throws: CodingError.Decoding.self) { _ = try decode([String].self, bad) }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("InlineArray decodes nested matrices and enforces exact count for JSONDecodable & CommonDecodable")
    func inlineArrayMatrixAndErrors() throws {
        let mJSON = "[[1,2,3,4],[5.5,6.5,7.5,8.5],[9,10,11,12],[13,14,15,16]]"
        let mat = try decode(InlineArray<4, InlineArray<4, Double>>.self, mJSON)
        #expect(mat[0][0] == 1.0)
        #expect(mat[1][2] == 7.5)
        #expect(mat[3][3] == 16.0)

        let matCommon = try decode(CommonOnlyBox<InlineArray<4, InlineArray<4, Double>>>.self, mJSON).value
        #expect(matCommon[1][2] == 7.5)
        #expect(matCommon[3][3] == 16.0)

        let empty = try decode(InlineArray<0, Int>.self, "[]")
        #expect(empty.count == 0)
        #expect(throws: CodingError.Decoding.self) { _ = try decode(InlineArray<0, Int>.self, "[1]") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(CommonOnlyBox<InlineArray<2, Int>>.self, "[1]") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(CommonOnlyBox<InlineArray<2, Int>>.self, "[1,2,3]") }
    }

    // MARK: 5. Single-Probe First-Occurrence-Wins Dictionary Semantics

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Single-probe dictionary insert preserves leading null on duplicate keys and validates duplicates")
    func singleProbeFirstWinsDictionary() throws {
        // Leading null MUST win over subsequent non-nil value (verifies `_modify` inserts nil value!)
        let dOptInt = try decode([String: Int?].self, #"{"a":null,"a":42,"b":7,"b":null}"#)
        #expect(dOptInt.keys.contains("a"))
        #expect(dOptInt["a"] == Optional<Int?>.some(nil))
        #expect(dOptInt["b"] == Optional<Int?>.some(7))

        let dOptStr = try decode([String: String?].self, #"{"k":null,"k":"later"}"#)
        #expect(dOptStr.keys.contains("k"))
        #expect(dOptStr["k"] == Optional<String?>.some(nil))

        let dIntKey = try decode([Int: Int?].self, #"{"1":null,"1":99,"2":5,"2":6}"#)
        #expect(dIntKey.keys.contains(1))
        #expect(dIntKey[1] == Optional<Int?>.some(nil))
        #expect(dIntKey[2] == Optional<Int?>.some(5))

        // CommonDecodable parity
        let cOptInt = try decode(CommonOnlyBox<[String: Int?]>.self, #"{"a":null,"a":42,"b":7,"b":null}"#).value
        #expect(cOptInt.keys.contains("a"))
        #expect(cOptInt["a"] == Optional<Int?>.some(nil))
        #expect(cOptInt["b"] == Optional<Int?>.some(7))

        // Duplicate invalid values MUST still be decoded and rejected
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode([String: Int].self, #"{"a":1,"a":"bad"}"#)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode([String: Int?].self, #"{"a":null,"a":"bad"}"#)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode(CommonOnlyBox<[String: Int?]>.self, #"{"a":null,"a":"bad"}"#)
        }
    }

    // MARK: 6. Signed-Int8 String Scanning & Hex LUT Edge Cases

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Signed-Int8 string scanner rejects all controls 0x00..0x1F and invalid UTF-8 at every lane 0..33")
    func signedInt8StringScanningEdges() throws {
        // Every unescaped control byte 0x00...0x1F at every lane offset 0...33 must throw
        for lane in 0...33 {
            for ctrl in UInt8(0x00)...UInt8(0x1F) {
                var bytes: [UInt8] = [0x22] // '"'
                bytes.append(contentsOf: repeatElement(UInt8(ascii: "a"), count: lane))
                bytes.append(ctrl)
                bytes.append(contentsOf: repeatElement(UInt8(ascii: "b"), count: 4))
                bytes.append(0x22)
                #expect(throws: CodingError.Decoding.self, "Control 0x\(String(ctrl, radix: 16)) at lane \(lane)") {
                    _ = try decodeBytes(String.self, bytes)
                }
            }
        }

        // Valid multi-byte UTF-8 straddling every lane 0...33 (across 16B and 32B boundaries)
        for lane in 0...33 {
            let prefix = String(repeating: "a", count: lane)
            let suffix = "tail"
            for multi in ["é", "€", "🚀", "é€🚀"] {
                let s = prefix + multi + suffix
                #expect(try decode(String.self, "\"\(s)\"") == s)
            }
        }

        // Invalid UTF-8 sequences at every lane 0...33 must throw
        let badUTF8Seqs: [[UInt8]] = [
            [0x80], [0xC0, 0xAF], [0xC1, 0x80], [0xE0, 0x80, 0xAF],
            [0xED, 0xA0, 0x80], [0xF5, 0x80, 0x80, 0x80], [0xFF], [0xC3],
        ]
        for lane in 0...33 {
            for seq in badUTF8Seqs {
                var bytes: [UInt8] = [0x22]
                bytes.append(contentsOf: repeatElement(UInt8(ascii: "a"), count: lane))
                bytes.append(contentsOf: seq)
                bytes.append(UInt8(ascii: "z"))
                bytes.append(0x22)
                #expect(throws: CodingError.Decoding.self, "Invalid UTF-8 \(seq) at lane \(lane)") {
                    _ = try decodeBytes(String.self, bytes)
                }
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Hex LUT unicode escapes, surrogate pairs, 512B stack-to-heap spill, and invalid \\u sequences")
    func hexLUTAndEscapedStringSpill() throws {
        // Exercise all hex digits 0-9, a-f, A-F and all 1..4B UTF-8 output lengths
        #expect(try decode(String.self, #""\u0041\u00e9\u20AC\uD83D\uDE80\u0000\u007f\u0080\u07ff\u0800\uffff""#)
                == "\u{0041}\u{00E9}\u{20AC}\u{1F680}\u{0000}\u{007F}\u{0080}\u{07FF}\u{0800}\u{FFFF}")
        #expect(try decode(String.self, #""\u00aB\u00Cd\u00eF\u0123\u4567\u89aB\uCdEf""#)
                == "\u{00AB}\u{00CD}\u{00EF}\u{0123}\u{4567}\u{89AB}\u{CDEF}")

        // Escaped strings crossing the 512-byte stack scratch buffer boundary
        for prefixLen in [500, 510, 511, 512, 513, 1024] {
            let prefix = String(repeating: "x", count: prefixLen)
            let json = "\"\(prefix)\\n\\u20AC\\uD83D\\uDE80end\""
            #expect(try decode(String.self, json) == "\(prefix)\n€🚀end")
        }

        // Invalid / truncated \u escapes (including ASCII boundary bytes adjacent to 0-9, A-F, a-f)
        let badEscapes = [
            #""\u""#, #""\u1""#, #""\u12""#, #""\u123""#,
            #""\u123/""#, #""\u123:""#, #""\u123@""#, #""\u123G""#, #""\u123`""#, #""\u123g""#,
            #""\uD800""#, #""\uDBFF""#, #""\uDC00""#, #""\uDFFF""#,
            #""\uD800\u0041""#, #""\uD800\uD800""#, #""\uD800x""#,
        ]
        for bad in badEscapes {
            #expect(throws: CodingError.Decoding.self, "Should reject \(bad)") {
                _ = try decode(String.self, bad)
            }
        }
    }

    // MARK: 7. SIMD16 Base64 Differential & Exhaustive Invalid-Byte Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 Base64 matches Foundation across lengths 0..1024, escaped slashes, and JSONPrimitiveDecoder")
    func simd16Base64Differential() throws {
        var rng = SplitMix64(seed: 0xB45E_6416_CAFE_0001)
        let lengths = Array(0...300) + [511, 512, 513, 1000, 1024]

        for len in lengths {
            var raw = [UInt8](repeating: 0, count: len)
            for i in 0..<len {
                raw[i] = UInt8(truncatingIfNeeded: rng.next())
            }
            let b64 = Data(raw).base64EncodedString()
            let json = "\"\(b64)\""

            let decoded = try decode(Wave2BytesBox.self, json)
            #expect(decoded.bytes == raw, "JSONParserDecoder Base64 mismatch at len \(len)")

            // Also test JSONPrimitiveDecoder on representative lengths (<=256B stack & >256B heap)
            if len <= 64 || len == 255 || len == 256 || len == 257 || len == 512 {
                var primDec = JSONPrimitiveDecoder(value: .string(b64))
                let primDecoded = try Wave2BytesBox.decode(from: &primDec)
                #expect(primDecoded.bytes == raw, "JSONPrimitiveDecoder Base64 mismatch at len \(len)")
            }
        }

        // Escaped `\/` at every lane 0...15 inside a 64-char Base64 string falls back cleanly
        let allSlashRaw = [UInt8](repeating: 0xFF, count: 48) // 64 '/' chars in Base64
        let baseChars = Array(repeating: "/", count: 64)
        for lane in 0..<16 {
            var chars = baseChars
            chars[lane] = "\\/"
            let json = "\"" + chars.joined() + "\""
            #expect(try decode(Wave2BytesBox.self, json).bytes == allSlashRaw, "Escaped slash at lane \(lane)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 Base64 rejects every invalid byte 0x00..0xFF at multiple vector lanes in both decoders")
    func simd16Base64ExhaustiveInvalidBytes() {
        let validSet: Set<UInt8> = Set(
            Array(UInt8(ascii: "A")...UInt8(ascii: "Z")) +
            Array(UInt8(ascii: "a")...UInt8(ascii: "z")) +
            Array(UInt8(ascii: "0")...UInt8(ascii: "9")) +
            [UInt8(ascii: "+"), UInt8(ascii: "/")]
        )
        // 32 valid Base64 chars = two full SIMD16 blocks
        let template = Array("QUJDREVGR0hJSktMTU5PUFFSU1RVVldY".utf8)
        let testLanes = [0, 7, 15, 16, 31]

        for byte in UInt8(0x00)...UInt8(0xFF) {
            if validSet.contains(byte) { continue }
            for lane in testLanes {
                // '=' at lane 31 is valid padding for a 32-char string (QUJD...Vld=), skip only that valid case
                if byte == UInt8(ascii: "=") && lane == 31 { continue }
                // Skip raw '"' and '\' for raw-byte JSON string test (tested separately as JSON syntax/escape)
                if byte == UInt8(ascii: "\"") || byte == UInt8(ascii: "\\") { continue }

                var mutated = template
                mutated[lane] = byte
                var jsonBytes: [UInt8] = [0x22]
                jsonBytes.append(contentsOf: mutated)
                jsonBytes.append(0x22)

                #expect(throws: CodingError.Decoding.self, "JSONParserDecoder should reject 0x\(String(byte, radix: 16)) at lane \(lane)") {
                    _ = try decodeBytes(Wave2BytesBox.self, jsonBytes)
                }

                // For valid UTF-8 ASCII bytes, also verify JSONPrimitiveDecoder rejects identically
                if byte < 0x80 {
                    let s = String(decoding: mutated, as: UTF8.self)
                    var primDec = JSONPrimitiveDecoder(value: .string(s))
                    #expect(throws: CodingError.Decoding.self, "JSONPrimitiveDecoder should reject 0x\(String(byte, radix: 16)) at lane \(lane)") {
                        _ = try Wave2BytesBox.decode(from: &primDec)
                    }
                }
            }
        }

        // Malformed padding & length cases
        let badBase64 = [
            "A", "AB", "ABC", "AAAAA", "====", "A===", "AB=C", "A=BC",
            "QUJD====", "QUJD=QUJD", "QUJD\nQUJD", "QUJD QUJD",
        ]
        for b in badBase64 {
            #expect(throws: CodingError.Decoding.self, "JSONParserDecoder bad Base64: \(b)") {
                _ = try decode(Wave2BytesBox.self, "\"\(b)\"")
            }
            var primDec = JSONPrimitiveDecoder(value: .string(b))
            #expect(throws: CodingError.Decoding.self, "JSONPrimitiveDecoder bad Base64: \(b)") {
                _ = try Wave2BytesBox.decode(from: &primDec)
            }
        }
    }
}
