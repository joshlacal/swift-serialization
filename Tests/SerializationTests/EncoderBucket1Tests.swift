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
// Full Foundation where it exists: Thread and DispatchSemaphore are not in FoundationEssentials,
// which is the module the other test files import on Linux.
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
@testable import SIMDSerialization

// MARK: - Helpers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeOwnedBytes<T: JSONEncodable>(
    _ value: T,
    encoder: NewJSONEncoder
) throws(CodingError.Encoding) -> GrowableEncodingBytes {
    try encoder.encode(value)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeJSONString<T: JSONEncodable>(
    _ value: T,
    options: NewJSONEncoder.Options = .init()
) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in
        raw.withUnsafeBytes { Array($0) }
    }
    return String(decoding: bytes, as: UTF8.self)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EmptyEmitter: JSONEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        // Intentionally writes zero bytes to test empty output + initialCapacity cleanup.
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawSpanBytesBox: JSONEncodable {
    let bytes: [UInt8]
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeBytes(bytes.span.bytes)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SequenceBytesBox: JSONEncodable {
    let bytes: [UInt8]
    let passCount: Bool
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        // AnySequence does not expose contiguous storage, exercising the sequence fallback path.
        let seq = AnySequence(bytes)
        try encoder.encodeBytes(seq, count: passCount ? bytes.count : nil)
    }
}

private final class Bucket1StackBox<T>: @unchecked Sendable {
    var value: T?
}

