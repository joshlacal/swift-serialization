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
#elseif canImport(Bionic)
import Bionic
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(ucrt)
import ucrt
#elseif canImport(WASILibc)
import WASILibc
#endif
#if canImport(FoundationEssentials)
import FoundationEssentials
#elseif FOUNDATION_FRAMEWORK
import Foundation
#endif
import SIMDSerialization

#if canImport(Darwin) || canImport(Glibc)
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func withCBORGuardPage<R>(
    _ bytes: [UInt8],
    _ body: (RawSpan) -> R
) -> R {
    let pageSize = Int(getpagesize())
    precondition(bytes.count <= pageSize, "Guard-page payload must fit in one page")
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
    return body(RawSpan(_unsafeBytes: rawBuf))
}
#endif

private func hexBytes(_ hex: String) -> [UInt8] {
    var out = [UInt8]()
    var iter = hex.utf8.makeIterator()
    while let a = iter.next() {
        if a == UInt8(ascii: " ") { continue }
        guard let b = iter.next() else { break }
        func nibble(_ c: UInt8) -> UInt8 {
            switch c {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): return c - UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): return c - UInt8(ascii: "a") + 10
            case UInt8(ascii: "A")...UInt8(ascii: "F"): return c - UInt8(ascii: "A") + 10
            default: fatalError("Invalid hex char")
            }
        }
        out.append((nibble(a) << 4) | nibble(b))
    }
    return out
}

private func toHex(_ bytes: [UInt8]) -> String {
    let digits = Array("0123456789abcdef".utf8)
    var out = [UInt8]()
    out.reserveCapacity(bytes.count * 2)
    for b in bytes {
        out.append(digits[Int(b >> 4)])
        out.append(digits[Int(b & 0x0F)])
    }
    return String(decoding: out, as: UTF8.self)
}

