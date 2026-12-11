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
// Full Foundation where it exists: this file uses APIs that FoundationEssentials, the module
// the other test files import on Linux, does not have.
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
import SIMDSerialization
#if canImport(Foundation)
import Foundation
#endif

// Regression tests for class (a) bugs uncovered during NOTE-comment triage:
// 1. JSONParserDecoder.DictionaryDecoder.decodeEachKey / decodeKey accepting non-string keys (#47)
// 2. Fast-path dictionary/array decode overloads bypassing maximumRecursionDepth (#41, #43, #44, #59)
// 3. Fast-path JSONParserDecoder dictionary decode last-wins vs first-wins & missing coding paths (#41, #43, #44)
// 4. JSONParserDecoder.decodeBytes dropping codingPath on visitor & base64 errors (#45)
// 5. JSONParserDecoder.FieldDecoder.matches(_: StaticString) trapping on single-scalar StaticStrings (#40)

// MARK: - Helpers

/// Uses `CommonDictionaryDecoder.decodeEachKey` with a key closure that skips the key (leaving validation to the decoder).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SkipKeyEachKeyDict: JSONDecodable {
    let values: [Int]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var values: [Int] = []
        try decoder.decodeDictionary { dict throws(CodingError.Decoding) in
            try dict.decodeEachKey { _ in
                // Deliberately do not read the key; the decoder must still require a JSON string key.
            } andValue: { val throws(CodingError.Decoding) in
                values.append(try val.decode(Int.self))
            }
        }
        return Self(values: values)
    }
}

/// Uses `CommonDictionaryDecoder.decodeEachKey` attempting to decode the key as an `Int`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct IntKeyEachKeyDict: JSONDecodable {
    let pairs: [(Int, Int)]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var pairs: [(Int, Int)] = []
        try decoder.decodeDictionary { dict throws(CodingError.Decoding) in
            var k = 0
            try dict.decodeEachKey { keyDecoder throws(CodingError.Decoding) in
                k = try keyDecoder.decode(Int.self)
            } andValue: { valDecoder throws(CodingError.Decoding) in
                pairs.append((k, try valDecoder.decode(Int.self)))
            }
        }
        return Self(pairs: pairs)
    }
}

/// Uses `CommonDictionaryDecoder.decodeKey` in a loop with a key closure that skips the key.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SkipKeySingleStepDict: JSONDecodable {
    let values: [Int]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var values: [Int] = []
        try decoder.decodeDictionary { dict throws(CodingError.Decoding) in
            while try dict.decodeKey({ _ in
                // Deliberately skip reading the key.
            }, andValue: { val throws(CodingError.Decoding) in
                values.append(try val.decode(Int.self))
            }) {}
        }
        return Self(values: values)
    }
}

/// Uses `CommonDictionaryDecoder.decodeKey` attempting to decode the key as `Int`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct IntKeySingleStepDict: JSONDecodable {
    let pairs: [(Int, Int)]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var pairs: [(Int, Int)] = []
        try decoder.decodeDictionary { dict throws(CodingError.Decoding) in
            var k = 0
            while try dict.decodeKey({ keyDecoder throws(CodingError.Decoding) in
                k = try keyDecoder.decode(Int.self)
            }, andValue: { valDecoder throws(CodingError.Decoding) in
                pairs.append((k, try valDecoder.decode(Int.self)))
            }) {}
        }
        return Self(pairs: pairs)
    }
}

/// Uses `CommonDictionaryDecoder.decodeEachKey` with valid `String` keys so we can inspect value error codingPaths.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct StringKeyEachKeyDict: JSONDecodable {
    let map: [String: Int]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var map: [String: Int] = [:]
        try decoder.decodeDictionary { dict throws(CodingError.Decoding) in
            var key = ""
            try dict.decodeEachKey { keyDecoder throws(CodingError.Decoding) in
                key = try keyDecoder.decode(String.self)
            } andValue: { valDecoder throws(CodingError.Decoding) in
                map[key] = try valDecoder.decode(Int.self)
            }
        }
        return Self(map: map)
    }
}

/// Recursive `JSONDecodable` that delegates directly to `[String: Self]` (the fast-path dictionary overload).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum RecursiveJSONDict: JSONDecodable {
    case map([String: RecursiveJSONDict])
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        .map(try decoder.decode([String: RecursiveJSONDict].self, sizeHint: 0))
    }
}

/// Recursive `JSONDecodable` that delegates directly to `[Self]` (the fast-path array overload).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum RecursiveJSONArray: JSONDecodable {
    case list([RecursiveJSONArray])
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        .list(try decoder.decode([RecursiveJSONArray].self, sizeHint: 0))
    }
}

/// Recursive `CommonDecodable`-only type (not `JSONDecodable`) that hits the `CommonDecoder` fast-path dict overload.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum RecursiveCommonDict: CommonDecodable {
    case map([String: RecursiveCommonDict])
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Self {
        .map(try decoder.decode([String: RecursiveCommonDict].self, sizeHint: 0))
    }
}

/// Recursive `CommonDecodable`-only type (not `JSONDecodable`) that hits the `CommonDecoder` fast-path array overload.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum RecursiveCommonArray: CommonDecodable {
    case list([RecursiveCommonArray])
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Self {
        .list(try decoder.decode([RecursiveCommonArray].self, sizeHint: 0))
    }
}

/// Context passed into `RecursiveContextArray` to exercise `decode([Element].self, context:sizeHint:)`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ArrayDepthContext {
    var arraysEntered: Int = 0
}

