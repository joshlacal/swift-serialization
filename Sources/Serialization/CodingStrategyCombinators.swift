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

// MARK: - PassthroughStrategy

/// A strategy that delegates to the value's own `CommonCodable` conformance.
///
///     @CodableBy([.losslessStringConversion : .pass])
///     let scores: [(Int, MyStruct)]
///
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct PassthroughCodingStrategy<Value: CommonEncodable & CommonDecodable>: CommonCodingStrategy, JSONCodingStrategy {
    @inlinable @inline(__always)
    public init() {}

    @_optimize(size)
    public func encode(_ value: borrowing Value, to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(value)
    }

    @_optimize(size)
    public func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> Value {
        try decoder.decode(Value.self)
    }
}

// MARK: - ArrayElementStrategy

/// A strategy that encodes/decodes an `Array` by applying an inner strategy
/// to each element.
///
///     @CodableBy([.dateFormat(.iso8601)])
///     let timestamps: [Date]
///
///     @CodableBy(.array(.base64))
///     let attachments: [Data]
///
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct ArrayElementCodingStrategy<Element: CommonCodingStrategy>: CommonCodingStrategy, JSONCodingStrategy where Element.Value: Copyable {
    public typealias Value = [Element.Value]

    @usableFromInline internal let elementStrategy: Element

    @inlinable @inline(__always)
    public init(_ elementStrategy: Element) {
        self.elementStrategy = elementStrategy
    }

    @_optimize(size)
    public func encode(_ value: borrowing [Element.Value], to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        let strategy = elementStrategy
        try encoder.encodeArray(elementCount: value.count) { arrayEncoder throws(CodingError.Encoding) in
            for index in value.indices {
                try arrayEncoder.encodeElement { elementEncoder throws(CodingError.Encoding) in
                    try elementEncoder.encode(value[index], using: strategy)
                }
            }
        }
    }

    @_optimize(size)
    public func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> [Element.Value] {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            var result = [Element.Value]()
            if let hint = arrayDecoder.sizeHint {
                // A hint can come straight from an untrusted container header; cap the
                // up-front reservation and let the array grow past it.
                result.reserveCapacity(Swift.min(hint, 4096))
            }
            while let element = try arrayDecoder.decodeNext({ elementDecoder throws(CodingError.Decoding) in
                try elementDecoder.decode(using: elementStrategy)
            }) {
                result.append(element)
            }
            return result
        }
    }
}

// MARK: - DictionaryPairsCodingStrategy

/// A strategy that encodes a sequence of key-value pairs as a dictionary/map,
/// applying separate strategies to keys and values.
///
///     @CodableBy([.losslessStringConversion : .pass])
///     let scores: [(Int, String)]
///     // Encodes as: {"1": "Alice", "2": "Bob"}
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct DictionaryPairsCodingStrategy<KeyStrategy: CommonCodingStrategy, ValueStrategy: CommonCodingStrategy>: CommonCodingStrategy, JSONCodingStrategy where KeyStrategy.Value: Hashable & Copyable, ValueStrategy.Value: Copyable {
    public typealias Value = [(KeyStrategy.Value, ValueStrategy.Value)]

    @usableFromInline internal let keyStrategy: KeyStrategy
    @usableFromInline internal let valueStrategy: ValueStrategy

    @inlinable @inline(__always)
    public init(key: KeyStrategy, value: ValueStrategy) {
        self.keyStrategy = key
        self.valueStrategy = value
    }

    @_optimize(size)
    public func encode(_ value: borrowing [(KeyStrategy.Value, ValueStrategy.Value)], to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        let kStrategy = keyStrategy
        let vStrategy = valueStrategy
        try encoder.encodeDictionary(elementCount: value.count) { dictEncoder throws(CodingError.Encoding) in
            for index in value.indices {
                let (k, v) = value[index]
                try dictEncoder.encodeKey { keyEncoder throws(CodingError.Encoding) in
                    try keyEncoder.encode(k, using: kStrategy)
                } valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                    try valueEncoder.encode(v, using: vStrategy)
                }
            }
        }
    }

    @_optimize(size)
    public func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> [(KeyStrategy.Value, ValueStrategy.Value)] {
        try decoder.decodeDictionary { dictDecoder throws(CodingError.Decoding) in
            var result = [(KeyStrategy.Value, ValueStrategy.Value)]()

            var key: KeyStrategy.Value? = nil
            try dictDecoder.decodeEachKey { keyDecoder throws(CodingError.Decoding) in
                key = try keyDecoder.decode(using: keyStrategy)
            } andValue: { valueDecoder throws(CodingError.Decoding) in
                let value = try valueDecoder.decode(using: valueStrategy)
                result.append((key!, value))
            }

            return result
        }
    }
}

