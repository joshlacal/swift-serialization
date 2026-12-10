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

// Regressions for number/escape edge cases reported against upstream swift-foundation's
// JSON parser, pinned here so the SIMD fork never reintroduces them.

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Int32Holder: JSONDecodable {
    let n: Int32

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Int32Holder {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var n: Int32?
            var isN = false
            try s.decodeEachField { f throws(CodingError.Decoding) in
                isN = f.matches("n")
            } andValue: { v throws(CodingError.Decoding) in
                if isN { n = try v.decode(Int32.self) }
            }
            guard let n else { throw CodingError.dataCorrupted(debugDescription: "missing n") }
            return Int32Holder(n: n)
        }
    }
}

@Suite("Upstream JSON parser regressions")
struct UpstreamRegressionTests {
    private func bytes(_ s: String) -> Data { Data(s.utf8) }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Overflowing integer followed by a non-digit throws (no hang)")
    func overflowFollowedByNonDigit() {
        for json in ["99999999999 ", "99999999999", "99999999999\n", "-99999999999 "] {
            #expect(throws: CodingError.Decoding.self, "\(json)") {
                _ = try NewJSONDecoder().decode(Int32.self, from: bytes(json).bytes)
            }
        }
        for json in [#"{"n":99999999999}"#, #"{"n":99999999999 }"#, #"{"n":99999999999,"m":1}"#] {
            #expect(throws: CodingError.Decoding.self, "\(json)") {
                _ = try NewJSONDecoder().decode(Int32Holder.self, from: bytes(json).bytes)
            }
        }
        // In-range control.
        #expect((try? NewJSONDecoder().decode(Int32Holder.self, from: bytes(#"{"n":2147483647}"#).bytes))?.n == Int32.max)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Unicode escape whose hex digits are invalid UTF-8 throws (no trap)")
    func unicodeEscapeWithInvalidUTF8HexBytes() {
        let payloads: [[UInt8]] = [
            Array(#""\u"#.utf8) + [0xFF, 0xFE, 0xFD, 0xFC] + Array(#"""#.utf8),
            Array(#""\u00"#.utf8) + [0xC3, 0xA9] + Array(#"""#.utf8),
            Array(#""\u"#.utf8) + [0xE2, 0x82, 0xAC, 0x30] + Array(#"""#.utf8),
            Array(#""\u"#.utf8) + [0x80, 0x80, 0x80, 0x80] + Array(#"""#.utf8),
        ]
        for payload in payloads {
            #expect(throws: CodingError.Decoding.self) {
                _ = try NewJSONDecoder().decode(String.self, from: Data(payload).bytes)
            }
            // Same bytes inside a skipped (unknown) object member.
            let wrapped = Array(#"{"n":1,"x":"#.utf8) + payload + Array("}".utf8)
            #expect(throws: CodingError.Decoding.self) {
                _ = try NewJSONDecoder().decode(Int32Holder.self, from: Data(wrapped).bytes)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Negative values are rejected for unsigned integer types")
    func negativeUnsigned() {
        for json in ["-1", "-0.5", "-1e2"] {
            #expect(throws: CodingError.Decoding.self, "\(json) UInt8") {
                _ = try NewJSONDecoder().decode(UInt8.self, from: bytes(json).bytes)
            }
            #expect(throws: CodingError.Decoding.self, "\(json) UInt64") {
                _ = try NewJSONDecoder().decode(UInt64.self, from: bytes(json).bytes)
            }
            #expect(throws: CodingError.Decoding.self, "\(json) UInt128") {
                _ = try NewJSONDecoder().decode(UInt128.self, from: bytes(json).bytes)
            }
        }
        #expect((try? NewJSONDecoder().decode(UInt8.self, from: bytes("255").bytes)) == 255)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Zero with exponent decodes as signed zero")
    func zeroWithExponent() throws {
        let cases: [(String, FloatingPointSign)] = [
            ("0e4", .plus), ("0E9", .plus), ("-0.0e49", .minus), ("0.0E-400", .plus), ("-0e+0", .minus),
        ]
        for (json, sign) in cases {
            let d = try NewJSONDecoder().decode(Double.self, from: bytes(json).bytes)
            #expect(d == 0 && d.sign == sign, "\(json) as Double -> \(d)")
            let f = try NewJSONDecoder().decode(Float.self, from: bytes(json).bytes)
            #expect(f == 0 && f.sign == sign, "\(json) as Float -> \(f)")
        }
    }
}
