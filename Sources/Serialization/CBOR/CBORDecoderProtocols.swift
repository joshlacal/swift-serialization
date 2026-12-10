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

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias CBORCodable = CBOREncodable & CBORDecodable

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias CBORCodableWithContext = CBOREncodableWithContext & CBORDecodableWithContext

/// Types that can be decoded from CBOR.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORDecodable: ~Copyable {
    static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self

    static func decode(from decoder: inout CBORParserDecoder) throws(CodingError.Decoding) -> Self

    /// Internal hook allowing `[UInt8]` to decode natively from a major-2 byte string (`bstr`)
    /// even in generic `[Element]` contexts and Embedded Swift without `[Self]: Copyable`.
    static func _decodeCBORByteArray<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> [UInt8]?

    /// Internal hook allowing `InlineArray<N, UInt8>` to decode natively from a major-2 byte string (`bstr`).
    static func _decodeCBORInlineByteArray<let count: Int, D: CBORDecoderProtocol & ~Escapable>(
        from decoder: inout D,
        _: InlineArray<count, Self>.Type
    ) throws(CodingError.Decoding) -> InlineArray<count, Self>?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORDecodable where Self: ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode(from decoder: inout CBORParserDecoder) throws(CodingError.Decoding) -> Self {
        try _decodeFromGenericCBORDecoder(from: &decoder)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @usableFromInline
    internal static func _decodeFromGenericCBORDecoder<D: CBORDecoderProtocol & ~Escapable>(
        from decoder: inout D
    ) throws(CodingError.Decoding) -> Self {
        try Self.decode(from: &decoder)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public static func _decodeCBORByteArray<D: CBORDecoderProtocol & ~Escapable>(
        from decoder: inout D
    ) throws(CodingError.Decoding) -> [UInt8]? {
        nil
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public static func _decodeCBORInlineByteArray<let count: Int, D: CBORDecoderProtocol & ~Escapable>(
        from decoder: inout D,
        _: InlineArray<count, Self>.Type
    ) throws(CodingError.Decoding) -> InlineArray<count, Self>? {
        nil
    }
}

/// Types that can be decoded from CBOR with a context.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORDecodableWithContext: ~Copyable {
    associatedtype CBORDecodingContext: ~Copyable & ~Escapable
    @_lifetime(decoder: copy decoder)
    static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D, context: inout CBORDecodingContext) throws(CodingError.Decoding) -> Self
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORDecodableWithContext where Self: ~Copyable, CBORDecodingContext: Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(decoder: copy decoder)
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D, context: CBORDecodingContext) throws(CodingError.Decoding) -> Self {
        var mutableContext = context
        return try Self.decode(from: &decoder, context: &mutableContext)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORDecodingStrategy {
    associatedtype Value: ~Copyable
    func decode(from decoder: inout some (CBORDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> Value
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORCodingStrategy: CBOREncodingStrategy & CBORDecodingStrategy {}

/// Raw-byte field lookup protocol alias for macro-generated CBOR decoding fields.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias _CBORRawKeyDecodingField = _RawKeyDecodingField

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBOROptimizedDecodingField: StaticStringDecodingField, ~Escapable where Self.UTF8SpanComparator == DecodingFieldUTF8SpanRawByteEquivalanceComparator {}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBOROptimizedCodingField: CBOROptimizedDecodingField, CBOROptimizedEncodingField, ~Escapable {}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORFieldDecoder: CommonFieldDecoder & ~Escapable {
    @inlinable
    func decode<T: DecodingField>(_: T.Type) throws(CodingError.Decoding) -> T

    @inlinable
    func matches(_ field: some DecodingField) -> Bool

    @_alwaysEmitIntoClient
    func matches(_ key: StaticString) -> Bool
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORDictionaryDecoder: CommonStructDecoder, CommonDictionaryDecoder & ~Escapable where
    FieldDecoder: CBORFieldDecoder & ~Escapable,
    KeyDecoder: CommonDecoder & ~Escapable,
    ValueDecoder: CBORDecoderProtocol & ~Escapable
{
    @_lifetime(self: copy self)
    mutating func decodeEachField(
        _ fieldDecoderClosure: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
        andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void
    ) throws(CodingError.Decoding)

    @_lifetime(self: copy self)
    mutating func decodeEachKeyAndValue(
        _ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Bool
    ) throws(CodingError.Decoding)

    @_lifetime(self: copy self)
    mutating func decodeKeyAndValue(
        _ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Void
    ) throws(CodingError.Decoding) -> Bool

    @_lifetime(self: copy self)
    mutating func withWrappingDecoder<T>(
        _ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func withWrappingDecoderSkippingPeekedField<T>(
        _ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func peekField<T: ~Copyable>(
        key: StaticString,
        decodeValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T?

    var sizeHint: Int? { get }
    var codingPath: CodingPath { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension CBORDictionaryDecoder where Self: ~Escapable {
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

    var sizeHint: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORArrayDecoder: CommonArrayDecoder & ~Escapable where ElementDecoder: CBORDecoderProtocol & ~Escapable {
    @_lifetime(self: copy self)
    mutating func decodeNext<T: ~Copyable>(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T?

    @_lifetime(self: copy self)
    mutating func decodeEachElement(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding)

    var sizeHint: Int? { get }
    var codingPath: CodingPath { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORArrayDecoder where Self: ~Escapable {
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func decodeNext<T: CBORDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T? {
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
    public mutating func decodeRequiredNext<T: CBORDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T {
        return try decodeRequiredNext { elementDecoder throws(CodingError.Decoding) in
            try elementDecoder.decode(t)
        }
    }

    public var sizeHint: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORDecodingVisitor: DecodingBoolVisitor, DecodingNumberVisitor, DecodingStringVisitor, DecodingBytesVisitor, ~Copyable, ~Escapable {
    @_lifetime(decoder: copy decoder)
    func visit(decoder: inout some CBORDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> DecodedValue
    @_lifetime(decoder: copy decoder)
    func visit(decoder: inout some CBORArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> DecodedValue
    @_lifetime(decoder: copy decoder)
    func visitTag(_ tag: UInt64, decoder: inout some CBORDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> DecodedValue

    func visitNone() throws(CodingError.Decoding) -> DecodedValue
    func visitUndefined() throws(CodingError.Decoding) -> DecodedValue
    func visitSimple(_ value: UInt8) throws(CodingError.Decoding) -> DecodedValue
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension CBORDecodingVisitor where Self: ~Copyable & ~Escapable {
    @_optimize(size)
    @_lifetime(decoder: copy decoder)
    func visitTag(_ tag: UInt64, decoder: inout some CBORDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> DecodedValue {
        throw CodingError.unsupportedDecodingType("CBOR tag \(tag)")
    }

    @_optimize(size)
    func visitUndefined() throws(CodingError.Decoding) -> DecodedValue {
        throw CodingError.unsupportedDecodingType("CBOR undefined")
    }

    @_optimize(size)
    func visitSimple(_ value: UInt8) throws(CodingError.Decoding) -> DecodedValue {
        throw CodingError.unsupportedDecodingType("CBOR simple(\(value))")
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CBORDecoderProtocol: CommonDecoder & ~Escapable where
    StructDecoder: CBORDictionaryDecoder & ~Escapable,
    ArrayDecoder: CBORArrayDecoder & ~Escapable,
    FieldDecoder: CBORFieldDecoder & ~Escapable
{
    @_lifetime(self: copy self)
    mutating func decodeStruct<T: ~Copyable>(_ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decodeArray<T: ~Copyable>(_ closure: (inout ArrayDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decodeEnumCase<T: ~Copyable>(
        _ caseDecoder: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
        associatedValues valueDecoder: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decode<Key: CodingStringKeyRepresentable, Value: CBORDecodable>(_: [Key: Value].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Key: Value]

    @_lifetime(self: copy self)
    mutating func decode<Element: CBORDecodable>(_: [Element].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Element]

    @_lifetime(self: copy self)
    mutating func decodeCBORInlineArray<let count: Int, Element: CBORDecodable & ~Copyable>(_: InlineArray<count, Element>.Type) throws(CodingError.Decoding) -> InlineArray<count, Element>

    @_lifetime(self: copy self)
    mutating func decode<Element: CBORDecodableWithContext>(_: [Element].Type, context: inout Element.CBORDecodingContext, sizeHint: Int) throws(CodingError.Decoding) -> [Element]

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
    mutating func decodeNil() throws(CodingError.Decoding) -> Bool

    @_lifetime(self: copy self)
    mutating func decodeOptional(_ closure: (inout Self) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding)

    @_lifetime(self: copy self)
    mutating func decodeTag<T: ~Copyable>(
        _ closure: (UInt64, inout Self) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decodeAny<V: CBORDecodingVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue

    @_lifetime(self: copy self)
    mutating func decodeCBORPrimitive() throws(CodingError.Decoding) -> CBORPrimitive

    @_lifetime(self: copy self)
    mutating func withRawCBORBytes<T: ~Copyable>(
        _ body: (Span<UInt8>) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decodeRawCBORBytes() throws(CodingError.Decoding) -> [UInt8]

    @_lifetime(self: copy self)
    mutating func tryDecode<T: ~Copyable>(
        _ closure: (inout Self) throws(CodingError.Decoding) -> T
    ) -> Result<T, CodingError.Decoding>

    @_lifetime(self: copy self)
    mutating func decode<T: CBORDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decode<T: CBORDecodable & CommonDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T

    @_lifetime(self: copy self)
    mutating func decode<T: CommonDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T

#if !hasFeature(Embedded)
    @_disfavoredOverload
    @_lifetime(self: copy self)
    mutating func decode<T: Decodable>(_ t: T.Type) throws(CodingError.Decoding) -> T
#endif

    /// Whether `withRawCBORBytes` delivers one canonical DAG-CBOR item with no floats and only CID tags.
    var rawCBORBytesAreCanonicalDAGCBOR: Bool { get }

    var codingPath: CodingPath { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORDecoderProtocol where Self: ~Escapable {
    public var rawCBORBytesAreCanonicalDAGCBOR: Bool { false }

    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodableWithContext & ~Copyable>(with context: inout T.CBORDecodingContext) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self, context: &context)
    }

    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self)
    }

    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodable & ~Copyable>() throws(CodingError.Decoding) -> T {
        try self.decode(T.self)
    }

    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodableWithContext & ~Copyable>(_ type: T.Type, context: inout T.CBORDecodingContext) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self, context: &context)
    }

    @_lifetime(self: copy self)
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodableWithContext & ~Copyable>(_ type: T.Type, context: T.CBORDecodingContext) throws(CodingError.Decoding) -> T where T.CBORDecodingContext: Copyable {
        try T.decode(from: &self, context: context)
    }

    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func decode<S: CBORDecodingStrategy>(using strategy: S) throws(CodingError.Decoding) -> S.Value {
        try strategy.decode(from: &self)
    }

    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func decode<S: CBORDecodingStrategy>(_: S.Value.Type, using strategy: S) throws(CodingError.Decoding) -> S.Value {
        try strategy.decode(from: &self)
    }

    @_lifetime(self: copy self)
    @_optimize(size)
    @inlinable
    public mutating func decodeCBORInlineArray<let count: Int, Element: CBORDecodable & ~Copyable>(_: InlineArray<count, Element>.Type) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        if let specialized = try Element._decodeCBORInlineByteArray(from: &self, InlineArray<count, Element>.self) {
            return specialized
        }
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
    public mutating func decodeRawCBORBytes() throws(CodingError.Decoding) -> [UInt8] {
        try self.withRawCBORBytes { span throws(CodingError.Decoding) in
            span.withUnsafeBufferPointer { buf in
                Array(buf)
            }
        }
    }
}

// MARK: - Primitive Type Adoptions

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Bool: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int8: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int16: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int32: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int64: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int128: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@usableFromInline
internal struct _CBORByteArrayVisitor: DecodingBytesVisitor {
    @usableFromInline typealias DecodedValue = [UInt8]
    @inlinable internal init() {}
    @inlinable internal func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        span.withUnsafeBytes { Array($0) }
    }
    @inlinable internal func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] {
        array
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt8: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public static func _decodeCBORByteArray<D: CBORDecoderProtocol & ~Escapable>(
        from decoder: inout D
    ) throws(CodingError.Decoding) -> [UInt8]? {
        try decoder.decodeBytes(visitor: _CBORByteArrayVisitor())
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public static func _decodeCBORInlineByteArray<let count: Int, D: CBORDecoderProtocol & ~Escapable>(
        from decoder: inout D,
        _: InlineArray<count, UInt8>.Type
    ) throws(CodingError.Decoding) -> InlineArray<count, UInt8>? {
        guard let bytes = try Self._decodeCBORByteArray(from: &decoder) else { return nil }
        guard bytes.count == count else {
            throw CodingError.dataCorrupted(
                at: decoder.codingPath,
                debugDescription: "CBOR byte string length mismatch for InlineArray<\(count), UInt8>: got \(bytes.count)"
            )
        }
        return InlineArray<count, UInt8> { idx in bytes[idx] }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt16: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt32: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt64: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt128: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Float: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Double: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Optional: CBORDecodable where Wrapped: CBORDecodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        var result: Exclusive<Wrapped>? = nil
        try decoder.decodeOptional { valueDecoder throws(CodingError.Decoding) in
            result = Exclusive(try valueDecoder.decode(Wrapped.self))
        }
        return result?.take()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Array: CBORDecodable where Element: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self, sizeHint: 0)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Dictionary: CBORDecodable where Key: CodingStringKeyRepresentable, Value: CBORDecodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decode(Self.self, sizeHint: 0)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension RawRepresentable where Self: CBORDecodable, RawValue: CBORDecodable {
    @_alwaysEmitIntoClient
    @inlinable
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        let rawValue = try decoder.decode(RawValue.self)
        guard let result = Self(rawValue: rawValue) else {
            throw CodingError.dataCorrupted(debugDescription: "Invalid raw value \(rawValue) for type \(Self.self)")
        }
        return result
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension InlineArray: CBORDecodable where Element: CBORDecodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode(from decoder: inout some (CBORDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        try decoder.decodeCBORInlineArray(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Range: CBORDecodable where Bound: CBORDecodable {
    @_optimize(size)
    public static func decode(from decoder: inout some (CBORDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> Range {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            try _decodeRangeFromArray(&arrayDecoder) { d throws(CodingError.Decoding) in
                try d.decodeNext(Bound.self)
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension PartialRangeUpTo: CBORDecodable where Bound: CBORDecodable {
    @_optimize(size)
    public static func decode(from decoder: inout some (CBORDecoderProtocol & ~Escapable)) throws(CodingError.Decoding) -> PartialRangeUpTo {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            try _decodePartialRangeUpToFromArray(&arrayDecoder) { d throws(CodingError.Decoding) in
                try d.decodeNext(Bound.self)
            }
        }
    }
}