// MARK: - DictionaryCodingStrategy

/// A strategy that encodes/decodes a Swift `Dictionary` by applying separate
/// strategies to each key and value.
///
/// Unlike `DictionaryPairsCodingStrategy` (which operates on `[(K, V)]` tuples),
/// this strategy works directly with `Dictionary<K, V>`:
///
///     @CodableBy(.dictionary([.losslessStringConversion : .pass])
///     let scores: [Int: String]
///     // Encodes as: {"1": "Alice", "2": "Bob"}
///
///     @CodableBy([.losslessStringConversion : .array(.dateFormat(.iso8601))])
///     let schedule: [UInt8: [Date]]
///     // Encodes as: {"1": ["2026-02-14T10:00:00Z"], "42": ["2026-11-11T11:11:00Z"]}
///
/// Duplicate keys keep the **first occurrence** (while still decoding and validating subsequent
/// duplicate values). This intentionally differs from upstream `swiftlang/swift-serialization`
/// (`d8815e97`), which used last-occurrence-wins (`result[key!] = value`), to match
/// ``JSONParserDecoder``, ``JSONPrimitiveDecoder``, Swift Foundation's `JSONDecoder`, and Petrel's
/// iOS 18↔26 backend parity contract.
///
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct DictionaryCodingStrategy<KeyStrategy: CommonCodingStrategy, ValueStrategy: CommonCodingStrategy>: CommonCodingStrategy, JSONCodingStrategy where KeyStrategy.Value: Hashable & Copyable, ValueStrategy.Value: Copyable {
    public typealias Value = [KeyStrategy.Value: ValueStrategy.Value]

    @usableFromInline internal let keyStrategy: KeyStrategy
    @usableFromInline internal let valueStrategy: ValueStrategy

    @inlinable @inline(__always)
    public init(key: KeyStrategy, value: ValueStrategy) {
        self.keyStrategy = key
        self.valueStrategy = value
    }

    @_optimize(size)
    public func encode(_ value: borrowing [KeyStrategy.Value: ValueStrategy.Value], to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        let kStrategy = keyStrategy
        let vStrategy = valueStrategy
        try encoder.encodeDictionary(elementCount: value.count) { dictEncoder throws(CodingError.Encoding) in
            for index in value.indices {
                let k = value.keys[index]
                let v = value.values[index]
                try dictEncoder.encodeKey { keyEncoder throws(CodingError.Encoding) in
                    try keyEncoder.encode(k, using: kStrategy)
                } valueEncoder: { valueEncoder throws(CodingError.Encoding) in
                    try valueEncoder.encode(v, using: vStrategy)
                }
            }
        }
    }

    @_optimize(size)
    public func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> [KeyStrategy.Value: ValueStrategy.Value] {
        try decoder.decodeDictionary { dictDecoder throws(CodingError.Decoding) in
            var result = [KeyStrategy.Value: ValueStrategy.Value]()

            var key: KeyStrategy.Value? = nil
            try dictDecoder.decodeEachKey { keyDecoder throws(CodingError.Decoding) in
                key = try keyDecoder.decode(using: keyStrategy)
            } andValue: { valueDecoder throws(CodingError.Decoding) in
                let value = try valueDecoder.decode(using: valueStrategy)
                if result.index(forKey: key!) == nil {
                    result[key!] = value
                }
            }

            return result
        }
    }
}

// MARK: - LosslessStringCodingStrategy

/// A strategy that encodes/decodes a value as a string using its
/// `LosslessStringConvertible` conformance. It encodes via
/// `description` and decodes via `init?(_ description:)`:
///
///     @CodableBy(.losslessStringConversion)
///     let port: UInt16
///     // Encodes as: "8080"
///
///     @CodableBy([.losslessStringConversion : .pass])
///     let lookup: [Int:String]
///     // Encodes as: {"42": "answer", "7": "lucky"}
///
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct LosslessStringCodingStrategy<Value: LosslessStringConvertible>: CommonCodingStrategy, JSONCodingStrategy {
    @inlinable @inline(__always)
    public init() {}

    @_optimize(size)
    public func encode(_ value: borrowing Value, to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeString(value.description)
    }

    @_optimize(size)
    public func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> Value {
        let string = try decoder.decode(String.self)
        guard let value = Value(string) else {
#if hasFeature(Embedded)
            throw CodingError.dataCorrupted(debugDescription: "Failed to convert string via LosslessStringConvertible")
#else
            throw CodingError.dataCorrupted(debugDescription: "Failed to convert '\(string)' to \(Value.self) via LosslessStringConvertible")
#endif
        }
        return value
    }
}

