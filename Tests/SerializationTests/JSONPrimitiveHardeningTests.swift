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

/// Collects every byte the decoder offers.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct AllBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        span.withUnsafeBytes { Array($0) }
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        var result: [UInt8] = []
        while let byte = try iterator.next() { result.append(byte) }
        return result
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { array }
}

/// Reads nothing, leaving validation of the remaining input entirely to the decoder.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct NoBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = Int
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> Int { 0 }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> Int { 0 }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> Int { 0 }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct AllBytes: JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> AllBytes {
        AllBytes(bytes: try decoder.decodeBytes(visitor: AllBytesVisitor()))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct NoBytes: JSONDecodable {
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> NoBytes {
        _ = try decoder.decodeBytes(visitor: NoBytesVisitor())
        return NoBytes()
    }
}

/// Traditional `Decodable` with an `Int` field, decoded through the adaptor decoder.
private struct Legacy: Decodable, Equatable {
    let id: Int
}

/// Traditional `Decodable` that reads its payload through `superDecoder(forKey:)`.
private struct SuperUser: Decodable, Equatable {
    let base: Legacy
    let name: String
    enum CodingKeys: String, CodingKey { case base, name }
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.base = try Legacy(from: container.superDecoder(forKey: .base))
        self.name = try container.decode(String.self, forKey: .name)
    }
}

