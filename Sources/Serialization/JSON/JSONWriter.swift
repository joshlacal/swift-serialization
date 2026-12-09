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
@frozen
@usableFromInline
internal struct JSONWriter: ~Copyable {
    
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
    internal var omitRootObjectBraces = false
    
    @usableFromInline
    internal var data: GrowableEncodingBytes
    
    @inlinable
    internal init(pretty: Bool, withoutEscapingSlashes: Bool, initialCapacity: Int = 0) {
        self.data = initialCapacity > 0 ? GrowableEncodingBytes(capacity: initialCapacity) : GrowableEncodingBytes()
        self.pretty = pretty
        self.withoutEscapingSlashes = withoutEscapingSlashes
    }

    @inlinable
    internal init(pretty: Bool, withoutEscapingSlashes: Bool, stackBuffer: UnsafeMutableRawPointer, stackCapacity: Int) {
        self.data = GrowableEncodingBytes(_unsafeStackBuffer: stackBuffer, capacity: stackCapacity)
        self.pretty = pretty
        self.withoutEscapingSlashes = withoutEscapingSlashes
    }
    
    @inlinable
    @inline(__always)
    mutating func write(_ string: StaticString) {
        write(pointer: string.utf8Start, count: string.utf8CodeUnitCount)
    }
    
    @inlinable
    @inline(__always)
    mutating func write(contentsOf sequence: some Sequence<UInt8>) {
        let done: Void? = sequence.withContiguousStorageIfAvailable {
            self.write(buffer: RawSpan(_unsafeElements: $0))
        }
        if done != nil { return }
        self.write(slowpathContentsOf: sequence)
    }
    
    @usableFromInline
    @inline(never)
    @_optimize(size)
    mutating func write(slowpathContentsOf sequence: some Sequence<UInt8>) {
        for byte in sequence {
            self.write(ascii: byte)
        }
    }
    
    @inlinable
    @inline(__always)
    mutating func write(ascii: UInt8) {
        data.append(ascii)
    }
    
    @inlinable
    @inline(__always)
    mutating func write(pointer: UnsafePointer<UInt8>, count: Int) {
        guard count > 0 else { return }
        data.reserveCapacity(data._count &+ count)
        data._appendUnchecked(from: UnsafeRawPointer(pointer), count: count)
    }
    