// MARK: - Convenience static members

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CommonCodingStrategy {
    /// Apply an inner strategy element-wise to an array.
    /// The `@CodableBy` macro expands `[]` array literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func array<S: CommonCodingStrategy>(_ elementStrategy: S) -> ArrayElementCodingStrategy<S> where Self == ArrayElementCodingStrategy<S> {
        .init(elementStrategy)
    }

    /// Encode a sequence of pairs as a dictionary, with separate strategies for keys and values.
    /// The `@CodableBy` macro expands `[:]` dictionary literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryPairsCodingStrategy<K, V> where Self == DictionaryPairsCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Encode/decode a `Dictionary` with separate strategies for keys and values.
    /// The `@CodableBy` macro expands `[:]` dictionary literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryCodingStrategy<K, V> where Self == DictionaryCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Use the value's own `CommonCodable` conformance (the identity/passthrough strategy).
    /// The `@CodableBy` macro expands  the more convenient `.pass` token to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func passthrough<T: CommonEncodable & CommonDecodable>() -> PassthroughCodingStrategy<T> where Self == PassthroughCodingStrategy<T> {
        .init()
    }

    /// Encode/decode a value as a string using `LosslessStringConvertible`.
    /// The `@CodableBy` macro expands  the more convenient `.losslessStringConversion` token to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func losslessStringConversion<T: LosslessStringConvertible>() -> LosslessStringCodingStrategy<T> where Self == LosslessStringCodingStrategy<T> {
        .init()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CommonEncodingStrategy {
    /// Apply an inner strategy element-wise to an array.
    /// The `@EncodableBy` macro expands `[]` array literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func array<S: CommonEncodingStrategy>(_ elementStrategy: S) -> ArrayElementCodingStrategy<S> where Self == ArrayElementCodingStrategy<S> {
        .init(elementStrategy)
    }

    /// Encode a sequence of pairs as a dictionary, with separate strategies for keys and values.
    /// The `@EncodableBy` macro expands `[:]` dictionary literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryPairsCodingStrategy<K, V> where Self == DictionaryPairsCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Encode/decode a `Dictionary` with separate strategies for keys and values.
    /// The `@EncodableBy` macro expands `[:]` dictionary literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryCodingStrategy<K, V> where Self == DictionaryCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Use the value's own `CommonCodable` conformance (the identity/passthrough strategy).
    /// The `@EncodableBy` macro expands  the more convenient `.pass` token to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func passthrough<T: CommonEncodable & CommonDecodable>() -> PassthroughCodingStrategy<T> where Self == PassthroughCodingStrategy<T> {
        .init()
    }

    /// Encode/decode a value as a string using `LosslessStringConvertible`.
    /// The `@EncodableBy` macro expands  the more convenient `.losslessStringConversion` token to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func losslessStringConversion<T: LosslessStringConvertible>() -> LosslessStringCodingStrategy<T> where Self == LosslessStringCodingStrategy<T> {
        .init()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CommonDecodingStrategy {
    /// Apply an inner strategy element-wise to an array.
    /// The `@DecodableBy` macro expands `[]` array literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func array<S: CommonEncodingStrategy>(_ elementStrategy: S) -> ArrayElementCodingStrategy<S> where Self == ArrayElementCodingStrategy<S> {
        .init(elementStrategy)
    }

    /// Encode a sequence of pairs as a dictionary, with separate strategies for keys and values.
    /// The `@DecodableBy` macro expands `[:]` dictionary literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryPairsCodingStrategy<K, V> where Self == DictionaryPairsCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Encode/decode a `Dictionary` with separate strategies for keys and values.
    /// The `@DecodableBy` macro expands `[:]` dictionary literal syntax to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryCodingStrategy<K, V> where Self == DictionaryCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Use the value's own `CommonCodable` conformance (the identity/passthrough strategy).
    /// The `@DecodableBy` macro expands  the more convenient `.pass` token to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func passthrough<T: CommonEncodable & CommonDecodable>() -> PassthroughCodingStrategy<T> where Self == PassthroughCodingStrategy<T> {
        .init()
    }

    /// Encode/decode a value as a string using `LosslessStringConvertible`.
    /// The `@DecodableBy` macro expands  the more convenient `.losslessStringConversion` token to this strategy.
    @_alwaysEmitIntoClient @inline(__always)
    public static func losslessStringConversion<T: LosslessStringConvertible>() -> LosslessStringCodingStrategy<T> where Self == LosslessStringCodingStrategy<T> {
        .init()
    }
}