// MARK: - Macro-Generated Test Models

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CBORCodable
private struct CanonicalOrderRecord: Equatable {
    let longFieldName: String
    let z: Int
    let aa: Bool
    let b: [UInt8]
    @CodableDefault(42)
    var withDefault: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct OptionalAndLongKeyRecord: Equatable {
    @CodingKey("veryLongCanonicalCBORKeyExceeding23Bytes")
    let longKey: String
    let optStr: String?
    let optBytes: [UInt8]?
    @DecodableAlias("alt_flag")
    let flag: Bool
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
@CBORCodable
private struct MultiFormatEnvelope: Equatable {
    let kind: String
    let seq: Int64
    let payload: [UInt8]
    let nested: CanonicalOrderRecord?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private enum CBORActionEnum: Equatable {
    case ping
    case post(text: String, likes: Int)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct StreamHeader: Equatable {
    let op: Int
    let t: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct StreamBody: Equatable {
    let seq: Int64
    let blocks: [UInt8]
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct VerifierAuditMidSmall: Equatable {
    var a: Int
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@CBORCodable
private struct VerifierAuditEmptyKeyRecord: Equatable {
    @CodingKey("") var empty: Int
    var z: String
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct NonCanonicalKeyStruct: CBOREncodable, CBORDecodable, Equatable {
    let café: String
    let ascii: Int

    enum CodingFields: CBOROptimizedCodingField, _RawKeyDecodingField {
        case café
        case ascii
        case unknown

        var staticString: StaticString {
            switch self {
            case .café: "café"
            case .ascii: "ascii"
            case .unknown: fatalError()
            }
        }

        static func _fieldRawBytes(_ base: UnsafePointer<UInt8>, count: Int) throws(CodingError.Decoding) -> Self {
            switch count {
            case 5:
                if memcmp(base, "ascii", 5) == 0 { return .ascii }
                if memcmp(base, "café", 5) == 0 { return .café }
            default:
                break
            }
            return .unknown
        }
    }

    func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
        try encoder._withCanonicalMap(count: 2) { enc throws(CodingError.Encoding) in
            try enc._encodePreformattedCBOR("\u{65}ascii", value: ascii)
            try enc._encodePreformattedCBOR("\u{65}café", value: café)
        }
    }

    static func decode(from decoder: inout some CBORDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var café: String?
        var ascii: Int?
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var f: CodingFields?
            try s.decodeEachField { fd throws(CodingError.Decoding) in
                f = try fd.decode(CodingFields.self)
            } andValue: { vd throws(CodingError.Decoding) in
                switch f! {
                case .café: café = try vd.decode(String.self)
                case .ascii: ascii = try vd.decode(Int.self)
                case .unknown: break
                }
            }
        }
        guard let café, let ascii else {
            throw CodingError.dataCorrupted(debugDescription: "missing fields")
        }
        return Self(café: café, ascii: ascii)
    }
}

@Suite("CBOR & DAG-CBOR Engine Tests")
struct CBORTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func encodeRFC<T: CBOREncodable & ~Copyable>(_ value: borrowing T) throws -> [UInt8] {
        try NewCBOREncoder(options: .rfc8949).encode(value) { span in
            span.withUnsafeBytes { Array($0) }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func encodeDAG<T: CBOREncodable & ~Copyable>(
        _ value: borrowing T,
        options: NewCBOREncoder.Options = .dagCBOR
    ) throws -> [UInt8] {
        try NewCBOREncoder(options: options).encode(value) { span in
            span.withUnsafeBytes { Array($0) }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decodeRFC<T: CBORDecodable>(_ type: T.Type, _ bytes: [UInt8], options: NewCBORDecoder.Options = .rfc8949) throws -> T {
        try NewCBORDecoder(options: options).decode(type, from: bytes.span.bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decodeDAG<T: CBORDecodable>(_ type: T.Type, _ bytes: [UInt8], options: NewCBORDecoder.Options = .dagCBOR) throws -> T {
        try NewCBORDecoder(options: options).decode(type, from: bytes.span.bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func checkedRawItemsUseDestinationOptionsAndRemainingDepth() throws {
        struct Raw: CBOREncodable {
            let bytes: [UInt8]

            func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeRawCBOR(bytes.span.bytes)
            }
        }

        let highInteger = Raw(bytes: hexBytes("1bffffffffffffffff"))
        #expect(try encodeDAG(highInteger) == highInteger.bytes)
        #expect(throws: (any Error).self) { _ = try encodeDAG(highInteger, options: .dagCBORRepositoryBlock) }

        var oneLevel = NewCBOREncoder.Options.dagCBOR
        oneLevel.maximumRecursionDepth = 1
        let nested = Raw(bytes: hexBytes("8101"))
        #expect(try encodeDAG(nested, options: oneLevel) == nested.bytes)
        #expect(throws: (any Error).self) { _ = try encodeDAG([nested], options: oneLevel) }
        #expect(throws: (any Error).self) { _ = try encodeDAG(Raw(bytes: [1, 2])) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func validatorStackSpillsAndReturnsToSibling() throws {
        let nested = [UInt8](repeating: 0x81, count: 70) + [0x01]
        let block = [0x82] + nested + nested
        var options = NewCBORDecoder.Options.dagCBOR
        options.maximumRecursionDepth = 71
        #expect(try NewCBORDecoder.validateDAGCBOR(block.span.bytes, options: options) == block.count)
        options.maximumRecursionDepth = 70
        #expect(throws: (any Error).self) {
            _ = try NewCBORDecoder.validateDAGCBOR(block.span.bytes, options: options)
        }
    }

    // MARK: - RFC 8949 Appendix A Vectors

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func rfc8949AppendixAIntegersAndPrimitives() throws {
        // Unsigned integers
        #expect(toHex(try encodeRFC(0)) == "00")
        #expect(toHex(try encodeRFC(1)) == "01")
        #expect(toHex(try encodeRFC(10)) == "0a")
        #expect(toHex(try encodeRFC(23)) == "17")
        #expect(toHex(try encodeRFC(24)) == "1818")
        #expect(toHex(try encodeRFC(25)) == "1819")
        #expect(toHex(try encodeRFC(100)) == "1864")
        #expect(toHex(try encodeRFC(1000)) == "1903e8")
        #expect(toHex(try encodeRFC(1_000_000)) == "1a000f4240")
        #expect(toHex(try encodeRFC(1_000_000_000_000 as UInt64)) == "1b000000e8d4a51000")
        #expect(toHex(try encodeRFC(UInt64.max)) == "1bffffffffffffffff")

        // Negative integers
        #expect(toHex(try encodeRFC(-1)) == "20")
        #expect(toHex(try encodeRFC(-10)) == "29")
        #expect(toHex(try encodeRFC(-100)) == "3863")
        #expect(toHex(try encodeRFC(-1000)) == "3903e7")
        #expect(toHex(try encodeRFC(Int64.min)) == "3b7fffffffffffffff")
        #expect(toHex(try encodeRFC(Int128(-1) - Int128(UInt64.max))) == "3bffffffffffffffff")

        // Decode back
        #expect(try decodeRFC(UInt64.self, hexBytes("1bffffffffffffffff")) == UInt64.max)
        #expect(try decodeRFC(Int64.self, hexBytes("3b7fffffffffffffff")) == Int64.min)
        #expect(try decodeRFC(Int128.self, hexBytes("3bffffffffffffffff")) == -18_446_744_073_709_551_616)

        // Bool / Null / Undefined / Simple
        #expect(toHex(try encodeRFC(false)) == "f4")
        #expect(toHex(try encodeRFC(true)) == "f5")
        #expect(toHex(try encodeRFC(nil as Int?)) == "f6")
        #expect(toHex(try encodeRFC(CBORPrimitive.undefined)) == "f7")
        #expect(toHex(try encodeRFC(CBORPrimitive.simple(16))) == "f0")
        #expect(toHex(try encodeRFC(CBORPrimitive.simple(255))) == "f8ff")

        #expect(try decodeRFC(CBORPrimitive.self, hexBytes("f7")) == .undefined)
        #expect(try decodeRFC(CBORPrimitive.self, hexBytes("f0")) == .simple(16))
        #expect(try decodeRFC(CBORPrimitive.self, hexBytes("f8ff")) == .simple(255))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func rfc8949AppendixAFloatsPreferredAndDecode() throws {
        #expect(toHex(try encodeRFC(0.0)) == "f90000")
        #expect(toHex(try encodeRFC(-0.0)) == "f98000")
        #expect(toHex(try encodeRFC(1.0)) == "f93c00")
        #expect(toHex(try encodeRFC(1.5)) == "f93e00")
        #expect(toHex(try encodeRFC(65504.0)) == "f97bff")
        #expect(toHex(try encodeRFC(100000.0)) == "fa47c35000")
        #expect(toHex(try encodeRFC(Double(Float(3.4028234663852886e+38)))) == "fa7f7fffff")
        #expect(toHex(try encodeRFC(1.0e+300)) == "fb7e37e43c8800759c")
        #expect(toHex(try encodeRFC(5.960464477539063e-08)) == "f90001")
        #expect(toHex(try encodeRFC(0.00006103515625)) == "f90400")
        #expect(toHex(try encodeRFC(-4.0)) == "f9c400")
        #expect(toHex(try encodeRFC(-4.1)) == "fbc010666666666666")
        #expect(toHex(try encodeRFC(Double.infinity)) == "f97c00")
        #expect(toHex(try encodeRFC(-Double.infinity)) == "f9fc00")
        #expect(toHex(try encodeRFC(Double.nan)) == "f97e00")

        #expect(try decodeRFC(Double.self, hexBytes("f90001")) == 5.960464477539063e-08)
        #expect(try decodeRFC(Double.self, hexBytes("f97bff")) == 65504.0)
        #expect(try decodeRFC(Double.self, hexBytes("fa47c35000")) == 100000.0)
        #expect(try decodeRFC(Double.self, hexBytes("fb7e37e43c8800759c")) == 1.0e+300)
        #expect(try decodeRFC(Double.self, hexBytes("f97e00")).isNaN)
        #expect(try decodeRFC(Double.self, hexBytes("f9fc00")) == -Double.infinity)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func rfc8949AppendixAStringsBytesContainersTags() throws {
        #expect(toHex(try encodeRFC([UInt8]())) == "40")
        #expect(toHex(try encodeRFC([UInt8]([1, 2, 3, 4]))) == "4401020304")
        #expect(toHex(try encodeRFC("")) == "60")
        #expect(toHex(try encodeRFC("a")) == "6161")
        #expect(toHex(try encodeRFC("IETF")) == "6449455446")
        #expect(toHex(try encodeRFC("\"\\")) == "62225c")
        #expect(toHex(try encodeRFC("\u{00fc}")) == "62c3bc")
        #expect(toHex(try encodeRFC("\u{6c34}")) == "63e6b0b4")
        #expect(toHex(try encodeRFC("\u{10151}")) == "64f0908591")

        #expect(toHex(try encodeRFC([Int]())) == "80")
        #expect(toHex(try encodeRFC([1, 2, 3])) == "83010203")
        #expect(toHex(try encodeRFC([[1], [2, 3], [4, 5]])) == "838101820203820405")
        #expect(toHex(try encodeRFC([String: Int]())) == "a0")

        // Indefinite lengths (.rfc8949)
        #expect(try decodeRFC([UInt8].self, hexBytes("5f42010243030405ff")) == [1, 2, 3, 4, 5])
        #expect(try decodeRFC(String.self, hexBytes("7f657374726561646d696e67ff")) == "streaming")
        #expect(try decodeRFC(CBORPrimitive.self, hexBytes("9f018202039f0405ffff")) == .array([
            .unsigned(1), .array([.unsigned(2), .unsigned(3)]), .array([.unsigned(4), .unsigned(5)]),
        ]))
        #expect(try decodeRFC([String: [Int]].self, hexBytes("bf6161810161629f0203ffff")) == ["a": [1], "b": [2, 3]])

        // Tags (.rfc8949)
        let taggedURI = try decodeRFC(CBORPrimitive.self, hexBytes("d82076687474703a2f2f7777772e6578616d706c652e636f6d"))
        #expect(taggedURI == .tagged(tag: 32, value: .textString("http://www.example.com")))
    }

    // MARK: - DAG-CBOR Canonical Encoding & Validation

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func dagCBORCanonicalKeyOrdering() throws {
        // Length-first, then bytewise lexicographical: "b" < "z" < "aa" < "ab" < "aaa"
        let dict: [String: Int] = ["aaa": 5, "ab": 4, "b": 1, "aa": 3, "z": 2]
        let encoded = try encodeDAG(dict)
        // Map(5) a5, "b":1 6162 01, "z":2 617a 02, "aa":3 626161 03, "ab":4 626162 04, "aaa":5 63616161 05
        #expect(toHex(encoded) == "a5616201617a0262616103626162046361616105")
        #expect(try NewCBORDecoder.validateDAGCBOR(encoded.span.bytes) == encoded.count)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func dagCBORMacroCanonicalFieldOrderAndRoundTrip() throws {
        // Properties declared as: longFieldName (13), z (1), aa (2), b (1), withDefault (11)
        // Canonical order: b (1), z (1), aa (2), withDefault (11), longFieldName (13)
        let record = CanonicalOrderRecord(
            longFieldName: "hello-cbor",
            z: -99,
            aa: true,
            b: [0xCA, 0xFE, 0xBA, 0xBE],
            withDefault: 77
        )
        let encoded = try encodeDAG(record)
        let primitive = try decodeDAG(CBORPrimitive.self, encoded)
        guard case .map(let pairs) = primitive else {
            Issue.record("Expected CBOR map")
            return
        }
        let wireKeys = pairs.map { pair -> String in
            guard case .textString(let s) = pair.key else { return "" }
            return s
        }
        #expect(wireKeys == ["b", "z", "aa", "withDefault", "longFieldName"])

        let decoded = try decodeDAG(CanonicalOrderRecord.self, encoded)
        #expect(decoded == record)

        // Default value omitted on wire (canonical 4-key map)
        let minimalWire = try encodeDAG(CBORPrimitive.map([
            (.textString("b"), .byteString([1, 2])),
            (.textString("z"), .unsigned(7)),
            (.textString("aa"), .bool(false)),
            (.textString("longFieldName"), .textString("x")),
        ]))
        let defaulted = try decodeDAG(CanonicalOrderRecord.self, minimalWire)
        #expect(defaulted == CanonicalOrderRecord(longFieldName: "x", z: 7, aa: false, b: [1, 2], withDefault: 42))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func dagCBORNegativeVectors() throws {
        // 1. Indefinite lengths & break byte rejected
        let indefiniteCases = [
            "5f4101ff", // indefinite bstr
            "7f6161ff", // indefinite tstr
            "9f01ff",   // indefinite array
            "bf616101ff", // indefinite map
            "ff",       // stray break
        ]
        for hexCase in indefiniteCases {
            let bytes = hexBytes(hexCase)
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, bytes) }
        }

        // 2. Non-minimal integer and length encodings rejected
        let nonMinimalCases = [
            "1817",     // 23 in 1-byte uint
            "1900ff",   // 255 in 2-byte uint
            "1a0000ffff",
            "1b00000000ffffffff",
            "3817",     // -24 encoded in 1-byte arg with 23
            "4800",     // invalid length vs non-minimal: 0x58 0x01 0xaa (len 1 in 1B form)
            "5801aa",   // bstr len 1 non-minimal
            "780161",   // tstr len 1 non-minimal
            "9800",     // array len 0 non-minimal
            "b800",     // map len 0 non-minimal
            "a178016101", // map key len 1 non-minimal
            "d81701",   // tag 23 in 1-byte form (also disallowed tag)
        ]
        for hexCase in nonMinimalCases {
            let bytes = hexBytes(hexCase)
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, bytes) }
        }

        // 3. Unsorted map keys & duplicate map keys rejected
        let unsortedByLen = hexBytes("a262616101616202") // {"aa":1, "b":2}
        let unsortedSameLen = hexBytes("a2616201616102") // {"b":1, "a":2}
        let duplicateKey = hexBytes("a2616101616102") // {"a":1, "a":2}
        let duplicateEmpty = hexBytes("a260016002") // {"":1, "":2}
        for badMap in [unsortedByLen, unsortedSameLen, duplicateKey, duplicateEmpty] {
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(badMap.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, badMap) }
        }
        // Also ensure macro-generated concrete struct decoder rejects unsorted/duplicate keys in DAG-CBOR!
        let unsortedForMacro = hexBytes("a4617a01616240626161f56d6c6f6e674669656c644e616d656178") // "z" before "b"
        #expect(throws: (any Error).self) { _ = try decodeDAG(CanonicalOrderRecord.self, unsortedForMacro) }

        // 4. Non-ASCII NFC vs NFD colliding keys rejected on encode & decode
        // "é" (C3 A9, len 2) < "e\u{0301}" (65 CC 81, len 3)
        let nfc = "é"
        let nfd = "e\u{0301}"
        #expect(nfc == nfd)
        let nfcBytes = Array(nfc.utf8) // [0xc3, 0xa9]
        let nfdBytes = Array(nfd.utf8) // [0x65, 0xcc, 0x81]
        var collidingMap: [UInt8] = [0xA2, 0x62]
        collidingMap.append(contentsOf: nfcBytes)
        collidingMap.append(0x01)
        collidingMap.append(0x63)
        collidingMap.append(contentsOf: nfdBytes)
        collidingMap.append(0x02)
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(collidingMap.span.bytes) }
        #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, collidingMap) }
        #expect(throws: (any Error).self) {
            _ = try encodeDAG(CBORPrimitive.map([
                (.textString(nfc), .unsigned(1)),
                (.textString(nfd), .unsigned(2)),
            ]))
        }

        // 5. Invalid UTF-8 in text strings (keys & values) rejected
        let invalidUTF8Cases = [
            hexBytes("6180"),         // lone continuation byte
            hexBytes("62c080"),       // overlong
            hexBytes("63eda080"),     // UTF-16 high surrogate
            hexBytes("64f4908080"),   // > U+10FFFF
            hexBytes("a1618001"),     // invalid UTF-8 in map key
        ]
        for badUTF8 in invalidUTF8Cases {
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(badUTF8.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, badUTF8) }
        }

        // 6. Floats & undefined disallowed in DAG-CBOR
        for floatBytes in [hexBytes("f93c00"), hexBytes("fa3f800000"), hexBytes("fb3ff0000000000000"), hexBytes("f7")] {
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(floatBytes.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, floatBytes) }
        }
        #expect(throws: (any Error).self) { _ = try encodeDAG(1.5) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func dagCBORMixedASCIIAndKelvinSignKeys() throws {
        let kelvin = "\u{212A}"
        for asciiKeys in [["K"], (65...81).map { String(UnicodeScalar($0)!) }] {
            let keys = asciiKeys + [kelvin]
            var bytes = [UInt8(0xa0 + keys.count)]
            for key in keys {
                bytes.append(UInt8(0x60 + key.utf8.count))
                bytes.append(contentsOf: key.utf8)
                bytes.append(0x01)
            }
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, bytes) }
            #expect(throws: (any Error).self) {
                _ = try encodeDAG(CBORPrimitive.map(keys.map { (.textString($0), .unsigned(1)) }))
            }
        }
        let distinct = CBORPrimitive.map([(.textString("k"), .unsigned(1)), (.textString(kelvin), .unsigned(2))])
        let bytes = try encodeDAG(distinct)
        #expect(try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) == bytes.count)
        #expect(try decodeDAG(CBORPrimitive.self, bytes) == distinct)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func dagCBORTag42AndTagPolicies() throws {
        // Valid Tag 42 CID (0x00 + 36-byte CIDv1 payload)
        let cidPayload = [UInt8](repeating: 0xAB, count: 36)
        let encodedCIDBytes = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
            try enc.encodeTaggedBytes(tag: 42, prefixByte: 0x00, cidPayload.span.bytes)
        }
        let encodedCID = encodedCIDBytes.span.withUnsafeBufferPointer { Array($0) }
        let expectedTag42Len = 2 + 2 + 1 + 36
        #expect(encodedCID.count == expectedTag42Len) // d8 2a + 58 25 + 00 + 36 bytes
        #expect(encodedCID[0] == 0xD8)
        #expect(encodedCID[1] == 0x2A)
        #expect(encodedCID[2] == 0x58)
        #expect(encodedCID[3] == 0x25)
        #expect(encodedCID[4] == 0x00)
        #expect(try NewCBORDecoder.validateDAGCBOR(encodedCID.span.bytes) == encodedCID.count)

        let decodedCID: [UInt8] = try NewCBORDecoder(options: .dagCBOR).withDecoder(from: encodedCID.span.bytes) { dec throws(CodingError.Decoding) in
            try dec.decodeTaggedBytes(expectedTag: 42, prefixByte: 0x00) { span in
                span.withUnsafeBytes { Array($0) }
            }
        }
        #expect(decodedCID == cidPayload)

        // Invalid Tag 42 cases
        let badTagCases = [
            "c001",         // Tag 0 disallowed
            "d82a01",       // Tag 42 wrapping int (not bstr)
            "d82a40",       // Tag 42 empty bstr
            "d82a4100",     // Tag 42 length 1 bstr (must be > 1)
            "d82a4301abcd", // Tag 42 bstr not starting with 0x00
        ]
        for hexCase in badTagCases {
            let bytes = hexBytes(hexCase)
            #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(bytes.span.bytes) }
            #expect(throws: (any Error).self) { _ = try decodeDAG(CBORPrimitive.self, bytes) }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func integerBoundsAndLimitsAndStreamFrames() throws {
        // 1. requireSigned64BitIntegers rejects UInt64 > Int64.max and Int128 < Int64.min
        let u64OverInt64Max = hexBytes("1b8000000000000000")
        let repoOpts = NewCBORDecoder.Options.dagCBORRepositoryBlock
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(u64OverInt64Max.span.bytes, options: repoOpts) }
        #expect(throws: (any Error).self) { _ = try decodeDAG(UInt64.self, u64OverInt64Max, options: repoOpts) }

        // 2. safe53BitIntegersOnly enforces +/- (2^53 - 1)
        let jsSafeMax: Int64 = 9_007_199_254_740_991
        let jsUnsafe: Int64 = 9_007_199_254_740_992
        var safeOpts = NewCBORDecoder.Options.dagCBOR
        safeOpts.safe53BitIntegersOnly = true
        let maxBytes = try encodeDAG(jsSafeMax)
        let overBytes = try encodeDAG(jsUnsafe)
        #expect(try decodeDAG(Int64.self, maxBytes, options: safeOpts) == jsSafeMax)
        #expect(throws: (any Error).self) { _ = try decodeDAG(Int64.self, overBytes, options: safeOpts) }

        // 3. allowFiniteFloat64InSkippedFields in DRISL skipped fields
        // Map: {"a": 1, "skip": 3.5 (0xfb)} -> "a" (1B) < "skip" (4B)
        var drislWithFloat = hexBytes("a261610164736b6970fb400c000000000000")
        var skipFloatOpts = NewCBORDecoder.Options.dagCBOR
        skipFloatOpts.allowFiniteFloat64InSkippedFields = true
        // Wait: "skip" is skipped in a minimal struct reading only "a":
        #expect(try NewCBORDecoder.validateDAGCBOR(drislWithFloat.span.bytes, options: skipFloatOpts) == drislWithFloat.count)
        // Non-finite float64 (Inf) still rejected even when allowFiniteFloat64InSkippedFields == true
        drislWithFloat[drislWithFloat.count - 8] = 0x7F
        drislWithFloat[drislWithFloat.count - 7] = 0xF0
        #expect(throws: (any Error).self) {
            _ = try NewCBORDecoder.validateDAGCBOR(drislWithFloat.span.bytes, options: skipFloatOpts)
        }

        // 4. Depth limit (> 64 rejected, == 64 accepted)
        let depth64 = [UInt8](repeating: 0x81, count: 64) + [0x01]
        let depth65 = [UInt8](repeating: 0x81, count: 65) + [0x01]
        #expect(try NewCBORDecoder.validateDAGCBOR(depth64.span.bytes) == depth64.count)
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(depth65.span.bytes) }

        // 5. Node limit & trailing bytes
        var tinyNodeOpts = NewCBORDecoder.Options.dagCBOR
        tinyNodeOpts.maximumNodeCount = 3
        let fourNodes = try encodeDAG([1, 2, 3]) // array + 3 ints = 4 nodes
        #expect(throws: (any Error).self) { _ = try NewCBORDecoder.validateDAGCBOR(fourNodes.span.bytes, options: tinyNodeOpts) }
        #expect(throws: (any Error).self) { _ = try decodeDAG([Int].self, fourNodes, options: tinyNodeOpts) }

        let withTrailing = try encodeDAG(7) + [0x00]
        #expect(throws: (any Error).self) { _ = try decodeDAG(Int.self, withTrailing) }

        // 6. Concatenated 2-object stream frame (.dagCBORStreamFrame)
        let header = StreamHeader(op: 1, t: "#commit")
        let body = StreamBody(seq: 123456, blocks: [0x01, 0x02, 0x03])
        let frame = try encodeDAG(header) + encodeDAG(body)
        try NewCBORDecoder(options: .dagCBORStreamFrame).withDecoder(from: frame.span.bytes) { dec throws(CodingError.Decoding) in
            let decodedHeader = try dec.decode(StreamHeader.self)
            let headerConsumed = dec.bytesConsumed
            let decodedBody = try dec.decode(StreamBody.self)
            let totalConsumed = dec.bytesConsumed
            #expect(decodedHeader == header)
            #expect(decodedBody == body)
            #expect(headerConsumed > 0 && headerConsumed < frame.count)
            #expect(totalConsumed == frame.count)
        }
    }

    // MARK: - Zero-Copy, PeekField, MultiFormat & Enum Macros

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func peekFieldSkippingAndRawBytesAndMultiFormatMacros() throws {
        // Construct CBOR map with "$type" in middle (non-leading) AND check peekField + withWrappingDecoderSkippingPeekedField
        // Keys in canonical order: "z" (1) < "aa" (2) < "alt_flag" (8) ... let's test MultiFormatEnvelope:
        let inner = CanonicalOrderRecord(longFieldName: "multi", z: -5, aa: false, b: [9, 8, 7], withDefault: 12)
        let env = MultiFormatEnvelope(kind: "commit", seq: 999_999, payload: [0xDE, 0xAD, 0xBE, 0xEF], nested: inner)

        // JSON round-trip
        let jsonData = try NewJSONEncoder().encode(env)
        let jsonDecoded = try NewJSONDecoder().decode(MultiFormatEnvelope.self, from: jsonData)
        #expect(jsonDecoded == env)

        // DAG-CBOR round-trip
        let cborBytes = try encodeDAG(env)
        let cborDecoded = try decodeDAG(MultiFormatEnvelope.self, cborBytes)
        #expect(cborDecoded == env)

        // Long key > 23 bytes + alias + optional String/Bytes
        let optRec = OptionalAndLongKeyRecord(longKey: "val", optStr: nil, optBytes: [0x01, 0x02], flag: true)
        let optBytes = try encodeDAG(optRec)
        #expect(try decodeDAG(OptionalAndLongKeyRecord.self, optBytes) == optRec)

        // Alias lookup works in .rfc8949
        let aliasMap = try encodeDAG(CBORPrimitive.map([
            (.textString("optStr"), .textString("hi")),
            (.textString("alt_flag"), .bool(false)),
            (.textString("optBytes"), .null),
            (.textString("veryLongCanonicalCBORKeyExceeding23Bytes"), .textString("ok")),
        ]))
        let aliasDecoded = try decodeRFC(OptionalAndLongKeyRecord.self, aliasMap)
        #expect(aliasDecoded == OptionalAndLongKeyRecord(longKey: "ok", optStr: "hi", optBytes: nil, flag: false))

        // Enum with associated values
        let enumCases: [CBORActionEnum] = [.ping, .post(text: "hello", likes: 12)]
        for item in enumCases {
            let enc = try encodeDAG(item)
            let dec = try decodeDAG(CBORActionEnum.self, enc)
            #expect(dec == item)
        }

        // Non-ASCII canonical map
        let nonASCII = NonCanonicalKeyStruct(café: "espresso", ascii: 3)
        let nonASCIIBytes = try encodeDAG(nonASCII)
        #expect(try decodeDAG(NonCanonicalKeyStruct.self, nonASCIIBytes) == nonASCII)

        // peekField + withWrappingDecoderSkippingPeekedField + withRawCBORBytes + tryDecode
        // Wire map: {"b": [1], "z": 2, "$type": "test.type", "aa": true, "withDefault": 3, "longFieldName": "ok"}
        // Canonical len order: "b"(1), "z"(1), "aa"(2), "$type"(5), "withDefault"(11), "longFieldName"(13)
        let unionWire = try encodeDAG(CBORPrimitive.map([
            (.textString("b"), .byteString([1])),
            (.textString("z"), .unsigned(2)),
            (.textString("aa"), .bool(true)),
            (.textString("$type"), .textString("test.type")),
            (.textString("withDefault"), .unsigned(3)),
            (.textString("longFieldName"), .textString("ok")),
        ]))
        try NewCBORDecoder(options: .dagCBOR).withDecoder(from: unionWire.span.bytes) { dec throws(CodingError.Decoding) in
            let parsed = try dec.decodeStruct { dict throws(CodingError.Decoding) -> (String?, CanonicalOrderRecord, Int) in
                let tag = try dict.peekField(key: "$type") { d throws(CodingError.Decoding) in
                    try d.decode(String.self)
                }
                let rec = try dict.withWrappingDecoderSkippingPeekedField { innerDec throws(CodingError.Decoding) in
                    // Also check tryDecode rollback on wrong type
                    let failed = innerDec.tryDecode { probe throws(CodingError.Decoding) in
                        try probe.decode(Int.self)
                    }
                    #expect((try? failed.get()) == nil)
                    return try CanonicalOrderRecord.decode(from: &innerDec)
                }
                return (tag, rec, 1)
            }
            #expect(parsed.0 == "test.type")
            #expect(parsed.1 == CanonicalOrderRecord(longFieldName: "ok", z: 2, aa: true, b: [1], withDefault: 3))
        }

        // Raw CBOR bytes extraction & differential parity with CBORPrimitiveDecoder
        let extractedRaw = try NewCBORDecoder(options: .dagCBOR).withDecoder(from: cborBytes.span.bytes) { dec throws(CodingError.Decoding) in
            try dec.decodeRawCBORBytes()
        }
        #expect(extractedRaw == cborBytes)
        let reappended = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
            try enc._appendUncheckedRawCBOR(extractedRaw.span.bytes)
        }
        #expect(reappended.span.withUnsafeBufferPointer { Array($0) } == cborBytes)
        #expect(throws: CodingError.Encoding.self) {
            _ = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
                try enc._appendUncheckedRawCBOR(RawSpan())
            }
        }
        let tree = try decodeDAG(CBORPrimitive.self, cborBytes)
        var treeDec = CBORPrimitiveDecoder(value: tree, options: .dagCBOR)
        #expect(try MultiFormatEnvelope.decode(from: &treeDec) == env)

        // InlineArray<4, UInt8> encodes as major-2 bstr (0x44 + 4 bytes)
        let inlineBytes: InlineArray<4, UInt8> = [0x10, 0x20, 0x30, 0x40]
        let encInline = try encodeDAG(inlineBytes)
        #expect(toHex(encInline) == "4410203040")
        let decInline = try decodeDAG(InlineArray<4, UInt8>.self, encInline)
        #expect(decInline[0] == 0x10 && decInline[3] == 0x40)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func standardCodableBridgeRoundTrip() throws {
        struct StdPayload: Codable, Equatable {
            let title: String
            let counts: [Int]
            let flag: Bool
        }
        let sample = StdPayload(title: "bridge", counts: [1, -2, 300], flag: true)
        let encoded: [UInt8] = try NewCBOREncoder(options: .dagCBOR).encode(sample) { span in
            span.withUnsafeBytes { Array($0) }
        }
        let decoded = try NewCBORDecoder(options: .dagCBOR).decode(StdPayload.self, from: encoded.span.bytes)
        #expect(decoded == sample)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func verifierAuditRegressionTests() throws {
        // 1. midContainer NFC/NFD collision detection inside withWrappingDecoderSkippingPeekedField
        let nfcKey = "caf\u{00E9}"      // 5 UTF-8 bytes
        let nfdKey = "cafe\u{0301}"     // 6 UTF-8 bytes
        // Canonical order by len: "a"(1), "$type"(5, '$' < 'c'), "caf\u{e9}"(5), "cafe\u{301}"(6)
        let nfcWire = try encodeRFC(CBORPrimitive.map([
            (.textString("a"), .unsigned(10)),
            (.textString("$type"), .textString("x")),
            (.textString(nfcKey), .unsigned(1)),
            (.textString(nfdKey), .unsigned(2)),
        ]))
        #expect(throws: (any Error).self) {
            try NewCBORDecoder(options: .dagCBOR).withDecoder(from: nfcWire.span.bytes) { dec throws(CodingError.Decoding) in
                _ = try dec.decodeStruct { dict throws(CodingError.Decoding) -> VerifierAuditMidSmall in
                    _ = try dict.peekField(key: "$type") { d throws(CodingError.Decoding) in
                        try d.decode(String.self)
                    }
                    return try dict.withWrappingDecoderSkippingPeekedField { inner throws(CodingError.Decoding) in
                        try VerifierAuditMidSmall.decode(from: &inner)
                    }
                }
            }
        }

        // Also test midContainer with unconsumed invalid trailing value inside definite map
        let badMidWire = try encodeRFC(CBORPrimitive.map([
            (.textString("a"), .unsigned(10)),
            (.textString("$type"), .textString("x")),
            (.textString("extra"), .float(1.5)),
        ]))
        #expect(throws: (any Error).self) {
            try NewCBORDecoder(options: .dagCBOR).withDecoder(from: badMidWire.span.bytes) { dec throws(CodingError.Decoding) in
                _ = try dec.decodeStruct { dict throws(CodingError.Decoding) -> VerifierAuditMidSmall in
                    _ = try dict.peekField(key: "$type") { d throws(CodingError.Decoding) in
                        try d.decode(String.self)
                    }
                    return try dict.withWrappingDecoderSkippingPeekedField { inner throws(CodingError.Decoding) in
                        try VerifierAuditMidSmall.decode(from: &inner)
                    }
                }
            }
        }

        // 2. Empty string @CodingKey("") single-scalar StaticString key matching
        let emptyRec = VerifierAuditEmptyKeyRecord(empty: 42, z: "tail")
        let emptyBytes = try encodeDAG(emptyRec)
        // Canonical order: "" (len 0 -> 0x60) comes before "z" (len 1 -> 0x61 0x7a)
        #expect(emptyBytes.prefix(2) == [0xA2, 0x60])
        #expect(try decodeDAG(VerifierAuditEmptyKeyRecord.self, emptyBytes) == emptyRec)
        let rfcEmptyRec = try NewCBORDecoder(options: .rfc8949).decode(VerifierAuditEmptyKeyRecord.self, from: emptyBytes.span.bytes)
        #expect(rfcEmptyRec == emptyRec)

        // 3a. withRawCBORBytes inside withWrappingDecoderSkippingPeekedField with LEADING peeked key
        let leadingPeekWire = try encodeDAG(CBORPrimitive.map([
            (.textString("$type"), .textString("t")),
            (.textString("z"), .unsigned(2)),
            (.textString("a"), .unsigned(1)),
        ]))
        // Canonical order: "a"(1), "z"(1), "$type"(5) -> "$type" is last here; test actual leading "$type" with longer keys!
        _ = leadingPeekWire
        let realLeadingWire = try encodeDAG(CBORPrimitive.map([
            (.textString("$type"), .textString("t")),
            (.textString("aaaaaa"), .unsigned(1)),
            (.textString("bbbbbb"), .unsigned(2)),
        ]))
        let expectedLeadingStripped = try encodeDAG(CBORPrimitive.map([
            (.textString("aaaaaa"), .unsigned(1)),
            (.textString("bbbbbb"), .unsigned(2)),
        ]))
        try NewCBORDecoder(options: .dagCBOR).withDecoder(from: realLeadingWire.span.bytes) { dec throws(CodingError.Decoding) in
            let stripped: [UInt8] = try dec.decodeStruct { dict throws(CodingError.Decoding) in
                let tag = try dict.peekField(key: "$type") { d throws(CodingError.Decoding) in try d.decode(String.self) }
                #expect(tag == "t")
                return try dict.withWrappingDecoderSkippingPeekedField { inner throws(CodingError.Decoding) in
                    try inner.decodeRawCBORBytes()
                }
            }
            #expect(stripped == expectedLeadingStripped)
        }

        // 3b. withRawCBORBytes inside withWrappingDecoderSkippingPeekedField with MIDDLE peeked key
        let middleWire = try encodeDAG(CBORPrimitive.map([
            (.textString("a"), .unsigned(1)),
            (.textString("$type"), .textString("t")),
            (.textString("longKey"), .unsigned(2)),
        ]))
        let expectedMiddleStripped = try encodeDAG(CBORPrimitive.map([
            (.textString("a"), .unsigned(1)),
            (.textString("longKey"), .unsigned(2)),
        ]))
        try NewCBORDecoder(options: .dagCBOR).withDecoder(from: middleWire.span.bytes) { dec throws(CodingError.Decoding) in
            let stripped: [UInt8] = try dec.decodeStruct { dict throws(CodingError.Decoding) in
                let tag = try dict.peekField(key: "$type") { d throws(CodingError.Decoding) in try d.decode(String.self) }
                #expect(tag == "t")
                return try dict.withWrappingDecoderSkippingPeekedField { inner throws(CodingError.Decoding) in
                    try inner.decodeRawCBORBytes()
                }
            }
            #expect(stripped == expectedMiddleStripped)
        }

        // 3c. withRawCBORBytes inside withWrappingDecoderSkippingPeekedField on RFC 8949 indefinite-length map
        // BF 61 61 01 65 24 74 79 70 65 61 74 61 62 02 FF => {"a": 1, "$type": "t", "b": 2}
        let indefWire = hexBytes("bf6161016524747970656174616202ff")
        let expectedIndefStripped = try encodeDAG(CBORPrimitive.map([
            (.textString("a"), .unsigned(1)),
            (.textString("b"), .unsigned(2)),
        ]))
        try NewCBORDecoder(options: .rfc8949).withDecoder(from: indefWire.span.bytes) { dec throws(CodingError.Decoding) in
            let stripped: [UInt8] = try dec.decodeStruct { dict throws(CodingError.Decoding) in
                let tag = try dict.peekField(key: "$type") { d throws(CodingError.Decoding) in try d.decode(String.self) }
                #expect(tag == "t")
                return try dict.withWrappingDecoderSkippingPeekedField { inner throws(CodingError.Decoding) in
                    try inner.decodeRawCBORBytes()
                }
            }
            #expect(stripped == expectedIndefStripped)
            #expect(dec.bytesConsumed == indefWire.count)
        }

        // 4. Duplicate keys in RFC 8949 follow first-wins parity across fast struct, generic CBORDecoderProtocol, and CBORPrimitiveDecoder
        // Raw map (count 6): {"b": h'01', "z": 7, "aa": true, "z": "wrong-type-ignored", "withDefault": 9, "longFieldName": "ok"}
        let dupRFCWire = hexBytes(
            "a6" +
            "61624101" +                         // "b": h'01'
            "617a07" +                           // "z": 7 (first)
            "626161f5" +                         // "aa": true
            "617a7277726f6e672d747970652d69676e6f726564" + // "z": "wrong-type-ignored" (duplicate)
            "6b7769746844656661756c7409" +       // "withDefault": 9
            "6d6c6f6e674669656c644e616d65626f6b" // "longFieldName": "ok"
        )
        let expectedDup = CanonicalOrderRecord(longFieldName: "ok", z: 7, aa: true, b: [1], withDefault: 9)
        let fastDup = try NewCBORDecoder(options: .rfc8949).decode(CanonicalOrderRecord.self, from: dupRFCWire.span.bytes)
        #expect(fastDup == expectedDup)

        func decodeGeneric<T: CBORDecodable, D: CBORDecoderProtocol & ~Escapable>(_ type: T.Type, from d: inout D) throws(CodingError.Decoding) -> T {
            try T.decode(from: &d)
        }
        try NewCBORDecoder(options: .rfc8949).withDecoder(from: dupRFCWire.span.bytes) { dec throws(CodingError.Decoding) in
            #expect(try decodeGeneric(CanonicalOrderRecord.self, from: &dec) == expectedDup)
        }
        let dupTree = try NewCBORDecoder(options: .rfc8949).decode(CBORPrimitive.self, from: dupRFCWire.span.bytes)
        var dupTreeDec = CBORPrimitiveDecoder(value: dupTree, options: .rfc8949)
        #expect(try CanonicalOrderRecord.decode(from: &dupTreeDec) == expectedDup)
        // Strict DAG-CBOR still rejects duplicate keys
        #expect(throws: (any Error).self) {
            _ = try decodeDAG(CanonicalOrderRecord.self, dupRFCWire)
        }
    }

    #if canImport(Darwin) || canImport(Glibc)
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test func guardPageTruncatedCBORInputs() throws {
        // Test every truncated prefix 0..<count flush against a PROT_NONE guard page.
        let inner = CanonicalOrderRecord(
            longFieldName: "café-long-utf8-payload-exceeding-16-bytes-for-simd16",
            z: Int.min,
            aa: true,
            b: [0x00, 0x01, 0x02, 0xFF],
            withDefault: 77
        )
        let env = MultiFormatEnvelope(
            kind: "app.bsky.feed.post",
            seq: Int64.max,
            payload: [UInt8](repeating: 0xAB, count: 40),
            nested: inner
        )
        let fullEnv = try encodeDAG(env)
        for prefixLen in 0..<fullEnv.count {
            let prefix = Array(fullEnv.prefix(prefixLen))
            let allFailed = withCBORGuardPage(prefix) { span -> Bool in
                let a = (try? NewCBORDecoder.validateDAGCBOR(span)) == nil
                let b = (try? NewCBORDecoder(options: .dagCBOR).decode(MultiFormatEnvelope.self, from: span)) == nil
                let c = (try? NewCBORDecoder(options: .dagCBOR).decode(CBORPrimitive.self, from: span)) == nil
                return a && b && c
            }
            #expect(allFailed)
        }
        let fullOk = withCBORGuardPage(fullEnv) { span -> Bool in
            let validated = try? NewCBORDecoder.validateDAGCBOR(span)
            let decoded = try? NewCBORDecoder(options: .dagCBOR).decode(MultiFormatEnvelope.self, from: span)
            return validated == fullEnv.count && decoded == env
        }
        #expect(fullOk)

        // Also guard-page test Tag 42 CID, >23-byte keys, and RFC 8949 indefinite-length / float payloads.
        let cidPayload = [UInt8](repeating: 0x55, count: 36)
        let tag42Owned = try NewCBOREncoder(options: .dagCBOR).withEncoder { enc throws(CodingError.Encoding) in
            try enc.encodeTaggedBytes(tag: 42, prefixByte: 0x00, cidPayload.span.bytes)
        }
        let tag42Bytes = tag42Owned.span.withUnsafeBufferPointer { Array($0) }
        for prefixLen in 0..<tag42Bytes.count {
            let prefix = Array(tag42Bytes.prefix(prefixLen))
            let allFailed = withCBORGuardPage(prefix) { span -> Bool in
                let a = (try? NewCBORDecoder.validateDAGCBOR(span)) == nil
                let b = (try? NewCBORDecoder(options: .dagCBOR).withDecoder(from: span) { dec throws(CodingError.Decoding) in
                    try dec.decodeTaggedBytes(expectedTag: 42, prefixByte: 0x00) { _ in () }
                }) == nil
                return a && b
            }
            #expect(allFailed)
        }

        let indefAndFloat = hexBytes("bf6161fb400c00000000000061627f63666f6f63626172ffff")
        for prefixLen in 0..<indefAndFloat.count {
            let prefix = Array(indefAndFloat.prefix(prefixLen))
            let failed = withCBORGuardPage(prefix) { span -> Bool in
                (try? NewCBORDecoder(options: .rfc8949).decode(CBORPrimitive.self, from: span)) == nil
            }
            #expect(failed)
        }
        let indefOk = withCBORGuardPage(indefAndFloat) { span -> Bool in
            guard let prim = try? NewCBORDecoder(options: .rfc8949).decode(CBORPrimitive.self, from: span),
                  case .map(let pairs) = prim else {
                return false
            }
            return pairs.count == 2
        }
        #expect(indefOk)
    }
    #endif
}
