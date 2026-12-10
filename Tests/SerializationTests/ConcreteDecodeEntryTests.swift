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

private final class _ConcreteEntryDispatchRecorder: @unchecked Sendable {
    var concreteCalls = 0
    var genericCalls = 0
    func reset() {
        concreteCalls = 0
        genericCalls = 0
    }
}

private let _concreteEntryRecorder = _ConcreteEntryDispatchRecorder()

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
struct _ConcreteTrackedLeaf: Equatable, JSONCodable {
    let value: Int

    static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> _ConcreteTrackedLeaf {
        _concreteEntryRecorder.concreteCalls += 1
        return _ConcreteTrackedLeaf(value: try decoder.decode(Int.self))
    }

    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> _ConcreteTrackedLeaf {
        _concreteEntryRecorder.genericCalls += 1
        return _ConcreteTrackedLeaf(value: try decoder.decode(Int.self))
    }

    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(value)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@JSONCodable
struct _ConcreteMacroParent: Equatable {
    let title: String
    let leaf: _ConcreteTrackedLeaf
    let leaves: [_ConcreteTrackedLeaf]
}

@Suite("Concrete JSONParserDecoder entry point", .serialized)
struct ConcreteDecodeEntryTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    typealias TrackedLeaf = _ConcreteTrackedLeaf
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    typealias MacroParent = _ConcreteMacroParent

    /// Dual conformer (`JSONDecodable & CommonDecodable`) verifying `JSONParserDecoder`'s disambiguating overload
    /// routes through the concrete `JSONParserDecoder` entry point.
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct DualTrackedLeaf: Equatable, JSONDecodable, CommonDecodable {
        let value: String

        static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> DualTrackedLeaf {
            _concreteEntryRecorder.concreteCalls += 1
            return DualTrackedLeaf(value: try decoder.decode(String.self))
        }

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> DualTrackedLeaf {
            _concreteEntryRecorder.genericCalls += 1
            return DualTrackedLeaf(value: try decoder.decode(String.self))
        }

        static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> DualTrackedLeaf {
            _concreteEntryRecorder.genericCalls += 1
            return DualTrackedLeaf(value: try decoder.decode(String.self))
        }
    }

