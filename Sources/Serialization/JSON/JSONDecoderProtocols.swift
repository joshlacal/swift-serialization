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

// MARK: - JSON Decoding Context Design

/// Types that can be decoded from JSON.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONDecodable: ~Copyable {
    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self

    static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Self
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDecodable where Self: ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Self {
        try _decodeFromGenericDecoder(from: &decoder)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @usableFromInline
    internal static func _decodeFromGenericDecoder<D: JSONDecoderProtocol & ~Escapable>(
        from decoder: inout D
    ) throws(CodingError.Decoding) -> Self {
        try Self.decode(from: &decoder)
    }
}

/// Types that can be decoded from JSON with a context.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONDecodableWithContext: ~Copyable {
    associatedtype JSONDecodingContext: ~Copyable & ~Escapable
    @_lifetime(decoder: copy decoder)
    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D, context: inout JSONDecodingContext) throws(CodingError.Decoding) -> Self
}

// Convenience for Copyable contexts - allows static member syntax
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDecodableWithContext where Self: ~Copyable, JSONDecodingContext: Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(decoder: copy decoder)
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D, context: JSONDecodingContext) throws(CodingError.Decoding) -> Self {
        var mutableContext = context
        return try Self.decode(from: &decoder, context: &mutableContext)
    }
}