private struct DefaultSuperUser: Decodable, Equatable {
    let base: Legacy
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: AnyKey.self)
        self.base = try Legacy(from: container.superDecoder())
    }
    struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func json<T: JSONDecodable>(_ type: T.Type, _ text: String) throws(CodingError.Decoding) -> T {
    try NewJSONDecoder().decode(T.self, from: Data(text.utf8))
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func primitive(_ text: String) throws -> JSONPrimitive {
    try json(JSONPrimitive.self, text)
}

@Suite("JSONPrimitive and shared-type hardening")
struct JSONPrimitiveHardeningTests {

    // MARK: Number reads

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Number integer reads: exact values only, never a trap")
    func numberIntegerReads() throws {
        func n(_ s: String) -> JSONPrimitive.Number { .init(extendedPrecisionRepresentation: s) }
        #expect(try n("42")[Int.self] == 42)
        #expect(try n("-0")[Int.self] == 0)
        #expect(try n("1e2")[Int.self] == 100)
        #expect(try n("-4.0")[Int8.self] == -4)
        #expect(try n("255")[UInt8.self] == 255)
        #expect(throws: (any Error).self) { _ = try n("256")[UInt8.self] }
        #expect(throws: (any Error).self) { _ = try n("-1")[UInt.self] }
        #expect(throws: (any Error).self) { _ = try n("1.5")[Int.self] }
        // >= 2^53 written with an exponent may already be rounded by Double.
        #expect(throws: (any Error).self) { _ = try n("9007199254740993.0")[Int64.self] }
        #expect(try n("9007199254740993")[Int64.self] == 9_007_199_254_740_993)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Number floating point reads reject overflow to infinity")
    func numberFloatReads() throws {
        func n(_ s: String) -> JSONPrimitive.Number { .init(extendedPrecisionRepresentation: s) }
        #expect(try n("-1.25e-3")[Double.self] == -1.25e-3)
        #expect(try n("3")[Float.self] == 3)
        #expect(throws: (any Error).self) { _ = try n("1e400")[Double.self] }
        #expect(throws: (any Error).self) { _ = try n("1e39")[Float.self] }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("JSONPrimitiveDecoder number errors are typed and carry the coding path")
    func primitiveDecoderNumberErrors() throws {
        let value = try primitive(#"{"a":[1,300]}"#)
        var decoder = JSONPrimitiveDecoder(value: value)
        let error = #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decode([String: [UInt8]].self)
        }
        #expect(error?.codingPath?.description.contains("a") == true)
    }

    // MARK: Equality

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Dictionary equality compares every member, in order")
    func dictionaryEquality() throws {
        #expect(try primitive(#"{"a":1}"#) != primitive(#"{"a":1,"b":2}"#))
        #expect(try primitive(#"{"a":1,"b":2}"#) != primitive(#"{"a":1}"#))
        #expect(try primitive(#"{"a":1,"b":2}"#) == primitive(#"{"a":1,"b":2}"#))
        #expect(try primitive(#"{"a":1,"b":2}"#) != primitive(#"{"b":2,"a":1}"#))
        #expect(try primitive("[1,2]") != primitive("[1,2,3]"))
    }

    // MARK: Bytes / base64

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Valid base64 decodes on both decoders")
    func base64Valid() throws {
        #expect(try json(AllBytes.self, #""SGVsbG8=""#).bytes == Array("Hello".utf8))
        #expect(try json(AllBytes.self, #""QQ==""#).bytes == [0x41])
        #expect(try json(AllBytes.self, #""""#).bytes == [])
        var d = JSONPrimitiveDecoder(value: .string("SGVsbG8="))
        #expect(try AllBytes.decode(from: &d).bytes == Array("Hello".utf8))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Malformed base64 throws instead of trapping", arguments: ["!!!!", "QQ", "Q", "QQ=A", "QQ===", "Q===", "SGVsbG8=SGVs", "\u{00E9}AAA"])
    func base64Invalid(_ text: String) {
        #expect(throws: CodingError.Decoding.self) { _ = try json(AllBytes.self, "\"\(text)\"") }
        #expect(throws: CodingError.Decoding.self) { _ = try json(NoBytes.self, "\"\(text)\"") }
        var d1 = JSONPrimitiveDecoder(value: .string(text))
        #expect(throws: CodingError.Decoding.self) { _ = try AllBytes.decode(from: &d1) }
        var d2 = JSONPrimitiveDecoder(value: .string(text))
        #expect(throws: CodingError.Decoding.self) { _ = try NoBytes.decode(from: &d2) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Byte arrays from JSONPrimitive reject non-byte elements, even unread ones")
    func primitiveByteArrays() throws {
        var ok = JSONPrimitiveDecoder(value: try primitive("[1,2,255]"))
        #expect(try AllBytes.decode(from: &ok).bytes == [1, 2, 255])
        for text in [#"[1,"x"]"#, "[1,256]", "[-1]", "[1.5]"] {
            var d1 = JSONPrimitiveDecoder(value: try primitive(text))
            #expect(throws: CodingError.Decoding.self, "\(text)") { _ = try AllBytes.decode(from: &d1) }
            var d2 = JSONPrimitiveDecoder(value: try primitive(text))
            #expect(throws: CodingError.Decoding.self, "\(text)") { _ = try NoBytes.decode(from: &d2) }
        }
    }

    // MARK: Decoder structure

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("ArrayDecoder.decodeNext reports zero-based indices")
    func decodeNextIndices() throws {
        var decoder = JSONPrimitiveDecoder(value: try primitive(#"[1,"two"]"#))
        let error = #expect(throws: CodingError.Decoding.self) {
            try decoder.decodeArray { array throws(CodingError.Decoding) in
                while try array.decodeNext({ element throws(CodingError.Decoding) in try element.decode(Int.self) }) != nil {}
            }
        }
        #expect(error?.codingPath?.description == "[1]" || error?.codingPath?.description.contains("1") == true)
        #expect(error?.codingPath?.description.contains("2") == false)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("withWrappingDecoder consumes the remaining fields, like the parser decoder")
    func wrappingDecoderConsumes() throws {
        var decoder = JSONPrimitiveDecoder(value: try primitive(#"{"a":1,"b":2}"#))
        let (wrappedKeys, leftover) = try decoder.decodeStruct { s throws(CodingError.Decoding) in
            let keys = try s.withWrappingDecoder { inner throws(CodingError.Decoding) in
                try inner.decodeStruct { innerStruct throws(CodingError.Decoding) in
                    var keys: [String] = []
                    try innerStruct.decodeEachKeyAndValue { key, _ throws(CodingError.Decoding) in
                        keys.append(key)
                        return false
                    }
                    return keys
                }
            }
            var leftover = 0
            try s.decodeEachKeyAndValue { _, _ throws(CodingError.Decoding) in
                leftover += 1
                return false
            }
            return (keys, leftover)
        }
        #expect(wrappedKeys == ["a", "b"])
        #expect(leftover == 0)
    }

    // MARK: Decodable adaptor

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Decodable errors from JSONPrimitiveDecoder are typed CodingErrors with a path")
    func decodableErrorWrapping() throws {
        var decoder = JSONPrimitiveDecoder(value: try primitive(#"{"id":"nope"}"#))
        let error = #expect(throws: CodingError.Decoding.self) { _ = try decoder.decode(Legacy.self) }
        if case .typeMismatch? = error?.kind {} else { Issue.record("expected typeMismatch, got \(String(describing: error))") }
        #expect(error?.codingPath?.description.contains("id") == true)

        var missing = JSONPrimitiveDecoder(value: try primitive("{}"))
        let missingError = #expect(throws: CodingError.Decoding.self) { _ = try missing.decode(Legacy.self) }
        if case .keyNotFound? = missingError?.kind {} else { Issue.record("expected keyNotFound, got \(String(describing: missingError))") }

        var overflow = JSONPrimitiveDecoder(value: try primitive(#"{"id":1e400}"#))
        #expect(throws: CodingError.Decoding.self) { _ = try overflow.decode(Legacy.self) }

        var ok = JSONPrimitiveDecoder(value: try primitive(#"{"id":7}"#))
        #expect(try ok.decode(Legacy.self) == Legacy(id: 7))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Adaptor superDecoder(forKey:) and superDecoder() decode the keyed value")
    func adaptorSuperDecoder() throws {
        var decoder = JSONPrimitiveDecoder(value: try primitive(#"{"base":{"id":3},"name":"x"}"#))
        #expect(try decoder.decode(SuperUser.self) == SuperUser.init(fromBase: 3, name: "x"))

        var withSuper = JSONPrimitiveDecoder(value: try primitive(#"{"super":{"id":9}}"#))
        #expect(try withSuper.decode(DefaultSuperUser.self).base == Legacy(id: 9))

        var missing = JSONPrimitiveDecoder(value: try primitive(#"{"name":"x"}"#))
        #expect(throws: CodingError.Decoding.self) { _ = try missing.decode(SuperUser.self) }
        var missingSuper = JSONPrimitiveDecoder(value: try primitive("{}"))
        #expect(throws: CodingError.Decoding.self) { _ = try missingSuper.decode(DefaultSuperUser.self) }
    }

    // MARK: Common adoptions

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Range / PartialRangeUpTo with missing bounds throw instead of trapping")
    func rangeMissingBounds() throws {
        var full = JSONPrimitiveDecoder(value: try primitive("[1,3]"))
        #expect(try full.decode(Range<Int>.self) == 1..<3)
        for text in ["[]", "[1]"] {
            var d = JSONPrimitiveDecoder(value: try primitive(text))
            let error = #expect(throws: CodingError.Decoding.self, "\(text)") { _ = try d.decode(Range<Int>.self) }
            if case .valueNotFound(let description)? = error?.kind {
                #expect(description == "Int")
            } else {
                Issue.record("expected valueNotFound, got \(String(describing: error))")
            }
        }
        var empty = JSONPrimitiveDecoder(value: try primitive("[]"))
        #expect(throws: CodingError.Decoding.self) { _ = try empty.decode(PartialRangeUpTo<Int>.self) }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("InlineArray count mismatches explain themselves")
    func inlineArrayCount() throws {
        var ok = JSONPrimitiveDecoder(value: try primitive("[1,2]"))
        let pair = try ok.decode(InlineArray<2, Int>.self)
        #expect(pair[0] == 1 && pair[1] == 2)
        for text in ["[1]", "[1,2,3]"] {
            var d = JSONPrimitiveDecoder(value: try primitive(text))
            let error = #expect(throws: CodingError.Decoding.self, "\(text)") { _ = try d.decode(InlineArray<2, Int>.self) }
            #expect(error?.userDebugDescription?.contains("Expected exactly 2 elements") == true)
        }
    }

    // MARK: Field comparators

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Canonical-equivalence comparator matches precomposed and decomposed keys")
    func canonicalComparator() {
        func matches(_ key: String, _ candidate: String) -> Bool {
            DecodingFieldUTF8SpanCanonicalEquivalenceComparator(key.utf8Span).matchesSpan(candidate.utf8Span)
        }
        func literalMatches(_ literal: StaticString, _ key: String) -> Bool {
            literal ~= DecodingFieldUTF8SpanCanonicalEquivalenceComparator(key.utf8Span)
        }
        let precomposed = "caf\u{00E9}"
        let decomposed = "cafe\u{0301}"
        #expect(matches(precomposed, decomposed))
        #expect(matches(precomposed, precomposed))
        #expect(!matches(precomposed, "cafe"))
        #expect(literalMatches("caf\u{00E9}", decomposed))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Raw-byte comparator: empty keys match; single-scalar StaticStrings do not trap")
    func rawByteComparator() {
        func matches(_ key: String, _ candidate: String) -> Bool {
            DecodingFieldUTF8SpanRawByteEquivalanceComparator(key.utf8Span).matchesSpan(candidate.utf8Span)
        }
        func rawLiteralMatches(_ literal: StaticString, _ key: String) -> Bool {
            literal ~= DecodingFieldUTF8SpanRawByteEquivalanceComparator(key.utf8Span)
        }
        func canonicalLiteralMatches(_ literal: StaticString, _ key: String) -> Bool {
            literal ~= DecodingFieldUTF8SpanCanonicalEquivalenceComparator(key.utf8Span)
        }
        #expect(matches("", ""))
        #expect(!matches("", "a"))
        #expect(rawLiteralMatches("", ""))

        let scalar = singleScalarStaticString(StaticString.self)
        #expect(!scalar.hasPointerRepresentation)
        #expect(rawLiteralMatches(scalar, "\u{00E9}"))
        #expect(canonicalLiteralMatches(scalar, "e\u{0301}"))
        #expect(!rawLiteralMatches(scalar, "e"))
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("SourceLocation.countingLinesAndColumns clamps out-of-range offsets and handles a trailing CR")
    func sourceLocationBounds() {
        func location(_ text: String, _ offset: Int) -> CodingError.Decoding.SourceLocation {
            let bytes = Array(text.utf8)
            return bytes.span.bytes.withUnsafeBytes { raw in
                CodingError.Decoding.SourceLocation.countingLinesAndColumns(upTo: offset, in: RawSpan(_unsafeBytes: raw))
            }
        }
        #expect(location("ab", 99).byteOffset == 2)
        #expect(location("ab", -5).byteOffset == 0)
        #expect(location("a\r", 2).line == 2)
        #expect(location("a\r\nb", 3).line == 2)
    }

    // MARK: Nesting depth through key/value iteration

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Key/value iteration keeps the recursion limit for nested values", arguments: DepthIteration.allCases)
    func iterationKeepsRecursionDepth(_ via: DepthIteration) throws {
        // Within the limit: decodes to the bottom.
        var shallow = JSONPrimitiveDecoder(value: nestedDictionary(levels: 100))
        #expect(try descend(&shallow, via: via) == 101)

        // Deeper than `maximumRecursionDepth` (512): must throw the typed depth error rather than
        // restart the count at every level.
        // Debug-build frames for 512 nested decoders overflow a test worker's default stack, so the
        // deep walk runs on a thread with a large stack.
        let result = onLargeStack { () -> Result<Int, CodingError.Decoding> in
            var deep = JSONPrimitiveDecoder(value: nestedDictionary(levels: 600))
            do throws(CodingError.Decoding) {
                return .success(try descend(&deep, via: via))
            } catch {
                return .failure(error)
            }
        }
        guard case let .failure(error) = result else {
            Issue.record("600 nested dictionaries decoded via \(via) without hitting the depth limit: \(result)")
            return
        }
        #expect(error.debugDescription.contains("Too many nested"), "\(error)")
    }

    // MARK: Enum cases

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("decodeEnumCase reports the case value and path when the payload is not a dictionary")
    func enumCaseNonDictionaryAssociatedValue() throws {
        var decoder = JSONPrimitiveDecoder(value: try primitive(#"{"c":5}"#))
        let error = #expect(throws: CodingError.Decoding.self) {
            _ = try decoder.decodeEnumCase({ _ in }, associatedValues: { _ in 0 })
        }
        guard let error else { return }
        guard case let .typeMismatch(expected, actual) = error.kind else {
            Issue.record("expected typeMismatch, got \(error.kind)")
            return
        }
        #expect(expected == "dictionary")
        #expect(actual == "5")
        guard case let .stringKey(last)? = error.codingPath?.components.last else {
            Issue.record("expected a trailing string key, got \(String(describing: error.codingPath))")
            return
        }
        #expect(last == "c")

        // Control: a dictionary payload decodes.
        var ok = JSONPrimitiveDecoder(value: try primitive(#"{"c":{}}"#))
        #expect(try ok.decodeEnumCase({ _ in }, associatedValues: { _ in 7 }) == 7)
    }
}

enum DepthIteration: CaseIterable, Sendable {
    case eachKey, eachKeyAndValue, eachField
}

private final class LargeStackResultBox<T>: @unchecked Sendable { var value: T? }

/// Runs `body` synchronously on a fresh thread with a 256 MiB stack and returns its result.
private func onLargeStack<T>(_ body: @escaping @Sendable () -> T) -> T {
    let box = LargeStackResultBox<T>()
    let done = DispatchSemaphore(value: 0)
    let thread = Thread {
        box.value = body()
        done.signal()
    }
    thread.stackSize = 256 << 20
    thread.start()
    done.wait()
    // Invariant: the thread assigns `value` before signalling.
    return box.value!
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func nestedDictionary(levels: Int) -> JSONPrimitive {
    var value = JSONPrimitive.dictionary([])
    for _ in 0..<levels {
        value = .dictionary([(key: "a", value: value)])
    }
    return value
}

/// Walks a chain of single-key dictionaries through the chosen iteration API and returns how many
/// dictionaries were entered.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func descend(_ decoder: inout JSONPrimitiveDecoder, via: DepthIteration) throws(CodingError.Decoding) -> Int {
    try decoder.decodeStruct { (s) throws(CodingError.Decoding) -> Int in
        var below = 0
        switch via {
        case .eachKey:
            try s.decodeEachKey({ _ in }, andValue: { (v) throws(CodingError.Decoding) in below = try descend(&v, via: via) })
        case .eachKeyAndValue:
            try s.decodeEachKeyAndValue { (_, v) throws(CodingError.Decoding) -> Bool in
                below = try descend(&v, via: via)
                return false
            }
        case .eachField:
            try s.decodeEachField({ _ in }, andValue: { (v) throws(CodingError.Decoding) in below = try descend(&v, via: via) })
        }
        return below + 1
    }
}

/// A literal typed through a generic `ExpressibleByUnicodeScalarLiteral` context yields the
/// non-pointer (single-scalar) StaticString representation.
private func singleScalarStaticString<T: ExpressibleByUnicodeScalarLiteral>(_: T.Type) -> T { "\u{00E9}" }

private extension SuperUser {
    init(fromBase id: Int, name: String) {
        self.base = Legacy(id: id)
        self.name = name
    }
}