    /// Legacy conformer implementing ONLY generic `decode<D>(from:)` (verifies 100% source compatibility
    /// via the defaulted concrete protocol requirement).
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct LegacyOnlyModel: Equatable, JSONDecodable {
        let name: String
        let leaf: TrackedLeaf

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> LegacyOnlyModel {
            try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                var name: String?
                var leaf: TrackedLeaf?
                try structDecoder.decodeEachKeyAndValue { key, valueDecoder throws(CodingError.Decoding) in
                    switch key {
                    case "name": name = try valueDecoder.decode(String.self)
                    case "leaf": leaf = try valueDecoder.decode(TrackedLeaf.self)
                    default: break
                    }
                    return false
                }
                guard let name, let leaf else {
                    throw CodingError.dataCorrupted(debugDescription: "missing LegacyOnlyModel field")
                }
                return LegacyOnlyModel(name: name, leaf: leaf)
            }
        }
    }

    /// Generic wrapper verifying nested `Payload` still dispatches to `Payload`'s concrete entry point.
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct Envelope<Payload: JSONDecodable>: JSONDecodable {
        let payload: Payload
        let optionalPayload: Payload?
        let items: [Payload]
        let map: [String: Payload]
        let inferred: Payload

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Envelope<Payload> {
            try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                var payload: Payload?
                var optionalPayload: Payload?
                var items: [Payload]?
                var map: [String: Payload]?
                var inferred: Payload?
                try structDecoder.decodeEachKeyAndValue { key, valueDecoder throws(CodingError.Decoding) in
                    switch key {
                    case "payload": payload = try valueDecoder.decode(Payload.self)
                    case "optionalPayload": optionalPayload = try valueDecoder.decode(Payload?.self)
                    case "items": items = try valueDecoder.decode([Payload].self)
                    case "map": map = try valueDecoder.decode([String: Payload].self)
                    case "inferred":
                        let decoded: Payload = try valueDecoder.decode()
                        inferred = decoded
                    default: break
                    }
                    return false
                }
                guard let payload, let items, let map, let inferred else {
                    throw CodingError.dataCorrupted(debugDescription: "missing Envelope field")
                }
                return Envelope(payload: payload, optionalPayload: optionalPayload, items: items, map: map, inferred: inferred)
            }
        }
    }

    /// Non-copyable `JSONDecodable` conformer testing `~Copyable` support on both concrete and default entries.
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct NonCopyableConcrete: ~Copyable, JSONDecodable {
        let value: Int

        static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> NonCopyableConcrete {
            _concreteEntryRecorder.concreteCalls += 1
            return NonCopyableConcrete(value: try decoder.decode(Int.self))
        }

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> NonCopyableConcrete {
            _concreteEntryRecorder.genericCalls += 1
            return NonCopyableConcrete(value: try decoder.decode(Int.self))
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct NonCopyableLegacy: ~Copyable, JSONDecodable {
        let value: Int

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> NonCopyableLegacy {
            _concreteEntryRecorder.genericCalls += 1
            return NonCopyableLegacy(value: try decoder.decode(Int.self))
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct InlineArrayHolder: JSONDecodable {
        let pair: InlineArray<2, TrackedLeaf>

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> InlineArrayHolder {
            let pair = try decoder.decode(InlineArray<2, TrackedLeaf>.self)
            return InlineArrayHolder(pair: pair)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    struct ArrayNextHolder: Equatable, JSONDecodable {
        let first: TrackedLeaf
        let second: TrackedLeaf?

        static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> ArrayNextHolder {
            try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
                let first = try arrayDecoder.decodeRequiredNext(TrackedLeaf.self)
                let second = try arrayDecoder.decodeNext(TrackedLeaf.self)
                return ArrayNextHolder(first: first, second: second)
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @inline(never)
    private static func decodeViaOpaqueGeneric<T: JSONDecodable>(_ type: T.Type, bytes: [UInt8]) throws -> T {
        try NewJSONDecoder().decode(type, from: bytes.span.bytes)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Top-level RawSpan and UTF8Span dispatch to concrete JSONParserDecoder entry")
    func topLevelRawSpanAndUTF8Span() throws {
        _concreteEntryRecorder.reset()
        let bytes = Array("42".utf8)
        let fromRaw = try NewJSONDecoder().decode(TrackedLeaf.self, from: bytes.span.bytes)
        #expect(fromRaw == TrackedLeaf(value: 42))
        #expect(_concreteEntryRecorder.concreteCalls == 1)
        #expect(_concreteEntryRecorder.genericCalls == 0)

        let str = "99"
        let fromUTF8 = try NewJSONDecoder().decode(TrackedLeaf.self, from: str.utf8Span)
        #expect(fromUTF8 == TrackedLeaf(value: 99))
        #expect(_concreteEntryRecorder.concreteCalls == 2)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Opaque generic wrapper still hits concrete witness")
    func opaqueGenericWrapperDispatchesConcrete() throws {
        _concreteEntryRecorder.reset()
        let bytes = Array("7".utf8)
        let decoded = try Self.decodeViaOpaqueGeneric(TrackedLeaf.self, bytes: bytes)
        #expect(decoded == TrackedLeaf(value: 7))
        #expect(_concreteEntryRecorder.concreteCalls == 1)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Nested struct, optional, array, dictionary, and type-inferred decode() all dispatch concretely")
    func nestedContainersDispatchConcrete() throws {
        _concreteEntryRecorder.reset()
        let json = """
        {"payload":1,"optionalPayload":2,"items":[3,4,5],"map":{"a":6,"b":7},"inferred":8}
        """
        let bytes = Array(json.utf8)
        let env = try NewJSONDecoder().decode(Envelope<TrackedLeaf>.self, from: bytes.span.bytes)
        #expect(env.payload == TrackedLeaf(value: 1))
        #expect(env.optionalPayload == TrackedLeaf(value: 2))
        #expect(env.items == [TrackedLeaf(value: 3), TrackedLeaf(value: 4), TrackedLeaf(value: 5)])
        #expect(env.map == ["a": TrackedLeaf(value: 6), "b": TrackedLeaf(value: 7)])
        #expect(env.inferred == TrackedLeaf(value: 8))
        // 1 + 1 + 3 + 2 + 1 = 8 TrackedLeaf decodes, ALL via concrete entry!
        #expect(_concreteEntryRecorder.concreteCalls == 8)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("ArrayDecoder.decodeNext, decodeRequiredNext, and InlineArray dispatch concretely")
    func arrayNextAndInlineArrayDispatchConcrete() throws {
        _concreteEntryRecorder.reset()
        let bytes = Array("[10,20]".utf8)
        let nextHolder = try NewJSONDecoder().decode(ArrayNextHolder.self, from: bytes.span.bytes)
        #expect(nextHolder == ArrayNextHolder(first: TrackedLeaf(value: 10), second: TrackedLeaf(value: 20)))
        #expect(_concreteEntryRecorder.concreteCalls == 2)
        #expect(_concreteEntryRecorder.genericCalls == 0)

        let inlineHolder = try NewJSONDecoder().decode(InlineArrayHolder.self, from: bytes.span.bytes)
        #expect(inlineHolder.pair[0] == TrackedLeaf(value: 10))
        #expect(inlineHolder.pair[1] == TrackedLeaf(value: 20))
        #expect(_concreteEntryRecorder.concreteCalls == 4)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Dual JSONDecodable & CommonDecodable conformer dispatches concretely")
    func dualConformerDispatchesConcrete() throws {
        _concreteEntryRecorder.reset()
        let bytes = Array("[\"hello\",\"world\"]".utf8)
        let values = try NewJSONDecoder().decode([DualTrackedLeaf].self, from: bytes.span.bytes)
        #expect(values == [DualTrackedLeaf(value: "hello"), DualTrackedLeaf(value: "world")])
        #expect(_concreteEntryRecorder.concreteCalls == 2)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Legacy generic-only conformer and @JSONCodable macro remain source-compatible and dispatch children concretely")
    func legacyConformerAndMacroCompatibility() throws {
        _concreteEntryRecorder.reset()
        let bytes = Array("{\"name\":\"ok\",\"leaf\":123}".utf8)
        let model = try NewJSONDecoder().decode(LegacyOnlyModel.self, from: bytes.span.bytes)
        #expect(model == LegacyOnlyModel(name: "ok", leaf: TrackedLeaf(value: 123)))
        #expect(_concreteEntryRecorder.concreteCalls == 1)
        #expect(_concreteEntryRecorder.genericCalls == 0)

        _concreteEntryRecorder.reset()
        let macroBytes = Array("{\"title\":\"m\",\"leaf\":1,\"leaves\":[2,3]}".utf8)
        let macroModel = try NewJSONDecoder().decode(MacroParent.self, from: macroBytes.span.bytes)
        #expect(macroModel == MacroParent(title: "m", leaf: TrackedLeaf(value: 1), leaves: [TrackedLeaf(value: 2), TrackedLeaf(value: 3)]))
        #expect(_concreteEntryRecorder.concreteCalls == 3)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Non-copyable conformers work with both concrete override and default forwarding")
    func nonCopyableConformers() throws {
        _concreteEntryRecorder.reset()
        let bytes = Array("55".utf8)
        let concrete = try NewJSONDecoder().decode(NonCopyableConcrete.self, from: bytes.span.bytes)
        #expect(concrete.value == 55)
        #expect(_concreteEntryRecorder.concreteCalls == 1)
        #expect(_concreteEntryRecorder.genericCalls == 0)

        let legacy = try NewJSONDecoder().decode(NonCopyableLegacy.self, from: bytes.span.bytes)
        #expect(legacy.value == 55)
        #expect(_concreteEntryRecorder.genericCalls == 1)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitiveDecoder still dispatches to generic decode<D> with identical values")
    func primitiveDecoderUsesGenericEntry() throws {
        _concreteEntryRecorder.reset()
        let json = """
        {"payload":1,"optionalPayload":null,"items":[2,3],"map":{"k":4},"inferred":5}
        """
        let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: Array(json.utf8).span.bytes)
        var primDecoder = JSONPrimitiveDecoder(value: prim)
        let env = try primDecoder.decode(Envelope<TrackedLeaf>.self)
        #expect(env.payload == TrackedLeaf(value: 1))
        #expect(env.optionalPayload == nil)
        #expect(env.items == [TrackedLeaf(value: 2), TrackedLeaf(value: 3)])
        #expect(env.map == ["k": TrackedLeaf(value: 4)])
        #expect(env.inferred == TrackedLeaf(value: 5))
        #expect(_concreteEntryRecorder.concreteCalls == 0)
        #expect(_concreteEntryRecorder.genericCalls == 5)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("tryDecode rollback preserves cursor when concrete decode throws")
    func tryDecodeRollbackThroughConcreteEntry() throws {
        struct Probe: JSONDecodable {
            let fallback: String
            static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Probe {
                let first: Result<TrackedLeaf, CodingError.Decoding> = decoder.tryDecode { inner throws(CodingError.Decoding) in
                    try inner.decode(TrackedLeaf.self)
                }
                guard case .failure = first else {
                    throw CodingError.dataCorrupted(debugDescription: "expected failure")
                }
                return Probe(fallback: try decoder.decode(String.self))
            }
        }
        _concreteEntryRecorder.reset()
        let bytes = Array("\"recovered\"".utf8)
        let probe = try NewJSONDecoder().decode(Probe.self, from: bytes.span.bytes)
        #expect(probe.fallback == "recovered")
        #expect(_concreteEntryRecorder.concreteCalls == 1)
        #expect(_concreteEntryRecorder.genericCalls == 0)
    }
}
