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

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias CommonCodable = CommonEncodable & CommonDecodable

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias JSONCodable = JSONEncodable & JSONDecodable

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias CommonCodableWithContext = CommonEncodableWithContext & CommonDecodableWithContext

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias JSONCodableWithContext = JSONEncodableWithContext & JSONDecodableWithContext

/// Unsafely discard any lifetime dependency on the `dependent` argument. Return
/// a value identical to `dependent` with a lifetime dependency on the caller's
/// borrow scope of the `source` argument.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@unsafe
@_unsafeNonescapableResult
@_alwaysEmitIntoClient
@_transparent
@_lifetime(borrow source)
internal func _overrideLifetime<
  T: ~Copyable & ~Escapable, U: ~Copyable & ~Escapable
>(
  _ dependent: consuming T, borrowing source: borrowing U
) -> T {
  // NOTE (mirrors the stdlib's copy of this helper): once the language offers a builtin that
  // expresses an unsafe lifetime dependence inside the body, use it instead of relying on this
  // function's attributes.
dependent
}

/// Unsafely discard any lifetime dependency on the `dependent` argument.
/// Return a value identical to `dependent` with a lifetime dependency
/// on the caller's exclusive borrow scope of the `source` argument.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@unsafe
@_unsafeNonescapableResult
@_alwaysEmitIntoClient
@_transparent
@_lifetime(&source)
internal func _overrideLifetime<
  T: ~Copyable & ~Escapable, U: ~Copyable & ~Escapable
>(
  _ dependent: consuming T,
  mutating source: inout U
) -> T {
  dependent
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension RawSpan {
    @inlinable
    @inline(__always)
    internal func _loadByteUnchecked(_ offset: Int) -> UInt8 {
        unsafeLoadUnaligned(fromUncheckedByteOffset: offset, as: UInt8.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String {
    @usableFromInline
    static func _tryFromUTF8(_ span: borrowing RawSpan) -> String? {
        return span.withUnsafeBytes {
            _tryFromUTF8($0.bindMemory(to: UInt8.self))
        }
    }
}

/// The base protocol for all decoding visitors.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol BaseDecodingVisitor: ~Copyable & ~Escapable {
    /// The type of value being decoded.
    associatedtype DecodedValue: ~Copyable
}

/// A type that will visit a boolean value from a decoder to produce a decoded value.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingBoolVisitor: BaseDecodingVisitor & ~Copyable & ~Escapable {
    /// Produces a `DecodedValue` from the boolean encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ bool: Bool) throws(CodingError.Decoding) -> DecodedValue
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingNumberVisitor: BaseDecodingVisitor & ~Copyable & ~Escapable {
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: Int) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: Int8) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: Int16) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: Int32) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: Int64) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: Int128) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: UInt) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: UInt8) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: UInt16) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: UInt32) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: UInt64) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ integer: UInt128) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ double: Double) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the integer encountered by the decoder
    /// or throws an error if the value is invalid.
    func visit(_ float: Float) throws(CodingError.Decoding) -> DecodedValue
}

/// A type that will visit a numerical value from a decoder to produce a decoded value.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension DecodingNumberVisitor where Self: ~Copyable & ~Escapable {
    func visit(_ integer: Int) throws(CodingError.Decoding) -> DecodedValue { try visit(Int64(integer)) }
    func visit(_ integer: Int8) throws(CodingError.Decoding) -> DecodedValue { try visit(Int64(integer)) }
    func visit(_ integer: Int16) throws(CodingError.Decoding) -> DecodedValue { try visit(Int64(integer)) }
    func visit(_ integer: Int32) throws(CodingError.Decoding) -> DecodedValue { try visit(Int64(integer)) }
    func visit(_ integer: Int64) throws(CodingError.Decoding) -> DecodedValue { throw CodingError.unsupportedDecodingType("Int64") }
    func visit(_ integer: Int128) throws(CodingError.Decoding) -> DecodedValue { throw CodingError.unsupportedDecodingType("Int128") }
    func visit(_ integer: UInt) throws(CodingError.Decoding) -> DecodedValue { try visit(UInt64(integer)) }
    func visit(_ integer: UInt8) throws(CodingError.Decoding) -> DecodedValue { try visit(UInt64(integer)) }
    func visit(_ integer: UInt16) throws(CodingError.Decoding) -> DecodedValue { try visit(UInt64(integer)) }
    func visit(_ integer: UInt32) throws(CodingError.Decoding) -> DecodedValue { try visit(UInt64(integer)) }
    func visit(_ integer: UInt64) throws(CodingError.Decoding) -> DecodedValue { throw CodingError.unsupportedDecodingType("UInt64") }
    func visit(_ integer: UInt128) throws(CodingError.Decoding) -> DecodedValue { throw CodingError.unsupportedDecodingType("UInt128") }
    func visit(_ float: Float) throws(CodingError.Decoding) -> DecodedValue { try visit(Double(float)) }
    func visit(_ double: Double) throws(CodingError.Decoding) -> DecodedValue { throw CodingError.unsupportedDecodingType("Double") }
}