    @inlinable
    @inline(__always)
    mutating func write(buffer: RawSpan) {
        data.append(buffer)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
    mutating func serializeSimpleStringContentsSpan(_ span: UTF8Span) {
        write(buffer: span.span.bytes)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
    mutating func serializeSimpleStringContentsSpan(_ span: Span<UInt8>) {
        write(buffer: span.bytes)
    }
    
    // Shortcut for strings known not to require escapes, like numbers.
    @inlinable
    @inline(__always)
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
    
    /// Copies `count` bytes from `src` to `dst` using overlapping unaligned scalar stores for `<= 16` bytes
    /// (avoiding `memcpy` calls for short JSON keys, small strings, and literals).
    @inlinable
    @inline(__always)
    internal static func _copySmallBytes(_ dst: UnsafeMutableRawPointer, from src: UnsafeRawPointer, count: Int) {
        if _fastPath(count <= 16) {
            if count >= 8 {
                let w0 = src.loadUnaligned(fromByteOffset: 0, as: UInt64.self)
                let w1 = src.loadUnaligned(fromByteOffset: count &- 8, as: UInt64.self)
                dst.storeBytes(of: w0, toByteOffset: 0, as: UInt64.self)
                dst.storeBytes(of: w1, toByteOffset: count &- 8, as: UInt64.self)
            } else if count >= 4 {
                let w0 = src.loadUnaligned(fromByteOffset: 0, as: UInt32.self)
                let w1 = src.loadUnaligned(fromByteOffset: count &- 4, as: UInt32.self)
                dst.storeBytes(of: w0, toByteOffset: 0, as: UInt32.self)
                dst.storeBytes(of: w1, toByteOffset: count &- 4, as: UInt32.self)
            } else if count >= 2 {
                let w0 = src.loadUnaligned(fromByteOffset: 0, as: UInt16.self)
                let w1 = src.loadUnaligned(fromByteOffset: count &- 2, as: UInt16.self)
                dst.storeBytes(of: w0, toByteOffset: 0, as: UInt16.self)
                dst.storeBytes(of: w1, toByteOffset: count &- 2, as: UInt16.self)
            } else if count == 1 {
                dst.storeBytes(of: src.load(as: UInt8.self), as: UInt8.self)
            }
            return
        }
        dst.copyMemory(from: src, byteCount: count)
    }

    @inlinable
    @inline(__always)
    internal static func _storeQuoteColon(at dst: UnsafeMutableRawPointer) {
        #if _endian(little)
        // '"' (0x22) followed by ':' (0x3A)
        dst.storeBytes(of: UInt16(0x3A22), as: UInt16.self)
        #else
        dst.storeBytes(of: UInt8._quote, toByteOffset: 0, as: UInt8.self)
        dst.storeBytes(of: UInt8._colon, toByteOffset: 1, as: UInt8.self)
        #endif
    }

    @inlinable
    @inline(__always)
    internal static func _storeTrue(at dst: UnsafeMutableRawPointer) {
        #if _endian(little)
        dst.storeBytes(of: UInt32(0x6575_7274), as: UInt32.self)
        #else
        let lit: StaticString = "true"
        dst.copyMemory(from: UnsafeRawPointer(lit.utf8Start), byteCount: 4)
        #endif
    }

    @inlinable
    @inline(__always)
    internal static func _storeFalse(at dst: UnsafeMutableRawPointer) {
        #if _endian(little)
        dst.storeBytes(of: UInt32(0x736C_6166), toByteOffset: 0, as: UInt32.self)
        dst.storeBytes(of: UInt8(ascii: "e"), toByteOffset: 4, as: UInt8.self)
        #else
        let lit: StaticString = "false"
        dst.copyMemory(from: UnsafeRawPointer(lit.utf8Start), byteCount: 5)
        #endif
    }

    @inlinable
    @inline(__always)
    internal static func _storeNull(at dst: UnsafeMutableRawPointer) {
        #if _endian(little)
        dst.storeBytes(of: UInt32(0x6C6C_756E), as: UInt32.self)
        #else
        let lit: StaticString = "null"
        dst.copyMemory(from: UnsafeRawPointer(lit.utf8Start), byteCount: 4)
        #endif
    }

    /// 200-byte lookup table of two-digit ASCII decimal pairs ("00"..."99").
    @usableFromInline
    internal static let digitPairsTable: StaticString = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899"

    @inlinable
    @inline(__always)
    internal static func _storeDigitPair(_ v: Int, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) {
        let pair = table.loadUnaligned(fromByteOffset: v &<< 1, as: UInt16.self)
        dst.storeBytes(of: pair, as: UInt16.self)
    }

    @inline(__always)
    private static func _write4DigitsPadded(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        let q = (v &* 5243) &>> 19
        let r = v &- q &* 100
        _storeDigitPair(Int(q), at: dst, table: table)
        _storeDigitPair(Int(r), at: dst.advanced(by: 2), table: table)
        return dst.advanced(by: 4)
    }

    @inline(__always)
    private static func _write8DigitsPadded(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        let hi4 = UInt32(truncatingIfNeeded: (UInt64(v) &* 1_759_218_605) &>> 44)
        let lo4 = v &- hi4 &* 10_000
        let p = _write4DigitsPadded(hi4, at: dst, table: table)
        return _write4DigitsPadded(lo4, at: p, table: table)
    }

    @inline(__always)
    private static func _writeUpTo4Digits(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        if v >= 100 {
            let q = (v &* 5243) &>> 19
            let r = v &- q &* 100
            if q >= 10 {
                _storeDigitPair(Int(q), at: dst, table: table)
                _storeDigitPair(Int(r), at: dst.advanced(by: 2), table: table)
                return dst.advanced(by: 4)
            } else {
                dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: q), as: UInt8.self)
                _storeDigitPair(Int(r), at: dst.advanced(by: 1), table: table)
                return dst.advanced(by: 3)
            }
        } else if v >= 10 {
            _storeDigitPair(Int(v), at: dst, table: table)
            return dst.advanced(by: 2)
        } else {
            dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: v), as: UInt8.self)
            return dst.advanced(by: 1)
        }
    }

    @inline(__always)
    private static func _writeUpTo8Digits(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        if v >= 10_000 {
            let hi4 = UInt32(truncatingIfNeeded: (UInt64(v) &* 1_759_218_605) &>> 44)
            let lo4 = v &- hi4 &* 10_000
            let p = _writeUpTo4Digits(hi4, at: dst, table: table)
            return _write4DigitsPadded(lo4, at: p, table: table)
        }
        return _writeUpTo4Digits(v, at: dst, table: table)
    }

    /// Writes a `UInt8` directly into `data`, assuming at least 3 bytes of free capacity are reserved.
    @inlinable
    @inline(__always)
    mutating func _writeUInt8Reserved(_ value: UInt8) {
        let currentCount = data._count
        let dst = data._freePointer
        if value < 10 {
            dst.storeBytes(of: UInt8(ascii: "0") &+ value, toByteOffset: 0, as: UInt8.self)
            data._count = currentCount &+ 1
        } else if value < 100 {
            let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
            Self._storeDigitPair(Int(value), at: dst, table: table)
            data._count = currentCount &+ 2
        } else {
            let hundreds: UInt8 = value >= 200 ? 2 : 1
            let rem = Int(value &- (hundreds &* 100))
            let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
            dst.storeBytes(of: UInt8(ascii: "0") &+ hundreds, toByteOffset: 0, as: UInt8.self)
            Self._storeDigitPair(rem, at: dst.advanced(by: 1), table: table)
            data._count = currentCount &+ 3
        }
    }

    /// Writes a `UInt64` directly into `data`, assuming at least 20 bytes of free capacity are reserved.
    @inlinable
    @inline(__always)
    mutating func _writeUInt64Reserved(_ value: UInt64) {
        let currentCount = data._count
        if _fastPath(value < 100) {
            let dst = data._freePointer
            if value < 10 {
                dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: value), toByteOffset: 0, as: UInt8.self)
                data._count = currentCount &+ 1
            } else {
                let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
                Self._storeDigitPair(Int(truncatingIfNeeded: value), at: dst, table: table)
                data._count = currentCount &+ 2
            }
            return
        }
        _writeLargeUInt64Reserved(value)
    }

    /// Formats `value >= 100` directly into `data` using parallel 8-digit/4-digit divisionless splitting,
    /// assuming at least 20 bytes of free capacity are reserved.
    @usableFromInline
    mutating func _writeLargeUInt64Reserved(_ value: UInt64) {
        let currentCount = data._count
        let start = data._freePointer
        let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
        let end: UnsafeMutableRawPointer
        if value < 10_000 {
            let v32 = UInt32(truncatingIfNeeded: value)
            let q = (v32 &* 5243) &>> 19
            let r = v32 &- q &* 100
            if q < 10 {
                start.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: q), as: UInt8.self)
                Self._storeDigitPair(Int(r), at: start.advanced(by: 1), table: table)
                end = start.advanced(by: 3)
            } else {
                Self._storeDigitPair(Int(q), at: start, table: table)
                Self._storeDigitPair(Int(r), at: start.advanced(by: 2), table: table)
                end = start.advanced(by: 4)
            }
        } else if value < 100_000_000 {
            let v32 = UInt32(truncatingIfNeeded: value)
            let hi4 = UInt32(truncatingIfNeeded: (value &* 1_759_218_605) &>> 44)
            let lo4 = v32 &- hi4 &* 10_000
            let p = Self._writeUpTo4Digits(hi4, at: start, table: table)
            end = Self._write4DigitsPadded(lo4, at: p, table: table)
        } else if value < 10_000_000_000_000_000 {
            let hi8 = value / 100_000_000
            let lo8 = UInt32(truncatingIfNeeded: value &- hi8 &* 100_000_000)
            let p = Self._writeUpTo8Digits(UInt32(truncatingIfNeeded: hi8), at: start, table: table)
            end = Self._write8DigitsPadded(lo8, at: p, table: table)
        } else {
            let top4 = value / 10_000_000_000_000_000
            let rem16 = value &- top4 &* 10_000_000_000_000_000
            let mid8 = rem16 / 100_000_000
            let lo8 = UInt32(truncatingIfNeeded: rem16 &- mid8 &* 100_000_000)
            let p1 = Self._writeUpTo4Digits(UInt32(truncatingIfNeeded: top4), at: start, table: table)
            let p2 = Self._write8DigitsPadded(UInt32(truncatingIfNeeded: mid8), at: p1, table: table)
            end = Self._write8DigitsPadded(lo8, at: p2, table: table)
        }
        data._count = currentCount &+ start.distance(to: end)
    }

    /// Writes `value` (`0 <= value < 10^19`) as exactly 19 zero-padded ASCII digits, assuming >= 19 bytes reserved.
    @usableFromInline
    @_optimize(size)
    mutating func _writeZeroPadded19DigitsReserved(_ value: UInt64) {
        let currentCount = data._count
        let start = data._freePointer
        let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
        let top3 = value / 10_000_000_000_000_000
        let rem16 = value &- top3 &* 10_000_000_000_000_000
        let mid8 = rem16 / 100_000_000
        let lo8 = UInt32(truncatingIfNeeded: rem16 &- mid8 &* 100_000_000)
        let top32 = UInt32(truncatingIfNeeded: top3)
        let hundreds = (top32 &* 5243) &>> 19
        let rem2 = top32 &- hundreds &* 100
        start.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: hundreds), as: UInt8.self)
        Self._storeDigitPair(Int(rem2), at: start.advanced(by: 1), table: table)
        let p2 = Self._write8DigitsPadded(UInt32(truncatingIfNeeded: mid8), at: start.advanced(by: 3), table: table)
        _ = Self._write8DigitsPadded(lo8, at: p2, table: table)
        data._count = currentCount &+ 19
    }

    /// Writes a `UInt128` directly into `data`, assuming at least 39 bytes of free capacity are reserved.
    @usableFromInline
    @_optimize(size)
    mutating func _writeUInt128Reserved(_ value: UInt128) {
        if value <= UInt128(UInt64.max) {
            _writeUInt64Reserved(UInt64(truncatingIfNeeded: value))
            return
        }
        let ten19: UInt128 = 10_000_000_000_000_000_000
        let (q1, r1) = value.quotientAndRemainder(dividingBy: ten19)
        if q1 <= UInt128(UInt64.max) {
            _writeUInt64Reserved(UInt64(truncatingIfNeeded: q1))
            _writeZeroPadded19DigitsReserved(UInt64(truncatingIfNeeded: r1))
        } else {
            let (q2, r2) = q1.quotientAndRemainder(dividingBy: ten19)
            _writeUInt64Reserved(UInt64(truncatingIfNeeded: q2))
            _writeZeroPadded19DigitsReserved(UInt64(truncatingIfNeeded: r2))
            _writeZeroPadded19DigitsReserved(UInt64(truncatingIfNeeded: r1))
        }
    }

    @inlinable
    @inline(__always)
    mutating func writeFiniteDoubleReserved(_ value: Double) {
        let written = JSONFloatFormatter.writeFiniteDouble(value, into: data._freePointer)
        data._count &+= written
    }

    @inlinable
    @inline(__always)
    mutating func writeFiniteDouble(_ value: Double) {
        data.reserveCapacity(data._count &+ 36)
        writeFiniteDoubleReserved(value)
    }

    @inlinable
    @inline(__always)
    mutating func writeFiniteFloatReserved(_ value: Float) {
        let written = JSONFloatFormatter.writeFiniteFloat(value, into: data._freePointer)
        data._count &+= written
    }

    @inlinable
    @inline(__always)
    mutating func writeFiniteFloat(_ value: Float) {
        data.reserveCapacity(data._count &+ 36)
        writeFiniteFloatReserved(value)
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: UInt64) {
        let currentCount = data._count
        if _fastPath(value < 100) {
            data.reserveCapacity(currentCount &+ 2)
            let dst = data._freePointer
            if value < 10 {
                dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: value), toByteOffset: 0, as: UInt8.self)
                data._count = currentCount &+ 1
            } else {
                let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
                Self._storeDigitPair(Int(truncatingIfNeeded: value), at: dst, table: table)
                data._count = currentCount &+ 2
            }
            return
        }
        data.reserveCapacity(currentCount &+ 20)
        _writeLargeUInt64Reserved(value)
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: Int64) {
        if _fastPath(value >= 0) {
            writeInteger(UInt64(bitPattern: value))
        } else {
            data.reserveCapacity(data._count &+ 20)
            data._appendUnchecked(._minus)
            _writeUInt64Reserved(0 &- UInt64(bitPattern: value))
        }
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: Int) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: Int8) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: Int16) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: Int32) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: UInt) {
        writeInteger(UInt64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: UInt8) {
        data.reserveCapacity(data._count &+ 3)
        _writeUInt8Reserved(value)
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: UInt16) {
        writeInteger(UInt64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: UInt32) {
        writeInteger(UInt64(value))
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: UInt128) {
        if _fastPath(value <= UInt128(UInt64.max)) {
            writeInteger(UInt64(truncatingIfNeeded: value))
            return
        }
        data.reserveCapacity(data._count &+ 40)
        _writeUInt128Reserved(value)
    }

    @inlinable
    @inline(__always)
    mutating func writeInteger(_ value: Int128) {
        if _fastPath(value >= 0) {
            writeInteger(UInt128(bitPattern: value))
        } else {
            data.reserveCapacity(data._count &+ 40)
            data._appendUnchecked(._minus)
            _writeUInt128Reserved(0 &- UInt128(bitPattern: value))
        }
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
        // Explicit 8-lane narrowing avoids an out-of-line SIMD8.init(truncatingIfNeeded:) call + register spills
        // in Release builds and reliably fuses into a single ARM64 `shrn.8b`.
        let s = unsafeBitCast(mask, to: SIMD8<UInt16>.self) &>> 4
        let nibbles = SIMD8<UInt8>(
            UInt8(truncatingIfNeeded: s[0]), UInt8(truncatingIfNeeded: s[1]),
            UInt8(truncatingIfNeeded: s[2]), UInt8(truncatingIfNeeded: s[3]),
            UInt8(truncatingIfNeeded: s[4]), UInt8(truncatingIfNeeded: s[5]),
            UInt8(truncatingIfNeeded: s[6]), UInt8(truncatingIfNeeded: s[7])
        )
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

    @inline(__always)
    private static func _writeEscapedByteUnchecked(_ byte: UInt8, to dst: inout UnsafeMutableRawPointer) {
        switch byte {
        case ._quote, ._backslash, ._slash:
            dst.storeBytes(of: ._backslash, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: byte, toByteOffset: 1, as: UInt8.self)
            dst = dst.advanced(by: 2)
        case 0x0A:
            #if _endian(little)
            dst.storeBytes(of: UInt16(0x6E5C), as: UInt16.self) // \n
            #else
            dst.storeBytes(of: ._backslash, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "n"), toByteOffset: 1, as: UInt8.self)
            #endif
            dst = dst.advanced(by: 2)
        case 0x0D:
            #if _endian(little)
            dst.storeBytes(of: UInt16(0x725C), as: UInt16.self) // \r
            #else
            dst.storeBytes(of: ._backslash, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "r"), toByteOffset: 1, as: UInt8.self)
            #endif
            dst = dst.advanced(by: 2)
        case 0x09:
            #if _endian(little)
            dst.storeBytes(of: UInt16(0x745C), as: UInt16.self) // \t
            #else
            dst.storeBytes(of: ._backslash, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "t"), toByteOffset: 1, as: UInt8.self)
            #endif
            dst = dst.advanced(by: 2)
        case 0x08:
            #if _endian(little)
            dst.storeBytes(of: UInt16(0x625C), as: UInt16.self) // \b
            #else
            dst.storeBytes(of: ._backslash, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "b"), toByteOffset: 1, as: UInt8.self)
            #endif
            dst = dst.advanced(by: 2)
        case 0x0C:
            #if _endian(little)
            dst.storeBytes(of: UInt16(0x665C), as: UInt16.self) // \f
            #else
            dst.storeBytes(of: ._backslash, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "f"), toByteOffset: 1, as: UInt8.self)
            #endif
            dst = dst.advanced(by: 2)
        default:
            // Control character 0x00...0x1F -> \u00XX (6 bytes)
            let src = UnsafeRawPointer(Self.controlEscapeTable.utf8Start).advanced(by: 8 &* Int(byte))
            dst.storeBytes(of: src.loadUnaligned(fromByteOffset: 0, as: UInt32.self), toByteOffset: 0, as: UInt32.self)
            dst.storeBytes(of: src.loadUnaligned(fromByteOffset: 4, as: UInt16.self), toByteOffset: 4, as: UInt16.self)
            dst = dst.advanced(by: 6)
        }
    }

    @usableFromInline
    @inline(never)
    mutating func writeEscapedByte(_ byte: UInt8) {
        data.reserveCapacity(data._count &+ 6)
        var dst = data._freePointer
        let start = dst
        Self._writeEscapedByteUnchecked(byte, to: &dst)
        data._count &+= start.distance(to: dst)
    }

    /// Branchless 8-byte SWAR JSON escape test (little-endian). Returns non-zero iff any lane
    /// holds a control byte (`< 0x20`), `"`, `\`, or (when `escapeSlash`) `/`. When non-zero,
    /// `trailingZeroBitCount >> 3` is the exact index of the first byte needing escaping.
    @inlinable
    @inline(__always)
    internal static func _swarWordNeedsEscape(_ u64: UInt64, escapeSlash: Bool) -> UInt64 {
        let ones: UInt64 = 0x0101_0101_0101_0101
        let hasCtrl = u64 &- 0x2020_2020_2020_2020
        let hasQuote = (u64 ^ (ones &* UInt64(UInt8._quote))) &- ones
        let hasBackslash = (u64 ^ (ones &* UInt64(UInt8._backslash))) &- ones
        var m = hasCtrl | hasQuote | hasBackslash
        if escapeSlash {
            let hasSlash = (u64 ^ (ones &* UInt64(UInt8._slash))) &- ones
            m |= hasSlash
        }
        return m & ~u64 & 0x8080_8080_8080_8080
    }

    /// Single-pass SIMD16 scan-and-store for clean quoted strings (with optional trailing `:` for keys).
    /// Caller must reserve at least `count + (appendColon ? 3 : 2)` bytes of free capacity before calling.
    @usableFromInline
    @inline(never)
    mutating func _writeQuotedBytesReserved(
        _ ptr: UnsafePointer<UInt8>,
        count: Int,
        escapeSlash: Bool,
        appendColon: Bool
    ) {
        let startCount = data._count
        let base = data._freePointer
        base.storeBytes(of: ._quote, as: UInt8.self)
        let dst = base.advanced(by: 1)
        let rawSrc = UnsafeRawPointer(ptr)
        var i = 0

        if !escapeSlash {
            #if !SERIALIZATION_SCALAR_EMBEDDED && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
            let spaces = SIMD16<UInt8>(repeating: ._space)
            let quotes = SIMD16<UInt8>(repeating: ._quote)
            let backslashes = SIMD16<UInt8>(repeating: ._backslash)

            while (count &- i) >= 16 {
                let v = rawSrc.loadUnaligned(fromByteOffset: i, as: SIMD16<UInt8>.self)
                let m = (v .< spaces) .| (v .== quotes) .| (v .== backslashes)
                dst.storeBytes(of: v, toByteOffset: i, as: SIMD16<UInt8>.self)
                #if arch(x86_64)
                let p = unsafeBitCast(m, to: SIMD2<UInt64>.self)
                if _slowPath((p[0] | p[1]) != 0) {
                    let mask = Self.simd16MaskToNibbleBitmask(m)
                    let escOff = i &+ (mask.trailingZeroBitCount &>> 2)
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: false, appendColon: appendColon)
                    return
                }
                #else
                let mask = Self.simd16MaskToNibbleBitmask(m)
                if _slowPath(mask != 0) {
                    let escOff = i &+ (mask.trailingZeroBitCount &>> 2)
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: false, appendColon: appendColon)
                    return
                }
                #endif
                i &+= 16
            }
            #elseif _endian(little)
            while (count &- i) >= 8 {
                let w = rawSrc.loadUnaligned(fromByteOffset: i, as: UInt64.self)
                let bits = Self._swarWordNeedsEscape(w, escapeSlash: false)
                dst.storeBytes(of: w, toByteOffset: i, as: UInt64.self)
                if _slowPath(bits != 0) {
                    let escOff = i &+ (bits.trailingZeroBitCount &>> 3)
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: false, appendColon: appendColon)
                    return
                }
                i &+= 8
            }
            #endif

            #if _endian(little)
            let rem = count &- i
            if rem >= 8 {
                let w0 = rawSrc.loadUnaligned(fromByteOffset: i, as: UInt64.self)
                let w1 = rawSrc.loadUnaligned(fromByteOffset: count &- 8, as: UInt64.self)
                let b0 = Self._swarWordNeedsEscape(w0, escapeSlash: false)
                let b1 = Self._swarWordNeedsEscape(w1, escapeSlash: false)
                dst.storeBytes(of: w0, toByteOffset: i, as: UInt64.self)
                if _fastPath((b0 | b1) == 0) {
                    dst.storeBytes(of: w1, toByteOffset: count &- 8, as: UInt64.self)
                    i = count
                } else {
                    let escOff: Int
                    if b0 != 0 {
                        escOff = i &+ (b0.trailingZeroBitCount &>> 3)
                    } else {
                        dst.storeBytes(of: w1, toByteOffset: count &- 8, as: UInt64.self)
                        escOff = (count &- 8) &+ (b1.trailingZeroBitCount &>> 3)
                    }
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: false, appendColon: appendColon)
                    return
                }
            } else if rem >= 4 {
                let w0 = rawSrc.loadUnaligned(fromByteOffset: i, as: UInt32.self)
                let w1 = rawSrc.loadUnaligned(fromByteOffset: count &- 4, as: UInt32.self)
                let combined = UInt64(w0) | (UInt64(w1) &<< 32)
                if _fastPath(Self._swarWordNeedsEscape(combined, escapeSlash: false) == 0) {
                    dst.storeBytes(of: w0, toByteOffset: i, as: UInt32.self)
                    dst.storeBytes(of: w1, toByteOffset: count &- 4, as: UInt32.self)
                    i = count
                }
            }
            #endif

            while i < count {
                let b = ptr[i]
                if _slowPath(b < ._space || b == ._quote || b == ._backslash) {
                    data._count = startCount &+ 1 &+ i
                    _finishQuotedSlowPath(ptr, count: count, from: i, escapeSlash: false, appendColon: appendColon)
                    return
                }
                dst.storeBytes(of: b, toByteOffset: i, as: UInt8.self)
                i &+= 1
            }
        } else {
            #if !SERIALIZATION_SCALAR_EMBEDDED && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
            let spaces = SIMD16<UInt8>(repeating: ._space)
            let quotes = SIMD16<UInt8>(repeating: ._quote)
            let slashes = SIMD16<UInt8>(repeating: ._slash)
            let backslashes = SIMD16<UInt8>(repeating: ._backslash)

            while (count &- i) >= 16 {
                let v = rawSrc.loadUnaligned(fromByteOffset: i, as: SIMD16<UInt8>.self)
                let m = (v .< spaces) .| (v .== quotes) .| (v .== slashes) .| (v .== backslashes)
                dst.storeBytes(of: v, toByteOffset: i, as: SIMD16<UInt8>.self)
                #if arch(x86_64)
                let p = unsafeBitCast(m, to: SIMD2<UInt64>.self)
                if _slowPath((p[0] | p[1]) != 0) {
                    let mask = Self.simd16MaskToNibbleBitmask(m)
                    let escOff = i &+ (mask.trailingZeroBitCount &>> 2)
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: true, appendColon: appendColon)
                    return
                }
                #else
                let mask = Self.simd16MaskToNibbleBitmask(m)
                if _slowPath(mask != 0) {
                    let escOff = i &+ (mask.trailingZeroBitCount &>> 2)
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: true, appendColon: appendColon)
                    return
                }
                #endif
                i &+= 16
            }
            #elseif _endian(little)
            while (count &- i) >= 8 {
                let w = rawSrc.loadUnaligned(fromByteOffset: i, as: UInt64.self)
                let bits = Self._swarWordNeedsEscape(w, escapeSlash: true)
                dst.storeBytes(of: w, toByteOffset: i, as: UInt64.self)
                if _slowPath(bits != 0) {
                    let escOff = i &+ (bits.trailingZeroBitCount &>> 3)
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: true, appendColon: appendColon)
                    return
                }
                i &+= 8
            }
            #endif

            #if _endian(little)
            let rem = count &- i
            if rem >= 8 {
                let w0 = rawSrc.loadUnaligned(fromByteOffset: i, as: UInt64.self)
                let w1 = rawSrc.loadUnaligned(fromByteOffset: count &- 8, as: UInt64.self)
                let b0 = Self._swarWordNeedsEscape(w0, escapeSlash: true)
                let b1 = Self._swarWordNeedsEscape(w1, escapeSlash: true)
                dst.storeBytes(of: w0, toByteOffset: i, as: UInt64.self)
                if _fastPath((b0 | b1) == 0) {
                    dst.storeBytes(of: w1, toByteOffset: count &- 8, as: UInt64.self)
                    i = count
                } else {
                    let escOff: Int
                    if b0 != 0 {
                        escOff = i &+ (b0.trailingZeroBitCount &>> 3)
                    } else {
                        dst.storeBytes(of: w1, toByteOffset: count &- 8, as: UInt64.self)
                        escOff = (count &- 8) &+ (b1.trailingZeroBitCount &>> 3)
                    }
                    data._count = startCount &+ 1 &+ escOff
                    _finishQuotedSlowPath(ptr, count: count, from: escOff, escapeSlash: true, appendColon: appendColon)
                    return
                }
            } else if rem >= 4 {
                let w0 = rawSrc.loadUnaligned(fromByteOffset: i, as: UInt32.self)
                let w1 = rawSrc.loadUnaligned(fromByteOffset: count &- 4, as: UInt32.self)
                let combined = UInt64(w0) | (UInt64(w1) &<< 32)
                if _fastPath(Self._swarWordNeedsEscape(combined, escapeSlash: true) == 0) {
                    dst.storeBytes(of: w0, toByteOffset: i, as: UInt32.self)
                    dst.storeBytes(of: w1, toByteOffset: count &- 4, as: UInt32.self)
                    i = count
                }
            }
            #endif

            while i < count {
                let b = ptr[i]
                if _slowPath(b < ._space || b == ._quote || b == ._slash || b == ._backslash) {
                    data._count = startCount &+ 1 &+ i
                    _finishQuotedSlowPath(ptr, count: count, from: i, escapeSlash: true, appendColon: appendColon)
                    return
                }
                dst.storeBytes(of: b, toByteOffset: i, as: UInt8.self)
                i &+= 1
            }
        }

        if appendColon {
            Self._storeQuoteColon(at: dst.advanced(by: count))
            data._count = startCount &+ count &+ 3
        } else {
            dst.storeBytes(of: ._quote, toByteOffset: count, as: UInt8.self)
            data._count = startCount &+ count &+ 2
        }
    }

    /// Mask-draining SIMD16 escape emitter invoked from the exact first escaped byte offset.
    /// Pre-reserves chunked worst-case output capacity (`<= 1024 * 6 + 4`) and drains all escapes
    /// in each 16-byte vector via a single register cursor with zero inner `reserveCapacity` calls.
    @usableFromInline
    @inline(never)
    mutating func _finishQuotedSlowPath(
        _ ptr: UnsafePointer<UInt8>,
        count: Int,
        from firstEscape: Int,
        escapeSlash: Bool,
        appendColon: Bool
    ) {
        let rawSrc = UnsafeRawPointer(ptr)
        var i = firstEscape
        #if !SERIALIZATION_SCALAR_EMBEDDED && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
        let spaces = SIMD16<UInt8>(repeating: ._space)
        let quotes = SIMD16<UInt8>(repeating: ._quote)
        let slashes = SIMD16<UInt8>(repeating: ._slash)
        let backslashes = SIMD16<UInt8>(repeating: ._backslash)
        #endif

        while i < count {
            let remaining = count &- i
            let chunkBytes = remaining <= 1024 ? remaining : 1024
            let chunkEnd = i &+ chunkBytes
            // Worst case: 6 bytes per input byte + 2 bytes for closing `"` and optional `:`.
            data.reserveCapacity(data._count &+ chunkBytes &* 6 &+ 4)
            let startPtr = data._freePointer
            var dst = startPtr

            if i == firstEscape {
                Self._writeEscapedByteUnchecked(ptr[i], to: &dst)
                i &+= 1
            }

            #if !SERIALIZATION_SCALAR_EMBEDDED && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
            while (chunkEnd &- i) >= 16 {
                let v = rawSrc.loadUnaligned(fromByteOffset: i, as: SIMD16<UInt8>.self)
                let m: SIMDMask<SIMD16<Int8>>
                if escapeSlash {
                    m = (v .< spaces) .| (v .== quotes) .| (v .== slashes) .| (v .== backslashes)
                } else {
                    m = (v .< spaces) .| (v .== quotes) .| (v .== backslashes)
                }
                #if arch(x86_64)
                let p = unsafeBitCast(m, to: SIMD2<UInt64>.self)
                if _fastPath((p[0] | p[1]) == 0) {
                    dst.storeBytes(of: v, as: SIMD16<UInt8>.self)
                    dst = dst.advanced(by: 16)
                    i &+= 16
                    continue
                }
                var mask = Self.simd16MaskToNibbleBitmask(m)
                #else
                var mask = Self.simd16MaskToNibbleBitmask(m)
                if _fastPath(mask == 0) {
                    dst.storeBytes(of: v, as: SIMD16<UInt8>.self)
                    dst = dst.advanced(by: 16)
                    i &+= 16
                    continue
                }
                #endif
                var lane = 0
                while mask != 0 {
                    let escLane = mask.trailingZeroBitCount &>> 2
                    let clean = escLane &- lane
                    if clean > 0 {
                        Self._copySmallBytes(dst, from: rawSrc.advanced(by: i &+ lane), count: clean)
                        dst = dst.advanced(by: clean)
                    }
                    Self._writeEscapedByteUnchecked(ptr[i &+ escLane], to: &dst)
                    lane = escLane &+ 1
                    mask &= ~(UInt64(0xF) &<< (escLane &<< 2))
                }
                let tail = 16 &- lane
                if tail > 0 {
                    Self._copySmallBytes(dst, from: rawSrc.advanced(by: i &+ lane), count: tail)
                    dst = dst.advanced(by: tail)
                }
                i &+= 16
            }
            #endif

            while i < chunkEnd {
                let b = ptr[i]
                if _slowPath(b < ._space || b == ._quote || b == ._backslash || (escapeSlash && b == ._slash)) {
                    Self._writeEscapedByteUnchecked(b, to: &dst)
                } else {
                    dst.storeBytes(of: b, as: UInt8.self)
                    dst = dst.advanced(by: 1)
                }
                i &+= 1
            }

            if i == count {
                if appendColon {
                    Self._storeQuoteColon(at: dst)
                    dst = dst.advanced(by: 2)
                } else {
                    dst.storeBytes(of: ._quote, as: UInt8.self)
                    dst = dst.advanced(by: 1)
                }
            }
            data._count &+= startPtr.distance(to: dst)
        }
    }

    /// Scans `buf` starting at `start` for the first byte requiring JSON escaping.
    /// Returns `buf.count` if no remaining bytes need escaping.
    @usableFromInline
    internal static func findFirstEscapedByte(
        in base: UnsafePointer<UInt8>,
        count: Int,
        from start: Int,
        escapeSlash: Bool
    ) -> Int {
        var cursor = start
        let rawBase = UnsafeRawPointer(base)
        #if !SERIALIZATION_SCALAR_EMBEDDED && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
        let spaces = SIMD16<UInt8>(repeating: ._space)
        let quotes = SIMD16<UInt8>(repeating: ._quote)
        let slashes = SIMD16<UInt8>(repeating: ._slash)
        let backslashes = SIMD16<UInt8>(repeating: ._backslash)

        while (count &- cursor) >= 16 {
            let v = rawBase.loadUnaligned(fromByteOffset: cursor, as: SIMD16<UInt8>.self)
            let m = escapeSlash
                ? ((v .< spaces) .| (v .== quotes) .| (v .== slashes) .| (v .== backslashes))
                : ((v .< spaces) .| (v .== quotes) .| (v .== backslashes))
            #if arch(x86_64)
            let p = unsafeBitCast(m, to: SIMD2<UInt64>.self)
            if _slowPath((p[0] | p[1]) != 0) {
                let mask = simd16MaskToNibbleBitmask(m)
                return cursor &+ (mask.trailingZeroBitCount &>> 2)
            }
            #else
            let mask = simd16MaskToNibbleBitmask(m)
            if mask != 0 {
                return cursor &+ (mask.trailingZeroBitCount &>> 2)
            }
            #endif
            cursor &+= 16
        }
        #elseif _endian(little)
        while (count &- cursor) >= 8 {
            let w = rawBase.loadUnaligned(fromByteOffset: cursor, as: UInt64.self)
            let bits = Self._swarWordNeedsEscape(w, escapeSlash: escapeSlash)
            if _slowPath(bits != 0) {
                return cursor &+ (bits.trailingZeroBitCount &>> 3)
            }
            cursor &+= 8
        }
        #endif

        while cursor < count {
            let b = base[cursor]
            if _slowPath(b < ._space || b == ._quote || b == ._backslash || (escapeSlash && b == ._slash)) {
                return cursor
            }
            cursor &+= 1
        }
        return count
    }

    @usableFromInline
    mutating func serializeQuotedBuffer(_ base: UnsafePointer<UInt8>?, count: Int, checkForEscapes: Bool) {
        if count == 0 || base == nil {
            data.reserveCapacity(data._count &+ 2)
            let dst = data._freePointer
            dst.storeBytes(of: ._quote, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: ._quote, toByteOffset: 1, as: UInt8.self)
            data._count &+= 2
            return
        }
        let ptr = base.unsafelyUnwrapped
        data.reserveCapacity(data._count &+ count &+ 2)
        if !checkForEscapes {
            let dst = data._freePointer
            dst.storeBytes(of: ._quote, as: UInt8.self)
            Self._copySmallBytes(dst.advanced(by: 1), from: UnsafeRawPointer(ptr), count: count)
            dst.storeBytes(of: ._quote, toByteOffset: count &+ 1, as: UInt8.self)
            data._count &+= count &+ 2
            return
        }
        _writeQuotedBytesReserved(ptr, count: count, escapeSlash: !self.withoutEscapingSlashes, appendColon: false)
    }
    
    @usableFromInline
    @_optimize(size)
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
    mutating func serializeStringContentsSpanNoEscapes(_ span: UTF8Span) {
        if span.isEmpty {
            return
        }
        self.write(buffer: span.span.bytes)
    }

    // MARK: - SIMD16 RFC 4648 Base64 String Encoder (Wave 5E)

    internal static let base64EncodeTable: StaticString = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

    @inline(__always)
    private static func _storeEscapedSlash(at dst: UnsafeMutableRawPointer, offset: Int) {
        #if _endian(little)
        // '\\' (0x5C) followed by '/' (0x2F)
        dst.storeBytes(of: UInt16(0x2F5C), toByteOffset: offset, as: UInt16.self)
        #else
        dst.storeBytes(of: UInt8._backslash, toByteOffset: offset, as: UInt8.self)
        dst.storeBytes(of: UInt8._slash, toByteOffset: offset &+ 1, as: UInt8.self)
        #endif
    }

    /// Encodes `span` as a quoted RFC 4648 Base64 JSON string (`"..."`), honoring `withoutEscapingSlashes`.
    /// Uses a 12B -> 16B pure-Swift SIMD16 kernel on ARM64 / x86-64 / Wasm `simd128` (`bl=0`, `sp=0`)
    /// with a compact scalar fallback for vectorless Embedded targets and tail bytes.
    @usableFromInline
    @inline(never)
    mutating func writeBase64String(_ span: RawSpan) {
        let count = span.byteCount
        if count == 0 {
            data.reserveCapacity(data._count &+ 2)
            let dst = data._freePointer
            dst.storeBytes(of: ._quote, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: ._quote, toByteOffset: 1, as: UInt8.self)
            data._count &+= 2
            return
        }
        span.withUnsafeBytes { rawBuf in
            let ptr = rawBuf.baseAddress.unsafelyUnwrapped.assumingMemoryBound(to: UInt8.self)
            if self.withoutEscapingSlashes {
                self._writeBase64NoSlashEscape(ptr, count: count)
            } else {
                self._writeBase64EscapingSlashes(ptr, count: count)
            }
        }
    }

    private mutating func _writeBase64NoSlashEscape(_ ptr: UnsafePointer<UInt8>, count: Int) {
        let groups = (count / 3) &+ (count % 3 == 0 ? 0 : 1)
        let base64Len = groups &* 4
        data.reserveCapacity(data._count &+ base64Len &+ 2)
        let base = data._freePointer
        base.storeBytes(of: ._quote, as: UInt8.self)
        let dst = base.advanced(by: 1)
        let rawSrc = UnsafeRawPointer(ptr)
        var i = 0
        var o = 0

        #if !SERIALIZATION_SCALAR_EMBEDDED && _endian(little) && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
        let mask16 = SIMD8<UInt16>(0x03F0, 0x003F, 0x03F0, 0x003F, 0x03F0, 0x003F, 0x03F0, 0x003F)
        let mul16 = SIMD8<UInt16>(0x0010, 0x0100, 0x0010, 0x0100, 0x0010, 0x0100, 0x0010, 0x0100)
        let c25 = SIMD16<Int8>(repeating: 25)
        let c51 = SIMD16<Int8>(repeating: 51)
        let c61 = SIMD16<Int8>(repeating: 61)
        let c63 = SIMD16<Int8>(repeating: 63)
        let off65 = SIMD16<UInt8>(repeating: 65)
        let off6 = SIMD16<UInt8>(repeating: 6)
        let off181 = SIMD16<UInt8>(repeating: 181)
        let off241 = SIMD16<UInt8>(repeating: 241)
        let off3 = SIMD16<UInt8>(repeating: 3)

        while (count &- i) >= 16 {
            let v = rawSrc.loadUnaligned(fromByteOffset: i, as: SIMD16<UInt8>.self)
            let shuf = SIMD16<UInt8>(
                v[1], v[0], v[2], v[1],
                v[4], v[3], v[5], v[4],
                v[7], v[6], v[8], v[7],
                v[10], v[9], v[11], v[10]
            )
            let u32 = unsafeBitCast(shuf, to: SIMD4<UInt32>.self)
            let u16 = unsafeBitCast(shuf, to: SIMD8<UInt16>.self)
            let t1 = (u16 & mask16) &* mul16
            let idx = unsafeBitCast(
                ((u32 & 0x0000_FC00) &>> 10)
                    | ((u32 & 0x0FC0_0000) &>> 6)
                    | unsafeBitCast(t1, to: SIMD4<UInt32>.self),
                to: SIMD16<UInt8>.self
            )
            let sidx = unsafeBitCast(idx, to: SIMD16<Int8>.self)
            let ge26 = unsafeBitCast(sidx .> c25, to: SIMD16<UInt8>.self)
            let ge52 = unsafeBitCast(sidx .> c51, to: SIMD16<UInt8>.self)
            let ge62 = unsafeBitCast(sidx .> c61, to: SIMD16<UInt8>.self)
            let eq63 = unsafeBitCast(sidx .== c63, to: SIMD16<UInt8>.self)
            let out = idx &+ off65
                &+ (ge26 & off6)
                &+ (ge52 & off181)
                &+ (ge62 & off241)
                &+ (eq63 & off3)
            dst.storeBytes(of: out, toByteOffset: o, as: SIMD16<UInt8>.self)
            i &+= 12
            o &+= 16
        }
        #endif

        let table = Self.base64EncodeTable.utf8Start
        while (count &- i) >= 3 {
            let b0 = Int(ptr[i])
            let b1 = Int(ptr[i &+ 1])
            let b2 = Int(ptr[i &+ 2])
            dst.storeBytes(of: table[b0 &>> 2], toByteOffset: o, as: UInt8.self)
            dst.storeBytes(of: table[((b0 & 0x03) &<< 4) | (b1 &>> 4)], toByteOffset: o &+ 1, as: UInt8.self)
            dst.storeBytes(of: table[((b1 & 0x0F) &<< 2) | (b2 &>> 6)], toByteOffset: o &+ 2, as: UInt8.self)
            dst.storeBytes(of: table[b2 & 0x3F], toByteOffset: o &+ 3, as: UInt8.self)
            i &+= 3
            o &+= 4
        }

        let rem = count &- i
        if rem == 1 {
            let b0 = Int(ptr[i])
            dst.storeBytes(of: table[b0 &>> 2], toByteOffset: o, as: UInt8.self)
            dst.storeBytes(of: table[(b0 & 0x03) &<< 4], toByteOffset: o &+ 1, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "="), toByteOffset: o &+ 2, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "="), toByteOffset: o &+ 3, as: UInt8.self)
            o &+= 4
        } else if rem == 2 {
            let b0 = Int(ptr[i])
            let b1 = Int(ptr[i &+ 1])
            dst.storeBytes(of: table[b0 &>> 2], toByteOffset: o, as: UInt8.self)
            dst.storeBytes(of: table[((b0 & 0x03) &<< 4) | (b1 &>> 4)], toByteOffset: o &+ 1, as: UInt8.self)
            dst.storeBytes(of: table[(b1 & 0x0F) &<< 2], toByteOffset: o &+ 2, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "="), toByteOffset: o &+ 3, as: UInt8.self)
            o &+= 4
        }

        dst.storeBytes(of: ._quote, toByteOffset: o, as: UInt8.self)
        data._count &+= o &+ 2
    }

    private mutating func _writeBase64EscapingSlashes(_ ptr: UnsafePointer<UInt8>, count: Int) {
        let groups = (count / 3) &+ (count % 3 == 0 ? 0 : 1)
        let base64Len = groups &* 4
        // Reserve Base64 length + ~12.5% headroom for '\/' escapes + tail/quote margin.
        data.reserveCapacity(data._count &+ base64Len &+ (base64Len &>> 3) &+ 48)
        var base = data._freePointer
        var avail = data._capacity &- data._count
        base.storeBytes(of: ._quote, as: UInt8.self)
        var o = 1
        let rawSrc = UnsafeRawPointer(ptr)
        var i = 0

        @inline(__always)
        func ensure(_ needed: Int, writer: inout JSONWriter, base: inout UnsafeMutableRawPointer, avail: inout Int, o: inout Int) {
            if _slowPath(avail &- o < needed) {
                writer.data._count &+= o
                writer.data._grow(ensuringCapacity: writer.data._count &+ needed)
                base = writer.data._freePointer
                avail = writer.data._capacity &- writer.data._count
                o = 0
            }
        }

        #if !SERIALIZATION_SCALAR_EMBEDDED && _endian(little) && !(hasFeature(Embedded) && !(arch(arm64) || arch(x86_64)))
        let mask16 = SIMD8<UInt16>(0x03F0, 0x003F, 0x03F0, 0x003F, 0x03F0, 0x003F, 0x03F0, 0x003F)
        let mul16 = SIMD8<UInt16>(0x0010, 0x0100, 0x0010, 0x0100, 0x0010, 0x0100, 0x0010, 0x0100)
        let c25 = SIMD16<Int8>(repeating: 25)
        let c51 = SIMD16<Int8>(repeating: 51)
        let c61 = SIMD16<Int8>(repeating: 61)
        let c63 = SIMD16<Int8>(repeating: 63)
        let off65 = SIMD16<UInt8>(repeating: 65)
        let off6 = SIMD16<UInt8>(repeating: 6)
        let off181 = SIMD16<UInt8>(repeating: 181)
        let off241 = SIMD16<UInt8>(repeating: 241)
        let off3 = SIMD16<UInt8>(repeating: 3)

        while (count &- i) >= 16 {
            let v = rawSrc.loadUnaligned(fromByteOffset: i, as: SIMD16<UInt8>.self)
            let shuf = SIMD16<UInt8>(
                v[1], v[0], v[2], v[1],
                v[4], v[3], v[5], v[4],
                v[7], v[6], v[8], v[7],
                v[10], v[9], v[11], v[10]
            )
            let u32 = unsafeBitCast(shuf, to: SIMD4<UInt32>.self)
            let u16 = unsafeBitCast(shuf, to: SIMD8<UInt16>.self)
            let t1 = (u16 & mask16) &* mul16
            let idx = unsafeBitCast(
                ((u32 & 0x0000_FC00) &>> 10)
                    | ((u32 & 0x0FC0_0000) &>> 6)
                    | unsafeBitCast(t1, to: SIMD4<UInt32>.self),
                to: SIMD16<UInt8>.self
            )
            let sidx = unsafeBitCast(idx, to: SIMD16<Int8>.self)
            let ge26 = unsafeBitCast(sidx .> c25, to: SIMD16<UInt8>.self)
            let ge52 = unsafeBitCast(sidx .> c51, to: SIMD16<UInt8>.self)
            let ge62 = unsafeBitCast(sidx .> c61, to: SIMD16<UInt8>.self)
            let eq63Mask = sidx .== c63
            let eq63 = unsafeBitCast(eq63Mask, to: SIMD16<UInt8>.self)
            let out = idx &+ off65
                &+ (ge26 & off6)
                &+ (ge52 & off181)
                &+ (ge62 & off241)
                &+ (eq63 & off3)

            let slashBits = unsafeBitCast(eq63, to: SIMD2<UInt64>.self)
            if _fastPath((slashBits[0] | slashBits[1]) == 0) {
                ensure(16, writer: &self, base: &base, avail: &avail, o: &o)
                base.storeBytes(of: out, toByteOffset: o, as: SIMD16<UInt8>.self)
                o &+= 16
            } else {
                ensure(32, writer: &self, base: &base, avail: &avail, o: &o)
                var sm = Self.simd16MaskToNibbleBitmask(eq63Mask)
                var tmp = out
                withUnsafeBytes(of: &tmp) { tmpBuf in
                    let tmpPtr = tmpBuf.baseAddress.unsafelyUnwrapped
                    var lane = 0
                    while sm != 0 {
                        let slashLane = sm.trailingZeroBitCount &>> 2
                        let clean = slashLane &- lane
                        if clean > 0 {
                            Self._copySmallBytes(base.advanced(by: o), from: tmpPtr.advanced(by: lane), count: clean)
                            o &+= clean
                        }
                        Self._storeEscapedSlash(at: base, offset: o)
                        o &+= 2
                        lane = slashLane &+ 1
                        sm &= ~(UInt64(0xF) &<< (slashLane &<< 2))
                    }
                    let tail = 16 &- lane
                    if tail > 0 {
                        Self._copySmallBytes(base.advanced(by: o), from: tmpPtr.advanced(by: lane), count: tail)
                        o &+= tail
                    }
                }
            }
            i &+= 12
        }
        #endif

        let table = Self.base64EncodeTable.utf8Start
        @inline(__always)
        func emitChar(_ ch: UInt8, base: UnsafeMutableRawPointer, o: inout Int) {
            if _slowPath(ch == ._slash) {
                Self._storeEscapedSlash(at: base, offset: o)
                o &+= 2
            } else {
                base.storeBytes(of: ch, toByteOffset: o, as: UInt8.self)
                o &+= 1
            }
        }

        while (count &- i) >= 3 {
            ensure(8, writer: &self, base: &base, avail: &avail, o: &o)
            let b0 = Int(ptr[i])
            let b1 = Int(ptr[i &+ 1])
            let b2 = Int(ptr[i &+ 2])
            emitChar(table[b0 &>> 2], base: base, o: &o)
            emitChar(table[((b0 & 0x03) &<< 4) | (b1 &>> 4)], base: base, o: &o)
            emitChar(table[((b1 & 0x0F) &<< 2) | (b2 &>> 6)], base: base, o: &o)
            emitChar(table[b2 & 0x3F], base: base, o: &o)
            i &+= 3
        }

        ensure(10, writer: &self, base: &base, avail: &avail, o: &o)
        let rem = count &- i
        if rem == 1 {
            let b0 = Int(ptr[i])
            emitChar(table[b0 &>> 2], base: base, o: &o)
            emitChar(table[(b0 & 0x03) &<< 4], base: base, o: &o)
            base.storeBytes(of: UInt8(ascii: "="), toByteOffset: o, as: UInt8.self)
            base.storeBytes(of: UInt8(ascii: "="), toByteOffset: o &+ 1, as: UInt8.self)
            o &+= 2
        } else if rem == 2 {
            let b0 = Int(ptr[i])
            let b1 = Int(ptr[i &+ 1])
            emitChar(table[b0 &>> 2], base: base, o: &o)
            emitChar(table[((b0 & 0x03) &<< 4) | (b1 &>> 4)], base: base, o: &o)
            emitChar(table[(b1 & 0x0F) &<< 2], base: base, o: &o)
            base.storeBytes(of: UInt8(ascii: "="), toByteOffset: o, as: UInt8.self)
            o &+= 1
        }

        base.storeBytes(of: ._quote, toByteOffset: o, as: UInt8.self)
        data._count &+= o &+ 1
    }
    
    @inlinable
    mutating func serializeString(_ str: String, checkForEscapes: Bool) {
        let done: Void? = str.utf8.withContiguousStorageIfAvailable { buf in
            self.serializeQuotedBuffer(buf.baseAddress, count: buf.count, checkForEscapes: checkForEscapes)
        }
        if done != nil { return }
        serializeStringSpan(str.utf8Span, checkForEscapes: checkForEscapes)
    }
    
    @inlinable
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

    @inlinable
    @inline(__always)
    mutating func _writeCompactKeyUnchecked(_ base: UnsafePointer<UInt8>?, count: Int, first: Bool) {
        var dst = data._freePointer
        let start = dst
        if !first {
            dst.storeBytes(of: ._comma, as: UInt8.self)
            dst = dst.advanced(by: 1)
        }
        dst.storeBytes(of: ._quote, as: UInt8.self)
        dst = dst.advanced(by: 1)
        if let base, count > 0 {
            Self._copySmallBytes(dst, from: UnsafeRawPointer(base), count: count)
            dst = dst.advanced(by: count)
        }
        Self._storeQuoteColon(at: dst)
        data._count &+= start.distance(to: dst) &+ 2
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    mutating func _writeObjectKeyPretty(_ base: UnsafePointer<UInt8>?, count: Int, first: Bool, checkForEscapes: Bool) {
        prepareForObjectKey(first: first)
        serializeQuotedBuffer(base, count: count, checkForEscapes: checkForEscapes)
        prepareForObjectValue()
    }

    @usableFromInline
    mutating func _writeCompactKeyChecked(_ base: UnsafePointer<UInt8>?, count: Int, first: Bool) {
        let extra = first ? 3 : 4
        data.reserveCapacity(data._count &+ count &+ extra)
        if count == 0 || base == nil {
            _writeCompactKeyUnchecked(nil, count: 0, first: first)
            return
        }
        let ptr = base.unsafelyUnwrapped
        let escapeSlash = !withoutEscapingSlashes
        #if _endian(little)
        if _fastPath(count <= 16) {
            let startCount = data._count
            var dst = data._freePointer
            if !first {
                dst.storeBytes(of: ._comma, as: UInt8.self)
                dst = dst.advanced(by: 1)
            }
            dst.storeBytes(of: ._quote, as: UInt8.self)
            dst = dst.advanced(by: 1)
            let rawSrc = UnsafeRawPointer(ptr)
            if count >= 8 {
                let w0 = rawSrc.loadUnaligned(fromByteOffset: 0, as: UInt64.self)
                let w1 = rawSrc.loadUnaligned(fromByteOffset: count &- 8, as: UInt64.self)
                if _fastPath((Self._swarWordNeedsEscape(w0, escapeSlash: escapeSlash) | Self._swarWordNeedsEscape(w1, escapeSlash: escapeSlash)) == 0) {
                    dst.storeBytes(of: w0, toByteOffset: 0, as: UInt64.self)
                    dst.storeBytes(of: w1, toByteOffset: count &- 8, as: UInt64.self)
                    Self._storeQuoteColon(at: dst.advanced(by: count))
                    data._count = startCount &+ count &+ extra
                    return
                }
            } else if count >= 4 {
                let w0 = rawSrc.loadUnaligned(fromByteOffset: 0, as: UInt32.self)
                let w1 = rawSrc.loadUnaligned(fromByteOffset: count &- 4, as: UInt32.self)
                let combined = UInt64(w0) | (UInt64(w1) &<< 32)
                if _fastPath(Self._swarWordNeedsEscape(combined, escapeSlash: escapeSlash) == 0) {
                    dst.storeBytes(of: w0, toByteOffset: 0, as: UInt32.self)
                    dst.storeBytes(of: w1, toByteOffset: count &- 4, as: UInt32.self)
                    Self._storeQuoteColon(at: dst.advanced(by: count))
                    data._count = startCount &+ count &+ extra
                    return
                }
            } else {
                var i = 0
                var clean = true
                while i < count {
                    let b = ptr[i]
                    if _slowPath(b < ._space || b == ._quote || b == ._backslash || (escapeSlash && b == ._slash)) {
                        clean = false
                        break
                    }
                    dst.storeBytes(of: b, toByteOffset: i, as: UInt8.self)
                    i &+= 1
                }
                if _fastPath(clean) {
                    Self._storeQuoteColon(at: dst.advanced(by: count))
                    data._count = startCount &+ count &+ extra
                    return
                }
            }
        }
        #endif
        if !first {
            data._appendUnchecked(._comma)
        }
        _writeQuotedBytesReserved(ptr, count: count, escapeSlash: escapeSlash, appendColon: true)
    }

    /// Fused key emitter operating on raw UTF-8 key bytes (avoids redundant `UTF8Span` unwraps).
    @inlinable
    @inline(__always)
    mutating func writeObjectKeyBuffer(_ base: UnsafePointer<UInt8>?, count: Int, first: Bool, checkForEscapes: Bool) {
        if _fastPath(!pretty) {
            if !checkForEscapes {
                let extra = first ? 3 : 4
                data.reserveCapacity(data._count &+ count &+ extra)
                _writeCompactKeyUnchecked(base, count: count, first: first)
                return
            }
            _writeCompactKeyChecked(base, count: count, first: first)
            return
        }
        _writeObjectKeyPretty(base, count: count, first: first, checkForEscapes: checkForEscapes)
    }

    /// Fused key emitter for compact JSON objects: writes optional `,`, `"`, key bytes, `"`, `:`
    /// with a single capacity check when `!pretty && !checkForEscapes`.
    @inlinable
    @inline(__always)
    mutating func writeObjectKey(_ key: UTF8Span, first: Bool, checkForEscapes: Bool) {
        let byteSpan = key.span
        let count = byteSpan.count
        if count == 0 {
            writeObjectKeyBuffer(nil, count: 0, first: first, checkForEscapes: checkForEscapes)
            return
        }
        byteSpan.withUnsafeBufferPointer { buf in
            self.writeObjectKeyBuffer(buf.baseAddress, count: count, first: first, checkForEscapes: checkForEscapes)
        }
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    mutating func _writeObjectKeyScalarSlow(_ key: StaticString, first: Bool, checkForEscapes: Bool) {
        key.withUTF8SpanForCodable { span in
            self.writeObjectKey(span, first: first, checkForEscapes: checkForEscapes)
        }
    }

    /// Direct `StaticString` key emitter avoiding `UTF8Span` construction when `hasPointerRepresentation`.
    @inlinable
    @inline(__always)
    mutating func writeObjectKey(_ key: StaticString, first: Bool, checkForEscapes: Bool) {
        if _fastPath(key.hasPointerRepresentation) {
            writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: first, checkForEscapes: checkForEscapes)
            return
        }
        _writeObjectKeyScalarSlow(key, first: first, checkForEscapes: checkForEscapes)
    }

    /// Direct `String` key emitter avoiding `String.utf8Span` when contiguous UTF-8 storage is available.
    @inlinable
    @inline(__always)
    mutating func writeObjectKey(_ key: borrowing String, first: Bool, checkForEscapes: Bool) {
        let done: Void? = key.utf8.withContiguousStorageIfAvailable { buf in
            self.writeObjectKeyBuffer(buf.baseAddress, count: buf.count, first: first, checkForEscapes: checkForEscapes)
        }
        if done != nil { return }
        writeObjectKey(key.utf8Span, first: first, checkForEscapes: checkForEscapes)
    }

    // MARK: - Fused StaticString Key + Primitive Field Writers (Item 13)
    //
    // Kept `@usableFromInline` (not `@inline(__always)`) so caller struct `encode(to:)` methods stay
    // compact enough for Swift to inline every `DictionaryEncoder.encode(field:value:)` call site,
    // constant-folding `field.staticString` and `first` while keeping SIMD `findFirstEscapedByte`
    // inlined once inside `NewCodable`.

    @usableFromInline
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, boolValue value: Bool) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 5)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            let dst = data._freePointer
            if value {
                Self._storeTrue(at: dst)
                data._count &+= 4
            } else {
                Self._storeFalse(at: dst)
                data._count &+= 5
            }
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        if value { write("true") } else { write("false") }
    }

    @usableFromInline
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, uint64Value value: UInt64) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 20)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            _writeUInt64Reserved(value)
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeInteger(value)
    }

    @usableFromInline
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, int64Value value: Int64) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 20)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            if _fastPath(value >= 0) {
                _writeUInt64Reserved(UInt64(bitPattern: value))
            } else {
                data._appendUnchecked(._minus)
                _writeUInt64Reserved(0 &- UInt64(bitPattern: value))
            }
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeInteger(value)
    }

    @usableFromInline
    @_optimize(size)
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, uint128Value value: UInt128) {
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeInteger(value)
    }

    @usableFromInline
    @_optimize(size)
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, int128Value value: Int128) {
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeInteger(value)
    }

    @usableFromInline
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, stringValue value: borrowing String) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            let done: Void? = value.utf8.withContiguousStorageIfAvailable { buf in
                let valLen = buf.count
                self.data.reserveCapacity(self.data._count &+ keyLen &+ extra &+ valLen &+ 2)
                self._writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
                if valLen == 0 || buf.baseAddress == nil {
                    let dst = self.data._freePointer
                    dst.storeBytes(of: ._quote, toByteOffset: 0, as: UInt8.self)
                    dst.storeBytes(of: ._quote, toByteOffset: 1, as: UInt8.self)
                    self.data._count &+= 2
                    return
                }
                self._writeQuotedBytesReserved(
                    buf.baseAddress.unsafelyUnwrapped,
                    count: valLen,
                    escapeSlash: !self.withoutEscapingSlashes,
                    appendColon: false
                )
            }
            if done != nil { return }
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        serializeString(value, checkForEscapes: true)
    }

    @usableFromInline
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, finiteDoubleValue value: Double) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 36)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            writeFiniteDoubleReserved(value)
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeFiniteDouble(value)
    }

    @usableFromInline
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, finiteFloatValue value: Float) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 36)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            writeFiniteFloatReserved(value)
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeFiniteFloat(value)
    }

    @usableFromInline
    mutating func writeObjectFieldNil(_ key: StaticString, first: Bool, checkForEscapes: Bool) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 4)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            Self._storeNull(at: data._freePointer)
            data._count &+= 4
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        write("null")
    }

    // MARK: - Preformatted Compact Wire-Key Prefix Writers (Wave 2M)
    //
    // Macro-generated `@JSONEncodable` structs emit compile-time formatted key prefixes:
    //   - First field:      `"\"name\":"`   (starts with `"`, ends with `":`, len >= 3)
    //   - Subsequent field: `",\"age\":"`   (starts with `,"`, ends with `":`, len >= 4)
    // Compact mode copies the entire prefix in one `_copySmallBytes` with zero `,`/`"`/`:`
    // branching; cold `pretty` mode strips the delimiters to recover the exact raw key.

    @inlinable
    @inline(__always)
    internal static func _rawKeySlice(fromPreformattedPrefix prefix: StaticString) -> (ptr: UnsafePointer<UInt8>, count: Int, isFirst: Bool) {
        let ptr = prefix.utf8Start
        let len = prefix.utf8CodeUnitCount
        let isFirst = ptr[0] != ._comma
        return (isFirst ? ptr.advanced(by: 1) : ptr.advanced(by: 2), len &- (isFirst ? 3 : 4), isFirst)
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    mutating func _writePreformattedKeyPretty(_ prefix: StaticString) {
        let slice = Self._rawKeySlice(fromPreformattedPrefix: prefix)
        prepareForObjectKey(first: slice.isFirst)
        serializeQuotedBuffer(slice.ptr, count: slice.count, checkForEscapes: false)
        prepareForObjectValue()
    }

    @inlinable
    @inline(__always)
    mutating func _writePreformattedPrefixReserved(_ prefix: StaticString) {
        let len = prefix.utf8CodeUnitCount
        Self._copySmallBytes(data._freePointer, from: UnsafeRawPointer(prefix.utf8Start), count: len)
        data._count &+= len
    }

    @usableFromInline
    mutating func writePreformattedKey(_ prefix: StaticString) {
        if _fastPath(!pretty) {
            let len = prefix.utf8CodeUnitCount
            data.reserveCapacity(data._count &+ len)
            _writePreformattedPrefixReserved(prefix)
            return
        }
        _writePreformattedKeyPretty(prefix)
    }

    @usableFromInline
    mutating func writePreformattedField(_ prefix: StaticString, stringValue value: borrowing String) {
        if _fastPath(!pretty) {
            let prefixLen = prefix.utf8CodeUnitCount
            let done: Void? = value.utf8.withContiguousStorageIfAvailable { buf in
                let valLen = buf.count
                self.data.reserveCapacity(self.data._count &+ prefixLen &+ valLen &+ 2)
                self._writePreformattedPrefixReserved(prefix)
                if valLen == 0 || buf.baseAddress == nil {
                    let dst = self.data._freePointer
                    dst.storeBytes(of: ._quote, toByteOffset: 0, as: UInt8.self)
                    dst.storeBytes(of: ._quote, toByteOffset: 1, as: UInt8.self)
                    self.data._count &+= 2
                    return
                }
                self._writeQuotedBytesReserved(
                    buf.baseAddress.unsafelyUnwrapped,
                    count: valLen,
                    escapeSlash: !self.withoutEscapingSlashes,
                    appendColon: false
                )
            }
            if done != nil { return }
        }
        writePreformattedKey(prefix)
        serializeString(value, checkForEscapes: true)
    }

    @usableFromInline
    mutating func writePreformattedField(_ prefix: StaticString, boolValue value: Bool) {
        if _fastPath(!pretty) {
            data.reserveCapacity(data._count &+ prefix.utf8CodeUnitCount &+ 5)
            _writePreformattedPrefixReserved(prefix)
            let dst = data._freePointer
            if value {
                Self._storeTrue(at: dst)
                data._count &+= 4
            } else {
                Self._storeFalse(at: dst)
                data._count &+= 5
            }
            return
        }
        _writePreformattedKeyPretty(prefix)
        if value { write("true") } else { write("false") }
    }

    @usableFromInline
    mutating func writePreformattedField(_ prefix: StaticString, int64Value value: Int64) {
        if _fastPath(!pretty) {
            data.reserveCapacity(data._count &+ prefix.utf8CodeUnitCount &+ 20)
            _writePreformattedPrefixReserved(prefix)
            if _fastPath(value >= 0) {
                _writeUInt64Reserved(UInt64(bitPattern: value))
            } else {
                data._appendUnchecked(._minus)
                _writeUInt64Reserved(0 &- UInt64(bitPattern: value))
            }
            return
        }
        _writePreformattedKeyPretty(prefix)
        writeInteger(value)
    }

    @usableFromInline
    mutating func writePreformattedField(_ prefix: StaticString, uint64Value value: UInt64) {
        if _fastPath(!pretty) {
            data.reserveCapacity(data._count &+ prefix.utf8CodeUnitCount &+ 20)
            _writePreformattedPrefixReserved(prefix)
            _writeUInt64Reserved(value)
            return
        }
        _writePreformattedKeyPretty(prefix)
        writeInteger(value)
    }

    @usableFromInline
    @_optimize(size)
    mutating func writePreformattedField(_ prefix: StaticString, int128Value value: Int128) {
        writePreformattedKey(prefix)
        writeInteger(value)
    }

    @usableFromInline
    @_optimize(size)
    mutating func writePreformattedField(_ prefix: StaticString, uint128Value value: UInt128) {
        writePreformattedKey(prefix)
        writeInteger(value)
    }

    @usableFromInline
    mutating func writePreformattedField(_ prefix: StaticString, finiteDoubleValue value: Double) {
        if _fastPath(!pretty) {
            data.reserveCapacity(data._count &+ prefix.utf8CodeUnitCount &+ 36)
            _writePreformattedPrefixReserved(prefix)
            writeFiniteDoubleReserved(value)
            return
        }
        _writePreformattedKeyPretty(prefix)
        writeFiniteDouble(value)
    }

    @usableFromInline
    mutating func writePreformattedField(_ prefix: StaticString, finiteFloatValue value: Float) {
        if _fastPath(!pretty) {
            data.reserveCapacity(data._count &+ prefix.utf8CodeUnitCount &+ 36)
            _writePreformattedPrefixReserved(prefix)
            writeFiniteFloatReserved(value)
            return
        }
        _writePreformattedKeyPretty(prefix)
        writeFiniteFloat(value)
    }

    @usableFromInline
    mutating func writePreformattedFieldNil(_ prefix: StaticString) {
        if _fastPath(!pretty) {
            data.reserveCapacity(data._count &+ prefix.utf8CodeUnitCount &+ 4)
            _writePreformattedPrefixReserved(prefix)
            Self._storeNull(at: data._freePointer)
            data._count &+= 4
            return
        }
        _writePreformattedKeyPretty(prefix)
        write("null")
    }
    
    @inlinable
    mutating func prepareForArray(depth: Int) throws(JSONError) {
        guard depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries()
        }
        
        write(ascii: ._openbracket)
    }
    
    @inlinable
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
    mutating func finishArray(empty: Bool) {
        if _slowPath(pretty && !empty) {
            write(ascii: ._newline)
            decAndWriteIndent()
        }
        write(ascii: ._closebracket)
    }
    
    @inlinable
    mutating func prepareForObject(depth: Int) throws(JSONError) {
        guard depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries()
        }
        
        self.write(ascii: ._openbrace)
    }
    
    @inlinable
    mutating func prepareForObjectKey(first: Bool) {
        if _slowPath(pretty) {
            if first {
                if _slowPath(omitRootObjectBraces) {
                    omitRootObjectBraces = false
                } else {
                    self.write(ascii: ._newline)
                    incIndent()
                }
            } else {
                self.write(",\n")
            }
            writeIndent()
        } else if !first {
            self.write(ascii: ._comma)
        }
    }
    
    @inlinable
    mutating func prepareForObjectValue() {
        if _slowPath(pretty) {
            self.write(" : ")
        } else {
            self.write(ascii: ._colon)
        }
    }
    
    @inlinable
    mutating func finishObject(empty: Bool) {
        if _slowPath(pretty && !empty) {
            self.write(ascii: ._newline)
            decAndWriteIndent()
        }
        self.write(ascii: ._closebrace)
    }
    
    @inlinable
    mutating func incIndent() {
        indent &+= 1
    }
    
    @inlinable
    mutating func incAndWriteIndent() {
        indent &+= 1
        writeIndent()
    }
    
    @inlinable
    mutating func decIndent() {
        assert(indent > 0, "JSONWriter indent underflow")
        if _fastPath(indent > 0) {
            indent &-= 1
        }
    }
    
    @inlinable
    mutating func decAndWriteIndent() {
        decIndent()
        writeIndent()
    }
    
    @usableFromInline
    @inline(never)
    @_optimize(size)
    mutating func writeIndent() {
        let spaces = indent &* 2
        guard spaces > 0 else { return }
        data.reserveCapacity(data._count &+ spaces)
        data._freePointer.initializeMemory(as: UInt8.self, repeating: ._space, count: spaces)
        data._count &+= spaces
    }
}