// MARK: - JSON Strategy Convenience (mirrors Common* extensions)

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONCodingStrategy {
    /// Apply an inner strategy element-wise to an array.
    @_alwaysEmitIntoClient @inline(__always)
    public static func array<S: CommonCodingStrategy>(_ elementStrategy: S) -> ArrayElementCodingStrategy<S> where Self == ArrayElementCodingStrategy<S> {
        .init(elementStrategy)
    }

    /// Encode a sequence of pairs as a dictionary, with separate strategies for keys and values.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryPairsCodingStrategy<K, V> where Self == DictionaryPairsCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Encode/decode a `Dictionary` with separate strategies for keys and values.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryCodingStrategy<K, V> where Self == DictionaryCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Use the value's own `CommonCodable` conformance (the identity/passthrough strategy).
    @_alwaysEmitIntoClient @inline(__always)
    public static func passthrough<T: CommonEncodable & CommonDecodable>() -> PassthroughCodingStrategy<T> where Self == PassthroughCodingStrategy<T> {
        .init()
    }

    /// Encode/decode a value as a string using `LosslessStringConvertible`.
    @_alwaysEmitIntoClient @inline(__always)
    public static func losslessStringConversion<T: LosslessStringConvertible>() -> LosslessStringCodingStrategy<T> where Self == LosslessStringCodingStrategy<T> {
        .init()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONEncodingStrategy {
    /// Apply an inner strategy element-wise to an array.
    @_alwaysEmitIntoClient @inline(__always)
    public static func array<S: CommonCodingStrategy>(_ elementStrategy: S) -> ArrayElementCodingStrategy<S> where Self == ArrayElementCodingStrategy<S> {
        .init(elementStrategy)
    }

    /// Encode a sequence of pairs as a dictionary, with separate strategies for keys and values.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryPairsCodingStrategy<K, V> where Self == DictionaryPairsCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Encode/decode a `Dictionary` with separate strategies for keys and values.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryCodingStrategy<K, V> where Self == DictionaryCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Use the value's own `CommonCodable` conformance (the identity/passthrough strategy).
    @_alwaysEmitIntoClient @inline(__always)
    public static func passthrough<T: CommonEncodable & CommonDecodable>() -> PassthroughCodingStrategy<T> where Self == PassthroughCodingStrategy<T> {
        .init()
    }

    /// Encode/decode a value as a string using `LosslessStringConvertible`.
    @_alwaysEmitIntoClient @inline(__always)
    public static func losslessStringConversion<T: LosslessStringConvertible>() -> LosslessStringCodingStrategy<T> where Self == LosslessStringCodingStrategy<T> {
        .init()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDecodingStrategy {
    /// Apply an inner strategy element-wise to an array.
    @_alwaysEmitIntoClient @inline(__always)
    public static func array<S: CommonCodingStrategy>(_ elementStrategy: S) -> ArrayElementCodingStrategy<S> where Self == ArrayElementCodingStrategy<S> {
        .init(elementStrategy)
    }

    /// Encode a sequence of pairs as a dictionary, with separate strategies for keys and values.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryPairsCodingStrategy<K, V> where Self == DictionaryPairsCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Encode/decode a `Dictionary` with separate strategies for keys and values.
    @_alwaysEmitIntoClient @inline(__always)
    public static func dictionary<K: CommonCodingStrategy, V: CommonCodingStrategy>(key: K, value: V) -> DictionaryCodingStrategy<K, V> where Self == DictionaryCodingStrategy<K, V>, K.Value: Hashable & Copyable, V.Value: Copyable {
        .init(key: key, value: value)
    }

    /// Use the value's own `CommonCodable` conformance (the identity/passthrough strategy).
    @_alwaysEmitIntoClient @inline(__always)
    public static func passthrough<T: CommonEncodable & CommonDecodable>() -> PassthroughCodingStrategy<T> where Self == PassthroughCodingStrategy<T> {
        .init()
    }

    /// Encode/decode a value as a string using `LosslessStringConvertible`.
    @_alwaysEmitIntoClient @inline(__always)
    public static func losslessStringConversion<T: LosslessStringConvertible>() -> LosslessStringCodingStrategy<T> where Self == LosslessStringCodingStrategy<T> {
        .init()
    }
}

