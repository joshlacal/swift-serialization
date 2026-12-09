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
    internal func _withUTF8SpanOutlined<T: ~Copyable, E>(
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

    @_optimize(size)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString._withUTF8SpanOutlined(closure)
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

// MARK: - Zero-Closure Struct Decoding & Speculative Wire-Order Matching

/// Register-sized cursor tracking object field iteration and `peekField` skip hints for
/// macro-generated concrete `JSONParserDecoder` struct decoders.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct _JSONStructCursor {
    @usableFromInline var peekedMatchOffset: Int
    @usableFromInline var peekedJumpOffset: Int
    public var hasMore: Bool

    @inlinable
    @inline(__always)
    public init(peekedMatchOffset: Int, peekedJumpOffset: Int, hasMore: Bool) {
        self.peekedMatchOffset = peekedMatchOffset
        self.peekedJumpOffset = peekedJumpOffset
        self.hasMore = hasMore
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder {
    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _enterStructAndStartFieldsSlow(
        midContainer: Bool,
        peekedMatchOffset: Int,
        peekedJumpOffset: Int
    ) throws(CodingError.Decoding) -> _JSONStructCursor {
        var cursor: _JSONStructCursor
        if !midContainer {
            if _slowPath(state.depth >= Self.maximumRecursionDepth) {
                try state._throwTooManyNestedContainers()
            }
            state.depth &+= 1
            let brace = try state.consumeWhitespaceAndPeekDecoding()
            if _slowPath(brace != ._openbrace) {
                try state._throwUnexpectedCharacter(context: "at beginning of object", ascii: brace)
            }
            state.reader.moveReaderIndex(forwardBy: 1)
            cursor = _JSONStructCursor(peekedMatchOffset: -1, peekedJumpOffset: -1, hasMore: false)
        } else {
            cursor = _JSONStructCursor(
                peekedMatchOffset: peekedMatchOffset,
                peekedJumpOffset: peekedJumpOffset,
                hasMore: false
            )
        }
        let nextChar = try state.consumeWhitespaceAndPeekDecoding()
        if nextChar == ._closebrace {
            cursor.hasMore = false
            return cursor
        }
        if _slowPath(nextChar != ._quote) {
            try state._throwUnexpectedObjectKeyAtCurrent()
        }
        if _slowPath(state.reader.readOffset == cursor.peekedMatchOffset) {
            let skipTo = cursor.peekedJumpOffset
            cursor.peekedMatchOffset = -1
            state.reader.readOffset = skipTo
            let b = state.reader.bytes._loadByteUnchecked(skipTo)
            if b == ._quote {
                cursor.hasMore = true
                return cursor
            }
            if b == ._closebrace {
                cursor.hasMore = false
                return cursor
            }
            try state._throwUnexpectedObjectKeyAtCurrent()
        }
        cursor.hasMore = true
        return cursor
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _finishStructSlow(_ cursor: inout _JSONStructCursor) throws(CodingError.Decoding) {
        var dict = try DictionaryDecoder(
            parserState: self.state,
            midContainer: true,
            peekedMatchOffset: cursor.peekedMatchOffset,
            peekedJumpOffset: cursor.peekedJumpOffset
        )
        try dict._finish()
        self.state.copyRelevantState(from: dict.innerParser.state)
    }

    /// Zero-closure struct frame entry/exit used by `@JSONDecodable` concrete `JSONParserDecoder` methods.
    /// Avoids `InlineArray<1, CodingPathNode>` stack canaries, `DictionaryDecoder` copies, and
    /// per-struct `_finish()` closure specializations.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _decodeStructFast<T: ~Copyable>(
        _ body: (inout JSONParserDecoder, inout _JSONStructCursor) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        let savedParent = state.currentTopCodingPathNode
        var dictionaryNode = CodingPathNode.newDictionaryNode(withParent: savedParent)
        return try withUnsafeMutablePointer(to: &dictionaryNode) { nodePtr throws(CodingError.Decoding) in
            state.currentTopCodingPathNode = nodePtr
            defer { state.currentTopCodingPathNode = savedParent }

            var inner = JSONParserDecoder(state: self.state)
            var cursor: _JSONStructCursor
            let startPos = inner.state.reader.readOffset
            let endPos = inner.state.reader.endOffset
            #if _endian(little)
            let isCompactOpenAndQuote = startPos &+ 1 < endPos
                && inner.state.reader.bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: startPos, as: UInt16.self) == 0x227B
            #else
            let isCompactOpenAndQuote = startPos &+ 1 < endPos
                && inner.state.reader.bytes._loadByteUnchecked(startPos) == ._openbrace
                && inner.state.reader.bytes._loadByteUnchecked(startPos &+ 1) == ._quote
            #endif
            if _fastPath(!midContainer && inner.state.depth < Self.maximumRecursionDepth && isCompactOpenAndQuote) {
                inner.state.depth &+= 1
                inner.state.reader.readOffset = startPos &+ 1
                cursor = _JSONStructCursor(peekedMatchOffset: -1, peekedJumpOffset: -1, hasMore: true)
            } else {
                cursor = try inner._enterStructAndStartFieldsSlow(
                    midContainer: midContainer,
                    peekedMatchOffset: peekedMatchOffset,
                    peekedJumpOffset: peekedJumpOffset
                )
            }

            let result = try body(&inner, &cursor)

            if !midContainer {
                let closePos = inner.state.reader.readOffset
                let closeEnd = inner.state.reader.endOffset
                if _fastPath(closePos < closeEnd && inner.state.reader.bytes._loadByteUnchecked(closePos) == ._closebrace) {
                    inner.state.reader.readOffset = closePos &+ 1
                    inner.state.depth &-= 1
                } else {
                    try inner._finishStructSlow(&cursor)
                }
            }

            self.state.copyRelevantState(from: inner.state)
            return result
        }
    }

    @inline(never)
    @_lifetime(self: copy self)
    internal mutating func _advanceObjectFieldPrettyOrSlow(_ cursor: inout _JSONStructCursor) throws(CodingError.Decoding) -> Bool {
        let pos = state.reader.readOffset
        let end = state.reader.endOffset
        if _fastPath(pos < end) {
            let sep = state.reader.bytes._loadByteUnchecked(pos)
            if _fastPath(sep == ._comma) {
                var nextPos = pos &+ 1
                while nextPos < end {
                    let c = state.reader.bytes._loadByteUnchecked(nextPos)
                    if _fastPath(c == ._quote) {
                        if _fastPath(nextPos != cursor.peekedMatchOffset) {
                            state.reader.readOffset = nextPos
                            return true
                        }
                        break
                    }
                    if _fastPath(c == ._space || c == ._newline || c == ._return || c == ._tab) {
                        nextPos &+= 1
                        continue
                    }
                    break
                }
            } else if sep == ._closebrace {
                return false
            }
        }
        return try _advanceObjectFieldSlow(&cursor)
    }

    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _advanceObjectFieldSlow(_ cursor: inout _JSONStructCursor) throws(CodingError.Decoding) -> Bool {
        let next = try state.consumeWhitespaceAndPeekDecoding()
        switch next {
        case ._comma:
            state.reader.moveReaderIndex(forwardBy: 1)
            let afterComma = try state.consumeWhitespaceAndPeekDecoding()
            if afterComma == ._closebrace {
                return false
            }
            if _slowPath(afterComma != ._quote) {
                try state._throwUnexpectedObjectKeyAtCurrent()
            }
            if _slowPath(state.reader.readOffset == cursor.peekedMatchOffset) {
                let skipTo = cursor.peekedJumpOffset
                cursor.peekedMatchOffset = -1
                state.reader.readOffset = skipTo
                let b = state.reader.bytes._loadByteUnchecked(skipTo)
                if b == ._quote { return true }
                if b == ._closebrace { return false }
                try state._throwUnexpectedObjectKeyAtCurrent()
            }
            return true
        case ._closebrace:
            return false
        default:
            try state._throwUnexpectedCharacter(context: "in object", ascii: next)
        }
    }

    @inline(__always)
    @_lifetime(self: copy self)
    internal mutating func _advanceObjectFieldInternal(_ cursor: inout _JSONStructCursor) throws(CodingError.Decoding) -> Bool {
        let pos = state.reader.readOffset
        let end = state.reader.endOffset
        if _fastPath(pos < end) {
            let sep = state.reader.bytes._loadByteUnchecked(pos)
            if _fastPath(sep == ._comma) {
                let nextPos = pos &+ 1
                if _fastPath(nextPos < end && state.reader.bytes._loadByteUnchecked(nextPos) == ._quote && nextPos != cursor.peekedMatchOffset) {
                    state.reader.readOffset = nextPos
                    return true
                }
            } else if sep == ._closebrace {
                return false
            }
        }
        return try _advanceObjectFieldPrettyOrSlow(&cursor)
    }

    /// Advances past `,` (and optional whitespace / Mode-2 peeked fields) to the next field's
    /// opening `"`, returning `true`, or stops at `}` and returns `false`.
    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _advanceObjectField(_ cursor: inout _JSONStructCursor) throws(CodingError.Decoding) -> Bool {
        try _advanceObjectFieldInternal(&cursor)
    }

    /// Parses the next field key at `readOffset` (which must point to `"`), advances past `:`,
    /// updates `currentTopCodingPathNode`, and returns the matched `DecodingField`.
    @inlinable
    @_lifetime(self: copy self)
    public mutating func _readFieldKey<F: DecodingField>(_ fieldType: F.Type) throws(CodingError.Decoding) -> F {
        state.reader.moveReaderIndex(forwardBy: 1) // consume open quote
        let keyStart = state.reader.readOffset
        let field: F
        switch try state.parsedStringContentAndTrailingQuoteDecoding() {
        case .span(let span):
            field = try F.field(for: span)
        case .string(let string, _):
            field = try FieldDecoder._decodeEscaped(F.self, string: string)
        }
        let rawKeyEnd = state.reader.readOffset &- 1
        let colonPos = state.reader.readOffset
        let end = state.reader.endOffset
        if _fastPath(colonPos < end && state.reader.bytes._loadByteUnchecked(colonPos) == ._colon) {
            let afterColon = colonPos &+ 1
            let skipSpace = (afterColon < end && state.reader.bytes._loadByteUnchecked(afterColon) == ._space) ? 1 : 0
            state.reader.readOffset = afterColon &+ skipSpace
        } else {
            try state._consumeColonSlowDecoding()
        }
        state.currentTopCodingPathNode.pointee.setDictionaryKey(start: keyStart, end: rawKeyEnd)
        return field
    }

    /// Skips the current unknown field's value, honoring Mode-1 `peekField` value-skip hints.
    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _skipUnknownValue(_ cursor: inout _JSONStructCursor) throws(CodingError.Decoding) {
        let preValueOffset = state.reader.readOffset
        if _slowPath((preValueOffset | Self._peekFlagMode1ValueSkip) == cursor.peekedMatchOffset) {
            state.reader.readOffset = cursor.peekedJumpOffset
            cursor.peekedMatchOffset = -1
        } else {
            try state.skipValue()
        }
    }

    @inline(never)
    @_optimize(size)
    internal func _rawSpanEqualsOther(at pos: Int, _ ptr: UnsafePointer<UInt8>, count len: Int) -> Bool {
        let bytes = state.reader.bytes
        if len >= 16 {
            if len <= 32 {
                let l0 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos, as: SIMD16<UInt8>.self)
                let r0 = UnsafeRawPointer(ptr).loadUnaligned(as: SIMD16<UInt8>.self)
                let l1 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos &+ len &- 16, as: SIMD16<UInt8>.self)
                let r1 = UnsafeRawPointer(ptr).loadUnaligned(fromByteOffset: len &- 16, as: SIMD16<UInt8>.self)
                let diff = unsafeBitCast((l0 ^ r0) | (l1 ^ r1), to: SIMD2<UInt64>.self)
                return (diff[0] | diff[1]) == 0
            }
            var i = 0
            while i &+ 16 <= len {
                let l = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos &+ i, as: SIMD16<UInt8>.self)
                let r = UnsafeRawPointer(ptr).loadUnaligned(fromByteOffset: i, as: SIMD16<UInt8>.self)
                if l != r { return false }
                i &+= 16
            }
            let tail = len &- 16
            let lt = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos &+ tail, as: SIMD16<UInt8>.self)
            let rt = UnsafeRawPointer(ptr).loadUnaligned(fromByteOffset: tail, as: SIMD16<UInt8>.self)
            return lt == rt
        }
        // len == 3 (`"":`)
        let l0 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos, as: UInt16.self)
        let r0 = UnsafeRawPointer(ptr).loadUnaligned(as: UInt16.self)
        return l0 == r0 && bytes._loadByteUnchecked(pos &+ 2) == ptr[2]
    }

    @inline(__always)
    @_lifetime(self: copy self)
    internal mutating func _tryMatchSpecKeyInternal(
        _ keyWithQuotesColon: StaticString,
        cursor: _JSONStructCursor
    ) -> Bool {
        guard _fastPath(cursor.hasMore) else { return false }
        let pos = state.reader.readOffset
        let totalLen = keyWithQuotesColon.utf8CodeUnitCount
        let end = state.reader.endOffset
        guard _fastPath((end &- pos) >= totalLen) else { return false }
        let bytes = state.reader.bytes
        let ptr = keyWithQuotesColon.utf8Start
        let matched: Bool
        if _fastPath(totalLen >= 8 && totalLen <= 16) {
            let l0 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos, as: UInt64.self)
            let r0 = UnsafeRawPointer(ptr).loadUnaligned(as: UInt64.self)
            let l1 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos &+ totalLen &- 8, as: UInt64.self)
            let r1 = UnsafeRawPointer(ptr).loadUnaligned(fromByteOffset: totalLen &- 8, as: UInt64.self)
            matched = ((l0 ^ r0) | (l1 ^ r1)) == 0
        } else if _fastPath(totalLen >= 4 && totalLen < 8) {
            let l0 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos, as: UInt32.self)
            let r0 = UnsafeRawPointer(ptr).loadUnaligned(as: UInt32.self)
            let l1 = bytes.unsafeLoadUnaligned(fromUncheckedByteOffset: pos &+ totalLen &- 4, as: UInt32.self)
            let r1 = UnsafeRawPointer(ptr).loadUnaligned(fromByteOffset: totalLen &- 4, as: UInt32.self)
            matched = ((l0 ^ r0) | (l1 ^ r1)) == 0
        } else {
            matched = _rawSpanEqualsOther(at: pos, ptr, count: totalLen)
        }
        guard _fastPath(matched) else { return false }
        let afterColon = pos &+ totalLen
        let skipSpace = (afterColon < end && bytes._loadByteUnchecked(afterColon) == ._space) ? 1 : 0
        state.reader.readOffset = afterColon &+ skipSpace
        state.currentTopCodingPathNode.pointee.setDictionaryKey(
            start: pos &+ 1,
            end: pos &+ totalLen &- 2
        )
        return true
    }

    /// Speculatively matches `"<key>":` at the current read cursor. On match, advances past `:`
    /// and updates the coding path; on mismatch, leaves the cursor untouched and returns `false`.
    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _tryMatchSpecKey(
        _ keyWithQuotesColon: StaticString,
        cursor: _JSONStructCursor
    ) -> Bool {
        _tryMatchSpecKeyInternal(keyWithQuotesColon, cursor: cursor)
    }

    // Outlined single-call primitive decoders for macro-generated pull-loop switch arms
    // (avoids inlining `@inlinable decode(T.self)` boilerplate into every struct switch arm).

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout String?) throws(CodingError.Decoding) {
        let pos = state.reader.readOffset
        let end = state.reader.endOffset
        if _fastPath(pos < end && state.reader.bytes._loadByteUnchecked(pos) == ._quote) {
            state.reader.readOffset = pos &+ 1
            out = try state.decodeStringValueDecoding()
        } else {
            out = try self.decode(String.self)
        }
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeOptionalField(into out: inout String?) throws(CodingError.Decoding) {
        let pos = state.reader.readOffset
        let end = state.reader.endOffset
        if _fastPath(pos < end && state.reader.bytes._loadByteUnchecked(pos) == ._quote) {
            state.reader.readOffset = pos &+ 1
            out = try state.decodeStringValueDecoding()
        } else {
            out = try self.decode(String?.self)
        }
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout Int?) throws(CodingError.Decoding) {
        out = try self.decode(Int.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout Int64?) throws(CodingError.Decoding) {
        out = try self.decode(Int64.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout Int32?) throws(CodingError.Decoding) {
        out = try self.decode(Int32.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout UInt64?) throws(CodingError.Decoding) {
        out = try self.decode(UInt64.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout UInt32?) throws(CodingError.Decoding) {
        out = try self.decode(UInt32.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout Bool?) throws(CodingError.Decoding) {
        out = try self.decode(Bool.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _decodeField(into out: inout Double?) throws(CodingError.Decoding) {
        out = try self.decode(Double.self)
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout String?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKeyInternal(keyWithQuotesColon, cursor: cursor) else { return false }
        let pos = state.reader.readOffset
        let end = state.reader.endOffset
        if _fastPath(pos < end && state.reader.bytes._loadByteUnchecked(pos) == ._quote) {
            state.reader.readOffset = pos &+ 1
            out = try state.decodeStringValueDecoding()
        } else {
            out = try self.decode(String.self)
        }
        cursor.hasMore = try _advanceObjectFieldInternal(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecOptionalField(
        _ keyWithQuotesColon: StaticString,
        into out: inout String?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKey(keyWithQuotesColon, cursor: cursor) else { return false }
        try _decodeOptionalField(into: &out)
        cursor.hasMore = try _advanceObjectField(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout Int?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKeyInternal(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(Int.self)
        cursor.hasMore = try _advanceObjectFieldInternal(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout Int64?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKeyInternal(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(Int64.self)
        cursor.hasMore = try _advanceObjectFieldInternal(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout Int32?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKey(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(Int32.self)
        cursor.hasMore = try _advanceObjectField(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout UInt64?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKeyInternal(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(UInt64.self)
        cursor.hasMore = try _advanceObjectFieldInternal(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout UInt32?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKey(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(UInt32.self)
        cursor.hasMore = try _advanceObjectField(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout Bool?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKey(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(Bool.self)
        cursor.hasMore = try _advanceObjectField(&cursor)
        return true
    }

    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _trySpecField(
        _ keyWithQuotesColon: StaticString,
        into out: inout Double?,
        cursor: inout _JSONStructCursor
    ) throws(CodingError.Decoding) -> Bool {
        guard _tryMatchSpecKey(keyWithQuotesColon, cursor: cursor) else { return false }
        out = try self.decode(Double.self)
        cursor.hasMore = try _advanceObjectField(&cursor)
        return true
    }
}
