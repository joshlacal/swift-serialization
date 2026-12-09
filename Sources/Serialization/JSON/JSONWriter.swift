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
    internal init(pretty: Bool, withoutEscapingSlashes: Bool, initialCapacity: Int = 0) {
        self.data = initialCapacity > 0 ? GrowableEncodingBytes(capacity: initialCapacity) : GrowableEncodingBytes()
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
    
    /// 200-byte lookup table of two-digit ASCII decimal pairs ("00"..."99").
    @usableFromInline
    internal static let digitPairsTable: StaticString = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899"

    @usableFromInline
    internal static let pow10UInt64: InlineArray<20, UInt64> = [
        1,
        10,
        100,
        1_000,
        10_000,
        100_000,
        1_000_000,
        10_000_000,
        100_000_000,
        1_000_000_000,
        10_000_000_000,
        100_000_000_000,
        1_000_000_000_000,
        10_000_000_000_000,
        100_000_000_000_000,
        1_000_000_000_000_000,
        10_000_000_000_000_000,
        100_000_000_000_000_000,
        1_000_000_000_000_000_000,
        10_000_000_000_000_000_000,
    ]

    /// Exact decimal digit count for any positive `UInt64` (`value >= 1`), using `clz` + static 10^k table.
    @usableFromInline
    @inline(__always)
    internal static func _decimalDigitCount(_ value: UInt64) -> Int {
        assert(value > 0)
        let bitWidth = 64 &- value.leadingZeroBitCount
        let approx = (bitWidth &* 1233) &>> 12
        return approx &+ (value >= Self.pow10UInt64[approx] ? 1 : 0)
    }

    /// Writes a `UInt8` directly into `data`, assuming at least 3 bytes of free capacity are reserved.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func _writeUInt8Reserved(_ value: UInt8) {
        let currentCount = data._count
        let dst = data._freePointer
        if value < 10 {
            dst.storeBytes(of: UInt8(ascii: "0") &+ value, toByteOffset: 0, as: UInt8.self)
            data._count = currentCount &+ 1
        } else if value < 100 {
            let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
            dst.copyMemory(from: table.advanced(by: Int(value) &<< 1), byteCount: 2)
            data._count = currentCount &+ 2
        } else {
            let hundreds: UInt8 = value >= 200 ? 2 : 1
            let rem = Int(value &- (hundreds &* 100))
            let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
            dst.storeBytes(of: UInt8(ascii: "0") &+ hundreds, toByteOffset: 0, as: UInt8.self)
            dst.advanced(by: 1).copyMemory(from: table.advanced(by: rem &<< 1), byteCount: 2)
            data._count = currentCount &+ 3
        }
    }

    /// Writes a `UInt64` directly into `data`, assuming at least 20 bytes of free capacity are reserved.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func _writeUInt64Reserved(_ value: UInt64) {
        let currentCount = data._count
        if _fastPath(value < 100) {
            let dst = data._freePointer
            if value < 10 {
                dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: value), toByteOffset: 0, as: UInt8.self)
                data._count = currentCount &+ 1
            } else {
                let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
                dst.copyMemory(from: table.advanced(by: Int(truncatingIfNeeded: value) &<< 1), byteCount: 2)
                data._count = currentCount &+ 2
            }
            return
        }
        _writeLargeUInt64Reserved(value)
    }

    /// Formats `value >= 100` directly into `data`, assuming at least 20 bytes of free capacity are reserved.
    @usableFromInline
    @_lifetime(self: copy self)
    mutating func _writeLargeUInt64Reserved(_ value: UInt64) {
        let currentCount = data._count
        let dst = data._freePointer
        let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
        if value < 10_000 {
            let q = Int(truncatingIfNeeded: value / 100)
            let r = Int(truncatingIfNeeded: value) &- q &* 100
            if q < 10 {
                dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: q), toByteOffset: 0, as: UInt8.self)
                dst.advanced(by: 1).copyMemory(from: table.advanced(by: r &<< 1), byteCount: 2)
                data._count = currentCount &+ 3
            } else {
                dst.copyMemory(from: table.advanced(by: q &<< 1), byteCount: 2)
                dst.advanced(by: 2).copyMemory(from: table.advanced(by: r &<< 1), byteCount: 2)
                data._count = currentCount &+ 4
            }
            return
        }
        let digitCount = Self._decimalDigitCount(value)
        var pos = digitCount
        var v = value
        while v >= 100 {
            let q = v / 100
            let r = Int(truncatingIfNeeded: v &- q &* 100)
            v = q
            pos &-= 2
            dst.advanced(by: pos).copyMemory(from: table.advanced(by: r &<< 1), byteCount: 2)
        }
        if v >= 10 {
            dst.copyMemory(from: table.advanced(by: Int(truncatingIfNeeded: v) &<< 1), byteCount: 2)
        } else {
            dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: v), toByteOffset: 0, as: UInt8.self)
        }
        data._count = currentCount &+ digitCount
    }

    /// Writes `value` (`0 <= value < 10^19`) as exactly 19 zero-padded ASCII digits, assuming >= 19 bytes reserved.
    @usableFromInline
    @_lifetime(self: copy self)
    mutating func _writeZeroPadded19DigitsReserved(_ value: UInt64) {
        let currentCount = data._count
        let dst = data._freePointer
        let table = UnsafeRawPointer(Self.digitPairsTable.utf8Start)
        var v = value
        var pos = 19
        for _ in 0..<9 {
            let q = v / 100
            let r = Int(truncatingIfNeeded: v &- q &* 100)
            v = q
            pos &-= 2
            dst.advanced(by: pos).copyMemory(from: table.advanced(by: r &<< 1), byteCount: 2)
        }
        dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: v), toByteOffset: 0, as: UInt8.self)
        data._count = currentCount &+ 19
    }

    /// Writes a `UInt128` directly into `data`, assuming at least 39 bytes of free capacity are reserved.
    @usableFromInline
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
    mutating func writeFiniteDoubleReserved(_ value: Double) {
        let written = JSONFloatFormatter.writeFiniteDouble(value, into: data._freePointer)
        data._count &+= written
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeFiniteDouble(_ value: Double) {
        data.reserveCapacity(data._count &+ 36)
        writeFiniteDoubleReserved(value)
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeFiniteFloatReserved(_ value: Float) {
        let written = JSONFloatFormatter.writeFiniteFloat(value, into: data._freePointer)
        data._count &+= written
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeFiniteFloat(_ value: Float) {
        data.reserveCapacity(data._count &+ 36)
        writeFiniteFloatReserved(value)
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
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
                dst.copyMemory(from: table.advanced(by: Int(truncatingIfNeeded: value) &<< 1), byteCount: 2)
                data._count = currentCount &+ 2
            }
            return
        }
        data.reserveCapacity(currentCount &+ 20)
        _writeLargeUInt64Reserved(value)
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: Int) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: Int8) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: Int16) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: Int32) {
        writeInteger(Int64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: UInt) {
        writeInteger(UInt64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: UInt8) {
        data.reserveCapacity(data._count &+ 3)
        _writeUInt8Reserved(value)
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: UInt16) {
        writeInteger(UInt64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeInteger(_ value: UInt32) {
        writeInteger(UInt64(value))
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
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

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func _writeCompactKeyUnchecked(_ base: UnsafePointer<UInt8>?, count: Int, first: Bool) {
        if !first {
            data._appendUnchecked(._comma)
        }
        data._appendUnchecked(._quote)
        if let base, count > 0 {
            data._appendUnchecked(from: UnsafeRawPointer(base), count: count)
        }
        data._appendUnchecked(._quote)
        data._appendUnchecked(._colon)
    }

    /// Fused key emitter operating on raw UTF-8 key bytes (avoids redundant `UTF8Span` unwraps).
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeObjectKeyBuffer(_ base: UnsafePointer<UInt8>?, count: Int, first: Bool, checkForEscapes: Bool) {
        if _fastPath(!pretty && !checkForEscapes) {
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ count &+ extra)
            _writeCompactKeyUnchecked(base, count: count, first: first)
            return
        }
        prepareForObjectKey(first: first)
        serializeQuotedBuffer(base, count: count, checkForEscapes: checkForEscapes)
        prepareForObjectValue()
    }

    /// Fused key emitter for compact JSON objects: writes optional `,`, `"`, key bytes, `"`, `:`
    /// with a single capacity check when `!pretty && !checkForEscapes`.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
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

    /// Direct `StaticString` key emitter avoiding `UTF8Span` construction when `hasPointerRepresentation`.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    mutating func writeObjectKey(_ key: StaticString, first: Bool, checkForEscapes: Bool) {
        if _fastPath(key.hasPointerRepresentation) {
            writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: first, checkForEscapes: checkForEscapes)
            return
        }
        key.withUTF8SpanForCodable { span in
            self.writeObjectKey(span, first: first, checkForEscapes: checkForEscapes)
        }
    }

    /// Direct `String` key emitter avoiding `String.utf8Span` when contiguous UTF-8 storage is available.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, boolValue value: Bool) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 5)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            if value {
                let lit: StaticString = "true"
                data._appendUnchecked(from: UnsafeRawPointer(lit.utf8Start), count: 4)
            } else {
                let lit: StaticString = "false"
                data._appendUnchecked(from: UnsafeRawPointer(lit.utf8Start), count: 5)
            }
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        if value { write("true") } else { write("false") }
    }

    @usableFromInline
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, uint128Value value: UInt128) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 40)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            _writeUInt128Reserved(value)
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeInteger(value)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, int128Value value: Int128) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 40)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            if _fastPath(value >= 0) {
                _writeUInt128Reserved(UInt128(bitPattern: value))
            } else {
                data._appendUnchecked(._minus)
                _writeUInt128Reserved(0 &- UInt128(bitPattern: value))
            }
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        writeInteger(value)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    mutating func writeObjectField(_ key: StaticString, first: Bool, checkForEscapes: Bool, stringValue value: borrowing String) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            let done: Void? = value.utf8.withContiguousStorageIfAvailable { buf in
                let valLen = buf.count
                if valLen == 0 || buf.baseAddress == nil {
                    self.data.reserveCapacity(self.data._count &+ keyLen &+ extra &+ 2)
                    self._writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
                    self.data._appendUnchecked(._quote)
                    self.data._appendUnchecked(._quote)
                    return
                }
                let ptr = buf.baseAddress.unsafelyUnwrapped
                let escapeSlash = !self.withoutEscapingSlashes
                let firstEscape = Self.findFirstEscapedByte(in: ptr, count: valLen, from: 0, escapeSlash: escapeSlash)
                if _fastPath(firstEscape == valLen) {
                    self.data.reserveCapacity(self.data._count &+ keyLen &+ extra &+ valLen &+ 2)
                    self._writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
                    self.data._appendUnchecked(._quote)
                    self.data._appendUnchecked(from: UnsafeRawPointer(ptr), count: valLen)
                    self.data._appendUnchecked(._quote)
                    return
                }
                self.data.reserveCapacity(self.data._count &+ keyLen &+ extra)
                self._writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
                self.serializeQuotedBufferSlowPath(ptr, count: valLen, firstEscape: firstEscape, escapeSlash: escapeSlash)
            }
            if done != nil { return }
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        serializeString(value, checkForEscapes: true)
    }

    @usableFromInline
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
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
    @_lifetime(self: copy self)
    mutating func writeObjectFieldNil(_ key: StaticString, first: Bool, checkForEscapes: Bool) {
        if _fastPath(!pretty && !checkForEscapes && key.hasPointerRepresentation) {
            let keyLen = key.utf8CodeUnitCount
            let extra = first ? 3 : 4
            data.reserveCapacity(data._count &+ keyLen &+ extra &+ 4)
            _writeCompactKeyUnchecked(key.utf8Start, count: keyLen, first: first)
            let lit: StaticString = "null"
            data._appendUnchecked(from: UnsafeRawPointer(lit.utf8Start), count: 4)
            return
        }
        writeObjectKey(key, first: first, checkForEscapes: checkForEscapes)
        write("null")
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
    mutating func finishArray(empty: Bool) {
        if _slowPath(pretty && !empty) {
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
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func prepareForObjectKey(first: Bool) {
        if _slowPath(pretty) {
            if first {
                self.write(ascii: ._newline)
                incIndent()
            } else {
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
    mutating func finishObject(empty: Bool) {
        if _slowPath(pretty && !empty) {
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
    mutating func decIndent() {
        assert(indent > 0, "JSONWriter indent underflow")
        if _fastPath(indent > 0) {
            indent &-= 1
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    mutating func decAndWriteIndent() {
        decIndent()
        writeIndent()
    }
    
    @usableFromInline
    @_lifetime(self: copy self)
    mutating func writeIndent() {
        switch indent {
        case ...0: break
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
