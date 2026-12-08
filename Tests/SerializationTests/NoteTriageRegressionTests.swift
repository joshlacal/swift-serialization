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
import NewCodable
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
        let parserJSONDict = try NewJSONDecoder().decode([String: Int].self, from: json.bytes)
        let parserCommonDict = try NewJSONDecoder().decode([String: CommonInt].self, from: json.bytes)

        let prim = try NewJSONDecoder().decode(JSONPrimitive.self, from: json.bytes)
        var primDec1 = JSONPrimitiveDecoder(value: prim)
        let primJSONDict = try primDec1.decode([String: Int].self)
        var primDec2 = JSONPrimitiveDecoder(value: prim)
        let primCommonDict = try primDec2.decode([String: CommonInt].self)

        // Confirm Foundation parity + parser/primitive parity on first-wins:
        #expect(foundationDict["a"] == 1, "Foundation returned \(foundationDict)")
        #expect(primJSONDict == ["a": 1, "b": 2])
        #expect(primCommonDict == ["a": CommonInt(value: 1), "b": CommonInt(value: 2)])
        #expect(parserJSONDict == ["a": 1, "b": 2], "JSONParserDecoder [String: Int] got \(parserJSONDict)")
        #expect(parserCommonDict == ["a": CommonInt(value: 1), "b": CommonInt(value: 2)], "JSONParserDecoder [String: CommonInt] got \(parserCommonDict)")

        // Optional values: first-wins even when the first occurrence is `null`.
        let optJSON = Data(#"{"a":null,"a":2}"#.utf8)
        let parserOptDict = try NewJSONDecoder().decode([String: Int?].self, from: optJSON.bytes)
        #expect(parserOptDict["a"] == .some(nil))

        // Malformed duplicate value must still be rejected, not skipped silently.
        #expect(throws: CodingError.Decoding.self) {
            _ = try NewJSONDecoder().decode([String: Int].self, from: Data(#"{"a":1,"a":"bad"}"#.utf8).bytes)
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
}