private func runWithLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = Bucket1StackBox<T>()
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
private struct NestedBytesAtDepth: JSONEncodable {
    let depth: Int
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        if depth == 0 {
            let sample: [UInt8] = [1, 2]
            try encoder.encodeBytes(sample.span.bytes)
        } else {
            try encoder.encodeArray { arr throws(CodingError.Encoding) in
                try arr.encode(NestedBytesAtDepth(depth: depth - 1))
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ValidatedRawAtKey: JSONEncodable {
    let key: String
    let raw: [UInt8]
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { d throws(CodingError.Encoding) in
            try d.encode(key: key) { v throws(CodingError.Encoding) in
                try v.encodeValidatedRawJSON(raw.span)
            }
        }
    }
}

private func singleScalarStaticString<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T {
    "é"
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SingleScalarOptimizedField: JSONOptimizedEncodingField {
    var staticString: StaticString { singleScalarStaticString(StaticString.self) }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct AllPrimitiveFieldsStruct: JSONEncodable {
    enum Field: Int, JSONOptimizedEncodingField {
        case s, emptyS, escS, utf8S, bTrue, bFalse
        case i, i8, i16, i32, i64, i128
        case u, u8, u16, u32, u64, u128
        case optSSome, optSNone, optBSome, optBNone
        case optISome, optINone, optI32Some, optI32None
        case optI64Some, optI64None, optU32Some, optU32None
        case optU64Some, optU64None

        @_transparent var staticString: StaticString {
            switch self {
            case .s: "s"
            case .emptyS: "emptyS"
            case .escS: "escS"
            case .utf8S: "utf8S"
            case .bTrue: "bTrue"
            case .bFalse: "bFalse"
            case .i: "i"
            case .i8: "i8"
            case .i16: "i16"
            case .i32: "i32"
            case .i64: "i64"
            case .i128: "i128"
            case .u: "u"
            case .u8: "u8"
            case .u16: "u16"
            case .u32: "u32"
            case .u64: "u64"
            case .u128: "u128"
            case .optSSome: "optSSome"
            case .optSNone: "optSNone"
            case .optBSome: "optBSome"
            case .optBNone: "optBNone"
            case .optISome: "optISome"
            case .optINone: "optINone"
            case .optI32Some: "optI32Some"
            case .optI32None: "optI32None"
            case .optI64Some: "optI64Some"
            case .optI64None: "optI64None"
            case .optU32Some: "optU32Some"
            case .optU32None: "optU32None"
            case .optU64Some: "optU64Some"
            case .optU64None: "optU64None"
            }
        }
    }

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { d throws(CodingError.Encoding) in
            try d.encode(field: Field.s, value: "hello/world")
            try d.encode(field: Field.emptyS, value: "")
            try d.encode(field: Field.escS, value: "line1\n\"quoted\"\\end")
            try d.encode(field: Field.utf8S, value: "café 🚀 日本語")
            try d.encode(field: Field.bTrue, value: true)
            try d.encode(field: Field.bFalse, value: false)
            try d.encode(field: Field.i, value: -42 as Int)
            try d.encode(field: Field.i8, value: Int8.min)
            try d.encode(field: Field.i16, value: Int16.min)
            try d.encode(field: Field.i32, value: Int32.min)
            try d.encode(field: Field.i64, value: Int64.min)
            try d.encode(field: Field.i128, value: Int128.min)
            try d.encode(field: Field.u, value: 99 as UInt)
            try d.encode(field: Field.u8, value: UInt8.max)
            try d.encode(field: Field.u16, value: UInt16.max)
            try d.encode(field: Field.u32, value: UInt32.max)
            try d.encode(field: Field.u64, value: UInt64.max)
            try d.encode(field: Field.u128, value: UInt128.max)
            let someS: String? = "opt"
            let noneS: String? = nil
            let someB: Bool? = true
            let noneB: Bool? = nil
            let someI: Int? = 7
            let noneI: Int? = nil
            let someI32: Int32? = -1000
            let noneI32: Int32? = nil
            let someI64: Int64? = Int64.max
            let noneI64: Int64? = nil
            let someU32: UInt32? = 12345
            let noneU32: UInt32? = nil
            let someU64: UInt64? = UInt64.max
            let noneU64: UInt64? = nil
            try d.encode(field: Field.optSSome, value: someS)
            try d.encode(field: Field.optSNone, value: noneS)
            try d.encode(field: Field.optBSome, value: someB)
            try d.encode(field: Field.optBNone, value: noneB)
            try d.encode(field: Field.optISome, value: someI)
            try d.encode(field: Field.optINone, value: noneI)
            try d.encode(field: Field.optI32Some, value: someI32)
            try d.encode(field: Field.optI32None, value: noneI32)
            try d.encode(field: Field.optI64Some, value: someI64)
            try d.encode(field: Field.optI64None, value: noneI64)
            try d.encode(field: Field.optU32Some, value: someU32)
            try d.encode(field: Field.optU32None, value: noneU32)
            try d.encode(field: Field.optU64Some, value: someU64)
            try d.encode(field: Field.optU64None, value: noneU64)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct MixedPrimitiveAndThrowingStruct: JSONEncodable {
    enum Field: Int, JSONOptimizedEncodingField {
        case first, count, flag, badFloat, after
        @_transparent var staticString: StaticString {
            switch self {
            case .first: "first"
            case .count: "count"
            case .flag: "flag"
            case .badFloat: "badFloat"
            case .after: "after"
            }
        }
    }

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { d throws(CodingError.Encoding) in
            try d.encode(field: Field.first, value: "ok")
            #expect(d.codingPath.components.isEmpty)
            try d.encode(field: Field.count, value: 42)
            #expect(d.codingPath.components.isEmpty)
            try d.encode(field: Field.flag, value: true)
            #expect(d.codingPath.components.isEmpty)
            try d.encode(field: Field.badFloat, value: Double.nan)
            try d.encode(field: Field.after, value: "unreachable")
        }
    }
}

// MARK: - Bucket 1 Encoder Test Suite

@Suite("Bucket 1 Encoder Optimizations (Items 10, 12, 13)")
struct EncoderBucket1Tests {

    // MARK: Item 10 — Integer Formatting

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 10: All signed & unsigned integer edge cases match String(value) and roundtrip")
    func integerFormattingEdgeCases() throws {
        let decoder = NewJSONDecoder()

        // Exhaustive small integers -256...256
        for v in -256...256 {
            let encoded = try encodeJSONString(v)
            #expect(encoded == String(v))
            #expect(try decoder.decode(Int.self, from: Data(encoded.utf8).bytes) == v)
        }

        // Exact power-of-10 boundaries for Int64 / UInt64
        var int64Cases: [Int64] = [
            0, 1, 9, 10, 11, 99, 100, 101, 999, 1000, 1001, 9999, 10000, 10001,
            -1, -9, -10, -11, -99, -100, -101, -999, -1000, -9999, -10000,
            Int64.min, Int64.min + 1, Int64.max - 1, Int64.max,
        ]
        var p64: Int64 = 1
        for _ in 0..<18 {
            int64Cases.append(contentsOf: [p64 - 1, p64, p64 + 1, -(p64 - 1), -p64, -(p64 + 1)])
            p64 *= 10
        }
        for v in int64Cases {
            let encoded = try encodeJSONString(v)
            #expect(encoded == String(v), "Int64 mismatch for \(v): got \(encoded)")
            #expect(try decoder.decode(Int64.self, from: Data(encoded.utf8).bytes) == v)
        }

        var uint64Cases: [UInt64] = [
            0, 1, 9, 10, 99, 100, 999, 1000, 9999, 10000,
            UInt64(Int64.max), UInt64(Int64.max) + 1, UInt64.max - 1, UInt64.max,
        ]
        var up64: UInt64 = 1
        for _ in 0..<19 {
            if up64 > 0 { uint64Cases.append(up64 - 1) }
            uint64Cases.append(up64)
            uint64Cases.append(up64 + 1)
            up64 *= 10
        }
        uint64Cases.append(contentsOf: [up64 - 1, up64, up64 + 1]) // 10^19 boundary
        for v in uint64Cases {
            let encoded = try encodeJSONString(v)
            #expect(encoded == String(v), "UInt64 mismatch for \(v): got \(encoded)")
            #expect(try decoder.decode(UInt64.self, from: Data(encoded.utf8).bytes) == v)
        }

        // Narrow types min/max/0
        #expect(try encodeJSONString(Int8.min) == "-128")
        #expect(try encodeJSONString(Int8.max) == "127")
        #expect(try encodeJSONString(Int8(0)) == "0")
        #expect(try encodeJSONString(Int16.min) == "-32768")
        #expect(try encodeJSONString(Int16.max) == "32767")
        #expect(try encodeJSONString(Int32.min) == "-2147483648")
        #expect(try encodeJSONString(Int32.max) == "2147483647")
        #expect(try encodeJSONString(Int.min) == String(Int.min))
        #expect(try encodeJSONString(Int.max) == String(Int.max))
        #expect(try encodeJSONString(UInt8.min) == "0")
        #expect(try encodeJSONString(UInt8.max) == "255")
        #expect(try encodeJSONString(UInt16.max) == "65535")
        #expect(try encodeJSONString(UInt32.max) == "4294967295")
        #expect(try encodeJSONString(UInt.max) == String(UInt.max))

        // Exhaustive UInt8 (0...255)
        for b in UInt8.min...UInt8.max {
            #expect(try encodeJSONString(b) == String(b))
        }

        // 128-bit integer boundaries (including 10^19, UInt64.max, 10^38, Int128.min/max, UInt128.max)
        let ten19: UInt128 = 10_000_000_000_000_000_000
        let ten38: UInt128 = ten19 * ten19
        let uint128Cases: [UInt128] = [
            0, 1, 9, 10, 99, 100, 999, 1000, 9999, 10000,
            ten19 - 1, ten19, ten19 + 1,
            UInt128(UInt64.max) - 1, UInt128(UInt64.max), UInt128(UInt64.max) + 1,
            ten19 * 2, ten19 * UInt128(UInt64.max),
            ten38 - 1, ten38, ten38 + 1,
            ten38 * 3 + 42,
            UInt128.max - 1, UInt128.max,
        ]
        for v in uint128Cases {
            let encoded = try encodeJSONString(v)
            #expect(encoded == String(v), "UInt128 mismatch for \(v): got \(encoded)")
            #expect(try decoder.decode(UInt128.self, from: Data(encoded.utf8).bytes) == v)
        }

        let sTen19: Int128 = 10_000_000_000_000_000_000
        let int128Cases: [Int128] = [
            0, 1, -1, 9, -9, 10, -10, 99, -99, 100, -100, 9999, -9999, 10000, -10000,
            Int128(Int64.min), Int128(Int64.max), Int128(UInt64.max), -Int128(UInt64.max),
            sTen19 - 1, sTen19, sTen19 + 1, -(sTen19 - 1), -sTen19, -(sTen19 + 1),
            Int128.min, Int128.min + 1, Int128.max - 1, Int128.max,
        ]
        for v in int128Cases {
            let encoded = try encodeJSONString(v)
            #expect(encoded == String(v), "Int128 mismatch for \(v): got \(encoded)")
            #expect(try decoder.decode(Int128.self, from: Data(encoded.utf8).bytes) == v)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 10: encodeBytes pre-reservation, compact/pretty parity, sequence fallback, and depth guard")
    func encodeBytesComprehensive() throws {
        let allBytes = Array(UInt8.min...UInt8.max)
        let expectedAll = "[" + allBytes.map(String.init).joined(separator: ",") + "]"

        // Empty, single-byte boundaries, all 256 bytes, and large 4KB buffer
        #expect(try encodeJSONString(RawSpanBytesBox(bytes: [])) == "[]")
        for b: UInt8 in [0, 1, 9, 10, 99, 100, 199, 200, 255] {
            #expect(try encodeJSONString(RawSpanBytesBox(bytes: [b])) == "[\(b)]")
        }
        #expect(try encodeJSONString(RawSpanBytesBox(bytes: allBytes)) == expectedAll)

        let large = (0..<4096).map { UInt8(($0 * 73 + 19) & 0xFF) }
        let encodedLarge = try encodeJSONString(RawSpanBytesBox(bytes: large))
        let decodedLarge = try NewJSONDecoder().decode([UInt8].self, from: Data(encodedLarge.utf8).bytes)
        #expect(decodedLarge == large)

        // Pretty mode parity
        let prettySmall = try encodeJSONString(RawSpanBytesBox(bytes: [0, 42, 255]), options: .init(pretty: true))
        let prettyArray = try encodeJSONString([0 as UInt8, 42, 255], options: .init(pretty: true))
        #expect(prettySmall == prettyArray)

        // Sequence<UInt8> fallback (non-contiguous AnySequence with and without count)
        #expect(try encodeJSONString(SequenceBytesBox(bytes: allBytes, passCount: true)) == expectedAll)
        #expect(try encodeJSONString(SequenceBytesBox(bytes: allBytes, passCount: false)) == expectedAll)

        // Recursion depth limit: depth 511 outer arrays + 1 bytes array = 512 passes; 512 outer + 1 = 513 throws
        let ok512: Result<String, CodingError.Encoding> = runWithLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodeJSONString(NestedBytesAtDepth(depth: 511)))
            } catch {
                return .failure(error)
            }
        }
        switch ok512 {
        case .success(let str):
            #expect(str.hasPrefix(String(repeating: "[", count: 512)))
        case .failure(let err):
            Issue.record("Expected depth-512 encodeBytes to succeed, got \(err)")
        }

        let fail513: Result<String, CodingError.Encoding> = runWithLargeStack {
            do throws(CodingError.Encoding) {
                return .success(try encodeJSONString(NestedBytesAtDepth(depth: 512)))
            } catch {
                return .failure(error)
            }
        }
        if case .success = fail513 {
            Issue.record("Expected depth-513 encodeBytes to throw CodingError.Encoding")
        }
    }

    // MARK: Item 12 — GrowableEncodingBytes & Zero-Alloc encodeValidatedRawJSON

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 12: NewJSONEncoder.Options.initialCapacity and malloc/realloc/free lifecycle")
    func initialCapacityAndMallocLifecycle() throws {
        // Negative and zero initialCapacity do not trap
        let neg = try encodeJSONString([1, 2, 3], options: .init(initialCapacity: -128))
        #expect(neg == "[1,2,3]")

        // Pre-sized initialCapacity allocates at least requested capacity and transfers cleanly to Data(.free)
        let preEnc = NewJSONEncoder(options: .init(withoutEscapingSlashes: true, initialCapacity: 4096))
        let owned = try encodeOwnedBytes(["hello": 42], encoder: preEnc)
        #expect(owned.capacity >= 4096)
        let (storage, count) = owned.deconstruct()
        #expect(storage.baseAddress != nil)
        #expect(storage.count >= 4096)
        #expect(count == 12)
        let data = Data(bytesNoCopy: storage.baseAddress!, count: count, deallocator: .free)
        #expect(String(decoding: data, as: UTF8.self) == #"{"hello":42}"#)

        // Empty output with non-zero initialCapacity releases backing buffer cleanly (no leak under ASan)
        let emptyBytes = try encodeOwnedBytes(EmptyEmitter(), encoder: preEnc)
        #expect(emptyBytes.count == 0)
        let (emptyStorage, emptyCount) = emptyBytes.deconstruct()
        #expect(emptyStorage.baseAddress == nil)
        #expect(emptyCount == 0)

        // Multi-growth realloc path + shrink + copy + explicit GrowableEncodingBytes.deallocate
        var buf = GrowableEncodingBytes(capacity: 16)
        let payload = Array(repeating: UInt8(ascii: "x"), count: 10_000)
        buf.append(payload.span.bytes)
        #expect(buf.count == 10_000)
        #expect(buf.capacity >= 10_000)
        buf.reallocate(capacity: 10_000)
        #expect(buf.capacity == 10_000)
        let dup = buf.copy(capacity: 10_000)
        #expect(dup.count == 10_000)
        let (dupStorage, dupCount) = dup.deconstruct()
        #expect(dupCount == 10_000)
        if let ptr = dupStorage.baseAddress {
            #expect(ptr.load(as: UInt8.self) == UInt8(ascii: "x"))
            GrowableEncodingBytes.deallocate(ptr)
        }
        // `buf` itself is freed automatically by deinit without deconstruct.
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 12: Zero-alloc encodeValidatedRawJSON depth 512/513, UTF-8, trailing commas, and codingPath")
    func validatedRawJSONDepthAndCodingPath() throws {
        // Exact depth 512 passes, depth 513 throws with enclosing codingPath
        let depth512 = Array((String(repeating: "[", count: 512) + String(repeating: "]", count: 512)).utf8)
        let depth513 = Array((String(repeating: "[", count: 513) + String(repeating: "]", count: 513)).utf8)

        let ok = try encodeJSONString(ValidatedRawAtKey(key: "payload", raw: depth512))
        #expect(ok == #"{"payload":"# + String(decoding: depth512, as: UTF8.self) + "}")

        do {
            _ = try encodeJSONString(ValidatedRawAtKey(key: "payload", raw: depth513))
            Issue.record("Expected depth-513 raw JSON validation to throw")
        } catch {
            #expect(String(describing: error).contains("payload"))
        }

        // Valid multibyte UTF-8 + escapes + surrounding whitespace trimmed cleanly
        let utf8Raw = Array("  \t {\"text\":\"café 🚀 日本語 \\\"ok\\\" \\uD83D\\uDE80\",\"n\":-12.5e3}\r\n ".utf8)
        let encodedUTF8 = try encodeJSONString(ValidatedRawAtKey(key: "raw", raw: utf8Raw))
        #expect(encodedUTF8 == #"{"raw":{"text":"café 🚀 日本語 \"ok\" \uD83D\uDE80","n":-12.5e3}}"#)

        // Invalid cases (trailing commas, trailing tokens, bad UTF-8 inside/outside strings) all carry codingPath
        let badInputs: [[UInt8]] = [
            Array(#"{"a":1,}"#.utf8),
            Array("[1,]".utf8),
            Array("{} trailing".utf8),
            [0x34, 0x32, 0x20, 0xFF], // "42 \xFF"
            [0x22, 0xC2, 0x22],       // truncated 2-byte UTF-8 inside string
            [0x22, 0xED, 0xA0, 0x80, 0x22], // UTF-8 encoded surrogate
            Array(#""\uD800""#.utf8), // lone high surrogate escape
            Array(#""\uDC00""#.utf8), // lone low surrogate escape
        ]
        for bad in badInputs {
            do {
                _ = try encodeJSONString(ValidatedRawAtKey(key: "badField", raw: bad))
                Issue.record("Expected encodeValidatedRawJSON to reject input: \(bad)")
            } catch {
                #expect(String(describing: error).contains("badField"))
            }
        }
    }

    // MARK: Item 13 — Direct Primitive Struct Field Overloads

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 13: All primitive & optional field overloads roundtrip in compact and pretty modes")
    func primitiveStructFieldsRoundtrip() throws {
        let decoder = NewJSONDecoder()
        for pretty in [false, true] {
            for noSlash in [false, true] {
                let opts = NewJSONEncoder.Options(withoutEscapingSlashes: noSlash, pretty: pretty)
                let json = try encodeJSONString(AllPrimitiveFieldsStruct(), options: opts)
                let decoded = try decoder.decode(JSONPrimitive.self, from: Data(json.utf8).bytes)
                guard case .dictionary(let pairs) = decoded else {
                    Issue.record("Expected dictionary, got \(decoded)")
                    return
                }
                let map = Dictionary(uniqueKeysWithValues: pairs.map { ($0.key, $0.value) })
                #expect(map["s"] == .string("hello/world"))
                #expect(map["emptyS"] == .string(""))
                #expect(map["escS"] == .string("line1\n\"quoted\"\\end"))
                #expect(map["utf8S"] == .string("café 🚀 日本語"))
                #expect(map["bTrue"] == .bool(true))
                #expect(map["bFalse"] == .bool(false))
                #expect(map["i"] == .number(.init(extendedPrecisionRepresentation: "-42")))
                #expect(map["i8"] == .number(.init(extendedPrecisionRepresentation: "-128")))
                #expect(map["i64"] == .number(.init(extendedPrecisionRepresentation: String(Int64.min))))
                #expect(map["i128"] == .number(.init(extendedPrecisionRepresentation: String(Int128.min))))
                #expect(map["u64"] == .number(.init(extendedPrecisionRepresentation: String(UInt64.max))))
                #expect(map["u128"] == .number(.init(extendedPrecisionRepresentation: String(UInt128.max))))
                #expect(map["optSSome"] == .string("opt"))
                #expect(map["optSNone"] == .null)
                #expect(map["optBSome"] == .bool(true))
                #expect(map["optBNone"] == .null)
                #expect(map["optISome"] == .number(.init(extendedPrecisionRepresentation: "7")))
                #expect(map["optINone"] == .null)
                #expect(map["optI32Some"] == .number(.init(extendedPrecisionRepresentation: "-1000")))
                #expect(map["optI32None"] == .null)
                #expect(map["optI64Some"] == .number(.init(extendedPrecisionRepresentation: String(Int64.max))))
                #expect(map["optI64None"] == .null)
                #expect(map["optU32Some"] == .number(.init(extendedPrecisionRepresentation: "12345")))
                #expect(map["optU32None"] == .null)
                #expect(map["optU64Some"] == .number(.init(extendedPrecisionRepresentation: String(UInt64.max))))
                #expect(map["optU64None"] == .null)

                if noSlash {
                    #expect(json.contains(#""hello/world""#))
                } else {
                    #expect(json.contains(#""hello\/world""#))
                }
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 13: Single-scalar StaticString field, explicit StaticString checkForEscapes, and String/UTF8Span keys")
    func staticStringAndDynamicKeyPrimitiveOverloads() throws {
        struct VariousKeys: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeDictionary { d throws(CodingError.Encoding) in
                    // Single-scalar non-pointer StaticString JSONOptimizedEncodingField
                    try d.encode(field: SingleScalarOptimizedField(), value: "scalarVal")
                    // Explicit StaticString key with checkForEscapes: false and true
                    let plainKey: StaticString = "plain"
                    let escKey: StaticString = "need\"esc"
                    try d.encode(key: plainKey, checkForEscapes: false, value: 123)
                    try d.encode(key: escKey, checkForEscapes: true, value: true)
                    // Dynamic String keys (escaped + plain)
                    try d.encode(key: "dyn\nkey", value: "v\t1")
                    try d.encode(key: "dynInt", value: -99999 as Int64)
                    try d.encode(key: "dynUInt", value: UInt64.max)
                    // UTF8Span keys
                    let spanKey = "spanKey"
                    try d.encode(key: spanKey.utf8Span, checkForEscapes: false, value: false)
                }
            }
        }
        let json = try encodeJSONString(VariousKeys())
        #expect(json == #"{"é":"scalarVal","plain":123,"need\"esc":true,"dyn\nkey":"v\t1","dynInt":-99999,"dynUInt":18446744073709551615,"spanKey":false}"#)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Item 13: Throwing field after direct primitive fields preserves exact codingPath")
    func throwingFieldAfterPrimitiveFieldsPreservesCodingPath() {
        do {
            _ = try encodeJSONString(MixedPrimitiveAndThrowingStruct())
            Issue.record("Expected NaN throw")
        } catch {
            let keys = (error.codingPath?.components ?? []).compactMap { comp -> String? in
                if case .stringKey(let s) = comp { return s }
                return nil
            }
            #expect(keys == ["badFloat"])
        }
    }
}