// NOTE: JSON-specific today; open question whether this belongs in the format-agnostic Common protocols.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONFieldDecoder: CommonFieldDecoder & ~Escapable {
    @inlinable
    func decode<T: DecodingField>(_: T.Type) throws(CodingError.Decoding) -> T
    
    @inlinable
    func matches(_ field: some DecodingField) -> Bool
    
    @_alwaysEmitIntoClient
    func matches(_ key: StaticString) -> Bool
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONDictionaryDecoder: CommonStructDecoder, CommonDictionaryDecoder & ~Escapable where
    FieldDecoder: JSONFieldDecoder & ~Escapable,
    KeyDecoder: CommonDecoder & ~Escapable,
    ValueDecoder: JSONDecoderProtocol & ~Escapable
{
    @_lifetime(self: copy self)
    mutating func decodeExpectedOrderField(required: Bool, matchingClosure: (UTF8Span) -> Bool, optimizedSafeStringKey: JSONSafeStringKey?, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool
    
    @_lifetime(self: copy self)
    mutating func decodeEachField(_ fieldDecoderClosure: (inout FieldDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding)
        
    @_lifetime(self: copy self)
    mutating func decodeEachKeyAndValue(_ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Bool) throws(CodingError.Decoding)

    @_lifetime(self: copy self)
    mutating func decodeKeyAndValue(_ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool

    @_lifetime(self: copy self)
    mutating func withWrappingDecoder<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T

    /// Wraps the remaining fields of this object in a `ValueDecoder` (like
    /// ``withWrappingDecoder(_:)``), skipping the single field most recently matched by
    /// ``peekField(key:decodeValue:)`` so the inner decoder does not re-scan or re-match
    /// the discriminator.
    ///
    /// Use this when the inner decoder ignores the peeked discriminator (for example,
    /// typed union members that already dispatched on `"$type"`). Callers that require
    /// the discriminator to remain visible (such as unknown-type fallbacks or
    /// `withRawJSONBytes`) must use ``withWrappingDecoder(_:)``.
    @_lifetime(self: copy self)
    mutating func withWrappingDecoderSkippingPeekedField<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T

    /// Scans top-level keys of the current object for a field matching `key`,
    /// skipping non-matching values without allocating intermediate trees.
    ///
    /// When `key` is found, `valueDecoderClosure` decodes its value and the
    /// decoder is restored to the start of the object so subsequent decoding
    /// (such as ``withWrappingDecoder(_:)``) reads the full object.
    ///
    /// - Parameters:
    ///   - key: The exact top-level field name to locate (for example, `"$type"`).
    ///   - valueDecoderClosure: Closure invoked with a decoder positioned at the matched field's value.
    /// - Returns: The decoded value returned by `valueDecoderClosure`, or `nil` if `key` is not present.
    @_lifetime(self: copy self)
    mutating func peekField<T: ~Copyable>(
        key: StaticString,
        decodeValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T?

    func prepareIntermediateValueStorage() -> JSONIntermediateKeyValueStorage
    
    var sizeHint: Int? { get }
    
    var codingPath: CodingPath { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension JSONDictionaryDecoder where Self: ~Escapable {
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    mutating func decodeExpectedOrderField<Field: DecodingField>(_ field: Field, inOrder: inout Bool, required: Bool = true, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
        guard inOrder else { return }
        inOrder = try self.decodeExpectedOrderField(required: required, matchingClosure: { span in field.matches(span) }, optimizedSafeStringKey: nil, andValue: valueDecoderClosure)
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    mutating func decodeExpectedOrderField<Field: JSONOptimizedDecodingField>(_ field: Field, inOrder: inout Bool, required: Bool = true, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
        guard inOrder else { return }
        inOrder = try self.decodeExpectedOrderField(required: required, matchingClosure: { _ in false }, optimizedSafeStringKey: field.safeStringKey, andValue: valueDecoderClosure)
    }

    @_lifetime(self: copy self)
    mutating func decodeEachKeyAndValue(_ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
        try self.decodeEachKeyAndValue { key, valueDecoder throws(CodingError.Decoding) in
            try closure(key, &valueDecoder)
            return false
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    mutating func withWrappingDecoderSkippingPeekedField<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        try self.withWrappingDecoder(closure)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDictionaryDecoder where Self: ~Escapable {
    public var sizeHint: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONArrayDecoder: CommonArrayDecoder & ~Escapable where ElementDecoder: JSONDecoderProtocol & ~Escapable {    
    @_lifetime(self: copy self)
    mutating func decodeNext<T: ~Copyable>(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T?
    
    @_lifetime(self: copy self)
    mutating func decodeEachElement(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding)
    
    var sizeHint: Int? { get }
    
    var codingPath: CodingPath { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONArrayDecoder where Self: ~Escapable {
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func decodeNext<T: JSONDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T? {
        try self.decodeNext { elementDecoder throws(CodingError.Decoding) in
            try elementDecoder.decode(t)
        }
    }
    
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func decodeRequiredNext<T: ~Copyable>(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        guard let result = try self.decodeNext(closure) else {
            throw CodingError.valueNotFound(expectedType: T.self, at: self.codingPath)
        }
        return result
    }
    
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func decodeRequiredNext<T: JSONDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T {
        return try decodeRequiredNext { elementDecoder throws(CodingError.Decoding) in
            try elementDecoder.decode(t)
        }
    }

    public var sizeHint: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONDecoderProtocol: CommonDecoder & ~Escapable where
    StructDecoder: JSONDictionaryDecoder & ~Escapable,
    ArrayDecoder: JSONArrayDecoder & ~Escapable,
    FieldDecoder: JSONFieldDecoder & ~Escapable
{    
    // MARK: - Structural Decoding
    
    @_lifetime(self: copy self)
    mutating func decodeStruct<T: ~Copyable>(_ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T
    
    @_lifetime(self: copy self)
    mutating func decodeArray<T: ~Copyable>(_ closure: (inout ArrayDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T
    
    // MARK: - Enum Decoding

    /// Decodes an enum case from `{"caseName":{...}}` format using a two-phase callback pattern.
    ///
    /// The first closure decodes the case field/name. The second closure decodes the
    /// associated values.
    @_lifetime(self: copy self)
    mutating func decodeEnumCase<T: ~Copyable>(
        _ caseDecoder: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
        associatedValues valueDecoder: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T
    
    @_lifetime(self: copy self)
    mutating func decode<Key: CodingStringKeyRepresentable, Value: JSONDecodable>(_: [Key:Value].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Key:Value]
    
    @_lifetime(self: copy self)
    mutating func decode<Element: JSONDecodable>(_: [Element].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Element]

    @_lifetime(self: copy self)
    mutating func decodeJSONInlineArray<let count: Int, Element: JSONDecodable & ~Copyable>(_: InlineArray<count, Element>.Type) throws(CodingError.Decoding) -> InlineArray<count, Element>
    
    @_lifetime(self: copy self)
    mutating func decode<Element: JSONDecodableWithContext>(_: [Element].Type, context: inout Element.JSONDecodingContext, sizeHint: Int) throws(CodingError.Decoding) -> [Element]
    
    @_lifetime(self: copy self)
    mutating func decode(_: Bool.Type) throws(CodingError.Decoding) -> Bool
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Int.Type) throws(CodingError.Decoding) -> Int
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Int8.Type) throws(CodingError.Decoding) -> Int8
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Int16.Type) throws(CodingError.Decoding) -> Int16
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Int32.Type) throws(CodingError.Decoding) -> Int32
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Int64.Type) throws(CodingError.Decoding) -> Int64
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Int128.Type) throws(CodingError.Decoding) -> Int128
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: UInt.Type) throws(CodingError.Decoding) -> UInt
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: UInt8.Type) throws(CodingError.Decoding) -> UInt8
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: UInt16.Type) throws(CodingError.Decoding) -> UInt16
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: UInt32.Type) throws(CodingError.Decoding) -> UInt32
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: UInt64.Type) throws(CodingError.Decoding) -> UInt64
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: UInt128.Type) throws(CodingError.Decoding) -> UInt128
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Float.Type) throws(CodingError.Decoding) -> Float
    
    @_lifetime(self: copy self)
    mutating func decode(_ hint: Double.Type) throws(CodingError.Decoding) -> Double
    
    @_lifetime(self: copy self)
    mutating func decode(_: String.Type) throws(CodingError.Decoding) -> String
    
    @_lifetime(self: copy self)
    mutating func decodeString<V: DecodingStringVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue
    
    @_lifetime(self: copy self)
    mutating func decodeBytes<V: DecodingBytesVisitor>(visitor: V) throws(CodingError.Decoding) -> V.DecodedValue
    
    @_lifetime(self: copy self)
    mutating func decodeNumber() throws(CodingError.Decoding) -> JSONPrimitive.Number
    
    @_lifetime(self: copy self)
    mutating func decodeNil() throws(CodingError.Decoding) -> Bool
    
    @_lifetime(self: copy self)
    mutating func decodeOptional(_ closure: (inout Self) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding)
    
    @_lifetime(self: copy self)
    mutating func decodeAny<V: JSONDecodingVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue
    
    @_lifetime(self: copy self)
    mutating func decodeJSONPrimitive() throws(CodingError.Decoding) -> JSONPrimitive

    /// Validates and captures the next JSON value as a raw UTF-8 byte slice
    /// (trimmed of surrounding whitespace) without allocating an intermediate AST,
    /// passing a borrowed `Span<UInt8>` to `body`.
    ///
    /// When invoked on a wrapping decoder inside an already-opened object
    /// (`withWrappingDecoder`), the slice includes the opening `{` and closing `}`
    /// and leaves the enclosing dictionary decoder positioned at `}`.
    @_lifetime(self: copy self)
    mutating func withRawJSONBytes<T: ~Copyable>(
        _ body: (Span<UInt8>) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T

    /// Validates and captures the next JSON value as a raw UTF-8 `[UInt8]` slice
    /// (trimmed of surrounding whitespace) without allocating an intermediate AST.
    @_lifetime(self: copy self)
    mutating func decodeRawJSONBytes() throws(CodingError.Decoding) -> [UInt8]

    /// Runs `closure` against this decoder; if `closure` throws, restores the
    /// decoder's cursor and state to where it was before the call and returns
    /// `.failure`, allowing the caller to recover and re-parse or skip the value.
    @_lifetime(self: copy self)
    mutating func tryDecode<T: ~Copyable>(
        _ closure: (inout Self) throws(CodingError.Decoding) -> T
    ) -> Result<T, CodingError.Decoding>
    
    // NOTE: Kept deliberately. For this to work, both the `JSONDecodable & CommonDecodable` and `CommonDecodable` overloads need to be in the SAME place (as requirements, and on the concrete type). It doesn't work if the former is in an extension on just `JSONDecoderProtocol` alone.
    @_lifetime(self: copy self)
    mutating func decode<T: JSONDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T
    
    @_lifetime(self: copy self)
    mutating func decode<T: JSONDecodable & CommonDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T
    
    @_lifetime(self: copy self)
    mutating func decode<T: CommonDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T
    
#if !hasFeature(Embedded)
    @_disfavoredOverload
    @_lifetime(self: copy self)
    mutating func decode<T: Decodable>(_ t: T.Type) throws(CodingError.Decoding) -> T
#endif
    
    var codingPath: CodingPath { get }
}

// MARK: - Convenience Extensions

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDecoderProtocol where Self: ~Escapable {
    /// Convenience: decode a value using the provided context.
    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: JSONDecodableWithContext & ~Copyable>(with context: inout T.JSONDecodingContext) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self, context: &context)
    }
    
    /// Convenience: decode a JSONDecodable type using its default implementation.
    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: JSONDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self)
    }
    
    /// Convenience: decode a JSONDecodable type using its default implementation, using return value type inference to determine the decodable type
    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: JSONDecodable & ~Copyable>() throws(CodingError.Decoding) -> T {
        try self.decode(T.self)
    }
    
    /// Convenience: decode using an explicit context (inout version for stateful contexts).
    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: JSONDecodableWithContext & ~Copyable>(_ type: T.Type, context: inout T.JSONDecodingContext) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self, context: &context)
    }
    
    /// Convenience: decode using an explicit context (copyable version for static member syntax).
    /// This enables clean syntax: `decoder.decode(Date.self, context: .iso8601)`
    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: JSONDecodableWithContext & ~Copyable>(_ type: T.Type, context: T.JSONDecodingContext) throws(CodingError.Decoding) -> T where T.JSONDecodingContext: Copyable {
        try T.decode(from: &self, context: context)
    }

    @_lifetime(self: copy self)
    @_optimize(size)
    @inlinable
    public mutating func decodeJSONInlineArray<let count: Int, Element: JSONDecodable & ~Copyable>(_: InlineArray<count, Element>.Type) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        if count == 0 {
            try self.decodeArray { arrayDecoder throws(CodingError.Decoding) in
                try arrayDecoder.decodeEachElement { _ throws(CodingError.Decoding) in
                    try _throwInlineArrayTooManyElements(expected: 0)
                }
            }
            return InlineArray<count, Element>({ _ in preconditionFailure() })
        }
        return try InlineArray<count, Element>(initializingWith: { outputSpan throws(CodingError.Decoding) in
            try self.decodeArray { arrayDecoder throws(CodingError.Decoding) in
                try arrayDecoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
                    if _slowPath(outputSpan.freeCapacity == 0) {
                        try _throwInlineArrayTooManyElements(expected: count)
                    }
                    let element = try elementDecoder.decode(Element.self)
                    outputSpan.append(element)
                }
                if _slowPath(outputSpan.count != count) {
                    try _throwInlineArrayTooFewElements(expected: count, actual: outputSpan.count)
                }
            }
        })
    }

    @_lifetime(self: copy self)
    @inlinable
    public mutating func decodeRawJSONBytes() throws(CodingError.Decoding) -> [UInt8] {
        try self.withRawJSONBytes { span throws(CodingError.Decoding) in
            span.withUnsafeBufferPointer { buf in
                Array(buf)
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONDecodingVisitor: DecodingBoolVisitor, DecodingNumberVisitor, DecodingStringVisitor, ~Copyable, ~Escapable {
    @_lifetime(decoder: copy decoder)
    func visit(decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> DecodedValue
    @_lifetime(decoder: copy decoder)
    func visit(decoder: inout some JSONArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> DecodedValue

    // NOTE: open API question: should these live in a JSON-specific refinement of DecodingNumberVisitor?
    var prefersArbitraryPrecisionNumbers: Bool { get }
    func visitArbitraryPrecisionNumber(_ span: UTF8Span) throws(CodingError.Decoding) -> DecodedValue
    func visitArbitraryPrecisionNumber(_ string: String) throws(CodingError.Decoding) -> DecodedValue

    func visitNone() throws(CodingError.Decoding) -> DecodedValue
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDecodingVisitor where Self: ~Copyable & ~Escapable {
    var prefersArbitraryPrecisionNumbers: Bool { false }
}

// MARK: Primitive type adoptions:

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Bool: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int8: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int16: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int32: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int64: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int128: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt8: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt16: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt32: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt64: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt128: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Float: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Double: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Optional: JSONDecodable where Wrapped: JSONDecodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        var result: Exclusive<Wrapped>? = nil
        try decoder.decodeOptional { valueDecoder throws(CodingError.Decoding) in
            result = Exclusive(try valueDecoder.decode(Wrapped.self))
        }
        return result?.take()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Array: JSONDecodable where Element: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self, sizeHint: 0)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Dictionary: JSONDecodable where Key: CodingStringKeyRepresentable, Value: JSONDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self, sizeHint: 0)
    }
}

// MARK: RawRepresentable extension

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension RawRepresentable where Self: JSONDecodable, RawValue: JSONDecodable {
    @_alwaysEmitIntoClient
    @inlinable
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        let rawValue = try decoder.decode(RawValue.self)
        guard let result = Self(rawValue: rawValue) else {
            throw CodingError.dataCorrupted(debugDescription: "Invalid raw value \(rawValue) for type \(Self.self)")
        }
        return result
    }
}

// MARK: stdlib adoptions

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@usableFromInline
@inline(never)
@_optimize(size)
internal func _throwInlineArrayTooManyElements(expected: Int) throws(CodingError.Decoding) -> Never {
    throw CodingError.dataCorrupted(debugDescription: "Expected exactly \(expected) elements for InlineArray but found more")
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@usableFromInline
@inline(never)
@_optimize(size)
internal func _throwInlineArrayTooFewElements(expected: Int, actual: Int) throws(CodingError.Decoding) -> Never {
    throw CodingError.dataCorrupted(debugDescription: "Expected exactly \(expected) elements for InlineArray but found \(actual)")
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension InlineArray: JSONDecodable where Element: JSONDecodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode(from decoder: inout some (JSONDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        try decoder.decodeJSONInlineArray(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Range: JSONDecodable where Bound: JSONDecodable {
    @_optimize(size)
    public static func decode(from decoder: inout some (JSONDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> Range {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            let lowerBound = try arrayDecoder.decodeRequiredNext(Bound.self)
            let upperBound = try arrayDecoder.decodeRequiredNext(Bound.self)
            
            guard lowerBound <= upperBound else {
                throw CodingError.dataCorrupted(
                  debugDescription: "Cannot initialize \(Range.self) with a lowerBound (\(lowerBound)) greater than upperBound (\(upperBound))"
                )
            }
            return self.init(uncheckedBounds: (lower: lowerBound, upper: upperBound))
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension PartialRangeUpTo: JSONDecodable where Bound: JSONDecodable {
    @_optimize(size)
    public static func decode(from decoder: inout some (JSONDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> PartialRangeUpTo {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            let upperBound = try arrayDecoder.decodeRequiredNext(Bound.self)
            return .init(upperBound)
        }
    }
}

// NOTE: ClosedRange / PartialRangeFrom / PartialRangeThrough conformances are not provided yet.

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct JSONSafeStringKey {
    public let string: StaticString
    
    @inline(__always)
    @_alwaysEmitIntoClient
    init(_ string: StaticString) {
        // NOTE: An unescaped-quote check was meant to constant-fold per literal but stops folding beyond ~9 characters,
        // so it is disabled. Keys must therefore be JSON-safe by construction (callers pass generated literals).
//        if Self.containsUnescapedQuote(string) {
//            preconditionFailure("Unsafe JSON key")
//        }
        self.string = string
    }
    
//    @inline(__always)
//    @_alwaysEmitIntoClient
//    static func containsUnescapedQuote(_ string: StaticString) -> Bool {
//        let utf8Start = string.utf8Start
//        let count = string.utf8CodeUnitCount
//        
//        var i = 0
//        while i < count {
//            let byte = utf8Start[i]
//            
//            // Check if we found a quote
//            if byte == UInt8(ascii: "\"") {
//                // Count preceding backslashes
//                var backslashCount = 0
//                var j = i - 1
//                while j >= 0 && utf8Start[j] == UInt8(ascii: "\\") {
//                    backslashCount += 1
//                    j -= 1
//                }
//                
//                // If even number of backslashes (including 0), the quote is unescaped
//                if backslashCount % 2 == 0 {
//                    return true
//                }
//            }
//            
//            i += 1
//        }
//        
//        return false
//    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONOptimizedDecodingField: StaticStringDecodingField, ~Escapable where Self.UTF8SpanComparator == DecodingFieldUTF8SpanRawByteEquivalanceComparator {
    var safeStringKey: JSONSafeStringKey { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension JSONOptimizedDecodingField where Self: ~Escapable {
    @inline(__always)
    @_alwaysEmitIntoClient
    var safeStringKey: JSONSafeStringKey {
        .init(self.staticString)
    }
}