/// Recursive `JSONDecodableWithContext` type that exercises the context-taking `[Element]` overload
/// (`JSONParserDecoder.swift:998` and `JSONPrimitiveDecoder.swift:383`).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum RecursiveContextArray: JSONDecodableWithContext {
    typealias JSONDecodingContext = ArrayDepthContext
    case list([RecursiveContextArray])

    static func decode<D: JSONDecoderProtocol & ~Escapable>(
        from decoder: inout D,
        context: inout ArrayDepthContext
    ) throws(CodingError.Decoding) -> Self {
        context.arraysEntered += 1
        return .list(try decoder.decode([RecursiveContextArray].self, context: &context, sizeHint: 0))
    }
}

/// Wrapper that decodes `RecursiveContextArray` with a fresh `ArrayDepthContext`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct ContextArrayRoot: JSONDecodable {
    let arraysEntered: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var ctx = ArrayDepthContext()
        _ = try RecursiveContextArray.decode(from: &decoder, context: &ctx)
        return Self(arraysEntered: ctx.arraysEntered)
    }
}

/// Element whose `decode(from:context:)` throws a pathless `CodingError.Decoding` when it sees a negative int.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PathlessFailingContextInt: JSONDecodableWithContext {
    typealias JSONDecodingContext = Int
    let value: Int
    static func decode<D: JSONDecoderProtocol & ~Escapable>(
        from decoder: inout D,
        context: inout Int
    ) throws(CodingError.Decoding) -> Self {
        let v = try decoder.decode(Int.self)
        if v < 0 {
            throw CodingError.dataCorrupted(debugDescription: "negative value rejected without path")
        }
        return Self(value: v + context)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PathlessContextArrayRoot: JSONDecodable {
    let items: [PathlessFailingContextInt]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var ctx = 1
        return Self(items: try decoder.decode([PathlessFailingContextInt].self, context: &ctx, sizeHint: 0))
    }
}

/// Element whose `decode` throws a pathless `CodingError.Decoding` when negative (for fast-path codingPath checks).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PathlessFailingJSONInt: JSONDecodable {
    let value: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        let v = try decoder.decode(Int.self)
        if v < 0 {
            throw CodingError.dataCorrupted(debugDescription: "negative value rejected without path")
        }
        return Self(value: v)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PathlessFailingCommonInt: CommonDecodable {
    let value: Int
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Self {
        let v = try decoder.decode(Int.self)
        if v < 0 {
            throw CodingError.dataCorrupted(debugDescription: "negative value rejected without path")
        }
        return Self(value: v)
    }
}

/// Recursive enum using `decodeEnumCase` (`{"next":{"v":...}}` or `{"leaf":{}}` — 2 JSON objects per level).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum RecursiveEnumCase: JSONDecodable {
    case leaf
    case next(RecursiveEnumCase)

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        var isNext = false
        return try decoder.decodeEnumCase { field throws(CodingError.Decoding) in
            isNext = field.matches("next")
        } associatedValues: { values throws(CodingError.Decoding) in
            guard isNext else { return .leaf }
            var child: RecursiveEnumCase?
            try values.decodeEachField { f throws(CodingError.Decoding) in
                _ = f.matches("v")
            } andValue: { val throws(CodingError.Decoding) in
                child = try val.decode(RecursiveEnumCase.self)
            }
            guard let child else {
                throw CodingError.dataCorrupted(debugDescription: "missing child")
            }
            return .next(child)
        }
    }
}

/// Recursive wrapper that descends arrays until reaching a leaf `BytesBox` (`decodeBytes`).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum NestedBytesOrArray: JSONDecodable {
    case array([NestedBytesOrArray])
    case bytes([UInt8])

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        // Peek whether it's an array of arrays or a byte payload by trying `decodeBytes` only when inside a wrapper key.
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var result: NestedBytesOrArray?
            var key = ""
            try s.decodeEachKeyAndValue { k, v throws(CodingError.Decoding) in
                key = k
                if k == "bytes" {
                    result = .bytes(try v.decodeBytes(visitor: CollectBytesVisitor()))
                } else if k == "next" {
                    result = try v.decode(NestedBytesOrArray.self)
                }
                return false
            }
            guard let result else {
                throw CodingError.dataCorrupted(debugDescription: "missing key \(key)")
            }
            return result
        }
    }
}

/// Decodes nested `{"a": ...}` objects and skips any `"skip"` field (exercising `skipValue()`),
/// or peeks `"tag"` (exercising `peekField`), or captures `"raw"` (exercising `withRawJSONBytes`).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum DeepBoundaryNode: JSONDecodable {
    case branch(DeepBoundaryNode)
    case leaf(Int)

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var next: DeepBoundaryNode?
            var leafVal: Int?
            try s.decodeEachKeyAndValue { key, v throws(CodingError.Decoding) in
                switch key {
                case "a":
                    next = try v.decode(DeepBoundaryNode.self)
                case "v":
                    leafVal = try v.decode(Int.self)
                case "raw":
                    _ = try v.decodeRawJSONBytes()
                default:
                    // Unread value -> triggers `ParserState.skipValue()`.
                    break
                }
                return false
            }
            if let next { return .branch(next) }
            return .leaf(leafVal ?? 0)
        }
    }
}

