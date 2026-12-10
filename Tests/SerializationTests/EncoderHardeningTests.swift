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
@testable import SIMDSerialization

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ValidatedRaw: JSONEncodable {
    let bytes: [UInt8]
    init(_ s: String) { bytes = Array(s.utf8) }
    init(bytes: [UInt8]) { self.bytes = bytes }
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeArray { array throws(CodingError.Encoding) in
            try array.encodeElement { element throws(CodingError.Encoding) in
                try element.encodeValidatedRawJSON(bytes.span)
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct UncheckedRaw: JSONEncodable {
    let bytes: [UInt8]
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeUncheckedRawJSON(bytes.span)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct IntKeyed: JSONEncodable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
            try dict.encodeKey(keyEncoder: { key throws(CodingError.Encoding) in try key.encode(-42) },
                               valueEncoder: { value throws(CodingError.Encoding) in try value.encode(true) })
            try dict.encodeKey(keyEncoder: { key throws(CodingError.Encoding) in try key.encode(UInt128.max) },
                               valueEncoder: { value throws(CodingError.Encoding) in try value.encode(1) })
            try dict.encodeKey(keyEncoder: { key throws(CodingError.Encoding) in try key.encode(Int8.min) },
                               valueEncoder: { value throws(CodingError.Encoding) in try value.encodeNil() })
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct NestedInfinity: JSONEncodable {
    let value: Double
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeDictionary { dict throws(CodingError.Encoding) in
            try dict.encode(key: "outer") { inner throws(CodingError.Encoding) in
                try inner.encodeArray { array throws(CodingError.Encoding) in
                    try array.encode(1.5)
                    try array.encode(value)
                }
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct StaticCase: JSONEncodable {
    let name: StaticString
    let withPayload: Bool
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        if withPayload {
            try encoder.encodeEnumCase(name, associatedValueCount: 1) { s throws(CodingError.Encoding) in
                try s.encode(key: "x", value: 1)
            }
        } else {
            try encoder.encodeEnumCase(name)
        }
    }
}

struct MisusingEncodable: Encodable {
    enum Kind { case keyedAfterSingle, unkeyedAfterKeyed, doubleSingle, nestedKeyedOverValue, nestedUnkeyedOverValue }
    enum Key: String, CodingKey { case a }
    let kind: Kind
    func encode(to encoder: any Encoder) throws {
        switch kind {
        case .keyedAfterSingle:
            var single = encoder.singleValueContainer()
            try single.encode(1)
            var keyed = encoder.container(keyedBy: Key.self)
            try keyed.encode(2, forKey: .a)
        case .unkeyedAfterKeyed:
            var keyed = encoder.container(keyedBy: Key.self)
            try keyed.encode(1, forKey: .a)
            var unkeyed = encoder.unkeyedContainer()
            try unkeyed.encode(2)
        case .doubleSingle:
            var single = encoder.singleValueContainer()
            try single.encode(1)
            try single.encode(2)
        case .nestedKeyedOverValue:
            var keyed = encoder.container(keyedBy: Key.self)
            try keyed.encode(1, forKey: .a)
            var nested = keyed.nestedContainer(keyedBy: Key.self, forKey: .a)
            try nested.encode(2, forKey: .a)
        case .nestedUnkeyedOverValue:
            var keyed = encoder.container(keyedBy: Key.self)
            try keyed.encode(1, forKey: .a)
            var nested = keyed.nestedUnkeyedContainer(forKey: .a)
            try nested.encode(2)
        }
    }
}

/// In generic context a unicode scalar literal must go through `_ExpressibleByBuiltinUnicodeScalarLiteral`,
/// which gives StaticString its non-pointer (single scalar) representation.
private func unicodeScalarLiteral<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T {
    "é"
}

private struct Holder<T: Encodable>: Encodable {
    let inner: T
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func encodeToString<T: JSONEncodable>(_ value: T, options: NewJSONEncoder.Options = .init()) throws(CodingError.Encoding) -> String {
    let bytes: [UInt8] = try NewJSONEncoder(options: options).encode(value) { raw in raw.withUnsafeBytes { Array($0) } }
    return String(decoding: bytes, as: UTF8.self)
}

@Suite("Encoder hardening")
struct EncoderHardeningTests {
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("encodeValidatedRawJSON accepts well-formed values and trims surrounding whitespace")
    func validatedRawAccepts() throws {
        #expect(try encodeToString(ValidatedRaw(#"{"a":[1,2.5e3,"éA"],"b":null}"#)) == #"[{"a":[1,2.5e3,"éA"],"b":null}]"#)
        #expect(try encodeToString(ValidatedRaw("  \n 42\t ")) == "[42]")
        #expect(try encodeToString(ValidatedRaw(#""\/""#)) == #"["\/"]"#)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("encodeValidatedRawJSON rejects malformed, invalid UTF-8, trailing commas, and trailing bytes",
          arguments: [
            Array("".utf8), Array("   ".utf8), Array("{".utf8), Array("[1,]".utf8), Array(#"{"a":1,}"#.utf8),
            Array("1 2".utf8), Array("{} x".utf8), Array("01".utf8), Array("nul".utf8), Array(#""\x""#.utf8),
            Array(#""\ud800""#.utf8), [0x22, 0xFF, 0x22], [0x22, 0xC0, 0x80, 0x22], [0x22, 0xED, 0xA0, 0x80, 0x22],
            [0x22, 0x01, 0x22], Array("NaN".utf8), Array("[1]]".utf8),
          ])
    func validatedRawRejects(_ input: [UInt8]) {
        #expect(throws: CodingError.Encoding.self) { try encodeToString(ValidatedRaw(bytes: input)) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("encodeUncheckedRawJSON writes bytes verbatim but still rejects empty input")
    func uncheckedRaw() throws {
        #expect(try encodeToString(UncheckedRaw(bytes: Array(" [1, 2] ".utf8))) == " [1, 2] ")
        #expect(throws: CodingError.Encoding.self) { try encodeToString(UncheckedRaw(bytes: [])) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Integer dictionary keys are written as quoted decimal strings")
    func integerKeys() throws {
        #expect(try encodeToString(IntKeyed()) == #"{"-42":true,"340282366920938463463374607431768211455":1,"-128":null}"#)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Non-conforming float errors carry the coding path")
    func nonConformingFloatCodingPath() throws {
        for value in [Double.infinity, -Double.infinity, Double.nan] {
            do {
                _ = try encodeToString(NestedInfinity(value: value))
                Issue.record("expected throw for \(value)")
            } catch {
                let description = String(describing: error)
                #expect(description.contains("outer"), "\(description)")
                #expect(description.contains("1"), "\(description)")
            }
        }
        let converted = try encodeToString(NestedInfinity(value: .infinity), options: .init(nonConformingFloatEncodingStrategy: .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")))
        #expect(converted == #"{"outer":[1.5,"inf"]}"#)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Single-scalar StaticString enum case names encode without trapping")
    func scalarStaticStringEnumCase() throws {
        let scalar: StaticString = unicodeScalarLiteral(StaticString.self)
        #expect(!scalar.hasPointerRepresentation)
        #expect(try encodeToString(StaticCase(name: scalar, withPayload: false)) == #"{"é":{}}"#)
        #expect(try encodeToString(StaticCase(name: scalar, withPayload: true)) == #"{"é":{"x":1}}"#)
        #expect(try encodeToString(StaticCase(name: "pointer", withPayload: false)) == #"{"pointer":{}}"#)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("GrowableEncodingBytes clamps out-of-range capacities instead of trapping")
    func growableClamps() {
        let negative = GrowableEncodingBytes(capacity: -5)
        #expect(negative.capacity == 0)
        #expect(negative.count == 0)

        var bytes = GrowableEncodingBytes(capacity: 8)
        for b: UInt8 in 1...4 { bytes.append(b) }
        bytes.reallocate(capacity: 1)
        #expect(bytes.capacity == 4)
        #expect(bytes.count == 4)
        let copy = bytes.copy(capacity: 0)
        #expect(copy.count == 4)
        #expect(copy.capacity == 4)
        #expect(copy.span.withUnsafeBufferPointer { Array($0) } == [1, 2, 3, 4])

        var empty = GrowableEncodingBytes(capacity: 16)
        empty.reallocate(capacity: 0)
        #expect(empty.capacity == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Encoder contract violations through the Encodable adaptor throw instead of trapping",
          arguments: [MisusingEncodable.Kind.keyedAfterSingle, .unkeyedAfterKeyed, .doubleSingle, .nestedKeyedOverValue, .nestedUnkeyedOverValue])
    func adaptorMisuseThrows(_ kind: MisusingEncodable.Kind) {
        let value = MisusingEncodable(kind: kind)
        #expect(throws: CodingError.Encoding.self) {
            let bytes: [UInt8] = try NewJSONEncoder().encode(EncodableBox(value)) { raw in raw.withUnsafeBytes { Array($0) } }
            _ = bytes
        }
        // Nested one level deeper: the error still propagates.
        #expect(throws: CodingError.Encoding.self) {
            let bytes: [UInt8] = try NewJSONEncoder().encode(EncodableBox(Holder(inner: value))) { raw in raw.withUnsafeBytes { Array($0) } }
            _ = bytes
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Valid Encodable values still encode through the adaptor")
    func adaptorValid() throws {
        struct Point: Encodable { let x: Int; let y: [String] }
        let bytes: [UInt8] = try NewJSONEncoder().encode(EncodableBox(Point(x: 1, y: ["a"]))) { raw in raw.withUnsafeBytes { Array($0) } }
        let decoded = try NewJSONDecoder().decode(JSONPrimitive.self, from: bytes.span.bytes)
        _ = decoded
        #expect(String(decoding: bytes, as: UTF8.self).contains(#""y":["a"]"#))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct EncodableBox<T: Encodable>: JSONEncodable {
    let value: T
    init(_ value: T) { self.value = value }
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(value)
    }
}