/// A type that will visit a string value from a decoder to produce a decoded value.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingStringVisitor: BaseDecodingVisitor & ~Copyable & ~Escapable {
    /// Produces a `DecodedValue` from the `UTF8Span` encountered by the decoder
    /// or throws an error if the value is invalid. This method must be implemented.
    func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the string encountered by the decoder
    /// or throws an error if the value is invalid. The default implementation calls `visitUTF8Bytes`.
    func visitString(_ string: String) throws(CodingError.Decoding) -> DecodedValue
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension DecodingStringVisitor where Self: ~Copyable & ~Escapable {
    func visitString(_ string: String) throws(CodingError.Decoding) -> DecodedValue {
        // NOTE: `String.utf8Span` may need to make a native contiguous copy for bridged or
        // non-contiguous strings; open question: is that cost acceptable on 32-bit watchOS?
        return try visitUTF8Bytes(string.utf8Span)
    }
}

/// A type that will visit a collection of encoded bytes from a decoder to produce a decoded value.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingBytesVisitor: BaseDecodingVisitor & ~Copyable & ~Escapable {
    /// Produces a `DecodedValue` from the `RawSpan` encountered by the decoder
    /// or throws an error if the bytes are invalid.
    ///
    /// Decoders may invoke this function if the encoded data directly includes the bytes inline.
    /// Implement this function to avoid making an extra copy of the bytes, when possible. If you do
    /// you must still implement `visitBytes(_:[UInt8])`. The default implementation creates
    /// a `[UInt8]` from the `span` and calls `visitBytes(_:[UInt8])`.
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the byte iterator created by the decoder or throws
    /// an error if the bytes are invalid.
    ///
    /// Decoders may invoke this function if the byte sequence can be produced while referencing
    /// the encoded data without copying it. For example, if a serialization format encodes bytes as
    /// a Base64 string, the decoder can avoid making an extra full copy of the data by supplying
    /// an iterator to this function that progressively decodes one byte at a time from the Base64
    /// string.
    ///
    /// Implement this function to avoid making an extra copy of the bytes, when possible. If you do
    /// you must still implement `visitBytes(_:[UInt8])`. The default implementation creates
    /// a `[UInt8]` from values emitted by the `iterator` and calls `visitBytes(_:[UInt8])`.
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> DecodedValue
    
    /// Produces a `DecodedValue` from the `[UInt8]` created by the decoder or throws
    /// an error if the bytes are invalid.
    ///
    /// Decoders should invoke this function only if it isn't possible or reasonably efficient to invoke either
    /// of the above two functions.
    ///
    /// This function must be implemented by conformers.
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> DecodedValue
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension DecodingBytesVisitor where Self: ~Copyable & ~Escapable {
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> DecodedValue {
        try span.withUnsafeBytes { bytes throws(CodingError.Decoding) in
            return try visitBytes([UInt8](bytes))
        }
        
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> DecodedValue {
        var bytes = [UInt8]()
        while let b = try iterator.next() {
            bytes.append(b)
        }
        return try visitBytes(bytes)
    }
}


/// A non-escapable iterator of bytes originating from a decoder.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingBytesIterator: ~Copyable & ~Escapable {
    /// Advances to the next byte and returns it, or nil if no next byte exists.
    /// - throws: An error if decoding the next byte fails.
    mutating func next() throws(CodingError.Decoding) -> UInt8?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingFieldUTF8SpanComparator: ~Escapable {
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(copy span)
    init(_ span: UTF8Span)
    
    @_alwaysEmitIntoClient
    @inline(__always)
    func matchesSpan(_ span: UTF8Span) -> Bool
    
    @_alwaysEmitIntoClient
    @inline(__always)
    static func ~= (lhs: StaticString, rhs: Self) -> Bool
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension DecodingFieldUTF8SpanComparator where Self: ~Escapable {
    @_alwaysEmitIntoClient
    @inline(__always)
    static func ~= (lhs: StaticString, rhs: Self) -> Bool {
        lhs.withUTF8SpanForCodable { (span: UTF8Span) -> Bool in rhs.matchesSpan(span) }
    }
}
 
/// Matches keys that are canonically equivalent Unicode (e.g. precomposed `é` and `e` + U+0301).
/// Covered by `SharedTypesTests` in the test target.

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct DecodingFieldUTF8SpanCanonicalEquivalenceComparator: DecodingFieldUTF8SpanComparator, ~Escapable {
    public let span: UTF8Span
    
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(copy span)
    public init(_ span: UTF8Span) {
        self.span = span
    }
    
    @_alwaysEmitIntoClient
    @inline(__always)
    public func matchesSpan(_ span: UTF8Span) -> Bool {
        self.span.isCanonicallyEquivalent(to: span)
    }

    /// Two ASCII strings are canonically equivalent iff they are byte-equal (no ASCII code point
    /// has a canonical decomposition or is a combining mark); bypasses libswiftCore NFC/NFD setup.
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func ~= (lhs: StaticString, rhs: Self) -> Bool {
        if _fastPath(lhs.hasPointerRepresentation && lhs.isASCII && rhs.span.isKnownASCII) {
            let len = lhs.utf8CodeUnitCount
            guard rhs.span.count == len else { return false }
            if len == 0 { return true }
            return rhs.span.span.withUnsafeBufferPointer { buf in
                guard let base = buf.baseAddress else { return false }
                return DecodingFieldUTF8SpanRawByteEquivalanceComparator._rawBytesEqual(lhs.utf8Start, base, count: len)
            }
        }
        return lhs.withUTF8SpanForCodable { (span: UTF8Span) -> Bool in rhs.matchesSpan(span) }
    }
}

/// Invokes `Dictionary.subscript(_:default:)._modify` without mutating an existing value,
/// providing single-probe first-occurrence-wins insertion (even for optional values).
@inlinable
@inline(__always)
internal func _noopTouch<T>(_ _: inout T) {}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct DecodingFieldUTF8SpanRawByteEquivalanceComparator: DecodingFieldUTF8SpanComparator, ~Escapable {
//    public let span: UTF8Span
    public let buffer: UnsafeBufferPointer<UInt8>
    
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(copy span)
    public init(_ span: UTF8Span) {
//        self.span = span
        // NOTE: Escaping the base pointer is deliberate: comparing through `UTF8Span` is not
        // optimized into a single `memcmp`, which the length-bucketed `switch` matching relies on.
        // Sound only because the comparator is `~Escapable` and `@_lifetime(copy span)`. Open
        // question: switch back once the optimizer handles the span comparison.
        self.buffer = span.span.withUnsafeBufferPointer {
            $0
        }
    }
    
    @_alwaysEmitIntoClient
    @_transparent
    internal static func _rawBytesEqual(
        _ lhs: UnsafePointer<UInt8>,
        _ rhs: UnsafePointer<UInt8>,
        count len: Int
    ) -> Bool {
        if len >= 16 {
            #if !SERIALIZATION_SCALAR_EMBEDDED && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
            if len <= 32 {
                let l0 = UnsafeRawPointer(lhs).loadUnaligned(as: SIMD16<UInt8>.self)
                let r0 = UnsafeRawPointer(rhs).loadUnaligned(as: SIMD16<UInt8>.self)
                let l1 = UnsafeRawPointer(lhs).loadUnaligned(fromByteOffset: len &- 16, as: SIMD16<UInt8>.self)
                let r1 = UnsafeRawPointer(rhs).loadUnaligned(fromByteOffset: len &- 16, as: SIMD16<UInt8>.self)
                let diff = unsafeBitCast((l0 ^ r0) | (l1 ^ r1), to: SIMD2<UInt64>.self)
                return (diff[0] | diff[1]) == 0
            }
            #endif
            return memcmp(lhs, rhs, len) == 0
        }
        if len >= 8 {
            let l0 = UnsafeRawPointer(lhs).loadUnaligned(as: UInt64.self)
            let r0 = UnsafeRawPointer(rhs).loadUnaligned(as: UInt64.self)
            let l1 = UnsafeRawPointer(lhs).loadUnaligned(fromByteOffset: len &- 8, as: UInt64.self)
            let r1 = UnsafeRawPointer(rhs).loadUnaligned(fromByteOffset: len &- 8, as: UInt64.self)
            return ((l0 ^ r0) | (l1 ^ r1)) == 0
        }
        if len >= 4 {
            let l0 = UnsafeRawPointer(lhs).loadUnaligned(as: UInt32.self)
            let r0 = UnsafeRawPointer(rhs).loadUnaligned(as: UInt32.self)
            let l1 = UnsafeRawPointer(lhs).loadUnaligned(fromByteOffset: len &- 4, as: UInt32.self)
            let r1 = UnsafeRawPointer(rhs).loadUnaligned(fromByteOffset: len &- 4, as: UInt32.self)
            return ((l0 ^ r0) | (l1 ^ r1)) == 0
        }
        if len >= 2 {
            let l0 = UnsafeRawPointer(lhs).loadUnaligned(as: UInt16.self)
            let r0 = UnsafeRawPointer(rhs).loadUnaligned(as: UInt16.self)
            let l1 = UnsafeRawPointer(lhs).loadUnaligned(fromByteOffset: len &- 2, as: UInt16.self)
            let r1 = UnsafeRawPointer(rhs).loadUnaligned(fromByteOffset: len &- 2, as: UInt16.self)
            return ((l0 ^ r0) | (l1 ^ r1)) == 0
        }
        if len == 1 {
            return lhs[0] == rhs[0]
        }
        return true
    }

    @_alwaysEmitIntoClient
    @inline(__always)
    public func matchesSpan(_ span: UTF8Span) -> Bool {
        let len = self.buffer.count
        guard len == span.count else { return false }
        // Two empty keys are equal; this also avoids handing a possibly-nil base address to loads/memcmp.
        guard len > 0 else { return true }

        return span.span.withUnsafeBufferPointer { buf2 in
            guard let lhs = self.buffer.baseAddress, let rhs = buf2.baseAddress else { return false }
            return Self._rawBytesEqual(lhs, rhs, count: len)
        }
    }
    
    @_alwaysEmitIntoClient
    @_transparent
    public static func ~= (lhs: StaticString, rhs: Self) -> Bool {
        // `utf8Start`/`utf8CodeUnitCount` trap for a single-scalar (non-pointer) StaticString.
        guard _fastPath(lhs.hasPointerRepresentation) else {
            if lhs.isASCII {
                return rhs.buffer.count == 1 && rhs.buffer[0] == UInt8(truncatingIfNeeded: lhs.unicodeScalar.value)
            }
            return lhs.withUTF8SpanForCodable { (span: UTF8Span) -> Bool in rhs.matchesSpan(span) }
        }
        let len = lhs.utf8CodeUnitCount
        guard len == rhs.buffer.count else {
            return false
        }
        guard let rhsBase = rhs.buffer.baseAddress, len > 0 else {
            return true // both empty
        }
        return Self._rawBytesEqual(lhs.utf8Start, rhsBase, count: len)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol DecodingField: ~Escapable {
    associatedtype UTF8SpanComparator: DecodingFieldUTF8SpanComparator & ~Escapable = DecodingFieldUTF8SpanCanonicalEquivalenceComparator
    
    // NOTE: Open API question: should there be a `RawSpan/Span<UInt8>` callout when we want to opt in the literal byte comparison (e.g. DecodingFieldUTF8SpanRawByteEquivalanceComparator) to skip the effort of validating the input's UTF-8? If it matches another valid UTF8Span and the client doesn't care about canonical equivalance, then this is redundant work.
    
    /// Converts the given `String` into the corresponding `Field`. If the value is
    /// unexpected, this can return `.unknown` or throw an error, depending on the
    /// desired decoding semantics.
    ///
    /// The default implementation calls `field(for key: UTF8Span)` with `key`'s
    /// `UTF8Span` and returns the result.
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(immortal)
    static func field(for key: String) throws(CodingError.Decoding) -> Self
    
    /// Converts the given `UTF8Span` into the corresponding `Field`. If the value is
    /// unexpected, this can return `.unknown` or throw an error, depending on the
    /// desired decoding semantics.
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(immortal)
    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> Self

    @_alwaysEmitIntoClient
    @inline(__always)
    func matches(_ key: UTF8Span) -> Bool
    
    @_alwaysEmitIntoClient
    @inline(__always)
    // NOTE: A `utf8Span` property cannot be offered because a single-scalar (non-pointer)
    // StaticString has no stable storage to borrow; the closure form covers both representations.
//    var utf8Span: UTF8Span { @_lifetime(borrow self) get }
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension DecodingField where Self: ~Escapable {
    @_alwaysEmitIntoClient
    @inline(__always)
    @_lifetime(immortal)
    static func field(for key: String) throws(CodingError.Decoding) -> Self {
        try self.field(for: key.utf8Span)
    }
    
    @_alwaysEmitIntoClient
    func matches(_ key: UTF8Span) -> Bool {
        return self.withUTF8Span { thisSpan in
            let comparator = UTF8SpanComparator(thisSpan)
            return comparator.matchesSpan(key)
        }
    }
    
    @_alwaysEmitIntoClient
    @inline(__always)
    func matches(_ key: String) -> Bool {
        return matches(key.utf8Span)
    }
    
    @_alwaysEmitIntoClient
    @inline(__always)
    var exactUTF8BCodeUnitCount: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CodingField: EncodingField, DecodingField, ~Escapable { }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol StaticStringDecodingField: DecodingField & ~Escapable {
    @inline(__always)
    var staticString: StaticString { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension DecodingField where Self: ~Escapable, Self: StaticStringDecodingField {
    @_alwaysEmitIntoClient
    @inline(__always)
    func matches(_ key: UTF8Span) -> Bool {
        let comparator = UTF8SpanComparator(key)
        return self.staticString ~= comparator
    }
    
    @_alwaysEmitIntoClient
    @inline(__always)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString.withUTF8SpanForCodable(closure)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension EncodingField where Self: ~Escapable, Self: StaticStringEncodingField {
    @_alwaysEmitIntoClient
    @inline(__always)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString.withUTF8SpanForCodable(closure)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol RawByteEquivalenceDecodingField: DecodingField & ~Escapable where UTF8SpanComparator == DecodingFieldUTF8SpanRawByteEquivalanceComparator {
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension RawByteEquivalenceDecodingField where Self: ~Escapable & StaticStringDecodingField {
    var exactUTF8BCodeUnitCount: Int? { self.staticString.utf8CodeUnitCount }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol EncodingField: ~Escapable {
    
    @_alwaysEmitIntoClient
    @inline(__always)
    // NOTE: A `utf8Span` property cannot be offered because a single-scalar (non-pointer)
    // StaticString has no stable storage to borrow; the closure form covers both representations.
//    var utf8Span: UTF8Span { @_lifetime(borrow self) get }
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T

}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol StaticStringEncodingField: EncodingField, ~Escapable {
    @inline(__always)
    var staticString: StaticString { get }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol StaticStringCodingField: StaticStringDecodingField, StaticStringEncodingField, ~Escapable { }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension StaticStringCodingField where Self: ~Escapable {
    @_alwaysEmitIntoClient
    @inline(__always)
//    var utf8Span: UTF8Span { @_lifetime(borrow self) get }
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString.withUTF8SpanForCodable(closure)
    }
}


@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension StaticString {
    @_alwaysEmitIntoClient
    @inline(__always)
    internal func withUTF8SpanForCodable<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        if self.hasPointerRepresentation {
            let utf8Span = UTF8Span(unchecked: .init(_unsafeStart: self.utf8Start, count: self.utf8CodeUnitCount), isKnownASCII: isASCII)
            return try closure(utf8Span)
        } else {
            // Single-scalar StaticString: encode the scalar into at most 4 stack bytes (no String
            // allocation, and works in Embedded Swift).
            var bytes = InlineArray<4, UInt8>(repeating: 0)
            var count = 0
            for byte in self.unicodeScalar.utf8 {
                bytes[count] = byte
                count &+= 1
            }
            let span = bytes.span.extracting(first: count)
            return try closure(UTF8Span(unchecked: span, isKnownASCII: count == 1))
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol CodingStringKeyRepresentable: ~Copyable {
    associatedtype KeyDecodingVisitor: DecodingStringVisitor & ~Copyable where KeyDecodingVisitor.DecodedValue == Self
    static var codingStringKeyVisitor: KeyDecodingVisitor { get }
    
    func withCodingStringUTF8Span<R, E>(_ body: (UTF8Span) throws(E) -> R) throws(E) -> R
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String: CodingStringKeyRepresentable {
    public static var codingStringKeyVisitor: String.Visitor {
        String.Visitor()
    }
    
    public func withCodingStringUTF8Span<R, E>(_ body: (UTF8Span) throws(E) -> R) throws(E) -> R {
        try body(self.utf8Span)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int: CodingStringKeyRepresentable {
    @frozen
    public struct KeyDecodingVisitor: DecodingStringVisitor {
        public typealias DecodedValue = Int
        
        public init() {}
        
        @_optimize(size)
        public func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> Int {
            // Try to parse directly from UTF8 bytes for efficiency
            let bytes = buffer.span
            guard bytes.count > 0 else {
                throw CodingError.dataCorrupted(debugDescription: "Empty string cannot be converted to Int key")
            }
            
            var magnitude: UInt = 0
            var isNegative = false
            var startIndex = 0
            
            // Check for sign
            if bytes[startIndex] == UInt8(ascii: "-") {
                isNegative = true
                startIndex &+= 1
                guard startIndex < bytes.count else {
                    throw CodingError.dataCorrupted(debugDescription: "String '-' cannot be converted to Int key")
                }
            } else if bytes[startIndex] == UInt8(ascii: "+") {
                startIndex &+= 1
                guard startIndex < bytes.count else {
                    throw CodingError.dataCorrupted(debugDescription: "String '+' cannot be converted to Int key")
                }
            }
            
            // Parse digits into unsigned magnitude so Int.min never overflows mid-parse.
            for i in startIndex..<bytes.count {
                let d = bytes[i] &- UInt8(ascii: "0")
                guard _fastPath(d < 10) else {
                    throw CodingError.dataCorrupted(debugDescription: "String with non-digit character cannot be converted to Int key")
                }
                
                let (mul, overflow1) = magnitude.multipliedReportingOverflow(by: 10)
                let (sum, overflow2) = mul.addingReportingOverflow(UInt(d))
                guard _fastPath(!overflow1 && !overflow2) else {
                    throw CodingError.dataCorrupted(debugDescription: "Integer overflow when converting string to Int key")
                }
                magnitude = sum
            }
            
            if isNegative {
                guard _fastPath(magnitude <= UInt(Int.max) &+ 1) else {
                    throw CodingError.dataCorrupted(debugDescription: "Integer overflow when converting string to Int key")
                }
                return Int(bitPattern: 0 &- magnitude)
            } else {
                guard _fastPath(magnitude <= UInt(Int.max)) else {
                    throw CodingError.dataCorrupted(debugDescription: "Integer overflow when converting string to Int key")
                }
                return Int(bitPattern: magnitude)
            }
        }
        
        @_optimize(size)
        public func visitString(_ string: String) throws(CodingError.Decoding) -> Int {
            try visitUTF8Bytes(string.utf8Span)
        }
    }
    
    public static var codingStringKeyVisitor: KeyDecodingVisitor {
        KeyDecodingVisitor()
    }
    
    public func withCodingStringUTF8Span<R, E>(_ body: (UTF8Span) throws(E) -> R) throws(E) -> R {
        try self.withDecimalDescriptionUTF8Span(body)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String {
    @frozen
    public struct Visitor: DecodingStringVisitor {
        public typealias DecodedValue = String

        @inlinable
        @inline(__always)
        public init() {}
        
        @inlinable
        @inline(__always)
        public func visitString(_ string: String) throws(CodingError.Decoding) -> DecodedValue {
            return string
        }
        
        @inlinable
        @inline(__always)
        public func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> String {
            String(copying: buffer)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Bool {
    @frozen
    @usableFromInline
    struct Visitor: DecodingBoolVisitor {
        @usableFromInline
        typealias DecodedValue = Bool
        
        @_alwaysEmitIntoClient
        @inline(__always)
        func visit(_ bool: Bool) throws(CodingError.Decoding) -> Bool { bool }
        
        @_alwaysEmitIntoClient
        @inline(__always)
        init(){}
    }
}

/// The error thrown when a decoded number cannot be represented exactly as the requested type
/// (e.g. `300` as `UInt8`, `1.5` as `Int`). Outlined to keep the visitors' fast paths small.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@inline(never)
@_optimize(size)
func _numberNotRepresentable<T>(_ value: some CustomStringConvertible, as type: T.Type) -> CodingError.Decoding {
    CodingError.dataCorrupted(debugDescription: "Number \(value) is not representable as \(type)")
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
struct IntegerVisitor<DecodedValue: FixedWidthInteger>: DecodingNumberVisitor {
    @inline(__always) func visit(_ integer: DecodedValue) throws(CodingError.Decoding) -> DecodedValue { integer }
    @inline(__always) func visit(_ integer: Int64) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ integer: Int128) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ integer: UInt64) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ integer: UInt128) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ float: Float) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: float) else {
            throw _numberNotRepresentable(float, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ double: Double) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: double) else {
            throw _numberNotRepresentable(double, as: DecodedValue.self)
        }
        return exact
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
struct FloatingPointVisitor<DecodedValue: BinaryFloatingPoint>: DecodingNumberVisitor {
    @inline(__always) func visit(_ fp: DecodedValue) throws(CodingError.Decoding) -> DecodedValue { fp }
    @inline(__always) func visit(_ integer: Int64) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ integer: Int128) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ integer: UInt64) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ integer: UInt128) throws(CodingError.Decoding) -> DecodedValue {
        guard let exact = DecodedValue(exactly: integer) else {
            throw _numberNotRepresentable(integer, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ float: Float) throws(CodingError.Decoding) -> DecodedValue {
        if float.isNaN { return .nan }
        
        guard let exact = DecodedValue(exactly: float) else {
            throw _numberNotRepresentable(float, as: DecodedValue.self)
        }
        return exact
    }
    @inline(__always) func visit(_ double: Double) throws(CodingError.Decoding) -> DecodedValue {
        if double.isNaN { return .nan }
        
        guard let exact = DecodedValue(exactly: double) else {
            throw _numberNotRepresentable(double, as: DecodedValue.self)
        }
        return exact
    }
}

@usableFromInline
@inline(never)
@_optimize(size)
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
internal func _formatUInt64Decimal(
    _ magnitude: UInt64,
    isNegative: Bool,
    into bufferEnd: UnsafeMutablePointer<UInt8>
) -> Int {
    let digits: StaticString = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899"
    let lut = digits.utf8Start
    var p = bufferEnd
    var v = magnitude
    while v >= 100 {
        let q = v / 100
        let r = Int(v &- q &* 100) &<< 1
        p = p.advanced(by: -2)
        p[0] = lut[r]
        p[1] = lut[r &+ 1]
        v = q
    }
    if v >= 10 {
        let r = Int(v) &<< 1
        p = p.advanced(by: -2)
        p[0] = lut[r]
        p[1] = lut[r &+ 1]
    } else {
        p = p.advanced(by: -1)
        p[0] = UInt8(truncatingIfNeeded: v) &+ 48
    }
    if isNegative {
        p = p.advanced(by: -1)
        p[0] = 0x2D // '-'
    }
    return p.distance(to: bufferEnd)
}

@usableFromInline
@inline(never)
@_optimize(size)
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
internal func _formatWideDecimal<I: BinaryInteger>(
    _ integer: I,
    into buffer: inout InlineArray<40, UInt8>
) -> Int {
    let isNegative = I.isSigned && integer < (0 as I)
    var value = integer.magnitude
    var index = 39
    while value >= 100 {
        let (quotient, remainder) = value.quotientAndRemainder(dividingBy: 100)
        let rem = UInt8(truncatingIfNeeded: remainder)
        buffer[index] = 0x30 &+ (rem % 10)
        buffer[index &- 1] = 0x30 &+ (rem / 10)
        index &-= 2
        value = quotient
    }
    let rem = UInt8(truncatingIfNeeded: value)
    if rem >= 10 {
        buffer[index] = 0x30 &+ (rem % 10)
        buffer[index &- 1] = 0x30 &+ (rem / 10)
        index &-= 2
    } else {
        buffer[index] = 0x30 &+ rem
        index &-= 1
    }
    if isNegative {
        buffer[index] = 0x2D
        index &-= 1
    }
    return 39 &- index
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension BinaryInteger {
    
    // Copied from EmbeddedSwift's version of `.description` and simplified down for Base 10 only.
    // NOTE: Public only as a stand-in for an equivalent stdlib API; external integer-string types
    // need it for full coverage. Open question: drop once the stdlib exposes one.
    @inlinable
    @_optimize(size)
    public func withDecimalDescriptionSpan<T, E>(_ closure: (Span<UInt8>) throws(E) -> T) throws(E) -> T {
        if self == (0 as Self) {
            let array: InlineArray<1, UInt8> = [0x30]
            return try closure(array.span)
        }

        var buffer = InlineArray<40, UInt8>(repeating: 0)
        let length: Int
        if self.bitWidth <= 64 {
            let isNegative = Self.isSigned && self < (0 as Self)
            let mag = UInt64(truncatingIfNeeded: self.magnitude)
            var mutSpan = buffer.mutableSpan
            length = mutSpan.withUnsafeMutableBufferPointer { buf in
                _formatUInt64Decimal(mag, isNegative: isNegative, into: buf.baseAddress!.advanced(by: 40))
            }
        } else {
            length = _formatWideDecimal(self, into: &buffer)
        }
        return try closure(buffer.span.extracting(last: length))
    }
    
    @inlinable
    public func withDecimalDescriptionUTF8Span<T, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try withDecimalDescriptionSpan { (rawSpan) throws(E) -> T in
            try closure(UTF8Span(unchecked: rawSpan, isKnownASCII: true))
        }
    }
    
}

// NOTE: Open API question: store components in a `UniqueArray` once that type is public.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct CodingPath: Sendable {
    public var components: [Component]
    
    @inlinable
    public init(_ components: [Component]) {
        self.components = components
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingPath: CustomStringConvertible, CustomDebugStringConvertible {
    @_optimize(size)
    public var description: String {
        components.reduce(into: "") {
            $0.append($1.pathDescription(asFirst: $0.isEmpty))
        }
    }
    
    @_optimize(size)
    public var debugDescription: String {
        description
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingPath {
    @frozen
    public enum Component: Sendable {
        case stringKey(String)
        case integerKey(Int)
        case index(Int)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingPath {
    @_optimize(size)
    public func appending(_ key: String) -> CodingPath {
        .init(self.components + [.stringKey(key)])
    }
    @_optimize(size)
    public func appending(index: Int) -> CodingPath {
        .init(self.components + [.index(index)])
    }
    @usableFromInline
    @_optimize(size)
    internal mutating func replaceLast(with key: String) {
        self.components[self.components.count - 1] = .stringKey(key)
    }
    @usableFromInline
    @_optimize(size)
    internal mutating func replaceLast(withIndex idx: Int) {
        self.components[self.components.count - 1] = .index(idx)
    }
    @usableFromInline
    @_optimize(size)
    internal mutating func incrementLast() {
        let lastIdx = self.components.count - 1
        guard lastIdx >= 0, case let .index(idx) = components[lastIdx] else {
            // Invariant: only called on paths whose last component was appended by this module via
            // `appending(index:)`; never reachable from input or public API.
            preconditionFailure("incrementLast() requires a trailing index component")
        }
        self.components[lastIdx] = .index(idx + 1)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@usableFromInline
@inline(never)
@_optimize(size)
internal func _intDecimalString(_ value: Int) -> String {
    value.withDecimalDescriptionUTF8Span { String(copying: $0) }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingPath.Component: CustomStringConvertible, CustomDebugStringConvertible {
    @_optimize(size)
    public var description: String {
        switch self {
        case .stringKey(let string): string
        case .integerKey(let integer): _intDecimalString(integer)
        case .index(let integer): "Index " + _intDecimalString(integer)
        }
    }
    
    @_optimize(size)
    public var debugDescription: String {
        description
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingPath.Component {
    @_optimize(size)
    internal func pathDescription(asFirst: Bool) -> String {
        switch self {
        case .stringKey(let string):
            return asFirst ? string : ("." + string)
        case .integerKey(let integer):
            let s = _intDecimalString(integer)
            return asFirst ? s : ("." + s)
        case .index(let index):
            return "[" + _intDecimalString(index) + "]"
        }
    }
}
#if !hasFeature(Embedded)
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingPath {
    /// Converts the coding path components to an array of `CodingKey` values
    /// for use with traditional `Decoder` APIs.
    @_optimize(size)
    public func toCodingKeys() -> [any CodingKey] {
        components.map { component in
            switch component {
            case .stringKey(let string):
                return _StringCodingKey(stringValue: string)
            case .integerKey(let integer):
                return _IntCodingKey(intValue: integer)
            case .index(let index):
                return _IntCodingKey(intValue: index)
            }
        }
    }
}

/// A simple `CodingKey` implementation for string keys.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct _StringCodingKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }
    
    init(stringValue: String) {
        self.stringValue = stringValue
    }
    
    init?(intValue: Int) {
        return nil
    }
}

/// A simple `CodingKey` implementation for integer keys/indices.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct _IntCodingKey: CodingKey {
    let _intValue: Int
    var stringValue: String { "\(_intValue)" }
    var intValue: Int? { _intValue }
    
    init(intValue: Int) {
        self._intValue = intValue
    }
    
    init?(stringValue: String) {
        guard let intValue = Int(stringValue) else {
            return nil
        }
        self._intValue = intValue
    }
}
#endif

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
protocol JSONByteIterator: ~Copyable, ~Escapable {
    mutating func nextByte() throws(JSONError) -> UInt8?
    mutating func finish() throws(JSONError)
}

/**
 Padding character used when the number of bytes to encode is not divisible by 3
 */
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private let base64Padding : UInt8 = 61 // =

// This table maps byte values 0-127, input bytes >127 are always invalid.
// Map the ASCII characters "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/" -> 0...63
// Map '=' (ASCII 61) to 0x40.
// All other values map to 0x7f. This allows '=' and invalid bytes to be checked together by testing bit 6 (0x40).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private let base64Decode: StaticString = """
\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\
\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\
\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\u{3e}\u{7f}\u{7f}\u{7f}\u{3f}\
\u{34}\u{35}\u{36}\u{37}\u{38}\u{39}\u{3a}\u{3b}\u{3c}\u{3d}\u{7f}\u{7f}\u{7f}\u{40}\u{7f}\u{7f}\
\u{7f}\u{00}\u{01}\u{02}\u{03}\u{04}\u{05}\u{06}\u{07}\u{08}\u{09}\u{0a}\u{0b}\u{0c}\u{0d}\u{0e}\
\u{0f}\u{10}\u{11}\u{12}\u{13}\u{14}\u{15}\u{16}\u{17}\u{18}\u{19}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}\
\u{7f}\u{1a}\u{1b}\u{1c}\u{1d}\u{1e}\u{1f}\u{20}\u{21}\u{22}\u{23}\u{24}\u{25}\u{26}\u{27}\u{28}\
\u{29}\u{2a}\u{2b}\u{2c}\u{2d}\u{2e}\u{2f}\u{30}\u{31}\u{32}\u{33}\u{7f}\u{7f}\u{7f}\u{7f}\u{7f}
"""

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
internal struct JSONBase64ByteIterator<B64ByteIterator: JSONByteIterator & ~Copyable & ~Escapable>: DecodingBytesIterator, ~Copyable, ~Escapable {
    var iterator: B64ByteIterator

    var currentByte: UInt8 = 0
    var validCharacterCount = 0
    var paddingCount = 0
    var index = 0
    var foundCloseQuote = false

    @_optimize(size)
    @_lifetime(copy iterator)
    init(iterator: consuming B64ByteIterator) {
        self.iterator = iterator
    }

    /// Consumes and validates any base64 characters the visitor did not read, then checks that the
    /// total length is a whole number of 4-character groups, and finally lets the underlying
    /// iterator finish (e.g. skip the closing quote).
    @_optimize(size)
    @_lifetime(self: copy self)
    mutating func finish() throws(_JSONDecodingError) {
        while (try self.next() ^^ .decodingError) != nil {}
        guard (validCharacterCount + paddingCount) % 4 == 0 else {
            throw .decoding(CodingError.dataCorrupted(debugDescription: "Invalid base64: the number of characters (\(validCharacterCount + paddingCount)) is not a multiple of 4"))
        }
        try iterator.finish() ^^ .jsonError
    }

    @inline(never)
    @_optimize(size)
    static func _invalidBase64(_ description: String) -> CodingError.Decoding {
        CodingError.dataCorrupted(debugDescription: "Invalid base64: \(description)")
    }

    /// Formats an invalid Base64 byte using pure UTF-8 / hex without touching `Character`
    /// (avoiding Embedded Swift Unicode grapheme-breaking table bloat).
    @inline(never)
    @_optimize(size)
    static func _unexpectedBase64Byte(_ byte: UInt8) -> CodingError.Decoding {
        if byte >= 0x20 && byte < 0x7F {
            let single: InlineArray<1, UInt8> = [byte]
            let ch = String(copying: UTF8Span(unchecked: single.span, isKnownASCII: true))
            return CodingError.dataCorrupted(debugDescription: "Invalid base64: unexpected character '\(ch)'")
        }
        let hex: StaticString = "0123456789abcdef"
        let pair: InlineArray<2, UInt8> = [
            hex.utf8Start[Int(byte &>> 4)],
            hex.utf8Start[Int(byte & 0x0F)],
        ]
        let hexStr = String(copying: UTF8Span(unchecked: pair.span, isKnownASCII: true))
        return CodingError.dataCorrupted(debugDescription: "Invalid base64: unexpected byte 0x\(hexStr)")
    }

    @_optimize(size)
    @_lifetime(self: copy self)
    mutating func processByte(_ base64Char: UInt8) throws(CodingError.Decoding) -> UInt8? {
        guard base64Char < base64Decode.utf8CodeUnitCount else {
            throw Self._unexpectedBase64Byte(base64Char)
        }
        let value = base64Decode.utf8Start[Int(base64Char)]
        if value & 0x40 == 0x40 {       // Input byte is either '=' or an invalid value.
            if value == 0x40 {          // '=' padding at end of input.
                paddingCount += 1
                guard paddingCount <= 2 else {
                    throw Self._invalidBase64("too much padding")
                }
                return nil
            }
            throw Self._unexpectedBase64Byte(base64Char)
        }

        // Padding found in the middle of the sequence is invalid.
        guard paddingCount == 0 else {
            throw Self._invalidBase64("padding is not at the end of the input")
        }

        validCharacterCount += 1

        switch index {
        case 0:
            currentByte = (value << 2)
            index = 1
            return nil
        case 1:
            let byteToReturn = currentByte | (value >> 4)
            currentByte = (value << 4)
            index = 2
            return byteToReturn
        case 2:
            let byteToReturn = currentByte | (value >> 2)
            currentByte = (value << 6)
            index = 3
            return byteToReturn
        default:
            // `index` only ever holds 0...3, so this is the `3` case.
            let byteToReturn = currentByte | value
            index = 0
            return byteToReturn
        }
    }

    @usableFromInline
    @_optimize(size)
    mutating func next() throws(CodingError.Decoding) -> UInt8? {
        while true {
            let nextChar: UInt8?
            do throws(JSONError) {
                nextChar = try iterator.nextByte()
            } catch {
                throw CodingError.dataCorrupted(debugDescription: error.debugDescription)
            }
            guard let nextChar else {
                return nil
            }
            if let outputByte = try self.processByte(nextChar) {
                return outputByte
            }
        }
    }
}
