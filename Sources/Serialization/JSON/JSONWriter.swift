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
@usableFromInline
internal struct JSONWriter: ~Copyable, ~Escapable {
    
    // Structures with container nesting deeper than this limit are not valid.
    @usableFromInline
    internal static var maximumRecursionDepth: Int { 512 }
    
    @usableFromInline
    internal var indent = 0
    @usableFromInline
    internal let pretty: Bool
    @usableFromInline
    internal let withoutEscapingSlashes: Bool
    
    @usableFromInline
    internal var data: GrowableEncodingBytes
    
    @inlinable
    @_lifetime(immortal)
    internal init(pretty: Bool, withoutEscapingSlashes: Bool) {
        self.data = .init()
        self.pretty = pretty
        self.withoutEscapingSlashes = withoutEscapingSlashes
    }
    
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func write(_ string: StaticString) {
        write(pointer: string.utf8Start, count: string.utf8CodeUnitCount)
    }
    
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func write(contentsOf sequence: some Sequence<UInt8>) {
        let done: Void? = sequence.withContiguousStorageIfAvailable {
            self.write(buffer: RawSpan(_unsafeElements: $0))
        }
        if done != nil { return }
        self.write(slowpathContentsOf: sequence)
    }
    
    @usableFromInline
    @inline(never)
    @_lifetime(self: copy self)
    mutating func write(slowpathContentsOf sequence: some Sequence<UInt8>) {
        for byte in sequence {
            self.write(ascii: byte)
        }
    }
    
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func write(ascii: UInt8) {
        data.append(ascii)
    }
    
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func write(pointer: UnsafePointer<UInt8>, count: Int) {
        guard count > 0 else { return }
        data.reserveCapacity(data._count &+ count)
        data._appendUnchecked(from: UnsafeRawPointer(pointer), count: count)
    }
    
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func write(buffer: RawSpan) {
        data.append(buffer)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func serializeSimpleStringContentsSpan(_ span: UTF8Span) {
        write(buffer: span.span.bytes)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func serializeSimpleStringContentsSpan(_ span: Span<UInt8>) {
        write(buffer: span.bytes)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func serializeSimpleStringContents(_ str: String) {
        let done: Void? = str.utf8.withContiguousStorageIfAvailable { buf in
            if let base = buf.baseAddress, buf.count > 0 {
                self.write(pointer: base, count: buf.count)
            }
        }
        if done != nil { return }
        serializeSimpleStringContentsSpan(str.utf8Span)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func serializeSimpleString(_ str: String) {
        let done: Void? = str.utf8.withContiguousStorageIfAvailable { buf in
            let len = buf.count
            self.data.reserveCapacity(self.data._count &+ len &+ 2)
            self.data._appendUnchecked(._quote)
            if let base = buf.baseAddress, len > 0 {
                self.data._appendUnchecked(from: UnsafeRawPointer(base), count: len)
            }
            self.data._appendUnchecked(._quote)
        }
        if done != nil { return }
        let utf8Span = str.utf8Span
        let byteSpan = utf8Span.span
        let len = byteSpan.count
        data.reserveCapacity(data._count &+ len &+ 2)
        data._appendUnchecked(._quote)
        if len > 0 {
            byteSpan.withUnsafeBufferPointer { buf in
                data._appendUnchecked(from: UnsafeRawPointer(buf.baseAddress!), count: len)
            }
        }
        data._appendUnchecked(._quote)
    }
    
    @usableFromInline
    internal static let controlEscapeTable: StaticString = """
    \\u0000\0 \\u0001\0 \\u0002\0 \\u0003\0 \
    \\u0004\0 \\u0005\0 \\u0006\0 \\u0007\0 \
    \\b\0     \\t\0     \\n\0     \\u000b\0 \
    \\f\0     \\r\0     \\u000e\0 \\u000f\0 \
    \\u0010\0 \\u0011\0 \\u0012\0 \\u0013\0 \
    \\u0014\0 \\u0015\0 \\u0016\0 \\u0017\0 \
    \\u0018\0 \\u0019\0 \\u001a\0 \\u001b\0 \
    \\u001c\0 \\u001d\0 \\u001e\0 \\u001f\0 
    """

    @usableFromInline
    @inline(__always)
    internal static func simd16MaskToNibbleBitmask(_ mask: SIMDMask<SIMD16<Int8>>) -> UInt64 {
        #if _endian(little)
        let words = unsafeBitCast(mask, to: SIMD8<UInt16>.self)
        let nibbles = SIMD8<UInt8>(truncatingIfNeeded: words &>> 4)
        return unsafeBitCast(nibbles, to: UInt64.self)
        #else
        var result: UInt64 = 0
        for i in 0..<16 {
            if mask[i] {
                result |= UInt64(0xF) &<< (i &<< 2)
            }
        }
        return result
        #endif
    }
    
    @usableFromInline
    @inline(never)
    @_lifetime(self: copy self)
    mutating func writeEscapedByte(_ byte: UInt8) {
        switch byte {
        case ._quote:
            write("\\\"")
        case ._backslash:
            write("\\\\")
        case ._slash:
            write("\\/")
        case 0x08:
            write("\\b")
        case 0x09:
            write("\\t")
        case 0x0A:
            write("\\n")
        case 0x0C:
            write("\\f")
        case 0x0D:
            write("\\r")
        default:
            // Control character 0x00...0x1F (other than \b,\t,\n,\f,\r) -> \u00XX (6 bytes)
            let ptr = Self.controlEscapeTable.utf8Start.advanced(by: 8 &* Int(byte))
            write(pointer: ptr, count: 6)
        }
    }

    /// Scans `buf` starting at `start` for the first byte requiring JSON escaping.
    /// Returns `buf.count` if no remaining bytes need escaping.
    @usableFromInline
    @inline(__always)
    internal static func findFirstEscapedByte(
        in base: UnsafePointer<UInt8>,
        count: Int,
        from start: Int,
        escapeSlash: Bool
    ) -> Int {
        var cursor = start
        let rawBase = UnsafeRawPointer(base)

        if !escapeSlash {
            // Fast path when withoutEscapingSlashes == true: only (< 0x20), '"', '\\' need escaping.
            let spaces = SIMD16<UInt8>(repeating: ._space)
            let quotes = SIMD16<UInt8>(repeating: ._quote)
            let backslashes = SIMD16<UInt8>(repeating: ._backslash)

            // 32-byte unrolled loop for longer strings (AT-URIs, CIDs, URLs, post text)
            while (count &- cursor) >= 32 {
                let v0 = rawBase.loadUnaligned(fromByteOffset: cursor, as: SIMD16<UInt8>.self)
                let v1 = rawBase.loadUnaligned(fromByteOffset: cursor &+ 16, as: SIMD16<UInt8>.self)
                let m0 = (v0 .< spaces) .| (v0 .== quotes) .| (v0 .== backslashes)
                let m1 = (v1 .< spaces) .| (v1 .== quotes) .| (v1 .== backslashes)
                let combined = simd16MaskToNibbleBitmask(m0 .| m1)
                if combined == 0 {
                    cursor &+= 32
                    continue
                }
                let mask0 = simd16MaskToNibbleBitmask(m0)
                if mask0 != 0 {
                    return cursor &+ (mask0.trailingZeroBitCount &>> 2)
                }
                let mask1 = simd16MaskToNibbleBitmask(m1)
                return cursor &+ 16 &+ (mask1.trailingZeroBitCount &>> 2)
            }

            if (count &- cursor) >= 16 {
                let v = rawBase.loadUnaligned(fromByteOffset: cursor, as: SIMD16<UInt8>.self)
                let m = (v .< spaces) .| (v .== quotes) .| (v .== backslashes)
                let mask = simd16MaskToNibbleBitmask(m)
                if mask != 0 {
                    return cursor &+ (mask.trailingZeroBitCount &>> 2)
                }
                cursor &+= 16
            }

            #if _endian(little)
            if (count &- cursor) >= 8 {
                let u64 = rawBase.loadUnaligned(fromByteOffset: cursor, as: UInt64.self)
                let ones: UInt64 = 0x0101_0101_0101_0101
                let hasCtrl = u64 &- 0x2020_2020_2020_2020
                let hasQuote = (u64 ^ (ones &* UInt64(UInt8._quote))) &- ones
                let hasBackslash = (u64 ^ (ones &* UInt64(UInt8._backslash))) &- ones
                let bits = (hasCtrl | hasQuote | hasBackslash) & ~u64 & 0x8080_8080_8080_8080
                if bits != 0 {
                    return cursor &+ (bits.trailingZeroBitCount &>> 3)
                }
                cursor &+= 8
            }
            #endif

            while cursor < count {
                let b = base[cursor]
                if _slowPath(b < ._space || b == ._quote || b == ._backslash) {
                    return cursor
                }
                cursor &+= 1
            }
            return count
        } else {
            // Also escape forward slash '/'.
            let spaces = SIMD16<UInt8>(repeating: ._space)
            let quotes = SIMD16<UInt8>(repeating: ._quote)
            let slashes = SIMD16<UInt8>(repeating: ._slash)
            let backslashes = SIMD16<UInt8>(repeating: ._backslash)

            while (count &- cursor) >= 32 {
                let v0 = rawBase.loadUnaligned(fromByteOffset: cursor, as: SIMD16<UInt8>.self)
                let v1 = rawBase.loadUnaligned(fromByteOffset: cursor &+ 16, as: SIMD16<UInt8>.self)
                let m0 = (v0 .< spaces) .| (v0 .== quotes) .| (v0 .== slashes) .| (v0 .== backslashes)
                let m1 = (v1 .< spaces) .| (v1 .== quotes) .| (v1 .== slashes) .| (v1 .== backslashes)
                let combined = simd16MaskToNibbleBitmask(m0 .| m1)
                if combined == 0 {
                    cursor &+= 32
                    continue
                }
                let mask0 = simd16MaskToNibbleBitmask(m0)
                if mask0 != 0 {
                    return cursor &+ (mask0.trailingZeroBitCount &>> 2)
                }
                let mask1 = simd16MaskToNibbleBitmask(m1)
                return cursor &+ 16 &+ (mask1.trailingZeroBitCount &>> 2)
            }

            if (count &- cursor) >= 16 {
                let v = rawBase.loadUnaligned(fromByteOffset: cursor, as: SIMD16<UInt8>.self)
                let m = (v .< spaces) .| (v .== quotes) .| (v .== slashes) .| (v .== backslashes)
                let mask = simd16MaskToNibbleBitmask(m)
                if mask != 0 {
                    return cursor &+ (mask.trailingZeroBitCount &>> 2)
                }
                cursor &+= 16
            }

            #if _endian(little)
            if (count &- cursor) >= 8 {
                let u64 = rawBase.loadUnaligned(fromByteOffset: cursor, as: UInt64.self)
                let ones: UInt64 = 0x0101_0101_0101_0101
                let hasCtrl = u64 &- 0x2020_2020_2020_2020
                let hasQuote = (u64 ^ (ones &* UInt64(UInt8._quote))) &- ones
                let hasSlash = (u64 ^ (ones &* UInt64(UInt8._slash))) &- ones
                let hasBackslash = (u64 ^ (ones &* UInt64(UInt8._backslash))) &- ones
                let bits = (hasCtrl | hasQuote | hasSlash | hasBackslash) & ~u64 & 0x8080_8080_8080_8080
                if bits != 0 {
                    return cursor &+ (bits.trailingZeroBitCount &>> 3)
                }
                cursor &+= 8
            }
            #endif

            while cursor < count {
                let b = base[cursor]
                if _slowPath(b < ._space || b == ._quote || b == ._slash || b == ._backslash) {
                    return cursor
                }
                cursor &+= 1
            }
            return count
        }
    }

    @usableFromInline
    @_lifetime(self: copy self)
    mutating func serializeQuotedBuffer(_ base: UnsafePointer<UInt8>?, count: Int, checkForEscapes: Bool) {
        if count == 0 || base == nil {
            data.reserveCapacity(data._count &+ 2)
            data._appendUnchecked(._quote)
            data._appendUnchecked(._quote)
            return
        }
        let ptr = base.unsafelyUnwrapped
        if !checkForEscapes {
            data.reserveCapacity(data._count &+ count &+ 2)
            data._appendUnchecked(._quote)
            data._appendUnchecked(from: UnsafeRawPointer(ptr), count: count)
            data._appendUnchecked(._quote)
            return
        }

        let escapeSlash = !self.withoutEscapingSlashes
        let firstEscape = Self.findFirstEscapedByte(in: ptr, count: count, from: 0, escapeSlash: escapeSlash)
        if _fastPath(firstEscape == count) {
            // Fast path: zero escapes in the entire string — single reserve + quote + memcpy + quote!
            data.reserveCapacity(data._count &+ count &+ 2)
            data._appendUnchecked(._quote)
            data._appendUnchecked(from: UnsafeRawPointer(ptr), count: count)
            data._appendUnchecked(._quote)
            return
        }

        serializeQuotedBufferSlowPath(ptr, count: count, firstEscape: firstEscape, escapeSlash: escapeSlash)
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeEscapedByteInline(_ byte: UInt8) {
        switch byte {
        case ._quote, ._backslash, ._slash:
            data.reserveCapacity(data._count &+ 2)
            data._appendUnchecked(._backslash)
            data._appendUnchecked(byte)
        case 0x0A:
            data.reserveCapacity(data._count &+ 2)
            data._appendUnchecked(._backslash)
            data._appendUnchecked(UInt8(ascii: "n"))
        case 0x0D:
            data.reserveCapacity(data._count &+ 2)
            data._appendUnchecked(._backslash)
            data._appendUnchecked(UInt8(ascii: "r"))
        case 0x09:
            data.reserveCapacity(data._count &+ 2)
            data._appendUnchecked(._backslash)
            data._appendUnchecked(UInt8(ascii: "t"))
        default:
            writeEscapedByte(byte)
        }
    }

    @usableFromInline
    @inline(never)
    @_lifetime(self: copy self)
    mutating func serializeQuotedBufferSlowPath(
        _ ptr: UnsafePointer<UInt8>,
        count: Int,
        firstEscape: Int,
        escapeSlash: Bool
    ) {
        data.reserveCapacity(data._count &+ count &+ 16)
        data._appendUnchecked(._quote)
        if firstEscape > 0 {
            data._appendUnchecked(from: UnsafeRawPointer(ptr), count: firstEscape)
        }
        writeEscapedByteInline(ptr[firstEscape])
        var mark = firstEscape &+ 1
        while mark < count {
            let nextEscape = Self.findFirstEscapedByte(in: ptr, count: count, from: mark, escapeSlash: escapeSlash)
            let chunkLen = nextEscape &- mark
            if chunkLen > 0 {
                write(pointer: ptr.advanced(by: mark), count: chunkLen)
            }
            if nextEscape == count {
                break
            }
            writeEscapedByteInline(ptr[nextEscape])
            mark = nextEscape &+ 1
        }
        write(ascii: ._quote)
    }
    
    @usableFromInline
    @_lifetime(self: copy self)
    mutating func serializeStringContentsSpan(_ span: UTF8Span) {
        let byteSpan = span.span
        let count = byteSpan.count
        if count == 0 {
            return
        }
        byteSpan.withUnsafeBufferPointer { buf in
            let ptr = buf.baseAddress.unsafelyUnwrapped
            let escapeSlash = !self.withoutEscapingSlashes
            var mark = 0
            while mark < count {
                let nextEscape = Self.findFirstEscapedByte(in: ptr, count: count, from: mark, escapeSlash: escapeSlash)
                let chunkLen = nextEscape &- mark
                if chunkLen > 0 {
                    write(pointer: ptr.advanced(by: mark), count: chunkLen)
                }
                if nextEscape == count {
                    break
                }
                writeEscapedByte(ptr[nextEscape])
                mark = nextEscape &+ 1
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func serializeStringContentsSpanNoEscapes(_ span: UTF8Span) {
        if span.isEmpty {
            return
        }
        self.write(buffer: span.span.bytes)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func serializeString(_ str: String, checkForEscapes: Bool) {
        let done: Void? = str.utf8.withContiguousStorageIfAvailable { buf in
            self.serializeQuotedBuffer(buf.baseAddress, count: buf.count, checkForEscapes: checkForEscapes)
        }
        if done != nil { return }
        serializeStringSpan(str.utf8Span, checkForEscapes: checkForEscapes)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func serializeStringSpan(_ str: borrowing UTF8Span, checkForEscapes: Bool) {
        let byteSpan = str.span
        let count = byteSpan.count
        if count == 0 {
            data.reserveCapacity(data._count &+ 2)
            data._appendUnchecked(._quote)
            data._appendUnchecked(._quote)
            return
        }
        byteSpan.withUnsafeBufferPointer { buf in
            self.serializeQuotedBuffer(buf.baseAddress, count: count, checkForEscapes: checkForEscapes)
        }
    }

    /// Fused key emitter for compact JSON objects: writes optional `,`, `"`, key bytes, `"`, `:`
    /// with a single capacity check when `!pretty && !checkForEscapes`.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeObjectKey(_ key: UTF8Span, first: Bool, checkForEscapes: Bool) {
        if _fastPath(!pretty && !checkForEscapes) {
            let byteSpan = key.span
            let count = byteSpan.count
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ count &+ extra)
            if !first {
                data._appendUnchecked(._comma)
            }
            data._appendUnchecked(._quote)
            if count > 0 {
                byteSpan.withUnsafeBufferPointer { buf in
                    data._appendUnchecked(from: UnsafeRawPointer(buf.baseAddress!), count: count)
                }
            }
            data._appendUnchecked(._quote)
            data._appendUnchecked(._colon)
            return
        }
        prepareForObjectKey(first: first)
        serializeStringSpan(key, checkForEscapes: checkForEscapes)
        prepareForObjectValue()
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func prepareForArray(depth: Int) throws(JSONError) {
        guard depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries()
        }
        
        write(ascii: ._openbracket)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func prepareForArrayElement(first: Bool) {
        if _slowPath(pretty) {
            if first {
                write(ascii: ._newline)
                incIndent()
            } else {
                write(",\n")
            }
            writeIndent()
        } else if !first {
            write(ascii: ._comma)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func finishArray() {
        if _slowPath(pretty) {
            write(ascii: ._newline)
            decAndWriteIndent()
        }
        write(ascii: ._closebracket)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func prepareForObject(depth: Int) throws(JSONError) {
        guard depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries()
        }
        
        self.write(ascii: ._openbrace)
        if _slowPath(pretty) {
            self.write(ascii: ._newline)
            incIndent()
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func prepareForObjectKey(first: Bool) {
        if _slowPath(pretty) {
            if !first {
                self.write(",\n")
            }
            writeIndent()
        } else if !first {
            self.write(ascii: ._comma)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func prepareForObjectValue() {
        if _slowPath(pretty) {
            self.write(" : ")
        } else {
            self.write(ascii: ._colon)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func finishObject() {
        if _slowPath(pretty) {
            self.write(ascii: ._newline)
            decAndWriteIndent()
        }
        self.write(ascii: ._closebrace)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func incIndent() {
        indent &+= 1
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func incAndWriteIndent() {
        indent &+= 1
        writeIndent()
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func decAndWriteIndent() {
        indent &-= 1
        writeIndent()
    }
    
    @usableFromInline
    @_lifetime(self: copy self)
    mutating func writeIndent() {
        switch indent {
        case 0:  break
        case 1:  self.write("  ")
        case 2:  self.write("    ")
        case 3:  self.write("      ")
        case 4:  self.write("        ")
        case 5:  self.write("          ")
        case 6:  self.write("            ")
        case 7:  self.write("              ")
        case 8:  self.write("                ")
        case 9:  self.write("                  ")
        case 10: self.write("                    ")
        default:
            for _ in 0..<indent {
                self.write("  ")
            }
        }
    }
}