/// Peeks `"tag"` only on the innermost `"leaf"` object so `peekField` runs at `depth == 512`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private indirect enum DeepPeekNode: JSONDecodable {
    case branch(DeepPeekNode)
    case leaf(String)

    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var result: DeepPeekNode?
            try s.decodeEachKeyAndValue { key, v throws(CodingError.Decoding) in
                if key == "a" {
                    result = .branch(try v.decode(DeepPeekNode.self))
                } else if key == "leaf" {
                    result = try v.decodeStruct { leafStruct throws(CodingError.Decoding) in
                        let tag = try leafStruct.peekField(key: "tag", decodeValue: { d throws(CodingError.Decoding) in
                            try d.decode(String.self)
                        })
                        return .leaf(tag ?? "")
                    }
                }
                return false
            }
            guard let result else { throw CodingError.dataCorrupted(debugDescription: "missing a/leaf") }
            return result
        }
    }
}

/// Wraps top-level object with `withWrappingDecoder` + `decodeRawJSONBytes` (`midContainer == true`).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct MidContainerRawBytesCapture: JSONDecodable {
    let rawCount: Int
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let bytes = try s.withWrappingDecoder { d throws(CodingError.Decoding) in
                try d.decodeRawJSONBytes()
            }
            return Self(rawCount: bytes.count)
        }
    }
}

/// Decodes `[Int]` via `ArrayDecoder.decodeNext` to test 0-based codingPath indices.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct DecodeNextIntArray: JSONDecodable {
    let values: [Int]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        try decoder.decodeArray { array throws(CodingError.Decoding) in
            var values: [Int] = []
            while let v = try array.decodeNext({ el throws(CodingError.Decoding) in try el.decode(Int.self) }) {
                values.append(v)
            }
            return Self(values: values)
        }
    }
}

/// Decodes `[String: Int]` via `DictionaryCodingStrategy` to verify first-wins duplicate key handling.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct StrategyDictBox: CommonDecodable, Equatable {
    let map: [Int: Int]
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Self {
        let strategy = DictionaryCodingStrategy(
            key: LosslessStringCodingStrategy<Int>(),
            value: PassthroughCodingStrategy<Int>()
        )
        return Self(map: try decoder.decode(using: strategy))
    }
}

/// CommonDecodable-only wrapper for testing `CommonDecoder.decode([String: CommonInt].self)` and `[CommonInt].self`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct CommonInt: CommonDecodable, Equatable {
    let value: Int
    static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Self {
        Self(value: try decoder.decode(Int.self))
    }
}

