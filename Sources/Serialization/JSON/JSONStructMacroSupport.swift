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

// MARK: - Outlined Field Protocol Helpers (Eliminates Per-Type Witness Thunk Bloat)

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension StaticString {
    /// Outlined slow path for single-UnicodeScalar `StaticString`s (`!hasPointerRepresentation`).
    /// Keeps every `withUTF8Span` witness and call site compact while allowing the hot pointer
    /// representation path to inline closures with zero captures or CoW copies.
    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _withUTF8SpanScalarSlow<T: ~Copyable, E>(
        _ closure: (UTF8Span) throws(E) -> T
    ) throws(E) -> T {
        var buffer: InlineArray<4, UInt8> = [0, 0, 0, 0]
        var length = 0
        for byte in self.unicodeScalar.utf8 {
            buffer[length] = byte
            length &+= 1
        }
        let span = buffer.span.extracting(0..<length)
        return try closure(UTF8Span(unchecked: span, isKnownASCII: self.isASCII))
    }

    @inlinable
    @inline(__always)
    internal func _withUTF8SpanFast<T: ~Copyable, E>(
        _ closure: (UTF8Span) throws(E) -> T
    ) throws(E) -> T {
        if _fastPath(self.hasPointerRepresentation) {
            let span = Span<UInt8>(_unsafeStart: self.utf8Start, count: self.utf8CodeUnitCount)
            return try closure(UTF8Span(unchecked: span, isKnownASCII: self.isASCII))
        }
        return try _withUTF8SpanScalarSlow(closure)
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _matchesRawBytesOutlined(_ key: UTF8Span) -> Bool {
        self ~= DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension JSONOptimizedDecodingField where Self: ~Escapable {
    @_optimize(size)
    func matches(_ key: UTF8Span) -> Bool {
        self.staticString._matchesRawBytesOutlined(key)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString._withUTF8SpanFast(closure)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension JSONOptimizedEncodingField where Self: ~Escapable {
    @inline(__always)
    @_alwaysEmitIntoClient
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString._withUTF8SpanFast(closure)
    }
}

// MARK: - Packed Key Dispatch Helpers for Macro-Generated field(for:)

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public enum _NewCodableMacroSupport {
    @inlinable
    @inline(__always)
    public static func loadU16(_ ptr: UnsafePointer<UInt8>) -> UInt16 {
        UnsafeRawPointer(ptr).loadUnaligned(as: UInt16.self)
    }

    @inlinable
    @inline(__always)
    public static func loadU24(_ ptr: UnsafePointer<UInt8>) -> UInt32 {
        UInt32(UnsafeRawPointer(ptr).loadUnaligned(as: UInt16.self))
            | (UInt32(ptr[2]) &<< 16)
    }

    @inlinable
    @inline(__always)
    public static func loadU32(_ ptr: UnsafePointer<UInt8>) -> UInt32 {
        UnsafeRawPointer(ptr).loadUnaligned(as: UInt32.self)
    }

    /// Packs 5...7 bytes into one `UInt64` using two overlapping unaligned `UInt32` loads:
    /// bytes `0..<4` in the low 32 bits and bytes `(count - 4)..<count` in the high 32 bits.
    @inlinable
    @inline(__always)
    public static func loadPacked5to7(_ ptr: UnsafePointer<UInt8>, count: Int) -> UInt64 {
        let raw = UnsafeRawPointer(ptr)
        let lo = UInt64(raw.loadUnaligned(as: UInt32.self))
        let hi = UInt64(raw.loadUnaligned(fromByteOffset: count &- 4, as: UInt32.self))
        return lo | (hi &<< 32)
    }

    @inlinable
    @inline(__always)
    public static func loadU64(_ ptr: UnsafePointer<UInt8>, offset: Int = 0) -> UInt64 {
        UnsafeRawPointer(ptr).loadUnaligned(fromByteOffset: offset, as: UInt64.self)
    }

    /// Outlined raw-byte equality check against a compile-time `StaticString` of identical byte length (`count > 16`).
    public static func rawBytesEqual(_ ptr: UnsafePointer<UInt8>, _ literal: StaticString, count: Int) -> Bool {
        DecodingFieldUTF8SpanRawByteEquivalanceComparator._rawBytesEqual(ptr, literal.utf8Start, count: count)
    }
}
