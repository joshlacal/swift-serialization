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
import SIMDSerialization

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

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2EmptyObject: Equatable {}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2PrettyRecord: Equatable {
    let id: Int
    let name: String
    let score: Double
    let active: Bool
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave2SmallPoint: Equatable, CommonDecodable, JSONDecodable {
    let x: Double
    let y: Double
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Wave2SmallPoint {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var x: Double?
            var y: Double?
            try s.decodeEachKeyAndValue { key, val throws(CodingError.Decoding) in
                if key == "x" { x = try val.decode(Double.self) }
                else if key == "y" { y = try val.decode(Double.self) }
                return false
            }
            guard let x, let y else {
                throw CodingError.dataCorrupted(debugDescription: "Missing x or y")
            }
            return Wave2SmallPoint(x: x, y: y)
        }
    }
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave2SmallPoint {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var x: Double?
            var y: Double?
            try s.decodeEachKeyAndValue { key, val throws(CodingError.Decoding) in
                if key == "x" { x = try val.decode(Double.self) }
                else if key == "y" { y = try val.decode(Double.self) }
                return false
            }
            guard let x, let y else {
                throw CodingError.dataCorrupted(debugDescription: "Missing x or y")
            }
            return Wave2SmallPoint(x: x, y: y)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave2NonCopyableInt: ~Copyable, CommonDecodable, JSONDecodable {
    let value: Int
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Wave2NonCopyableInt {
        Wave2NonCopyableInt(value: try decoder.decode(Int.self))
    }
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave2NonCopyableInt {
        Wave2NonCopyableInt(value: try decoder.decode(Int.self))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2DoublePairHolder {
    let coords: InlineArray<2, Double>
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2ByteBufHolder {
    let buf: InlineArray<1024, UInt8>
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2Int32QuadHolder {
    let vals: InlineArray<4, Int32>
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2Float16Holder {
    let vals: InlineArray<16, Float>
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2EmptyInlineHolder {
    let empty: InlineArray<0, Int>
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave2StringQuadHolder {
    let items: InlineArray<4, String>
}

/// Wrapper for recursive depth-limit testing with any leaf JSONDecodable at the bottom.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave2NestedArray<Leaf: JSONDecodable & ~Copyable>: ~Copyable, JSONDecodable {
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave2NestedArray<Leaf> {
        // Consumes `{"n": ...}` until `"leaf"` is reached, then decodes `Leaf`.
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            try s.decodeEachKeyAndValue { key, val throws(CodingError.Decoding) in
                if key == "n" {
                    _ = try val.decode(Wave2NestedArray<Leaf>.self)
                } else if key == "leaf" {
                    _ = try val.decode(Leaf.self)
                }
                return false
            }
            return Wave2NestedArray<Leaf>()
        }
    }
}

private final class Wave2StackBox<T>: @unchecked Sendable { var value: T? }

private func wave2OnLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = Wave2StackBox<T>()
    let done = DispatchSemaphore(value: 0)
    let thread = Thread {
        box.value = body()
        done.signal()
    }
    thread.stackSize = 64 << 20
    thread.start()
    done.wait()
    return box.value!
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

// MARK: - Wave 3D Helper Types

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave3DualPathTracker: Equatable, JSONDecodable, CommonDecodable {
    let path: String
    let value: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave3DualPathTracker {
        Wave3DualPathTracker(path: "json", value: try decoder.decode(Int.self))
    }
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Wave3DualPathTracker {
        Wave3DualPathTracker(path: "common", value: try decoder.decode(Int.self))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonDecodable
private struct Wave3CommonOnlyRecord: Equatable {
    let id: Int
    let name: String
    let scores: [Double]
    let points: [Wave2SmallPoint]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave3EarlyStopCommonArray: Equatable, CommonDecodable {
    let firstTwo: [Int]
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Wave3EarlyStopCommonArray {
        try decoder.decodeArray { arr throws(CodingError.Decoding) in
            var out: [Int] = []
            if let a = try arr.decodeNext(Int.self) { out.append(a) }
            if let b = try arr.decodeNext(Int.self) { out.append(b) }
            return Wave3EarlyStopCommonArray(firstTwo: out)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3ExpectedOrderLengths: Equatable {
    @CodingKey("") let k0: Int
    let a: Int
    let ab: Int
    let abc: Int
    let abcd: Int
    let abcdefg: Int
    let abcdefgh: Int
    let k15_abcdefghijk: Int
    let k16_abcdefghijkl: Int
    let k17_abcdefghijklm: Int
    let k32_abcdefghijklmnopqrstuvwxyz12: Int
    let k33_abcdefghijklmnopqrstuvwxyz123: Int
    let k48_abcdefghijklmnopqrstuvwxyz0123456789abcdefgh: Int

    static let keys: [String] = [
        "",
        "a",
        "ab",
        "abc",
        "abcd",
        "abcdefg",
        "abcdefgh",
        "k15_abcdefghijk",
        "k16_abcdefghijkl",
        "k17_abcdefghijklm",
        "k32_abcdefghijklmnopqrstuvwxyz12",
        "k33_abcdefghijklmnopqrstuvwxyz123",
        "k48_abcdefghijklmnopqrstuvwxyz0123456789abcdefgh",
    ]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct Wave3PeekAndSkipPayload: Equatable, JSONDecodable {
    let tag: String?
    let remaining: [(String, Int)]
    static func == (lhs: Self, rhs: Self) -> Bool {
        guard lhs.tag == rhs.tag && lhs.remaining.count == rhs.remaining.count else { return false }
        for i in 0..<lhs.remaining.count {
            if lhs.remaining[i] != rhs.remaining[i] { return false }
        }
        return true
    }
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wave3PeekAndSkipPayload {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                try d.decode(String.self)
            }
            let pairs = try s.withWrappingDecoderSkippingPeekedField { wrapped throws(CodingError.Decoding) in
                try wrapped.decodeStruct { inner throws(CodingError.Decoding) in
                    var out: [(String, Int)] = []
                    try inner.decodeEachKeyAndValue { k, v throws(CodingError.Decoding) in
                        if k == "$type" {
                            _ = try v.decode(String.self)
                        } else {
                            out.append((k, try v.decode(Int.self)))
                        }
                        return false
                    }
                    return out
                }
            }
            return Wave3PeekAndSkipPayload(tag: tag, remaining: pairs)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3InlineByte1 { let buf: InlineArray<1, UInt8> }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3InlineByte2 { let buf: InlineArray<2, UInt8> }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3InlineByte16 { let buf: InlineArray<16, UInt8> }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3InlineByte64 { let buf: InlineArray<64, UInt8> }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3InlineByte65 { let buf: InlineArray<65, UInt8> }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3NonConformingFloats {
    let d: Double
    let f: Float
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONDecodable
private struct Wave3RangeJSONHolder {
    let range: Range<Int>
    let partial: PartialRangeUpTo<Int>
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CommonDecodable
private struct Wave3RangeCommonHolder {
    let range: Range<Int>
    let partial: PartialRangeUpTo<Int>
}

// MARK: - Test Suite

@Suite("Wave 2 Decoder Hillclimb Correctness & Safety")
struct Wave2DecoderHillclimbTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decode<T: JSONDecodable & ~Copyable>(
        _: T.Type, _ json: String, options: NewJSONDecoder.Options = .init()
    ) throws(CodingError.Decoding) -> T {
        try NewJSONDecoder(options: options).decode(T.self, from: Data(json.utf8).bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decodeBytes<T: JSONDecodable & ~Copyable>(_: T.Type, _ bytes: [UInt8]) throws(CodingError.Decoding) -> T {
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
        let dOptInt = try decode([String: Int?].self, #"{"a":null,"a":42,"b":7,"b":null}"#, options: .init(rejectsDuplicateKeys: false))
        #expect(dOptInt.keys.contains("a"))
        #expect(dOptInt["a"] == Optional<Int?>.some(nil))
        #expect(dOptInt["b"] == Optional<Int?>.some(7))

        let dOptStr = try decode([String: String?].self, #"{"k":null,"k":"later"}"#, options: .init(rejectsDuplicateKeys: false))
        #expect(dOptStr.keys.contains("k"))
        #expect(dOptStr["k"] == Optional<String?>.some(nil))

        let dIntKey = try decode([Int: Int?].self, #"{"1":null,"1":99,"2":5,"2":6}"#, options: .init(rejectsDuplicateKeys: false))
        #expect(dIntKey.keys.contains(1))
        #expect(dIntKey[1] == Optional<Int?>.some(nil))
        #expect(dIntKey[2] == Optional<Int?>.some(5))

        // CommonDecodable parity
        let cOptInt = try decode(CommonOnlyBox<[String: Int?]>.self, #"{"a":null,"a":42,"b":7,"b":null}"#, options: .init(rejectsDuplicateKeys: false)).value
        #expect(cOptInt.keys.contains("a"))
        #expect(cOptInt["a"] == Optional<Int?>.some(nil))
        #expect(cOptInt["b"] == Optional<Int?>.some(7))

        // Duplicate invalid values MUST still be decoded and rejected
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode([String: Int].self, #"{"a":1,"a":"bad"}"#, options: .init(rejectsDuplicateKeys: false))
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode([String: Int?].self, #"{"a":null,"a":"bad"}"#, options: .init(rejectsDuplicateKeys: false))
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode(CommonOnlyBox<[String: Int?]>.self, #"{"a":null,"a":"bad"}"#, options: .init(rejectsDuplicateKeys: false))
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

    // MARK: 8. Direct InlineArray Fast Paths, ~Copyable Elements, CodingPath & Depth Limits

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Direct InlineArray fast paths: all element types, Common/JSON/Primitive parity, pretty & trailing comma, ~Copyable")
    func directInlineArrayFastPathsAndParity() throws {
        // 0-element InlineArray (compact, pretty)
        for json in ["[]", "[\n    \n]"] {
            let j0 = try decode(InlineArray<0, Int>.self, json)
            let c0 = try decode(CommonOnlyBox<InlineArray<0, Int>>.self, json).value
            #expect(j0.count == 0 && c0.count == 0)
        }
        do {
            var pd = JSONPrimitiveDecoder(value: .array([]))
            let p0 = try pd.decode(InlineArray<0, Int>.self)
            #expect(p0.count == 0)
        }

        // 1-element Double (hits _decodeFixedDoubleElements)
        for json in ["[42.25]", "[\n  42.25,\n]"] {
            #expect(try decode(InlineArray<1, Double>.self, json)[0] == 42.25)
            #expect(try decode(CommonOnlyBox<InlineArray<1, Double>>.self, json).value[0] == 42.25)
        }

        // 2-element Double (hits straight-line _decodeDoublePair)
        for json in ["[-65.613616999999977,43.420273000000009]",
                     "[\n    -65.613616999999977,\n    43.420273000000009\n]",
                     "[-65.613616999999977, 43.420273000000009, ]"] {
            let j2 = try decode(InlineArray<2, Double>.self, json)
            let c2 = try decode(CommonOnlyBox<InlineArray<2, Double>>.self, json).value
            #expect(j2[0] == -65.613616999999977 && j2[1] == 43.420273000000009)
            #expect(c2[0] == j2[0] && c2[1] == j2[1])
        }
        do {
            var pd = JSONPrimitiveDecoder(value: try decode(JSONPrimitive.self, "[-65.613616999999977, 43.420273000000009]"))
            let p2 = try pd.decode(InlineArray<2, Double>.self)
            #expect(p2[0] == -65.613616999999977 && p2[1] == 43.420273000000009)
        }

        // 4-element Double, Int, Int64, Int32
        let d4JSON = "[1.5, -2.5, 0.0, 1e10]"
        let d4 = try decode(InlineArray<4, Double>.self, d4JSON)
        let d4c = try decode(CommonOnlyBox<InlineArray<4, Double>>.self, d4JSON).value
        #expect([d4[0], d4[1], d4[2], d4[3]] == [1.5, -2.5, 0.0, 1e10])
        #expect([d4c[0], d4c[1], d4c[2], d4c[3]] == [1.5, -2.5, 0.0, 1e10])

        let i4JSON = "[\(Int.min), -1, 0, \(Int.max)]"
        let i4 = try decode(InlineArray<4, Int>.self, i4JSON)
        let i4c = try decode(CommonOnlyBox<InlineArray<4, Int>>.self, i4JSON).value
        let expectedInt4: [Int] = [Int.min, -1, 0, Int.max]
        #expect([i4[0], i4[1], i4[2], i4[3]] == expectedInt4)
        #expect([i4c[0], i4c[1], i4c[2], i4c[3]] == expectedInt4)

        let i64JSON = "[\(Int64.min), -9999999999, 42, \(Int64.max), ]"
        let i64 = try decode(InlineArray<4, Int64>.self, i64JSON)
        let i64c = try decode(CommonOnlyBox<InlineArray<4, Int64>>.self, i64JSON).value
        #expect([i64[0], i64[1], i64[2], i64[3]] == [Int64.min, -9999999999, 42, Int64.max])
        #expect([i64c[0], i64c[1], i64c[2], i64c[3]] == [Int64.min, -9999999999, 42, Int64.max])

        let i32JSON = "[\(Int32.min), -1, 123456, \(Int32.max)]"
        let i32 = try decode(InlineArray<4, Int32>.self, i32JSON)
        let i32c = try decode(CommonOnlyBox<InlineArray<4, Int32>>.self, i32JSON).value
        #expect([i32[0], i32[1], i32[2], i32[3]] == [Int32.min, -1, 123456, Int32.max])
        #expect([i32c[0], i32c[1], i32c[2], i32c[3]] == [Int32.min, -1, 123456, Int32.max])
        do {
            var pd = JSONPrimitiveDecoder(value: try decode(JSONPrimitive.self, i32JSON))
            let p32 = try pd.decode(InlineArray<4, Int32>.self)
            #expect([p32[0], p32[1], p32[2], p32[3]] == [Int32.min, -1, 123456, Int32.max])
        }

        // 16-element Float (with pretty whitespace + trailing comma)
        let f16Expected: [Float] = (0..<16).map { Float($0) * 0.5 - 3.25 }
        let f16JSON = "[\n  " + f16Expected.map { "\($0)" }.joined(separator: ",\n  ") + ",\n]"
        let f16 = try decode(InlineArray<16, Float>.self, f16JSON)
        let f16c = try decode(CommonOnlyBox<InlineArray<16, Float>>.self, f16JSON).value
        for i in 0..<16 {
            #expect(f16[i] == f16Expected[i] && f16c[i] == f16Expected[i])
        }

        // 1024-element UInt8
        let u8Expected: [UInt8] = (0..<1024).map { UInt8($0 & 0xFF) }
        let u8JSON = "[" + u8Expected.map(String.init).joined(separator: ",") + "]"
        let u8 = try decode(InlineArray<1024, UInt8>.self, u8JSON)
        let u8c = try decode(CommonOnlyBox<InlineArray<1024, UInt8>>.self, u8JSON).value
        for i in 0..<1024 {
            #expect(u8[i] == u8Expected[i] && u8c[i] == u8Expected[i])
        }

        // Nested InlineArray<4, InlineArray<4, Double>>
        let matJSON = "[[1,2,3,4],[5,6,7,8],[9,10,11,12],[13,14,15,16]]"
        let mat = try decode(InlineArray<4, InlineArray<4, Double>>.self, matJSON)
        for r in 0..<4 {
            for c in 0..<4 {
                #expect(mat[r][c] == Double(r * 4 + c + 1))
            }
        }

        // Struct element InlineArray<3, Wave2SmallPoint> (hits generic direct loop)
        let ptsJSON = #"[{"x":1.0,"y":2.0}, {"x":-3.5,"y":4.5}, {"x":0,"y":9.25}, ]"#
        let pts = try decode(InlineArray<3, Wave2SmallPoint>.self, ptsJSON)
        let ptsc = try decode(CommonOnlyBox<InlineArray<3, Wave2SmallPoint>>.self, ptsJSON).value
        let expectedPts = [Wave2SmallPoint(x: 1, y: 2), Wave2SmallPoint(x: -3.5, y: 4.5), Wave2SmallPoint(x: 0, y: 9.25)]
        for i in 0..<3 {
            #expect(pts[i] == expectedPts[i] && ptsc[i] == expectedPts[i])
        }

        // ~Copyable element InlineArray<2, Wave2NonCopyableInt> (JSON, Common, Primitive)
        let nc = try decode(InlineArray<2, Wave2NonCopyableInt>.self, "[77, -88]")
        #expect(nc[0].value == 77 && nc[1].value == -88)
        let ncc = try decode(InlineArray<2, Wave2NonCopyableInt>.self, "[\n    77,\n    -88,\n]")
        #expect(ncc[0].value == 77 && ncc[1].value == -88)
        do {
            var pd = JSONPrimitiveDecoder(value: try decode(JSONPrimitive.self, "[77, -88]"))
            let ncp = try pd.decode(InlineArray<2, Wave2NonCopyableInt>.self)
            #expect(ncp[0].value == 77 && ncp[1].value == -88)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Direct InlineArray error paths, exact codingPath, depth 512/513, partial-init cleanup, and guard page")
    func directInlineArrayErrorsDepthAndGuardPage() throws {
        func expectPath<T: JSONDecodable>(_ type: T.Type, _ json: String, expectedPath: String) {
            do {
                _ = try decode(type, json)
                Issue.record("Expected error for \(json)")
            } catch {
                #expect(error.codingPath?.description == expectedPath,
                        "For \(json), got codingPath '\(error.codingPath?.description ?? "nil")' expected '\(expectedPath)' (\(error.debugDescription))")
            }
        }

        // Too-few elements -> codingPath points at the array field itself
        expectPath(Wave2DoublePairHolder.self, #"{"coords":[]}"#, expectedPath: "coords")
        expectPath(Wave2DoublePairHolder.self, #"{"coords":[1.0]}"#, expectedPath: "coords")
        expectPath(Wave2DoublePairHolder.self, #"{"coords":[1.0, ]}"#, expectedPath: "coords")
        expectPath(Wave2Int32QuadHolder.self, #"{"vals":[]}"#, expectedPath: "vals")
        expectPath(Wave2Int32QuadHolder.self, #"{"vals":[1,2,3]}"#, expectedPath: "vals")
        expectPath(Wave2StringQuadHolder.self, #"{"items":["alpha","beta"]}"#, expectedPath: "items")

        // Too-many elements -> codingPath points at offending index `count`
        expectPath(Wave2EmptyInlineHolder.self, #"{"empty":[1]}"#, expectedPath: "empty[0]")
        expectPath(Wave2DoublePairHolder.self, #"{"coords":[1.0,2.0,3.0]}"#, expectedPath: "coords[2]")
        expectPath(Wave2Int32QuadHolder.self, #"{"vals":[1,2,3,4,5]}"#, expectedPath: "vals[4]")
        expectPath(Wave2StringQuadHolder.self, #"{"items":["a","b","c","d","e"]}"#, expectedPath: "items[4]")
        let tooMany1025 = #"{"buf":["# + Array(repeating: "0", count: 1025).joined(separator: ",") + "]}"
        expectPath(Wave2ByteBufHolder.self, tooMany1025, expectedPath: "buf[1024]")

        // Element mismatch / overflow -> exact index 0, 1, 2, 3, 15, 1023
        expectPath(Wave2DoublePairHolder.self, #"{"coords":["bad",2.0]}"#, expectedPath: "coords[0]")
        expectPath(Wave2DoublePairHolder.self, #"{"coords":[1.0,"bad"]}"#, expectedPath: "coords[1]")
        expectPath(Wave2Int32QuadHolder.self, #"{"vals":[1,2,3,2147483648]}"#, expectedPath: "vals[3]")
        expectPath(Wave2Int32QuadHolder.self, #"{"vals":[1,2,-2147483649,4]}"#, expectedPath: "vals[2]")
        let badFloat15 = #"{"vals":["# + Array(repeating: "1.0", count: 15).joined(separator: ",") + #","bad"]}"#
        expectPath(Wave2Float16Holder.self, badFloat15, expectedPath: "vals[15]")
        let overflowU8At1023 = #"{"buf":["# + Array(repeating: "1", count: 1023).joined(separator: ",") + ",256]}"
        expectPath(Wave2ByteBufHolder.self, overflowU8At1023, expectedPath: "buf[1023]")
        // Non-trivial String element failure midway (ASan verifies initialized elements 0 & 1 are freed)
        expectPath(Wave2StringQuadHolder.self, #"{"items":["heap-string-0123456789","heap-string-abcdefghij",123,"tail"]}"#, expectedPath: "items[2]")

        // Recursion depth: 511 outer objects + 1 leaf InlineArray = 512 total containers (PASS),
        // 512 outer objects + 1 leaf InlineArray = 513 total containers (THROW).
        // outerObjects=510 -> 511 nested structs + 1 InlineArray = depth 512 (allowed)
        // outerObjects=511 -> 512 nested structs + 1 InlineArray = depth 513 (throws)
        // Run on a large-stack thread because 512 nested Debug/ASan frames exceed Swift Testing's 512 KiB worker stack.
        let depthErrors: [String] = wave2OnLargeStack {
            func nestedJSON(outerObjects: Int, leafJSON: String) -> String {
                String(repeating: #"{"n":"#, count: outerObjects)
                    + #"{"leaf":"# + leafJSON + "}"
                    + String(repeating: "}", count: outerObjects)
            }
            var failures: [String] = []
            func checkDepth<Leaf: JSONDecodable & ~Copyable>(_ type: Leaf.Type, label: String, leafJSON: String) {
                let d512 = nestedJSON(outerObjects: 510, leafJSON: leafJSON)
                do {
                    _ = try NewJSONDecoder().decode(Wave2NestedArray<Leaf>.self, from: Data(d512.utf8).bytes)
                } catch {
                    failures.append("\(label) depth 512 failed: \(error)")
                }
                let d513 = nestedJSON(outerObjects: 511, leafJSON: leafJSON)
                do {
                    _ = try NewJSONDecoder().decode(Wave2NestedArray<Leaf>.self, from: Data(d513.utf8).bytes)
                    failures.append("\(label) depth 513 unexpectedly succeeded")
                } catch {
                    if !error.debugDescription.contains("Too many nested") {
                        failures.append("\(label) depth 513 wrong error: \(error)")
                    }
                }
            }
            checkDepth(InlineArray<0, Int>.self, label: "InlineArray<0, Int>", leafJSON: "[]")
            checkDepth(InlineArray<2, Double>.self, label: "InlineArray<2, Double>", leafJSON: "[1.0,2.0]")
            checkDepth(InlineArray<4, Int32>.self, label: "InlineArray<4, Int32>", leafJSON: "[1,2,3,4]")
            return failures
        }
        #expect(depthErrors.isEmpty, "\(depthErrors.joined(separator: "; "))")

        #if canImport(Darwin) || canImport(Glibc)
        let decoder = NewJSONDecoder()
        for payload in ["[1.5,-2.5]", "[\n  1.5,\n  -2.5\n]", "[1.5, -2.5, ]"] {
            let pair = try withGuardPageBuffer(Array(payload.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(InlineArray<2, Double>.self, from: span)
            }
            #expect(pair[0] == 1.5 && pair[1] == -2.5)
        }
        for bad in ["[", "[1.5", "[1.5,", "[1.5,-2.5", "[1.5,-2.5,"] {
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(bad.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(InlineArray<2, Double>.self, from: span)
                }
            }
        }
        let u8Bytes = Array(("[" + (0..<1024).map { String($0 & 0xFF) }.joined(separator: ",") + "]").utf8)
        let u8GP = try withGuardPageBuffer(u8Bytes) { span throws(CodingError.Decoding) in
            try decoder.decode(InlineArray<1024, UInt8>.self, from: span)
        }
        #expect(u8GP[0] == 0 && u8GP[255] == 255 && u8GP[1023] == 255)
        #endif
    }

    // MARK: 9. 16B SWAR Space-Run Whitespace & Outlined Pretty Separators

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("16B SWAR whitespace skipper: 0..64 spaces after \\n, mixed \\r\\n\\t, control rejection, and guard page")
    func swarPrettyWhitespaceAndGuardPage() throws {
        let spaceCounts = [0, 1, 2, 7, 8, 9, 15, 16, 17, 23, 24, 28, 31, 32, 33, 48, 64]
        let decoder = NewJSONDecoder()

        for n in spaceCounts {
            let indent = "\n" + String(repeating: " ", count: n)
            let objJSON = "{\(indent)\"id\"\(indent):\(indent)42,\(indent)\"name\"\(indent):\(indent)\"pretty-\(n)\",\(indent)\"score\"\(indent):\(indent)3.5,\(indent)\"active\"\(indent):\(indent)true\(indent)}"
            let expected = Wave2PrettyRecord(id: 42, name: "pretty-\(n)", score: 3.5, active: true)
            #expect(try decode(Wave2PrettyRecord.self, objJSON) == expected)

            let dictJSON = "{\(indent)\"a\"\(indent):\(indent)1,\(indent)\"b\"\(indent):\(indent)2,\(indent)}"
            #expect(try decode([String: Int].self, dictJSON) == ["a": 1, "b": 2])

            let arrJSON = "[\(indent)1.25,\(indent)2.5,\(indent)3.75\(indent)]"
            #expect(try decode([Double].self, arrJSON) == [1.25, 2.5, 3.75])

            #if canImport(Darwin) || canImport(Glibc)
            let decodedObj = try withGuardPageBuffer(Array(objJSON.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(Wave2PrettyRecord.self, from: span)
            }
            #expect(decodedObj == expected)

            // Trailing spaces after \n running flush into guard page (unterminated -> throws without fault)
            let unterminatedObj = "{\(indent)\"id\": 1,\(indent)"
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(unterminatedObj.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(Wave2PrettyRecord.self, from: span)
                }
            }
            let unterminatedArr = "[1.0,\(indent)"
            #expect(throws: CodingError.Decoding.self) {
                _ = try withGuardPageBuffer(Array(unterminatedArr.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode([Double].self, from: span)
                }
            }
            #endif
        }

        // Mixed \r\n\t + blank lines
        let mixedWS = "\r\n   \t\r\n\n    {\r\n\t  \"id\"\t:\r\n  7 ,\n\n   \"name\" : \"ok\",\r\n\t\"score\": 1.0,\n  \"active\": false \r\n\t } \r\n   "
        #expect(try decode(Wave2PrettyRecord.self, mixedWS) == Wave2PrettyRecord(id: 7, name: "ok", score: 1.0, active: false))

        // Non-whitespace control bytes immediately after \n + k spaces MUST throw (never swallowed by SWAR space mask)
        for ctrl: UInt8 in [0x00, 0x01, 0x0B, 0x0C, 0x1F] {
            for spaces in [0, 7, 8, 15, 16, 24, 32] {
                var bytes: [UInt8] = [UInt8(ascii: "["), UInt8(ascii: "\n")]
                bytes.append(contentsOf: repeatElement(UInt8(ascii: " "), count: spaces))
                bytes.append(ctrl)
                bytes.append(contentsOf: Array("1]".utf8))
                #expect(throws: CodingError.Decoding.self, "Control byte 0x\(String(ctrl, radix: 16)) after \(spaces) spaces") {
                    _ = try decodeBytes([Int].self, bytes)
                }
                #if canImport(Darwin) || canImport(Glibc)
                #expect(throws: CodingError.Decoding.self) {
                    _ = try withGuardPageBuffer(bytes) { span throws(CodingError.Decoding) in
                        try decoder.decode([Int].self, from: span)
                    }
                }
                #endif
            }
        }
    }

    // MARK: 10. BinaryInteger.withDecimalDescriptionSpan & UTF8Span Stack LUT

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("withDecimalDescriptionSpan & withDecimalDescriptionUTF8Span match String(v) across 8..128-bit integers")
    func decimalDescriptionSpanExactness() {
        func verify<I: BinaryInteger>(_ value: I) {
            let expected = String(value)
            let fromSpan: String = value.withDecimalDescriptionSpan { span in
                var bytes = [UInt8]()
                bytes.reserveCapacity(span.count)
                for i in 0..<span.count {
                    bytes.append(span[i])
                }
                return String(decoding: bytes, as: UTF8.self)
            }
            let fromUTF8: String = value.withDecimalDescriptionUTF8Span { utf8 in
                String(copying: utf8)
            }
            #expect(fromSpan == expected, "Span mismatch for \(I.self)(\(expected)): got '\(fromSpan)'")
            #expect(fromUTF8 == expected, "UTF8Span mismatch for \(I.self)(\(expected)): got '\(fromUTF8)'")
        }

        for v in [0, 1, -1, 9, -9, 10, -10, 99, -99, 100, -100, 999, -999, 1000, -1000, 9999, 10000, 99999, 100000, Int.min, Int.max] {
            verify(v)
        }
        for v: Int8 in [Int8.min, -100, -10, -1, 0, 1, 10, 100, Int8.max] { verify(v) }
        for v: Int16 in [Int16.min, -1000, -1, 0, 1, 1000, Int16.max] { verify(v) }
        for v: Int32 in [Int32.min, -1_000_000, -1, 0, 1, 1_000_000, Int32.max] { verify(v) }
        for v: Int64 in [Int64.min, Int64.min + 1, -1_000_000_000_000, -1, 0, 1, 1_000_000_000_000, Int64.max - 1, Int64.max] { verify(v) }
        for v: UInt8 in [0, 1, 9, 10, 99, 100, UInt8.max] { verify(v) }
        for v: UInt16 in [0, 1, 9999, UInt16.max] { verify(v) }
        for v: UInt32 in [0, 1, 999_999_999, UInt32.max] { verify(v) }
        for v: UInt64 in [0, 1, 9, 10, 99, 100, 999_999_999_999_999_999, UInt64.max - 1, UInt64.max] { verify(v) }

        // 128-bit boundaries (Int128.min is 40 bytes: '-' + 39 digits — exact fit for InlineArray<40, UInt8>)
        let i128Cases: [Int128] = [
            Int128.min, Int128.min + 1,
            Int128(Int64.min) - 1, Int128(Int64.min), -100, -10, -1,
            0, 1, 10, 100, Int128(Int64.max), Int128(Int64.max) + 1,
            Int128.max - 1, Int128.max,
        ]
        for v in i128Cases { verify(v) }

        let u128Cases: [UInt128] = [
            0, 1, 9, 10, 99, 100,
            UInt128(UInt64.max), UInt128(UInt64.max) + 1,
            UInt128.max - 1, UInt128.max,
        ]
        for v in u128Cases { verify(v) }

        var rng = SplitMix64(seed: 0xDEC1_AA41_1280_0001)
        for _ in 0..<100 {
            let lo = rng.next()
            let hi = rng.next()
            verify(lo)
            verify(Int64(bitPattern: lo))
            verify((UInt128(hi) << 64) | UInt128(lo))
            verify(Int128(bitPattern: (UInt128(hi) << 64) | UInt128(lo)))
        }
    }

    // MARK: 11. SIMD16 + 6B CJK SWAR validateUTF8FastOffset Exhaustive RFC 3629 Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SIMD16 + 6B CJK SWAR UTF-8 validator: valid CJK/mixed bursts and exhaustive RFC 3629 invalid edges (decode + skip + guard page)")
    func cjkSWARAndRFC3629UTF8Validation() throws {
        let decoder = NewJSONDecoder()
        let cjkUnit = Array("日本語東京漢字世界猫鳥花山川海空月星風雨".map(String.init))

        // 11a. Valid CJK bursts 1...40 chars across ASCII prefix alignments 0...17
        for prefixLen in [0, 1, 7, 15, 16, 17] {
            let prefix = String(repeating: "a", count: prefixLen)
            for count in [1, 2, 3, 4, 5, 6, 7, 8, 15, 16, 20, 40] {
                var s = prefix
                for i in 0..<count { s.append(cjkUnit[i % cjkUnit.count]) }
                let jsonStr = "\"\(s)\""
                #expect(try decode(String.self, jsonStr) == s)
                // Also exercise skipped-field UTF-8 validation path
                let skipJSON = "{\"ignored\":\(jsonStr)}"
                #expect(try decode(Wave2EmptyObject.self, skipJSON) == Wave2EmptyObject())
                #if canImport(Darwin) || canImport(Glibc)
                if count <= 8 || count == 40 {
                    let gp = try withGuardPageBuffer(Array(jsonStr.utf8)) { span throws(CodingError.Decoding) in
                        try decoder.decode(String.self, from: span)
                    }
                    #expect(gp == s)
                    let gpSkip = try withGuardPageBuffer(Array(skipJSON.utf8)) { span throws(CodingError.Decoding) in
                        try decoder.decode(Wave2EmptyObject.self, from: span)
                    }
                    #expect(gpSkip == Wave2EmptyObject())
                }
                #endif
            }
        }

        // 11b. Valid RFC 3629 boundary scalars (2B min/max, E0 min/max, ED max pre-surrogate, EE min post-surrogate, EF max, 4B F0/F1..F3/F4)
        let validBoundaryScalars = "\u{0080}\u{07FF}\u{0800}\u{0FFF}\u{1000}\u{D7FF}\u{E000}\u{FFFF}\u{10000}\u{1F680}\u{10FFFF}"
        let mixedValid = "0123456789abcdef" + validBoundaryScalars + "日本語東京漢字世界" + "éßΩ" + validBoundaryScalars
        #expect(try decode(String.self, "\"\(mixedValid)\"") == mixedValid)
        #expect(try decode(Wave2EmptyObject.self, "{\"skip\":\"\(mixedValid)\"}") == Wave2EmptyObject())

        // 11c. Exhaustive RFC 3629 invalid sequences (both decoded and skipped, with guard page)
        let invalidSeqs: [(String, [UInt8])] = [
            ("stray cont 0x80", [0x80]),
            ("stray cont 0xBF", [0xBF]),
            ("overlong 2B C0 80", [0xC0, 0x80]),
            ("overlong 2B C0 AF", [0xC0, 0xAF]),
            ("overlong 2B C1 BF", [0xC1, 0xBF]),
            ("trunc 2B C2", [0xC2]),
            ("bad 2B cont low", [0xC2, 0x7F]),
            ("bad 2B cont high", [0xC2, 0xC0]),
            ("overlong 3B E0 80 80", [0xE0, 0x80, 0x80]),
            ("overlong 3B E0 9F BF", [0xE0, 0x9F, 0xBF]),
            ("surrogate U+D800", [0xED, 0xA0, 0x80]),
            ("surrogate mid", [0xED, 0xAD, 0xBF]),
            ("surrogate low start", [0xED, 0xB0, 0x80]),
            ("surrogate U+DFFF", [0xED, 0xBF, 0xBF]),
            ("trunc 3B E4", [0xE4]),
            ("trunc 3B E4 B8", [0xE4, 0xB8]),
            ("overlong 4B F0 80 80 80", [0xF0, 0x80, 0x80, 0x80]),
            ("overlong 4B F0 8F BF BF", [0xF0, 0x8F, 0xBF, 0xBF]),
            ("above U+10FFFF F4 90", [0xF4, 0x90, 0x80, 0x80]),
            ("above U+10FFFF F4 BF", [0xF4, 0xBF, 0xBF, 0xBF]),
            ("invalid lead F5", [0xF5, 0x80, 0x80, 0x80]),
            ("invalid lead FE", [0xFE]),
            ("invalid lead FF", [0xFF]),
            ("trunc 4B F0", [0xF0]),
            ("trunc 4B F0 9F", [0xF0, 0x9F]),
            ("trunc 4B F0 9F 98", [0xF0, 0x9F, 0x98]),
        ]
        for (label, seq) in invalidSeqs {
            for prefix in [[UInt8](), Array("日本語東京".utf8), Array("0123456789abcdef".utf8)] {
                var strBytes: [UInt8] = [0x22]
                strBytes.append(contentsOf: prefix)
                strBytes.append(contentsOf: seq)
                strBytes.append(0x22)

                var skipBytes = Array("{\"x\":".utf8)
                skipBytes.append(contentsOf: strBytes)
                skipBytes.append(UInt8(ascii: "}"))

                #expect(throws: CodingError.Decoding.self, "String should reject \(label)") {
                    _ = try decodeBytes(String.self, strBytes)
                }
                #expect(throws: CodingError.Decoding.self, "Skip should reject \(label)") {
                    _ = try decodeBytes(Wave2EmptyObject.self, skipBytes)
                }
                #if canImport(Darwin) || canImport(Glibc)
                #expect(throws: CodingError.Decoding.self, "GuardPage String should reject \(label)") {
                    _ = try withGuardPageBuffer(strBytes) { span throws(CodingError.Decoding) in
                        try decoder.decode(String.self, from: span)
                    }
                }
                #endif
            }
        }

        // 11d. Corrupted continuation byte at EVERY non-lead position inside a 15-byte (5×3B) CJK burst
        let cjkBase = Array("日本語東京".utf8) // 15 bytes = two 6B SWAR steps + 3B tail
        #expect(cjkBase.count == 15)
        for pos in 0..<cjkBase.count where pos % 3 != 0 {
            for badByte: UInt8 in [0x41, 0x7F, 0xC0, 0xE3, 0xFF] {
                var mutated = cjkBase
                mutated[pos] = badByte
                var jsonBytes: [UInt8] = [0x22]
                jsonBytes.append(contentsOf: mutated)
                jsonBytes.append(0x22)
                #expect(throws: CodingError.Decoding.self, "Corrupted CJK byte 0x\(String(badByte, radix: 16)) at offset \(pos)") {
                    _ = try decodeBytes(String.self, jsonBytes)
                }
                var skipBytes = Array("{\"k\":".utf8)
                skipBytes.append(contentsOf: jsonBytes)
                skipBytes.append(UInt8(ascii: "}"))
                #expect(throws: CodingError.Decoding.self, "Skip corrupted CJK byte at offset \(pos)") {
                    _ = try decodeBytes(Wave2EmptyObject.self, skipBytes)
                }
            }
        }
    }

    // MARK: 12. parGPR 2x8B Float Fraction SWAR & Inline Eisel-Lemire Boundary Tests

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("parGPR 2x8B float fraction SWAR & inline Eisel-Lemire: bit-exact across int/frac grids, edge budgets, and guard page")
    func parGPRFloatFractionSWARAndGuardPage() throws {
        let intParts = ["0", "1", "7", "42", "123", "1234", "9999", "12345", "12345678", "1234567890123456", "1234567890123456789", "1234567890123456789012345"]
        let fracDigitsSource = "1415926535897932384626433"
        let fracLens = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 20]

        for intPart in intParts {
            for sign in ["", "-"] {
                let sInt = sign + intPart
                if let expD = Double(sInt) {
                    let decD = try decode(Double.self, sInt)
                    #expect(decD.bitPattern == expD.bitPattern, "Int-as-Double mismatch for \(sInt)")
                }
                for flen in fracLens {
                    let frac = String(fracDigitsSource.prefix(flen))
                    let s = "\(sign)\(intPart).\(frac)"
                    let expD = Double(s)!
                    let decD = try decode(Double.self, s)
                    #expect(decD.bitPattern == expD.bitPattern, "Double mismatch for \(s): got \(decD) vs \(expD)")

                    let expF = Float(s)!
                    let decF = try decode(Float.self, s)
                    #expect(decF.bitPattern == expF.bitPattern, "Float mismatch for \(s): got \(decF) vs \(expF)")
                }
            }
        }

        // Targeted budget==15 / budget==16 / leading-zero / Canada coords / Eisel-Lemire midpoint & slow-lo cases
        let targetedFloats = [
            "-65.613616999999977",
            "43.420273000000009",
            "-122.41941550000001",
            "1234.567890123456789",       // 4 int + 15+ frac (budget == 15, nd1 == 0, 7-digit c1 cap)
            "1234.56789012345678901234",  // 4 int + 20 frac (truncation into remaining fraction digits)
            "123.4567890123456789",       // 3 int + 16 frac (budget == 16, nd1 == 0)
            "12.34567890123456789",       // 2 int + 17 frac (budget == 17)
            "1.234567890123456789",       // 1 int + 18 frac (budget == 18)
            "0.00000000000000000012345678901234567",
            "0.0000000000000000000000000000000000000001",
            "9999.999999999999999",
            "9999.9999999999999999",
            "18014398509481984.0",        // 2^54 exact
            "9007199254740993.0",         // 2^53 + 1 midpoint
            "2.2250738585072014e-308",    // Double.leastNormalMagnitude
            "2.2250738585072011e-308",    // subnormal/normal boundary
            "5e-324",                     // Double.leastNonzeroMagnitude
            "1.7976931348623157e308",     // Double.greatestFiniteMagnitude
            "1.17549435e-38",             // Float.leastNormalMagnitude
            "1.401298464e-45",            // Float.leastNonzeroMagnitude
            "3.40282347e38",              // Float.greatestFiniteMagnitude
            // Eisel-Lemire near-ambiguous half-ULP values forcing slow-lo / strtod fallback
            "1.448997445238699",
            "3.14159265358979323846",
            "0.07031250000000001",
            "7.2057594037927936e16",
            // Just above exact half of Double.leastNonzeroMagnitude (2^-1075 + eps -> rounds up to 5e-324)
            "2.47032822920623272088284396434110686182529901307162382212792841250337753635104375932649918180817996189898282347722858865463328355177969898199387398005390939063150356595155702263922908583924491051844359318028499365361525003193704576782492193656236698636584807570015857692699037063119282795585513329278343384093519780155312465972635795746227664652728272200563740064854999770965994704540208281662262378573934507363390079677619305775067401763246736009689513405355374585166611342237666786041621596804619144672918403005300575308490487653917113865916462395249126236538818796362393732804238910186723484976682350898633885879256283027559956575244555072551893136908362547791869486679949683240497058210285131854513962138377228261454376934125320985913276672363281251e-324",
        ]
        for s in targetedFloats {
            let expD = Double(s)!
            let decD = try decode(Double.self, s)
            #expect(decD.bitPattern == expD.bitPattern, "Targeted Double mismatch for \(s)")
        }
        // Exact half of Double.leastNonzeroMagnitude (2^-1075) rounds to 0.0 -> rejected as non-zero underflow
        let exactHalfMinSubnormal = "2.4703282292062327208828439643411068618252990130716238221279284125033775363510437593264991818081799618989828234772285886546332835517796989819938739800539093906315035659515570226392290858392449105184435931802849936536152500319370457678249219365623669863658480757001585769269903706311928279558551332927834338409351978015531246597263579574622766465272827220056374006485499977096599470454020828166226237857393450736339007967761930577506740176324673600968951340535537458516661134223766678604162159680461914467291840300530057530849048765391711386591646239524912623653881879636239373280423891018672348497668235089863388587925628302755995657524455507255189313690836254779186948667994968324049705821028513185451396213837722826145437693412532098591327667236328125e-324"
        #expect(throws: CodingError.Decoding.self) {
            _ = try decode(Double.self, exactHalfMinSubnormal)
        }

        // Guard page: fractional floats of length 1...20 flush against PROT_NONE
        #if canImport(Darwin) || canImport(Glibc)
        let decoder = NewJSONDecoder()
        for intPart in ["1", "123", "1234", "12345"] {
            for flen in 1...20 {
                let s = "-\(intPart)." + String(fracDigitsSource.prefix(flen))
                let expD = Double(s)!
                let decD = try withGuardPageBuffer(Array(s.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(Double.self, from: span)
                }
                #expect(decD.bitPattern == expD.bitPattern, "GuardPage Double mismatch for \(s)")
            }
        }
        #endif
    }

    // MARK: 13. Wave 3D: Halfway-Only Eisel-Lemire Guard (Double & Float)

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3D: Halfway-only Eisel-Lemire guard is bit-exact on printed Doubles, truncation ties, and Float halfway ties")
    func wave3DHalfwayOnlyEiselLemireGuard() throws {
        // 13a. Printed 17..24-digit canada.json coordinates, trailing zeros past 19 digits,
        // and non-zero truncation past 19 digits (exact tie vs tie+eps).
        let doubleCases: [String] = [
            "-65.613616999999977",
            "43.420273000000009",
            "-122.41941550000001",
            "-140.99778000000002",
            "60.306396999999999",
            "1.234567890123456789000000",
            "1.234567890123456789000001",
            // Exact Double halfway ties around 2^53 (even rounds down, odd rounds up, +eps rounds up):
            "9007199254740992.5",
            "9007199254740992.50000000000000000000",
            "9007199254740992.50000000000000000001",
            "9007199254740993.5",
            "9007199254740993.50000000000000000000",
            "9007199254740993.50000000000000000001",
            "18014398509481985.0",
            "18014398509481987.0",
            "36028797018963970.0",
            "36028797018963974.0",
            // Negative exponents in exact power-of-5 range q in -4...23:
            "90071992547409925e-1",
            "90071992547409935e-1",
            "900719925474099250e-2",
            "900719925474099251e-2",
            "1.00000000000000011102230246251565404236316680908203125",  // 1 + 0.5 ULP exact -> rounds to even 1.0
            "1.000000000000000111022302462515654042363166809082031251", // 1 + 0.5 ULP + eps -> rounds up
            "1.00000000000000033306690738754696212708950042724609375",  // 1 + 1.5 ULP exact -> rounds to even 1 + 2 ULP
            // High exponents where 10^q has exact 128-bit factors:
            "4503599627370497e10",
            "4503599627370497e22",
            "9007199254740993e22",
            "9007199254740993e23",
            "-9007199254740992.5",
            "-9007199254740993.5",
        ]
        for s in doubleCases {
            let expected = Double(s)!
            let actual = try decode(Double.self, s)
            #expect(actual.bitPattern == expected.bitPattern, "Double halfway mismatch for \(s): got \(actual) vs \(expected)")
        }

        // Sweep exact decimal midpoints & neighbors for q in -4...23
        for q in -4...23 {
            let mantissas: [UInt64] = [
                9_007_199_254_740_991,
                9_007_199_254_740_992,
                9_007_199_254_740_993,
                9_007_199_254_740_995,
                18_014_398_509_481_983,
                18_014_398_509_481_985,
                18_014_398_509_481_987,
                1_125_899_906_842_624,
                2_251_799_813_685_249,
                4_503_599_627_370_497,
            ]
            for m in mantissas {
                for sign in ["", "-"] {
                    let s = "\(sign)\(m)e\(q)"
                    let expD = Double(s)!
                    let decD = try decode(Double.self, s)
                    #expect(decD.bitPattern == expD.bitPattern, "Double q=\(q) mismatch for \(s)")
                }
            }
        }

        // 13b. Float halfway ties + truncated tails + 200 seeded floats
        let floatCases: [String] = [
            "16777216.0",
            "16777217.0",                              // 2^24 + 1 exact halfway -> rounds to even 16777216.0
            "16777217.00000000000000000000",           // exact halfway with trailing zeros -> 16777216.0
            "16777217.00000000000000000001",           // above halfway -> 16777218.0
            "16777219.0",                              // 2^24 + 3 exact halfway -> rounds to even 16777220.0
            "16777219.00000000000000000000",
            "16777219.00000000000000000001",
            "33554434.0",                              // 2^25 + 2 exact halfway -> 33554432.0
            "33554438.0",                              // 2^25 + 6 exact halfway -> 33554440.0
            "1.000000059604644775390625",              // 1 + 0.5 Float ULP exact -> 1.0
            "1.0000000596046447753906251",             // 1 + 0.5 Float ULP + eps -> 1 + 1 ULP
            "-16777217.0",
            "-16777219.0",
            "1.401298464324817e-45",
            "3.4028234663852886e38",
        ]
        for s in floatCases {
            let expF = Float(s)!
            let decF = try decode(Float.self, s)
            #expect(decF.bitPattern == expF.bitPattern, "Float halfway mismatch for \(s): got \(decF) vs \(expF)")
        }

        var rng = SplitMix64(seed: 0x3D_E15E_1E11)
        for _ in 0..<200 {
            let bits = UInt32(truncatingIfNeeded: rng.next())
            let f = Float(bitPattern: bits)
            guard f.isFinite else { continue }
            let s = String(f)
            let expF = Float(s)!
            let decF = try decode(Float.self, s)
            #expect(decF.bitPattern == expF.bitPattern, "Seeded Float mismatch for \(s)")
        }
    }

    // MARK: 14. Wave 3D: Concrete CommonDecodable._decodeCommon & ArrayDecoder Fast Paths

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3D: Concrete _decodeCommon dispatch separation, existential decode, early-stop ArrayDecoder drain, and guard page")
    func wave3DCommonDecodableAndArrayDecoder() throws {
        let decoder = NewJSONDecoder()

        // 14a. Dual-conformer separation: direct decode picks JSONDecodable; generic CommonDecodable helper picks _decodeCommon
        let jsonPath = try decoder.decode(Wave3DualPathTracker.self, from: Data("42".utf8).bytes)
        #expect(jsonPath == Wave3DualPathTracker(path: "json", value: 42))

        @inline(never)
        func decodeViaCommonGeneric<T: CommonDecodable>(_ type: T.Type, data: Data) throws(CodingError.Decoding) -> T {
            try NewJSONDecoder().decode(type, from: data.bytes)
        }
        let commonPath = try decodeViaCommonGeneric(Wave3DualPathTracker.self, data: Data("42".utf8))
        #expect(commonPath == Wave3DualPathTracker(path: "common", value: 42))

        // Existential opening (`any CommonDecodable.Type`) routes through concrete `_decodeCommon` witness
        @inline(never)
        func decodeViaCommonExistential(_ type: any CommonDecodable.Type, data: Data) throws(CodingError.Decoding) -> Any {
            func open<T: CommonDecodable>(_ t: T.Type) throws(CodingError.Decoding) -> Any {
                try NewJSONDecoder().decode(t, from: data.bytes)
            }
            return try open(type)
        }
        let opened = try decodeViaCommonExistential(Wave3DualPathTracker.self, data: Data("99".utf8)) as? Wave3DualPathTracker
        #expect(opened == Wave3DualPathTracker(path: "common", value: 99))

        // 14b. CommonDecodable-only record with compact, pretty, and empty arrays (both RawSpan and UTF8Span)
        let compactJSON = #"{"id":7,"name":"catbird","scores":[1.5,2.25,-3.75],"points":[{"x":1.0,"y":2.0},{"x":-3.5,"y":4.5}]}"#
        let expectedRec = Wave3CommonOnlyRecord(
            id: 7,
            name: "catbird",
            scores: [1.5, 2.25, -3.75],
            points: [Wave2SmallPoint(x: 1.0, y: 2.0), Wave2SmallPoint(x: -3.5, y: 4.5)]
        )
        #expect(try decoder.decode(Wave3CommonOnlyRecord.self, from: Data(compactJSON.utf8).bytes) == expectedRec)
        let utf8Span = try UTF8Span(validating: Array(compactJSON.utf8).span)
        #expect(try decoder.decode(Wave3CommonOnlyRecord.self, from: utf8Span) == expectedRec)

        let emptyArrJSON = #"{"id":0,"name":"","scores":[],"points":[]}"#
        #expect(try decoder.decode(Wave3CommonOnlyRecord.self, from: Data(emptyArrJSON.utf8).bytes) == Wave3CommonOnlyRecord(id: 0, name: "", scores: [], points: []))

        // 14c. Early-stop ArrayDecoder drains and validates remaining elements (rejects malformed tail, preserves codingPath)
        let earlyValid = try decoder.decode(Wave3EarlyStopCommonArray.self, from: Data("[10, 20, 30, {\"nested\":[true,null,\"ok\"]}]".utf8).bytes)
        #expect(earlyValid == Wave3EarlyStopCommonArray(firstTwo: [10, 20]))

        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Wave3EarlyStopCommonArray.self, from: Data("[10, 20, invalid_tail]".utf8).bytes)
        }
        #expect(try decoder.decode(Wave3EarlyStopCommonArray.self, from: Data("[10, 20,]".utf8).bytes) == Wave3EarlyStopCommonArray(firstTwo: [10, 20]))
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Wave3EarlyStopCommonArray.self, from: Data("[10, 20,, 30]".utf8).bytes)
        }

        // Exact codingPath on element error inside CommonDecodable array
        do {
            _ = try decoder.decode(Wave3CommonOnlyRecord.self, from: Data(#"{"id":1,"name":"a","scores":[1.0,2.0,"oops"],"points":[]}"#.utf8).bytes)
            Issue.record("Expected error for invalid score at index 2")
        } catch {
            #expect(error.codingPath?.description == "scores[2]")
        }

        // Guard page on CommonDecodable record + empty arrays
        #if canImport(Darwin) || canImport(Glibc)
        for payload in [compactJSON, emptyArrJSON] {
            let gp = try withGuardPageBuffer(Array(payload.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(Wave3CommonOnlyRecord.self, from: span)
            }
            #expect(gp.id == (payload == compactJSON ? 7 : 0))
        }
        #endif
    }

    // MARK: 15. Wave 3D: Pretty SWAR Separators, Closure-Free Expected-Order Keys, Empty [] Fast-Exit, Canonical ASCII Fast Path

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3D: Pretty SWAR separators, expected-order key lengths 0..48, empty [] depth limit, and canonical key fast path")
    func wave3DPrettySeparatorsExpectedOrderAndEmptyArray() throws {
        let decoder = NewJSONDecoder()

        // 15a. Pretty separators `,\n` + 0...64 spaces and `\n` + 0...64 spaces before `}` and `]`
        for spaceCount in [0, 1, 2, 7, 8, 9, 15, 16, 17, 24, 31, 32, 33, 64] {
            let indent = String(repeating: " ", count: spaceCount)
            let objJSON = "{\n\(indent)\"id\": 10,\n\(indent)\"name\": \"n\(spaceCount)\",\n\(indent)\"score\": 2.5,\n\(indent)\"active\": true\n\(indent)}"
            let rec = try decode(Wave2PrettyRecord.self, objJSON)
            #expect(rec == Wave2PrettyRecord(id: 10, name: "n\(spaceCount)", score: 2.5, active: true))

            let arrJSON = "[\n\(indent)1,\n\(indent)2,\n\(indent)3\n\(indent)]"
            #expect(try decode([Int].self, arrJSON) == [1, 2, 3])
            #expect(try decode([UInt8].self, arrJSON) == [1, 2, 3])
            #expect(try decode([Double].self, arrJSON) == [1.0, 2.0, 3.0])

            #if canImport(Darwin) || canImport(Glibc)
            if spaceCount == 0 || spaceCount == 8 || spaceCount == 16 || spaceCount == 64 {
                let gpRec = try withGuardPageBuffer(Array(objJSON.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(Wave2PrettyRecord.self, from: span)
                }
                #expect(gpRec == rec)
                let gpArr = try withGuardPageBuffer(Array(arrJSON.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode([Int].self, from: span)
                }
                #expect(gpArr == [1, 2, 3])
            }
            #endif
        }

        // 15b. Closure-free decodeExpectedOrderField across key lengths 0, 1, 2, 3, 4, 7, 8, 15, 16, 17, 32, 33, 48
        let expectedOrder = Wave3ExpectedOrderLengths(
            k0: 0, a: 1, ab: 2, abc: 3, abcd: 4, abcdefg: 5, abcdefgh: 6,
            k15_abcdefghijk: 7, k16_abcdefghijkl: 8, k17_abcdefghijklm: 9,
            k32_abcdefghijklmnopqrstuvwxyz12: 10, k33_abcdefghijklmnopqrstuvwxyz123: 11,
            k48_abcdefghijklmnopqrstuvwxyz0123456789abcdefgh: 12
        )
        for colon in [":", ": ", ":\n    "] {
            let pairs = Wave3ExpectedOrderLengths.keys.enumerated().map { idx, k in
                "\"\(k)\"\(colon)\(idx)"
            }.joined(separator: ",")
            let inOrderJSON = "{\(pairs)}"
            #expect(try decode(Wave3ExpectedOrderLengths.self, inOrderJSON) == expectedOrder)

            #if canImport(Darwin) || canImport(Glibc)
            let gp = try withGuardPageBuffer(Array(inOrderJSON.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode(Wave3ExpectedOrderLengths.self, from: span)
            }
            #expect(gp == expectedOrder)
            #endif
        }

        // Escaped key matching expected order (`"a\u0062"` == `"ab"`) and reversed order fallback
        let escapedInOrder = Wave3ExpectedOrderLengths.keys.enumerated().map { idx, k -> String in
            let keyWire = (k == "ab") ? "a\\u0062" : k
            return "\"\(keyWire)\":\(idx)"
        }.joined(separator: ",")
        #expect(try decode(Wave3ExpectedOrderLengths.self, "{\(escapedInOrder)}") == expectedOrder)

        let reversedPairs = Wave3ExpectedOrderLengths.keys.enumerated().reversed().map { idx, k in
            "\"\(k)\":\(idx)"
        }.joined(separator: ",")
        #expect(try decode(Wave3ExpectedOrderLengths.self, "{\(reversedPairs)}") == expectedOrder)

        // 15c. Empty `[]` fast-exit across all specialized array decoders + exact 512/513 depth limit
        #expect(try decode([Double].self, "[]") == [])
        #expect(try decode([Float].self, "[]") == [])
        #expect(try decode([Int64].self, "[]") == [])
        #expect(try decode([UInt64].self, "[]") == [])
        #expect(try decode([Int].self, "[]") == [])
        #expect(try decode([Int32].self, "[]") == [])
        #expect(try decode([UInt8].self, "[]") == [])
        #expect(try decode([String].self, "[]") == [])
        #expect(try decode([Wave2SmallPoint].self, "[]") == [])

        let depthCheck: (Bool, Bool) = wave2OnLargeStack {
            func makeNested(_ objCount: Int) -> Data {
                let open = String(repeating: #"{"n":"#, count: objCount - 1) + #"{"leaf":[]"#
                let close = String(repeating: "}", count: objCount)
                return Data((open + close).utf8)
            }
            // 511 outer objects + 1 empty `[]` = 512 containers -> MUST succeed
            let ok512 = (try? NewJSONDecoder().decode(Wave2NestedArray<[Double]>.self, from: makeNested(511).bytes)) != nil
            // 512 outer objects + 1 empty `[]` = 513 containers -> MUST throw tooManyNestedContainers
            var threw513 = false
            do {
                _ = try NewJSONDecoder().decode(Wave2NestedArray<[Double]>.self, from: makeNested(512).bytes)
            } catch {
                threw513 = true
            }
            return (ok512, threw513)
        }
        #expect(depthCheck.0, "Empty [] at exact depth 512 must succeed")
        #expect(depthCheck.1, "Empty [] at depth 513 must throw tooManyNestedContainers")

        // 15d. DecodingFieldUTF8SpanCanonicalEquivalenceComparator ASCII fast path & Unicode NFC/NFD parity
        func matchesCanonical(_ key: StaticString, _ input: String) throws -> Bool {
            let bytes = Array(input.utf8)
            let span = try UTF8Span(validating: bytes.span)
            return key ~= DecodingFieldUTF8SpanCanonicalEquivalenceComparator(span)
        }
        #expect(try matchesCanonical("username", "username") == true)
        #expect(try matchesCanonical("username", "usernamf") == false)
        #expect(try matchesCanonical("username", "user") == false)
        #expect(try matchesCanonical("", "") == true)
        #expect(try matchesCanonical("a", "") == false)
        #expect(try matchesCanonical("caf\u{00E9}", "caf\u{00E9}") == true)
        #expect(try matchesCanonical("caf\u{00E9}", "cafe\u{0301}") == true)
        #expect(try matchesCanonical("cafe\u{0301}", "caf\u{00E9}") == true)
        #expect(try matchesCanonical("caf\u{00E9}", "cafe") == false)
    }

    // MARK: 16. Wave 3D: Fused 24B/12B NEON CJK UTF-8 Skip + Validate

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3D: Fused 24B/12B NEON CJK UTF-8 scanner validates lengths 1..60, mixed runs, per-byte corruption, truncation, and guard page")
    func wave3DFused24BNEONUTF8Validator() throws {
        let decoder = NewJSONDecoder()
        let cjkUnit = "日本語東京漢字世界" // 9 × 3B = 27B

        // 16a. CJK lengths 1...60 across prefix alignments 0...7 (exercises 24B NEON bursts, 12B tail, scalar tail)
        for align in 0...7 {
            let prefix = String(repeating: "a", count: align)
            for cjkCount in [1, 2, 3, 4, 5, 7, 8, 9, 12, 15, 16, 17, 24, 32, 48, 60] {
                var body = prefix
                var remaining = cjkCount
                while remaining > 0 {
                    for ch in cjkUnit where remaining > 0 {
                        body.append(ch)
                        remaining -= 1
                    }
                }
                let jsonStr = "\"\(body)\""
                #expect(try decode(String.self, jsonStr) == body)
                #expect(try decode(Wave2EmptyObject.self, "{\"skip\":\(jsonStr)}") == Wave2EmptyObject())
                #if canImport(Darwin) || canImport(Glibc)
                if align <= 2 && (cjkCount == 4 || cjkCount == 8 || cjkCount == 16 || cjkCount == 60) {
                    let gp = try withGuardPageBuffer(Array(jsonStr.utf8)) { span throws(CodingError.Decoding) in
                        try decoder.decode(String.self, from: span)
                    }
                    #expect(gp == body)
                }
                #endif
            }
        }

        // 16b. Mixed ASCII + 1-2B ASCII gaps between CJK bursts + 2B + 4B + escaped CJK
        let mixedRuns = [
            "日本語 a 東京 b 漢字 c 世界",
            "日本語ab東京cd漢字ef世界",
            "é日本語🚀東京ß漢字🌍世界",
            "日本語\\n東京\\t漢字\\u0041世界\\\"quoted\\\"",
        ]
        for wire in mixedRuns {
            let decoded = try decode(String.self, "\"\(wire)\"")
            #expect(!decoded.isEmpty)
            #expect(try decode(Wave2EmptyObject.self, "{\"s\":\"\(wire)\"}") == Wave2EmptyObject())
        }
        #expect(try decode(String.self, "\"日本語\\n東京\\u0041\"") == "日本語\n東京A")

        // 16c. Corrupted byte at EVERY byte offset 0..<24 inside a 24B (8×3B) NEON CJK chunk
        // and 0..<12 inside a 12B (4×3B) NEON CJK chunk
        let chunk24 = Array("日本語東京漢字世".utf8) // exactly 24 bytes
        #expect(chunk24.count == 24)
        for pos in 0..<24 {
            let badBytes: [UInt8] = (pos % 3 == 0) ? [0x80, 0xC0, 0xED, 0xF5, 0xFF] : [0x41, 0x7F, 0xC0, 0xE3, 0xFF]
            for bad in badBytes {
                var mutated = chunk24
                mutated[pos] = bad
                if bad == 0xED && pos % 3 == 0 {
                    // Make it an actual surrogate ED A0 80 (since ED 80..9F is valid!)
                    mutated[pos + 1] = 0xA0
                    mutated[pos + 2] = 0x80
                }
                var jsonBytes: [UInt8] = [0x22]
                jsonBytes.append(contentsOf: mutated)
                jsonBytes.append(0x22)
                #expect(throws: CodingError.Decoding.self, "24B NEON chunk must reject bad byte 0x\(String(bad, radix: 16)) at offset \(pos)") {
                    _ = try decodeBytes(String.self, jsonBytes)
                }
                var skipBytes = Array("{\"x\":".utf8)
                skipBytes.append(contentsOf: jsonBytes)
                skipBytes.append(UInt8(ascii: "}"))
                #expect(throws: CodingError.Decoding.self, "Skip 24B NEON chunk must reject bad byte at offset \(pos)") {
                    _ = try decodeBytes(Wave2EmptyObject.self, skipBytes)
                }
            }
        }

        let chunk12 = Array("日本語東".utf8) // exactly 12 bytes
        #expect(chunk12.count == 12)
        for pos in 0..<12 {
            var mutated = chunk12
            mutated[pos] = (pos % 3 == 0) ? 0xC0 : 0x41
            var jsonBytes: [UInt8] = [0x22]
            jsonBytes.append(contentsOf: mutated)
            jsonBytes.append(0x22)
            #expect(throws: CodingError.Decoding.self, "12B NEON chunk must reject corruption at offset \(pos)") {
                _ = try decodeBytes(String.self, jsonBytes)
            }
        }

        // 16d. Truncated UTF-8 before closing quote vs EOF (unterminated string) + guard page
        var truncBeforeQuote: [UInt8] = [0x22]
        truncBeforeQuote.append(contentsOf: chunk24)
        truncBeforeQuote.append(contentsOf: [0xE4, 0xB8]) // incomplete 3B sequence
        truncBeforeQuote.append(0x22)
        do {
            _ = try decodeBytes(String.self, truncBeforeQuote)
            Issue.record("Truncated UTF-8 before quote must throw")
        } catch {
            #expect(error.debugDescription.contains("UTF") || error.debugDescription.contains("utf") || !error.debugDescription.isEmpty)
        }

        var truncAtEOF: [UInt8] = [0x22]
        truncAtEOF.append(contentsOf: chunk24)
        truncAtEOF.append(contentsOf: [0xE4, 0xB8]) // no closing quote -> EOF
        #expect(throws: CodingError.Decoding.self) {
            _ = try decodeBytes(String.self, truncAtEOF)
        }
        #if canImport(Darwin) || canImport(Glibc)
        #expect(throws: CodingError.Decoding.self) {
            _ = try withGuardPageBuffer(truncAtEOF) { span throws(CodingError.Decoding) in
                try decoder.decode(String.self, from: span)
            }
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try withGuardPageBuffer(truncBeforeQuote) { span throws(CodingError.Decoding) in
                try decoder.decode(String.self, from: span)
            }
        }
        #endif
    }

    // MARK: 17. Wave 3D: Register-Resident UInt8 Arrays & Commit 3D-4b Code-Size Semantics

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 3D: Register-resident UInt8 arrays, JSONPrimitiveDecoder without OrderedDictionary, JSONError formatters, non-conforming floats, and Range")
    func wave3DUInt8ArraysAndCodeSizeSemantics() throws {
        let decoder = NewJSONDecoder()

        // 17a. Register-resident [UInt8] and InlineArray<N, UInt8> across 1/2/3-digit boundaries, staging flush (64B), errors, and guard page
        let all256: [UInt8] = (0...255).map { UInt8($0) }
        let all256JSON = "[" + all256.map { String($0) }.joined(separator: ",") + "]"
        #expect(try decode([UInt8].self, all256JSON) == all256)

        // Staging boundary lengths 1, 2, 16, 63, 64, 65, 128
        for n in [1, 2, 16, 63, 64, 65, 128] {
            let expected: [UInt8] = (0..<n).map { UInt8(($0 * 37) & 0xFF) }
            let json = "[" + expected.map { String($0) }.joined(separator: ",") + "]"
            #expect(try decode([UInt8].self, json) == expected)
            #if canImport(Darwin) || canImport(Glibc)
            let gp = try withGuardPageBuffer(Array(json.utf8)) { span throws(CodingError.Decoding) in
                try decoder.decode([UInt8].self, from: span)
            }
            #expect(gp == expected)
            #endif
        }

        // InlineArray<1/2/16/64/65, UInt8>
        #expect(try decode(Wave3InlineByte1.self, #"{"buf":[7]}"#).buf[0] == 7)
        let b2 = try decode(Wave3InlineByte2.self, #"{"buf":[0,255]}"#).buf
        #expect(b2[0] == 0 && b2[1] == 255)
        let vals16 = (0..<16).map { UInt8($0 * 17) }
        let b16 = try decode(Wave3InlineByte16.self, #"{"buf":[\#(vals16.map(String.init).joined(separator: ","))]}"#).buf
        for i in 0..<16 { #expect(b16[i] == vals16[i]) }
        let vals64 = (0..<64).map { UInt8($0 * 4) }
        let b64 = try decode(Wave3InlineByte64.self, #"{"buf":[\#(vals64.map(String.init).joined(separator: ","))]}"#).buf
        for i in 0..<64 { #expect(b64[i] == vals64[i]) }
        let vals65 = (0..<65).map { UInt8(($0 * 13) & 0xFF) }
        let b65JSON = #"{"buf":[\#(vals65.map(String.init).joined(separator: ","))]}"#
        let b65 = try decode(Wave3InlineByte65.self, b65JSON).buf
        for i in 0..<65 { #expect(b65[i] == vals65[i]) }
        #if canImport(Darwin) || canImport(Glibc)
        let gp65 = try withGuardPageBuffer(Array(b65JSON.utf8)) { span throws(CodingError.Decoding) in
            try decoder.decode(Wave3InlineByte65.self, from: span)
        }
        for i in 0..<65 { #expect(gp65.buf[i] == vals65[i]) }
        #endif

        // Float-as-UInt8 exact values & whitespace-separated UInt8 arrays
        #expect(try decode([UInt8].self, "[0.0, 1.0, 2e2, 255.0]") == [0, 1, 200, 255])

        // Leading zeros, overflows, negative, trailing comma, non-integer float -> exact codingPath
        for (badJSON, expectedIdx) in [
            ("[1,00,2]", 1),
            ("[1,01,2]", 1),
            ("[1,256,2]", 1),
            ("[1,999,2]", 1),
            ("[1,1000,2]", 1),
            ("[1,-1,2]", 1),
            ("[1,1.5,2]", 1),
        ] {
            do {
                _ = try decode([UInt8].self, badJSON)
                Issue.record("Expected [UInt8] to reject \(badJSON)")
            } catch {
                #expect(error.codingPath?.description == "[\(expectedIdx)]", "Wrong codingPath for \(badJSON): \(String(describing: error.codingPath))")
            }
            do {
                _ = try decode(Wave3InlineByte2.self, #"{"buf":\#(badJSON)}"#)
                Issue.record("Expected InlineArray<2, UInt8> to reject \(badJSON)")
            } catch {
                #expect(error.codingPath?.description == "buf[\(expectedIdx)]")
            }
        }
        // Trailing comma is accepted (JSON5 compatibility); double comma and missing close bracket are rejected
        #expect(try decode([UInt8].self, "[1,2,]") == [1, 2])
        let tc2 = try decode(Wave3InlineByte2.self, #"{"buf":[1,2,]}"#).buf
        #expect(tc2[0] == 1 && tc2[1] == 2)
        #expect(throws: CodingError.Decoding.self) { _ = try decode([UInt8].self, "[1,,2]") }
        #expect(throws: CodingError.Decoding.self) { _ = try decode(Wave3InlineByte2.self, #"{"buf":[1,,2]}"#) }

        // 17b. JSONPrimitiveDecoder without OrderedDictionary: first-wins dedup across small (0..16) and large (>16, O(N) Set) structs
        for uniqueCount in [0, 1, 2, 16, 17, 32, 2_500] {
            var pairs: [(key: String, value: JSONPrimitive)] = []
            pairs.reserveCapacity(uniqueCount * 2)
            for i in 0..<uniqueCount {
                pairs.append((key: "k\(i)", value: .number(.init(extendedPrecisionRepresentation: "\(i)"))))
            }
            // Append duplicates with different values — first-occurrence MUST win and wire order MUST be preserved
            for i in 0..<uniqueCount {
                pairs.append((key: "k\(i)", value: .number(.init(extendedPrecisionRepresentation: "\(i + 100_000)"))))
            }
            var structDec = JSONPrimitiveDecoder(value: .dictionary(pairs), options: .init(rejectsDuplicateKeys: false))
            let collected: [(String, Int)] = try structDec.decodeStruct { s throws(CodingError.Decoding) in
                var out: [(String, Int)] = []
                out.reserveCapacity(uniqueCount)
                try s.decodeEachKeyAndValue { k, v throws(CodingError.Decoding) in
                    out.append((k, try v.decode(Int.self)))
                    return false
                }
                return out
            }
            #expect(collected.count == uniqueCount)
            for i in 0..<uniqueCount {
                #expect(collected[i].0 == "k\(i)" && collected[i].1 == i)
            }
        }

        // Dictionary decode first-wins dedup on JSONPrimitiveDecoder
        var dupPairs: [(key: String, value: JSONPrimitive)] = []
        for i in 0..<20 {
            dupPairs.append((key: "k\(i)", value: .number(.init(extendedPrecisionRepresentation: "\(i)"))))
        }
        for i in 0..<20 {
            dupPairs.append((key: "k\(i)", value: .number(.init(extendedPrecisionRepresentation: "\(i + 1000)"))))
        }
        var primDictDec = JSONPrimitiveDecoder(value: .dictionary(dupPairs), options: .init(rejectsDuplicateKeys: false))
        let decodedDict = try primDictDec.decode([String: Int].self)
        #expect(decodedDict.count == 20)
        for i in 0..<20 { #expect(decodedDict["k\(i)"] == i) }

        // Leading null preserved on duplicate key in JSONPrimitiveDecoder
        var primNullDec = JSONPrimitiveDecoder(value: .dictionary([(key: "a", value: .null), (key: "a", value: .number(.init(extendedPrecisionRepresentation: "9")))]), options: .init(rejectsDuplicateKeys: false))
        let decodedOptDict = try primNullDec.decode([String: Int?].self)
        #expect(decodedOptDict["a"] == Optional<Int>.none)

        // peekField + withWrappingDecoderSkippingPeekedField (Mode 2) & withWrappingDecoder (Mode 1) parity on compact AND pretty `": "` / `" : "` JSON
        let peekCases: [String] = [
            #"{"$type":"lead","a":1,"b":2}"#,
            #"{"$type": "lead", "a": 1, "b": 2}"#,
            #"{"a": 1, "$type" : "mid", "b": 2}"#,
            #"{"a": 1, "$type":   "midSpaces", "b": 2}"#,
            #"{"a":1,"$type":"mid","b":2}"#,
            #"{"a":1,"b":2,"$type":"tail"}"#,
            #"{"a":1,"b":2}"#,
            #"{"$type":"only"}"#,
            #"{"a":1,"$type":"first","b":2,"$type":"second"}"#,
        ]
        for json in peekCases {
            let parserRes = try decode(Wave3PeekAndSkipPayload.self, json, options: .init(rejectsDuplicateKeys: false))
            let prim = try decode(JSONPrimitive.self, json, options: .init(rejectsDuplicateKeys: false))
            var primDec = JSONPrimitiveDecoder(value: prim, options: .init(rejectsDuplicateKeys: false))
            let primRes = try primDec.decode(Wave3PeekAndSkipPayload.self)
            #expect(primRes == parserRes, "JSONPrimitiveDecoder peekField parity mismatch on \(json)")

            // Mode 1: peekField + withWrappingDecoder where decodeEachField intentionally leaves "$type" unconsumed
            struct Mode1PeekSkip: JSONDecodable {
                let tag: String?
                let sum: Int
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Mode1PeekSkip {
                    try decoder.decodeStruct { s throws(CodingError.Decoding) in
                        let tag = try s.peekField(key: "$type") { d throws(CodingError.Decoding) in
                            try d.decode(String.self)
                        }
                        let sum = try s.withWrappingDecoder { wrapped throws(CodingError.Decoding) in
                            try wrapped.decodeStruct { inner throws(CodingError.Decoding) in
                                var total = 0
                                var isIntField = false
                                try inner.decodeEachField({ field throws(CodingError.Decoding) in
                                    isIntField = field.matches("a") || field.matches("b")
                                }, andValue: { val throws(CodingError.Decoding) in
                                    // Leave "$type" value completely untouched (triggers Mode 1 value-skip jump!)
                                    if isIntField {
                                        total += try val.decode(Int.self)
                                    }
                                })
                                return total
                            }
                        }
                        return Mode1PeekSkip(tag: tag, sum: sum)
                    }
                }
            }
            let m1 = try decode(Mode1PeekSkip.self, json, options: .init(rejectsDuplicateKeys: false))
            #expect(m1.tag == parserRes.tag)
            #expect(m1.sum == parserRes.remaining.reduce(0) { $0 + $1.1 })
        }

        // JSONPrimitiveDecoder decodeBytes (base64 string + byte array) & decode([Int])
        var primB64Dec = JSONPrimitiveDecoder(value: .string("SGVsbG8="))
        #expect(try primB64Dec.decodeBytes(visitor: Wave2AllBytesVisitor()) == Array("Hello".utf8))
        var primArrDec = JSONPrimitiveDecoder(value: .array([.number(.init(extendedPrecisionRepresentation: "10")), .number(.init(extendedPrecisionRepresentation: "20"))]))
        #expect(try primArrDec.decode([Int].self) == [10, 20])

        // 17c. Non-conforming floats (including Unicode canonical equivalence NFC <-> NFD parity with JSONPrimitive)
        let ncfDecoder = NewJSONDecoder(options: .init(
            nonConformingFloatDecodingStrategy: .convertFromString(positiveInfinity: "+INF", negativeInfinity: "-INF", nan: "NaN")
        ))
        let posInf = try ncfDecoder.decode(Wave3NonConformingFloats.self, from: Data(#"{"d":"+INF","f":"\u002BINF"}"#.utf8).bytes)
        #expect(posInf.d == .infinity && posInf.f == .infinity)
        let negInf = try ncfDecoder.decode(Wave3NonConformingFloats.self, from: Data(#"{"d":"-INF","f":"-INF"}"#.utf8).bytes)
        #expect(negInf.d == -.infinity && negInf.f == -.infinity)
        let nanVal = try ncfDecoder.decode(Wave3NonConformingFloats.self, from: Data(#"{"d":"NaN","f":"NaN"}"#.utf8).bytes)
        #expect(nanVal.d.isNaN && nanVal.f.isNaN)

        // Unicode canonical equivalence (NFC sentinel vs NFD wire JSON and vice versa)
        let ncfUnicodeDecoder = NewJSONDecoder(options: .init(
            nonConformingFloatDecodingStrategy: .convertFromString(
                positiveInfinity: "caf\u{00E9}",
                negativeInfinity: "-cafe\u{0301}",
                nan: "na\u{00F1}"
            )
        ))
        let nfdPos = try ncfUnicodeDecoder.decode(Wave3NonConformingFloats.self, from: Data("{\"d\":\"cafe\u{0301}\",\"f\":\"cafe\\u0301\"}".utf8).bytes)
        #expect(nfdPos.d == .infinity && nfdPos.f == .infinity)
        let nfcNeg = try ncfUnicodeDecoder.decode(Wave3NonConformingFloats.self, from: Data("{\"d\":\"-caf\u{00E9}\",\"f\":\"-caf\\u00E9\"}".utf8).bytes)
        #expect(nfcNeg.d == -.infinity && nfcNeg.f == -.infinity)
        let nfdNan = try ncfUnicodeDecoder.decode(Wave3NonConformingFloats.self, from: Data("{\"d\":\"nan\u{0303}\",\"f\":\"nan\u{0303}\"}".utf8).bytes)
        #expect(nfdNan.d.isNaN && nfdNan.f.isNaN)

        // Mismatch under .convertFromString and .throw preserve codingPath
        do {
            _ = try ncfDecoder.decode(Wave3NonConformingFloats.self, from: Data(#"{"d":"+INF","f":"WRONG"}"#.utf8).bytes)
            Issue.record("Expected typeMismatch for unknown non-conforming float token")
        } catch {
            #expect(error.codingPath?.description == "f")
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode(Wave3NonConformingFloats.self, from: Data(#"{"d":"+INF","f":"NaN"}"#.utf8).bytes)
        }

        // 17d. _decodeIntegerFromFloat error message slices source span directly (no String(double))
        for badFloatInt in ["1.5", "-0.25", "1e20", "9007199254740992.0", "9007199254740993.0"] {
            do {
                _ = try decode(Int64.self, badFloatInt)
                Issue.record("Expected Int64 to reject \(badFloatInt)")
            } catch {
                #expect(error.debugDescription.contains(badFloatInt), "Error should contain source slice '\(badFloatInt)', got: \(error.debugDescription)")
            }
        }

        // 17e. JSONError compact formatters (_formatByte / _formatHex) + CodingPathNode.decodedDictionaryKey
        let errorPayloads: [[UInt8]] = [
            [0x22, 0x01, 0x22],                           // unescaped control byte 0x01
            [0x22, 0x5C, 0x75, 0x44, 0x38, 0x30, 0x30, 0x22], // lone surrogate \uD800
            [0xFF],                                       // high invalid byte 0xFF
            [0x7B, 0x22, 0x61, 0x5C, 0x6E, 0x62, 0x22, 0x3A, 0x22, 0x78, 0x22, 0x7D], // escaped key "a\nb": "x" -> Int fails with decoded key
            [0x7B, 0x22, 0xFF, 0x61, 0x22, 0x3A, 0x22, 0x78, 0x22, 0x7D],             // invalid UTF-8 key -> ASCII '?' fallback on error path
        ]
        for bytes in errorPayloads {
            do {
                _ = try decodeBytes([String: Int].self, bytes)
                Issue.record("Expected malformed JSON to throw")
            } catch {
                #expect(!error.debugDescription.isEmpty)
            }
        }
        // Verify escaped key is unescaped in codingPath on error
        do {
            _ = try decode([String: Int].self, #"{"a\nb":"not_an_int"}"#)
            Issue.record("Expected Int decode failure")
        } catch {
            #expect(error.codingPath?.description == "a\nb")
        }

        // 17f. Range<Int> & PartialRangeUpTo<Int> (shared helpers across JSONDecodable & CommonDecodable)
        let rangeJSON = #"{"range":[2,9],"partial":[5]}"#
        let rj = try decode(Wave3RangeJSONHolder.self, rangeJSON)
        #expect(rj.range == 2..<9 && rj.partial.upperBound == 5)
        let rc = try decoder.decode(Wave3RangeCommonHolder.self, from: Data(rangeJSON.utf8).bytes)
        #expect(rc.range == 2..<9 && rc.partial.upperBound == 5)
        // Extra valid elements are drained (matching Foundation UnkeyedDecodingContainer); missing/reversed/malformed fail
        let extraJ = try decode(Wave3RangeJSONHolder.self, #"{"range":[1,2,3],"partial":[5,6]}"#)
        #expect(extraJ.range == 1..<2 && extraJ.partial.upperBound == 5)
        let extraC = try decoder.decode(Wave3RangeCommonHolder.self, from: Data(#"{"range":[1,2,3],"partial":[5,6]}"#.utf8).bytes)
        #expect(extraC.range == 1..<2 && extraC.partial.upperBound == 5)
        for badRange in [#"{"range":[9,2],"partial":[5]}"#, #"{"range":[1],"partial":[5]}"#, #"{"range":[],"partial":[5]}"#, #"{"range":[1,2],"partial":[]}"#, #"{"range":[1,2,bad],"partial":[5]}"#] {
            #expect(throws: CodingError.Decoding.self) { _ = try decode(Wave3RangeJSONHolder.self, badRange) }
            #expect(throws: CodingError.Decoding.self) { _ = try decoder.decode(Wave3RangeCommonHolder.self, from: Data(badRange.utf8).bytes) }
        }
    }

    // MARK: 18. Wave 4D: Direct-Pointer Speculative SIMD16 _decodeEscapedString & Escape LUT

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 4D: Speculative SIMD16 _decodeEscapedString handles all escapes, 496/512B stack-heap boundaries, surrogates, non-ASCII, errors, and guard page")
    func wave4DSpeculativeSIMD16EscapedStrings() throws {
        let decoder = NewJSONDecoder()

        // 18a. All 8 single-byte LUT escapes across SIMD16 lane offsets 0...17
        let singleEscapes: [(wire: String, expected: String)] = [
            (#"\""#, "\""),
            (#"\\"#, "\\"),
            (#"\/"#, "/"),
            (#"\b"#, "\u{0008}"),
            (#"\f"#, "\u{000C}"),
            (#"\n"#, "\n"),
            (#"\r"#, "\r"),
            (#"\t"#, "\t"),
        ]
        for padLen in 0...17 {
            let pad = String(repeating: "x", count: padLen)
            for (wire, exp) in singleEscapes {
                let json = "\"\(pad)\(wire)\(pad)\(wire)tail\""
                let expected = "\(pad)\(exp)\(pad)\(exp)tail"
                #expect(try decode(String.self, json) == expected)
            }
        }

        // 18b. Critical stack-capacity boundaries around 496 (SIMD speculative limit) and 512 (heap spill)
        for bodyLen in [479, 480, 494, 495, 496, 497, 510, 511, 512, 513, 520, 600, 1024, 2048] {
            let prefix = String(repeating: "a", count: bodyLen - 4)
            let wire = "\"\\n\(prefix)\\t\\u0041z\""
            let expected = "\n\(prefix)\tAz"
            #expect(try decode(String.self, wire) == expected, "Mismatch at bodyLen=\(bodyLen)")

            // Multi-escape long string exercising SIMD16 scan AFTER spilling to heap (>512B)
            if bodyLen >= 600 {
                let longWire = "\"\\n\(String(repeating: "b", count: bodyLen))\\t\(String(repeating: "c", count: 80))\\\"end\\\"\""
                let longExp = "\n\(String(repeating: "b", count: bodyLen))\t\(String(repeating: "c", count: 80))\"end\""
                #expect(try decode(String.self, longWire) == longExp)
            }

            #if canImport(Darwin) || canImport(Glibc)
            if bodyLen == 495 || bodyLen == 496 || bodyLen == 497 || bodyLen == 511 || bodyLen == 512 || bodyLen == 513 || bodyLen == 600 {
                let gp = try withGuardPageBuffer(Array(wire.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(String.self, from: span)
                }
                #expect(gp == expected, "Guard-page mismatch at bodyLen=\(bodyLen)")
            }
            #endif
        }

        // 18c. Direct-pointer \uXXXX (ASCII, 2B, 3B, 4B surrogate pairs, mixed-case hex) & malformed unicode/escapes
        let unicodeCases: [(String, String)] = [
            (#""\u0000\u0041\u007f""#, "\u{0000}A\u{007F}"),
            (#""\u0080\u00e9\u00E9\u07ff""#, "\u{0080}éé\u{07FF}"),
            (#""\u0800\u4e2d\uFFFF""#, "\u{0800}中\u{FFFF}"),
            (#""\uD83D\uDE00\ud800\udc00\uDBFF\uDFFF""#, "\u{1F600}\u{10000}\u{10FFFF}"),
            (#""<a href=\"https:\/\/catbird.blue\/post\/1\">Line\n\t\u003c\uD83D\uDE00\u00E9\\<\/a>""#,
             "<a href=\"https://catbird.blue/post/1\">Line\n\t<\u{1F600}é\\</a>"),
        ]
        for (wire, expected) in unicodeCases {
            #expect(try decode(String.self, wire) == expected)
        }

        let invalidEscapes: [String] = [
            #""\"#,
            #""abc\"#,
            #""\a""#,
            #""\x41""#,
            #""\0""#,
            #""\u""#,
            #""\u12""#,
            #""\u123G""#,
            #""\uD800""#,
            #""\uD800abc""#,
            #""\uD800\n""#,
            #""\uD800\u12""#,
            #""\uD800\u0041""#,
            #""\uD800\uDBFF""#,
            #""\uDC00""#,
            #""\uDFFF""#,
        ]
        for bad in invalidEscapes {
            #expect(throws: CodingError.Decoding.self, "Should reject invalid escape \(bad)") {
                _ = try decode(String.self, bad)
            }
            #if canImport(Darwin) || canImport(Glibc)
            #expect(throws: CodingError.Decoding.self, "GuardPage should reject invalid escape \(bad)") {
                _ = try withGuardPageBuffer(Array(bad.utf8)) { span throws(CodingError.Decoding) in
                    try decoder.decode(String.self, from: span)
                }
            }
            #endif
        }

        // 18d. Non-ASCII UTF-8 inside escaped strings (both stack <=496B and heap-spilled >512B) + invalid UTF-8/control rejection
        let cjkRun = "日本語東京漢字世界日本語東京漢字世界" // 54B (2x24B NEON + 6B)
        let stackEscNonASCII = "\"\\n\(cjkRun)\\t🚀\(cjkRun)\\\"\""
        #expect(try decode(String.self, stackEscNonASCII) == "\n\(cjkRun)\t🚀\(cjkRun)\"")
        let heapEscNonASCII = "\"\\n\(String(repeating: "p", count: 520))\(cjkRun)\\t\(cjkRun)\""
        #expect(try decode(String.self, heapEscNonASCII) == "\n\(String(repeating: "p", count: 520))\(cjkRun)\t\(cjkRun)")

        // Invalid UTF-8 & unescaped controls inside escaped strings (stack & heap)
        for prefix in ["\\n", "\\n" + String(repeating: "a", count: 520)] {
            var badUTF8 = Array("\"\(prefix)".utf8)
            badUTF8.append(contentsOf: [0xE4, 0x41, 0x80, 0x22])
            #expect(throws: CodingError.Decoding.self) { _ = try decodeBytes(String.self, badUTF8) }

            var badCtrl = Array("\"\(prefix)".utf8)
            badCtrl.append(contentsOf: [0x01, 0x22])
            #expect(throws: CodingError.Decoding.self) { _ = try decodeBytes(String.self, badCtrl) }
        }
    }

    // MARK: 19. Wave 4D: Smart-Cap Pretty _decodeDictionary, UTF8Span Byte Iterators, and _intDecimalString Formatting

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Wave 4D: _decodeDictionary smart cap (>512B) & pretty SWAR separators, escaped Base64 utf8Span iterators, and CodingPath/InlineArray decimal descriptions")
    func wave4DDictionaryPrettySeparatorsAndSizeEndgameParity() throws {
        let decoder = NewJSONDecoder(options: .init(rejectsDuplicateKeys: false))

        // 19a. Compact & pretty-printed dictionaries across 0, 1, 4, 16, 17, 64, 250 entries (crossing >512B heuristic)
        // with indent lengths 0, 1, 4, 8, 16, 24, 33 + duplicate first-wins + trailing comma + guard page
        for count in [0, 1, 4, 16, 17, 64, 250] {
            for indentLen in (count == 250 ? [0, 8, 24] : [0, 1, 4, 8, 16, 33]) {
                let indent = String(repeating: " ", count: indentLen)
                let sep = indentLen == 0 ? "," : ",\n\(indent)"
                var entries: [String] = []
                entries.reserveCapacity(count + 2)
                for i in 0..<count {
                    entries.append("\"key_\(i)\": \(i)")
                }
                if count > 0 {
                    // Duplicate first key with sentinel value — first occurrence (0) MUST win!
                    entries.append("\"key_0\": 999999")
                }
                let json = count == 0 ? "{}" : "{\n\(indent)" + entries.joined(separator: sep) + "\n}"
                let dict = try decode([String: Int].self, json, options: .init(rejectsDuplicateKeys: false))
                #expect(dict.count == count)
                for i in 0..<count {
                    #expect(dict["key_\(i)"] == i, "Mismatch at key_\(i) for count=\(count) indent=\(indentLen)")
                }

                #if canImport(Darwin) || canImport(Glibc)
                if count <= 64 && (indentLen == 0 || indentLen == 8 || indentLen == 16) {
                    let gp = try withGuardPageBuffer(Array(json.utf8)) { span throws(CodingError.Decoding) in
                        try decoder.decode([String: Int].self, from: span)
                    }
                    #expect(gp == dict)
                }
                #endif
            }
        }

        // Pretty dictionary with trailing comma `,\n    }` and mixed `\r\n\t` separators
        #expect(try decode([String: Int].self, "{\n    \"a\": 1,\n    \"b\": 2,\n    }") == ["a": 1, "b": 2])
        #expect(try decode([String: String].self, "{\r\n\t\"x\": \"one\",\r\n\t\"y\": \"two\"\r\n}") == ["x": "one", "y": "two"])

        // 19b. Escaped Base64 strings via utf8Span-backed JSONStringByteIterator & JSONPrimitiveStringByteIterator
        let sampleBytes: [UInt8] = Array(0..<64)
        let b64 = Data(sampleBytes).base64EncodedString()
        let escapedB64 = b64.replacingOccurrences(of: "/", with: "\\/")
        let parserBytes = try decode(Wave2BytesBox.self, "\"\(escapedB64)\"").bytes
        #expect(parserBytes == sampleBytes)
        var primBytesDec = JSONPrimitiveDecoder(value: .string(b64))
        #expect(try primBytesDec.decodeBytes(visitor: Wave2AllBytesVisitor()) == sampleBytes)
        #expect(try decode(Wave2BytesBox.self, "\"\"").bytes == [])
        var primEmptyDec = JSONPrimitiveDecoder(value: .string(""))
        #expect(try primEmptyDec.decodeBytes(visitor: Wave2AllBytesVisitor()) == [])

        // 19c. _intDecimalString parity in CodingPath & InlineArray error descriptions + JSONPrimitive negative/zero numbers
        let path = CodingPath([.stringKey("items"), .index(0), .integerKey(-42), .index(12345)])
        #expect(path.description == "items[0].-42[12345]")
        #expect(CodingPath.Component.index(7).description == "Index 7")
        #expect(CodingPath.Component.integerKey(-99).description == "-99")
        #expect(CodingPath.Component.integerKey(Int.max).description == String(Int.max))

        do {
            _ = try decode(Wave3InlineByte2.self, #"{"buf":[1]}"#)
            Issue.record("Expected too-few InlineArray error")
        } catch {
            #expect(error.debugDescription.contains("2") && error.debugDescription.contains("1"))
        }
        do {
            _ = try decode(Wave3InlineByte2.self, #"{"buf":[1,2,3]}"#)
            Issue.record("Expected too-many InlineArray error")
        } catch {
            #expect(error.debugDescription.contains("2"))
        }

        // JSONPrimitive negative/zero/positive numbers (exercises utf8Span-backed Number.isNegative)
        for (raw, expected) in [("-0", 0), ("0", 0), ("-42", -42), ("42", 42)] {
            let pd = JSONPrimitiveDecoder(value: .number(.init(extendedPrecisionRepresentation: raw)))
            #expect(try pd.decode(Int.self) == expected)
        }
    }
}