/// Decodes a byte payload via a custom visitor that always throws without a codingPath.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct FailingBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        throw CodingError.dataCorrupted(debugDescription: "visitor rejected bytes")
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        throw CodingError.dataCorrupted(debugDescription: "visitor rejected bytes")
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] {
        throw CodingError.dataCorrupted(debugDescription: "visitor rejected bytes")
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct CollectBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        span.withUnsafeBytes { Array($0) }
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        while let b = try iterator.next() { out.append(b) }
        return out
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { array }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct BytesBox: JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        Self(bytes: try decoder.decodeBytes(visitor: CollectBytesVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct FailingBytesBox: JSONDecodable {
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        _ = try decoder.decodeBytes(visitor: FailingBytesVisitor())
        return Self()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct NestedBytesEnvelope<Inner: JSONDecodable>: JSONDecodable {
    let blob: Inner
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            var blob: Inner?
            try s.decodeEachKeyAndValue { key, val throws(CodingError.Decoding) in
                if key == "blob" {
                    blob = try val.decode(Inner.self)
                }
                return false
            }
            guard let blob else { throw CodingError.dataCorrupted(debugDescription: "missing blob") }
            return Self(blob: blob)
        }
    }
}

private final class NoteLargeStackBox<T>: @unchecked Sendable { var value: T? }

private func runOnLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = NoteLargeStackBox<T>()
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
private func makeNestedDictJSON(levels: Int) -> [UInt8] {
    var s = ""
    s.reserveCapacity(levels * 6 + 2)
    for _ in 0..<levels { s += #"{"a":"# }
    s += "{}"
    for _ in 0..<levels { s += "}" }
    return Array(s.utf8)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func makeNestedArrayJSON(levels: Int) -> [UInt8] {
    var s = ""
    s.reserveCapacity(levels * 2 + 2)
    for _ in 0..<levels { s += "[" }
    for _ in 0..<levels { s += "]" }
    return Array(s.utf8)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func makeNestedPrimitiveDict(levels: Int) -> JSONPrimitive {
    var value = JSONPrimitive.dictionary([])
    for _ in 0..<levels { value = .dictionary([(key: "a", value: value)]) }
    return value
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func makeNestedPrimitiveArray(levels: Int) -> JSONPrimitive {
    var value = JSONPrimitive.array([])
    for _ in 0..<levels { value = .array([value]) }
    return value
}

// MARK: - Suite

@Suite("NOTE triage class-(a) regressions")
struct NoteTriageRegressionTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeEachKey and decodeKey reject non-string object keys (RFC 8259)")
    func dictionaryDecoderRejectsNonStringKeys() throws {
        let nonStringKeyPayloads = [
            #"{123:1}"#,
            #"{true:1}"#,
            #"{false:1}"#,
            #"{null:1}"#,
            #"{[1]:1}"#,
            #"{{}:1}"#,
            #"{"a":1,2:3}"#,
            #"{"a":1,true:2}"#,
            #"{,}"#,
            #"{"a":1,,}"#,
        ]
        for json in nonStringKeyPayloads {
            let data = Data(json.utf8)
            #expect(throws: CodingError.Decoding.self, "SkipKeyEachKeyDict must reject \(json)") {
                _ = try NewJSONDecoder().decode(SkipKeyEachKeyDict.self, from: data.bytes)
            }
            #expect(throws: CodingError.Decoding.self, "IntKeyEachKeyDict must reject \(json)") {
                _ = try NewJSONDecoder().decode(IntKeyEachKeyDict.self, from: data.bytes)
            }
            #expect(throws: CodingError.Decoding.self, "SkipKeySingleStepDict must reject \(json)") {
                _ = try NewJSONDecoder().decode(SkipKeySingleStepDict.self, from: data.bytes)
            }
            #expect(throws: CodingError.Decoding.self, "IntKeySingleStepDict must reject \(json)") {
                _ = try NewJSONDecoder().decode(IntKeySingleStepDict.self, from: data.bytes)
            }
        }

        // Valid quoted keys still work through both decodeEachKey and decodeKey (including trailing comma).
        #expect(try NewJSONDecoder().decode(SkipKeyEachKeyDict.self, from: Data(#"{"a":1,"b":2}"#.utf8).bytes).values == [1, 2])
        #expect(try NewJSONDecoder().decode(SkipKeySingleStepDict.self, from: Data(#"{"a":1,"b":2,}"#.utf8).bytes).values == [1, 2])
        #expect(try NewJSONDecoder().decode(SkipKeyEachKeyDict.self, from: Data("{}".utf8).bytes).values == [])
        #expect(try NewJSONDecoder().decode(SkipKeySingleStepDict.self, from: Data("{}".utf8).bytes).values == [])

        // Coding path includes the object key when value decoding fails inside decodeEachKey.
        let err = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(StringKeyEachKeyDict.self, from: Data(#"{"good":1,"bad":"oops"}"#.utf8).bytes)
        }
        #expect(err?.codingPath?.description.contains("bad") == true, "got \(String(describing: err?.codingPath))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Fast-path dictionary and array decoders enforce maximumRecursionDepth (512)")
    func fastPathCollectionDepthLimits() {
        let deepDictBytes = makeNestedDictJSON(levels: 550)
        let deepArrayBytes = makeNestedArrayJSON(levels: 550)

        let parserDictResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(RecursiveJSONDict.self, from: Data(deepDictBytes).bytes)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = parserDictResult {
            Issue.record("JSONParserDecoder.decode([String: JSONDecodable]) bypassed maximumRecursionDepth")
        }

        let parserArrayResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(RecursiveJSONArray.self, from: Data(deepArrayBytes).bytes)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = parserArrayResult {
            Issue.record("JSONParserDecoder.decode([JSONDecodable]) bypassed maximumRecursionDepth")
        }

        let parserCommonDictResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(RecursiveCommonDict.self, from: Data(deepDictBytes).bytes)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = parserCommonDictResult {
            Issue.record("JSONParserDecoder.decode([String: CommonDecodable]) bypassed maximumRecursionDepth")
        }

        let parserCommonArrayResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(RecursiveCommonArray.self, from: Data(deepArrayBytes).bytes)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = parserCommonArrayResult {
            Issue.record("JSONParserDecoder.decode([CommonDecodable]) bypassed maximumRecursionDepth")
        }

        let primDictResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedPrimitiveDict(levels: 550))
            do throws(CodingError.Decoding) {
                _ = try d.decode(RecursiveJSONDict.self)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = primDictResult {
            Issue.record("JSONPrimitiveDecoder.decode([String: JSONDecodable]) bypassed maximumRecursionDepth")
        }

        let primArrayResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedPrimitiveArray(levels: 550))
            do throws(CodingError.Decoding) {
                _ = try d.decode(RecursiveJSONArray.self)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = primArrayResult {
            Issue.record("JSONPrimitiveDecoder.decode([JSONDecodable]) bypassed maximumRecursionDepth")
        }

        let primCommonDictResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedPrimitiveDict(levels: 550))
            do throws(CodingError.Decoding) {
                _ = try d.decode(RecursiveCommonDict.self)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = primCommonDictResult {
            Issue.record("JSONPrimitiveDecoder.decode([String: CommonDecodable]) bypassed maximumRecursionDepth")
        }

        let primCommonArrayResult: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedPrimitiveArray(levels: 550))
            do throws(CodingError.Decoding) {
                _ = try d.decode(RecursiveCommonArray.self)
                return .success(())
            } catch {
                return .failure(error)
            }
        }
        if case .success = primCommonArrayResult {
            Issue.record("JSONPrimitiveDecoder.decode([CommonDecodable]) bypassed maximumRecursionDepth")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Fast-path dictionary decode uses first-occurrence-wins (matching JSONPrimitiveDecoder and Foundation)")
    func fastPathDictionaryDuplicateKeysFirstWins() throws {
        let json = Data(#"{"a":1,"b":2,"a":99}"#.utf8)
        let foundationDict = try JSONDecoder().decode([String: Int].self, from: json)
        let parserJSONDict = try NewJSONDecoder(options: .init(rejectsDuplicateKeys: false)).decode([String: Int].self, from: json.bytes)
        let parserCommonDict = try NewJSONDecoder(options: .init(rejectsDuplicateKeys: false)).decode([String: CommonInt].self, from: json.bytes)

        let prim = try NewJSONDecoder(options: .init(rejectsDuplicateKeys: false)).decode(JSONPrimitive.self, from: json.bytes)
        var primDec1 = JSONPrimitiveDecoder(value: prim, options: .init(rejectsDuplicateKeys: false))
        let primJSONDict = try primDec1.decode([String: Int].self)
        var primDec2 = JSONPrimitiveDecoder(value: prim, options: .init(rejectsDuplicateKeys: false))
        let primCommonDict = try primDec2.decode([String: CommonInt].self)

        // Confirm Foundation parity + parser/primitive parity on first-wins:
        #expect(foundationDict["a"] == 1, "Foundation returned \(foundationDict)")
        #expect(primJSONDict == ["a": 1, "b": 2])
        #expect(primCommonDict == ["a": CommonInt(value: 1), "b": CommonInt(value: 2)])
        #expect(parserJSONDict == ["a": 1, "b": 2], "JSONParserDecoder [String: Int] got \(parserJSONDict)")
        #expect(parserCommonDict == ["a": CommonInt(value: 1), "b": CommonInt(value: 2)], "JSONParserDecoder [String: CommonInt] got \(parserCommonDict)")

        // Optional values: first-wins even when the first occurrence is `null`.
        let optJSON = Data(#"{"a":null,"a":2}"#.utf8)
        let parserOptDict = try NewJSONDecoder(options: .init(rejectsDuplicateKeys: false)).decode([String: Int?].self, from: optJSON.bytes)
        #expect(parserOptDict["a"] == .some(nil))

        // Malformed duplicate value must still be rejected, not skipped silently.
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder(options: .init(rejectsDuplicateKeys: false)).decode([String: Int].self, from: Data(#"{"a":1,"a":"bad"}"#.utf8).bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Fast-path dictionary and CommonDecodable array errors carry element key/index in codingPath")
    func fastPathCollectionCodingPaths() {
        let dictErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([String: Int].self, from: Data(#"{"ok":1,"badKey":"oops"}"#.utf8).bytes)
        }
        #expect(dictErr?.codingPath?.description.contains("badKey") == true, "got \(String(describing: dictErr?.codingPath))")

        let commonDictErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([String: CommonInt].self, from: Data(#"{"ok":1,"badCommon":"oops"}"#.utf8).bytes)
        }
        #expect(commonDictErr?.codingPath?.description.contains("badCommon") == true, "got \(String(describing: commonDictErr?.codingPath))")

        let commonArrErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([CommonInt].self, from: Data(#"[1, 2, "oops"]"#.utf8).bytes)
        }
        #expect(commonArrErr?.codingPath?.description.contains("2") == true, "got \(String(describing: commonArrErr?.codingPath))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONParserDecoder.decodeBytes attaches codingPath to base64 and visitor errors")
    func decodeBytesErrorsCarryCodingPath() {
        let b64Err = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(NestedBytesEnvelope<BytesBox>.self, from: Data(#"{"blob":"!!!!"}"#.utf8).bytes)
        }
        #expect(b64Err?.codingPath?.description.contains("blob") == true, "base64 error path: \(String(describing: b64Err?.codingPath))")

        let visitorErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(NestedBytesEnvelope<FailingBytesBox>.self, from: Data(#"{"blob":"SGVsbG8="}"#.utf8).bytes)
        }
        #expect(visitorErr?.codingPath?.description.contains("blob") == true, "visitor error path: \(String(describing: visitorErr?.codingPath))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("FieldDecoder.matches(_: StaticString) handles single-scalar StaticString without trapping")
    func fieldDecoderMatchesSingleScalarStaticString() throws {
        func makeScalar<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T { "\u{00E9}" }
        let scalar: StaticString = makeScalar(StaticString.self)
        #expect(!scalar.hasPointerRepresentation)

        struct ScalarKeyMatch: JSONDecodable {
            let matched: Bool
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
                func scalarLiteral<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T { "\u{00E9}" }
                let key: StaticString = scalarLiteral(StaticString.self)
                var found = false
                try decoder.decodeStruct { s throws(CodingError.Decoding) in
                    try s.decodeEachField { f throws(CodingError.Decoding) in
                        if f.matches(key) { found = true }
                    } andValue: { _ in }
                }
                return Self(matched: found)
            }
        }

        // Unescaped UTF-8 (.span path — previously trapped calling key.utf8Start/utf8CodeUnitCount)
        #expect(try NewJSONDecoder().decode(ScalarKeyMatch.self, from: Data(#"{"é":1}"#.utf8).bytes).matched == true)
        #expect(try NewJSONDecoder().decode(ScalarKeyMatch.self, from: Data(#"{"x":1}"#.utf8).bytes).matched == false)
        // Escaped JSON key (.string path)
        #expect(try NewJSONDecoder().decode(ScalarKeyMatch.self, from: Data(#"{"\u00e9":1}"#.utf8).bytes).matched == true)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Context-taking [Element] overload enforces maximumRecursionDepth (512 pass, 513 throw) and codingPath")
    func contextArrayOverloadEnforcesExactDepthLimit() throws {
        let depth512Bytes = makeNestedArrayJSON(levels: 512)
        let depth513Bytes = makeNestedArrayJSON(levels: 513)

        // JSONParserDecoder: depth 512 passes, depth 513 throws recursion-depth error (no stack crash).
        let parser512: Result<Int, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                let root = try NewJSONDecoder().decode(ContextArrayRoot.self, from: Data(depth512Bytes).bytes)
                return .success(root.arraysEntered)
            } catch {
                return .failure(error)
            }
        }
        switch parser512 {
        case .success(let count):
            #expect(count == 512)
        case .failure(let err):
            Issue.record("JSONParserDecoder context [Element] overload rejected valid depth 512: \(err)")
        }

        let parser513: Result<Int, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                let root = try NewJSONDecoder().decode(ContextArrayRoot.self, from: Data(depth513Bytes).bytes)
                return .success(root.arraysEntered)
            } catch {
                return .failure(error)
            }
        }
        switch parser513 {
        case .success(let count):
            Issue.record("JSONParserDecoder context [Element] overload bypassed maximumRecursionDepth at depth 513 (entered \(count))")
        case .failure(let err):
            #expect(err.debugDescription.contains("Too many nested"), "unexpected error: \(err)")
        }

        // JSONPrimitiveDecoder parity: makeNestedPrimitiveArray(levels: 511) has 512 arrays; 512 has 513 arrays.
        let prim512: Result<Int, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedPrimitiveArray(levels: 511))
            do throws(CodingError.Decoding) {
                return .success(try d.decode(ContextArrayRoot.self).arraysEntered)
            } catch {
                return .failure(error)
            }
        }
        switch prim512 {
        case .success(let count):
            #expect(count == 512)
        case .failure(let err):
            Issue.record("JSONPrimitiveDecoder context [Element] overload rejected valid depth 512: \(err)")
        }

        let prim513: Result<Int, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedPrimitiveArray(levels: 512))
            do throws(CodingError.Decoding) {
                return .success(try d.decode(ContextArrayRoot.self).arraysEntered)
            } catch {
                return .failure(error)
            }
        }
        switch prim513 {
        case .success(let count):
            Issue.record("JSONPrimitiveDecoder context [Element] overload bypassed maximumRecursionDepth at depth 513 (entered \(count))")
        case .failure(let err):
            #expect(err.debugDescription.contains("Too many nested"), "unexpected error: \(err)")
        }

        // Pathless DecodingError thrown by context-taking element carries element index in codingPath.
        let pathErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PathlessContextArrayRoot.self, from: Data("[10, 20, -1]".utf8).bytes)
        }
        #expect(pathErr?.codingPath?.description.contains("2") == true, "got \(String(describing: pathErr?.codingPath))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeEnumCase counts both wrapper and associated-value objects on JSONPrimitiveDecoder (matching JSONParserDecoder)")
    func decodeEnumCaseDepthParity() {
        func makeEnumJSON(enumLevels: Int) -> [UInt8] {
            var s = ""
            for _ in 1..<enumLevels { s += #"{"next":{"v":"# }
            s += #"{"leaf":{}}"#
            for _ in 1..<enumLevels { s += "}}" }
            return Array(s.utf8)
        }
        @Sendable func makeEnumPrimitive(enumLevels: Int) -> JSONPrimitive {
            var v: JSONPrimitive = .dictionary([(key: "leaf", value: .dictionary([]))])
            for _ in 1..<enumLevels {
                v = .dictionary([(key: "next", value: .dictionary([(key: "v", value: v)]))])
            }
            return v
        }

        // 256 enum levels = 512 nested JSON objects -> MUST PASS on both decoders.
        let okBytes = makeEnumJSON(enumLevels: 256)
        let parserOk: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(RecursiveEnumCase.self, from: Data(okBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = parserOk {
            Issue.record("JSONParserDecoder.decodeEnumCase rejected 256 enum levels (512 objects): \(err)")
        }
        let primOk: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeEnumPrimitive(enumLevels: 256))
            do throws(CodingError.Decoding) {
                _ = try d.decode(RecursiveEnumCase.self)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = primOk {
            Issue.record("JSONPrimitiveDecoder.decodeEnumCase rejected 256 enum levels (512 objects): \(err)")
        }

        // 257 enum levels = 514 nested JSON objects -> MUST THROW on both decoders.
        let deepBytes = makeEnumJSON(enumLevels: 257)
        let parserDeep: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(RecursiveEnumCase.self, from: Data(deepBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .success = parserDeep {
            Issue.record("JSONParserDecoder.decodeEnumCase allowed 257 enum levels (514 objects)")
        }
        let primDeep: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeEnumPrimitive(enumLevels: 257))
            do throws(CodingError.Decoding) {
                _ = try d.decode(RecursiveEnumCase.self)
                return .success(())
            } catch { return .failure(error) }
        }
        switch primDeep {
        case .success:
            Issue.record("JSONPrimitiveDecoder.decodeEnumCase allowed 257 enum levels (514 objects) — half-depth bug")
        case .failure(let err):
            #expect(err.debugDescription.contains("Too many nested"), "unexpected error: \(err)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeBytes array container enforces maximumRecursionDepth (512 pass, 513 throw)")
    func decodeBytesArrayDepthLimit() {
        func makeNestedBytesJSON(outerObjects: Int, leafJSON: String) -> [UInt8] {
            var s = ""
            for _ in 0..<(outerObjects - 1) { s += #"{"next":"# }
            s += #"{"bytes":\#(leafJSON)}"#
            for _ in 0..<(outerObjects - 1) { s += "}" }
            return Array(s.utf8)
        }
        @Sendable func makeNestedBytesPrimitive(outerObjects: Int, leaf: JSONPrimitive) -> JSONPrimitive {
            var v: JSONPrimitive = .dictionary([(key: "bytes", value: leaf)])
            for _ in 0..<(outerObjects - 1) {
                v = .dictionary([(key: "next", value: v)])
            }
            return v
        }

        // 511 outer objects + 1 byte array = 512 containers -> PASS.
        let okBytes = makeNestedBytesJSON(outerObjects: 511, leafJSON: "[1,2,3]")
        let parserOk: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(NestedBytesOrArray.self, from: Data(okBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = parserOk {
            Issue.record("JSONParserDecoder.decodeBytes rejected byte array at depth 512: \(err)")
        }
        let primOk: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedBytesPrimitive(outerObjects: 511, leaf: .array([.number(.init(extendedPrecisionRepresentation: "1"))])))
            do throws(CodingError.Decoding) {
                _ = try d.decode(NestedBytesOrArray.self)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = primOk {
            Issue.record("JSONPrimitiveDecoder.decodeBytes rejected byte array at depth 512: \(err)")
        }

        // 512 outer objects + 1 byte array = 513 containers -> THROW.
        let deepBytes = makeNestedBytesJSON(outerObjects: 512, leafJSON: "[1,2,3]")
        let parserDeep: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(NestedBytesOrArray.self, from: Data(deepBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        switch parserDeep {
        case .success:
            Issue.record("JSONParserDecoder.decodeBytes allowed byte array at depth 513")
        case .failure(let err):
            #expect(err.debugDescription.contains("Too many nested"), "unexpected error: \(err)")
        }

        let primDeep: Result<Void, CodingError.Decoding> = runOnLargeStack {
            var d = JSONPrimitiveDecoder(value: makeNestedBytesPrimitive(outerObjects: 512, leaf: .array([.number(.init(extendedPrecisionRepresentation: "1"))])))
            do throws(CodingError.Decoding) {
                _ = try d.decode(NestedBytesOrArray.self)
                return .success(())
            } catch { return .failure(error) }
        }
        switch primDeep {
        case .success:
            Issue.record("JSONPrimitiveDecoder.decodeBytes allowed byte array at depth 513")
        case .failure(let err):
            #expect(err.debugDescription.contains("Too many nested"), "unexpected error: \(err)")
        }

        // Control: 512 outer objects + base64 string (scalar) = 512 containers -> PASS.
        let b64Bytes = makeNestedBytesJSON(outerObjects: 512, leafJSON: #""SGVsbG8=""#)
        let parserB64: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(NestedBytesOrArray.self, from: Data(b64Bytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = parserB64 {
            Issue.record("JSONParserDecoder.decodeBytes rejected base64 string inside depth 512 object: \(err)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("skipValue, peekField, and withRawJSONBytes enforce exact depth 512 boundary (reject 513)")
    func skipPeekAndRawBytesExactDepthBoundary() {
        func makeNestedObjectJSON(outerLevels: Int, innerFields: String) -> [UInt8] {
            var s = ""
            for _ in 0..<outerLevels { s += #"{"a":"# }
            s += "{\(innerFields)}"
            for _ in 0..<outerLevels { s += "}" }
            return Array(s.utf8)
        }

        // At outerLevels = 511, the innermost object is container #512 (depth == 512).
        // Scalars inside it must pass; a nested {} or [] is container #513 and must throw.
        let skipScalarBytes = makeNestedObjectJSON(outerLevels: 511, innerFields: #""skip":42,"v":7"#)
        let skipObj513Bytes = makeNestedObjectJSON(outerLevels: 511, innerFields: #""skip":{},"v":7"#)
        let skipArr513Bytes = makeNestedObjectJSON(outerLevels: 511, innerFields: #""skip":[],"v":7"#)

        let skipScalarRes: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(DeepBoundaryNode.self, from: Data(skipScalarBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = skipScalarRes {
            Issue.record("skipValue rejected scalar at depth 512: \(err)")
        }

        for (label, payload) in [("object", skipObj513Bytes), ("array", skipArr513Bytes)] {
            let res: Result<Void, CodingError.Decoding> = runOnLargeStack {
                do throws(CodingError.Decoding) {
                    _ = try NewJSONDecoder().decode(DeepBoundaryNode.self, from: Data(payload).bytes)
                    return .success(())
                } catch { return .failure(error) }
            }
            if case .success = res {
                Issue.record("skipValue allowed skipped \(label) at depth 513")
            }
        }

        // peekField skipping a value at depth == 512 (510 "a" objects + 1 "leaf" holder + 1 leaf object = 512).
        func makeDeepPeekJSON(innerFields: String) -> [UInt8] {
            var s = ""
            for _ in 0..<510 { s += #"{"a":"# }
            s += #"{"leaf":{\#(innerFields)}}"#
            for _ in 0..<510 { s += "}" }
            return Array(s.utf8)
        }
        let peekScalarBytes = makeDeepPeekJSON(innerFields: #""skip":42,"tag":"ok""#)
        let peekObj513Bytes = makeDeepPeekJSON(innerFields: #""skip":{},"tag":"ok""#)
        let peekScalarRes: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(DeepPeekNode.self, from: Data(peekScalarBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = peekScalarRes {
            Issue.record("peekField rejected skipped scalar at depth 512: \(err)")
        }
        let peekObj513Res: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(DeepPeekNode.self, from: Data(peekObj513Bytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .success = peekObj513Res {
            Issue.record("peekField fastSkipValue allowed skipped object at depth 513")
        }

        // withRawJSONBytes (midContainer == false) at depth == 512.
        let rawScalarBytes = makeNestedObjectJSON(outerLevels: 511, innerFields: #""raw":42,"v":7"#)
        let rawObj513Bytes = makeNestedObjectJSON(outerLevels: 511, innerFields: #""raw":{},"v":7"#)
        let rawScalarRes: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(DeepBoundaryNode.self, from: Data(rawScalarBytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .failure(let err) = rawScalarRes {
            Issue.record("withRawJSONBytes rejected scalar at depth 512: \(err)")
        }
        let rawObj513Res: Result<Void, CodingError.Decoding> = runOnLargeStack {
            do throws(CodingError.Decoding) {
                _ = try NewJSONDecoder().decode(DeepBoundaryNode.self, from: Data(rawObj513Bytes).bytes)
                return .success(())
            } catch { return .failure(error) }
        }
        if case .success = rawObj513Res {
            Issue.record("withRawJSONBytes allowed raw object at depth 513")
        }

        // withRawJSONBytes (midContainer == true) at top-level: 512 objects pass, 513 throw.
        let mid512Bytes = makeNestedObjectJSON(outerLevels: 511, innerFields: #""v":1"#)
        let mid513Bytes = makeNestedObjectJSON(outerLevels: 512, innerFields: #""v":1"#)
        #expect(throws: Never.self) {
            _ = try NewJSONDecoder().decode(MidContainerRawBytesCapture.self, from: Data(mid512Bytes).bytes)
        }
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(MidContainerRawBytesCapture.self, from: Data(mid513Bytes).bytes)
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONParserDecoder codingPath parity: decodeNext, peekField, expectedOrderField, and pathless fast-path errors")
    func parserCodingPathAndExpectedOrderFixes() throws {
        // 1. ArrayDecoder.decodeNext reports 0-based index (index 0 for first element, index 1 for second).
        let err0 = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(DecodeNextIntArray.self, from: Data(#"["bad"]"#.utf8).bytes)
        }
        #expect(err0?.codingPath?.description.contains("0") == true, "decodeNext[0] path: \(String(describing: err0?.codingPath))")

        let err1 = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(DecodeNextIntArray.self, from: Data(#"[1,"two"]"#.utf8).bytes)
        }
        #expect(err1?.codingPath?.description.contains("1") == true, "decodeNext[1] path: \(String(describing: err1?.codingPath))")
        #expect(err1?.codingPath?.description.contains("0") == false, "decodeNext[1] off-by-one path: \(String(describing: err1?.codingPath))")

        // 2. DictionaryDecoder.peekField sets key on codingPath (matching JSONPrimitiveDecoder) and handles single-scalar StaticString.
        struct PeekPathCheck: JSONDecodable {
            let val: Int
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Self {
                try decoder.decodeStruct { s throws(CodingError.Decoding) in
                    let v = try s.peekField(key: "$type", decodeValue: { d throws(CodingError.Decoding) in
                        try d.decode(Int.self)
                    })
                    return Self(val: v ?? 0)
                }
            }
        }
        let peekErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode(PeekPathCheck.self, from: Data(#"{"$type":"not-an-int"}"#.utf8).bytes)
        }
        #expect(peekErr?.codingPath?.description.contains("$type") == true, "peekField path: \(String(describing: peekErr?.codingPath))")

        // 3. CommonStructDecoder.decodeExpectedOrderField (optimizedSafeStringKey == nil) matches cleanly without over-reading closing quote.
        struct NonOptimizedExpectedOrder: CommonDecodable, Equatable {
            let a: Int
            let b: Int
            static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Self {
                try decoder.decodeStruct { s throws(CodingError.Decoding) in
                    var a: Int?
                    var b: Int?
                    let matchedA = try s.decodeExpectedOrderField(required: true, matchingClosure: { span in
                        String(copying: span) == "a"
                    }) { v throws(CodingError.Decoding) in
                        a = try v.decode(Int.self)
                    }
                    let matchedB = try s.decodeExpectedOrderField(required: true, matchingClosure: { span in
                        String(copying: span) == "b"
                    }) { v throws(CodingError.Decoding) in
                        b = try v.decode(Int.self)
                    }
                    guard matchedA, matchedB, let a, let b else {
                        throw CodingError.dataCorrupted(debugDescription: "expected-order mismatch")
                    }
                    return Self(a: a, b: b)
                }
            }
        }
        let ordered = try? NewJSONDecoder().decode(NonOptimizedExpectedOrder.self, from: Data(#"{"a":1,"b":2}"#.utf8).bytes)
        #expect(ordered == NonOptimizedExpectedOrder(a: 1, b: 2))

        // 4. Fast-path collections preserve active key/index when child throws a pathless CodingError.Decoding.
        let jDictErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([String: PathlessFailingJSONInt].self, from: Data(#"{"ok":1,"bad":-1}"#.utf8).bytes)
        }
        #expect(jDictErr?.codingPath?.description.contains("bad") == true, "got \(String(describing: jDictErr?.codingPath))")

        let jArrErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([PathlessFailingJSONInt].self, from: Data("[1, 2, -1]".utf8).bytes)
        }
        #expect(jArrErr?.codingPath?.description.contains("2") == true, "got \(String(describing: jArrErr?.codingPath))")

        let cDictErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([String: PathlessFailingCommonInt].self, from: Data(#"{"ok":1,"bad":-1}"#.utf8).bytes)
        }
        #expect(cDictErr?.codingPath?.description.contains("bad") == true, "got \(String(describing: cDictErr?.codingPath))")

        let cArrErr = #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([PathlessFailingCommonInt].self, from: Data("[1, 2, -1]".utf8).bytes)
        }
        #expect(cArrErr?.codingPath?.description.contains("2") == true, "got \(String(describing: cArrErr?.codingPath))")
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("DictionaryCodingStrategy uses first-occurrence-wins for duplicate keys")
    func strategyDictionaryFirstWins() throws {
        let json = Data(#"{"1":10,"2":20,"1":99}"#.utf8)
        let decoded = try NewJSONDecoder(options: .init(rejectsDuplicateKeys: false)).decode(StrategyDictBox.self, from: json.bytes)
        #expect(decoded.map == [1: 10, 2: 20])
    }
}
