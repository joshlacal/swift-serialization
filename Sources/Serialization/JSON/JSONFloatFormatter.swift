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

/// Direct-to-buffer shortest round-trip IEEE-754 binary64 (`Double`) and binary32 (`Float`)
/// decimal formatter using the Schubfach algorithm (Giulietti) with a 744-byte compressed
/// 128-bit power-of-10 ROM table.
///
/// Key properties:
/// - Produces the shortest decimal representation that rounds back bit-identically (ties to even),
///   formatted as valid RFC 8259 JSON without trailing `.0` (matching `-0` for `-0.0`).
/// - Zero heap allocations, zero `String` intermediates, and zero division instructions on the
///   hot formatting path.
/// - Fast path for decimal exponents `k ∈ [-26, 0]` (`e = -k ∈ [0, 26]`): `gLo == 0`, so the
///   Schubfach `rop` multiply reduces to a single 64×64→128-bit `multipliedFullWidth` per bound.
/// - Fully Embedded Swift compatible (`InlineArray` static ROM tables lower directly to `__TEXT,__const`).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@usableFromInline
internal enum JSONFloatFormatter {
    // MARK: - 744-Byte Compressed 128-bit Schubfach Multiplier Tables

    @usableFromInline
    internal static let eMin: Int = -292
    @usableFromInline
    internal static let stride: Int = 27

    /// Exact normalized `5^r << (62 - floor(log2(5^r)))` for `r ∈ 0..<27` (216 bytes).
    /// Also directly serves as the exact upper 64 bits `gHi` (with `gLo == 0`) for `e = -k ∈ 0...26`.
    @usableFromInline
    internal static let pow5Norm: InlineArray<27, UInt64> = [
        0x4000000000000000, 0x5000000000000000, 0x6400000000000000,
        0x7D00000000000000, 0x4E20000000000000, 0x61A8000000000000,
        0x7A12000000000000, 0x4C4B400000000000, 0x5F5E100000000000,
        0x7735940000000000, 0x4A817C8000000000, 0x5D21DBA000000000,
        0x746A528800000000, 0x48C2739500000000, 0x5AF3107A40000000,
        0x71AFD498D0000000, 0x470DE4DF82000000, 0x58D15E1762800000,
        0x6F05B59D3B200000, 0x4563918244F40000, 0x56BC75E2D6310000,
        0x6C6B935B8BBD4000, 0x43C33C1937564800, 0x54B40B1F852BDA00,
        0x69E10DE76676D080, 0x422CA8B0A00A4250, 0x52B7D2DCC80CD2E4,
    ]

    /// High 64 bits of `ceil(10^base_e * 2^(126 - floor_log2_pow10(base_e)))` for `base_e = -292 + 27 * grp` (184 bytes).
    @usableFromInline
    internal static let coarseBaseHi: InlineArray<23, UInt64> = [
        0x7FBBD8FE5F5E6E27, 0x672EB9FFA016CC71, 0x5359A56C64EFE037,
        0x435469CF7BB8B25E, 0x6CC6ED770C83463B, 0x57DE91A832277567,
        0x46FAF7D5E2CBCE47, 0x72ACC843CEEE555E, 0x5CA23849C7D44DE7,
        0x4AD431BB13CC4D56, 0x78E480405D7B9658, 0x61A8000000000000,
        0x4EE2D6D415B85ACE, 0x7F7285B812E1B504, 0x66F37EAF04D5E793,
        0x5329CC985FB5FFA2, 0x432DC3492DCDE2E1, 0x6C887BFF94034ED2,
        0x57AC20B32A535D5D, 0x46D238D4EF39BF12, 0x726AF411C952028A,
        0x5C6D0B3173D8050B, 0x4AA93D29016F8665,
    ]

    /// Low 64 bits of `ceil(10^base_e * 2^(126 - floor_log2_pow10(base_e)))` for `base_e = -292 + 27 * grp` (184 bytes).
    @usableFromInline
    internal static let coarseBaseLo: InlineArray<23, UInt64> = [
        0x92F4744E09DD87BE, 0xFD851E9096E40948, 0xFA17D52460752410,
        0x572EFFCE010198CC, 0x1DD6EB126ECD84AC, 0xF2E8C94F7C844C7E,
        0xE5469FFD0F7A31E1, 0xE6210535080E828B, 0x7C04720746AD9F35,
        0xEEF38009BCD22555, 0xA9926345896EB19D, 0x0000000000000000,
        0xF810000000000000, 0x01791B6823A9EADB, 0x76A601135AAF37C4,
        0xC26DC1A35BC30A8F, 0x05C511C95D22D4DA, 0x0D95D0A8C04A6D03,
        0x9C3D6468CB8013DA, 0x2E75767F6944F2EA, 0x87D5D79FF55299A6,
        0x9EB53A8F9DC9B122, 0x879BC00F0621F5E5,
    ]

    /// Packed 2-bit biased deltas `(exact_ceil - approx) + 1 ∈ {0, 1, 2}` for `e ∈ -292...324` (160 bytes).
    @usableFromInline
    internal static let corrBits: InlineArray<20, UInt64> = [
        0xA9699A99A6595659, 0x559A5A6AAA9AAAAA, 0x6596955565955665,
        0x59699AAAA9699559, 0x5655A5565A555A6A, 0xA6A5AA9AAAAAAA95,
        0x6AA9AAAAAAAA5AAA, 0x5555556AAAAAAAAA, 0x5995695655555555,
        0x5555555555555555, 0x6A95555555555555, 0x959AA6A995A96966,
        0x65959695659A5A96, 0x5451519569655569, 0xA955AAA566555145,
        0x55460551955559A5, 0x6951955555655554, 0xAA6A566A595555A6,
        0x5596555AAAAAAAAA, 0x0000000000015A65,
    ]

    // MARK: - Schubfach Math Helpers

    @inline(__always)
    private static func floorLog10Pow2(_ q: Int) -> Int {
        (q &* 1_262_611) &>> 22
    }

    @inline(__always)
    private static func floorLog10Pow2MinusLog10_4Over3(_ q: Int) -> Int {
        (q &* 1_262_611 &- 524_031) &>> 22
    }

    @inline(__always)
    private static func floorLog2Pow10(_ e: Int) -> Int {
        (e &* 1_741_647) &>> 19
    }

    /// Reconstructs the exact 128-bit Schubfach multiplier `g = ceil(10^e * 2^(126 - floor_log2_pow10(e)))`
    /// for `e ∈ -292...324` outside the `[0, 26]` fast path.
    @inline(never)
    @_optimize(size)
    private static func lookupMultiplierSlow(_ e: Int) -> (hi: UInt64, lo: UInt64) {
        let idx = e &- eMin
        let grp = idx / stride
        let rem = idx &- grp &* stride
        let b1 = coarseBaseHi[grp]
        let b0 = coarseBaseLo[grp]
        var g1: UInt64
        var g0: UInt64
        if rem == 0 {
            g1 = b1
            g0 = b0
        } else {
            let p5 = pow5Norm[rem]
            let p0 = b0.multipliedFullWidth(by: p5)
            let p1 = b1.multipliedFullWidth(by: p5)
            let (mid, carry) = p1.low.addingReportingOverflow(p0.high)
            let top = p1.high &+ (carry ? 1 : 0)
            if (top &>> 61) != 0 {
                g1 = (top &<< 1) | (mid &>> 63)
                g0 = (mid &<< 1) | (p0.low &>> 63)
            } else {
                g1 = (top &<< 2) | (mid &>> 62)
                g0 = (mid &<< 2) | (p0.low &>> 62)
            }
        }
        let stored = (corrBits[idx &>> 5] &>> UInt64((idx & 31) &<< 1)) & 3
        let signedDelta = Int64(bitPattern: stored) &- 1
        let (lo, carry) = g0.addingReportingOverflow(UInt64(bitPattern: signedDelta))
        let hiDelta = UInt64(bitPattern: signedDelta &>> 63)
        return (g1 &+ hiDelta &+ (carry ? 1 : 0), lo)
    }

    /// Rounded-to-odd product for the fast path (`gLo == 0`, `e ∈ 0...26`).
    @inline(__always)
    private static func ropFast(g1: UInt64, cp: UInt64) -> UInt64 {
        let p = cp.multipliedFullWidth(by: g1)
        return p.high | (p.low != 0 ? 1 : 0)
    }

    /// Rounded-to-odd product for the general 128-bit multiplier path.
    @inline(__always)
    private static func ropFull(g1: UInt64, g0: UInt64, cp: UInt64) -> UInt64 {
        let x1 = cp.multipliedFullWidth(by: g0).high
        let p1 = cp.multipliedFullWidth(by: g1)
        let (mid, carry) = p1.low.addingReportingOverflow(x1)
        let hi = p1.high &+ (carry ? 1 : 0)
        return hi | (mid != 0 ? 1 : 0)
    }

    /// Runs the Schubfach rounding-interval selection given `vb`, `vbl`, `vbr`, `acceptBounds`, and `k`.
    @inline(__always)
    private static func selectDecimal(
        vb: UInt64,
        vbl: UInt64,
        vbr: UInt64,
        acceptBounds: Bool,
        k: Int
    ) -> (digits: UInt64, exp10: Int) {
        let adj: UInt64 = acceptBounds ? 0 : 1
        let lower = vbl &+ adj
        let upper = vbr &- adj
        let s = vb &>> 2
        if s >= 10 {
            let sp = s / 10
            let sp40 = sp &* 40
            let upIn = sp40 >= lower
            let wpIn = (sp40 &+ 40) <= upper
            if upIn != wpIn {
                return (upIn ? sp : (sp &+ 1), k &+ 1)
            }
        }
        let s4 = s &<< 2
        let uIn = s4 >= lower
        let wIn = (s4 &+ 4) <= upper
        if uIn != wIn {
            return (uIn ? s : (s &+ 1), k)
        }
        let rem = vb & 3
        if rem < 2 {
            return (s, k)
        } else if rem > 2 {
            return (s &+ 1, k)
        } else {
            return ((s & 1) == 0 ? s : (s &+ 1), k)
        }
    }

    // MARK: - Divisionless Digit Formatting Helpers

    @inline(__always)
    private static func storePair(_ v: Int, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) {
        let pair = table.loadUnaligned(fromByteOffset: v &<< 1, as: UInt16.self)
        dst.storeBytes(of: pair, as: UInt16.self)
    }

    /// Writes exactly 4 zero-padded ASCII digits (`0 <= v < 10_000`) at `dst`, returning `dst + 4`.
    @inline(__always)
    private static func write4Padded(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        let q = (v &* 5243) &>> 19
        let r = v &- q &* 100
        storePair(Int(q), at: dst, table: table)
        storePair(Int(r), at: dst.advanced(by: 2), table: table)
        return dst.advanced(by: 4)
    }

    /// Writes 1..4 ASCII digits (`0 <= v < 10_000`) at `dst`, returning the advanced pointer.
    @inline(__always)
    private static func writeUpTo4(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        if v >= 100 {
            let q = (v &* 5243) &>> 19
            let r = v &- q &* 100
            if q >= 10 {
                storePair(Int(q), at: dst, table: table)
                storePair(Int(r), at: dst.advanced(by: 2), table: table)
                return dst.advanced(by: 4)
            } else {
                dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: q), as: UInt8.self)
                storePair(Int(r), at: dst.advanced(by: 1), table: table)
                return dst.advanced(by: 3)
            }
        } else if v >= 10 {
            storePair(Int(v), at: dst, table: table)
            return dst.advanced(by: 2)
        } else {
            dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: v), as: UInt8.self)
            return dst.advanced(by: 1)
        }
    }

    /// Writes 1..9 ASCII digits (`0 <= v < 1_000_000_000`) at `dst`, returning the advanced pointer.
    @inline(__always)
    private static func writeUpTo9(_ v: UInt32, at dst: UnsafeMutableRawPointer, table: UnsafeRawPointer) -> UnsafeMutableRawPointer {
        if v >= 100_000_000 {
            let top = v / 100_000_000
            let rem8 = v &- top &* 100_000_000
            dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: top), as: UInt8.self)
            let hi4 = UInt32(truncatingIfNeeded: (UInt64(rem8) &* 1_759_218_605) &>> 44)
            let lo4 = rem8 &- hi4 &* 10_000
            let p1 = write4Padded(hi4, at: dst.advanced(by: 1), table: table)
            return write4Padded(lo4, at: p1, table: table)
        } else if v >= 10_000 {
            let hi4 = UInt32(truncatingIfNeeded: (UInt64(v) &* 1_759_218_605) &>> 44)
            let lo4 = v &- hi4 &* 10_000
            let p1 = writeUpTo4(hi4, at: dst, table: table)
            return write4Padded(lo4, at: p1, table: table)
        } else {
            return writeUpTo4(v, at: dst, table: table)
        }
    }

    /// Formats positive decimal `(digits, exp10)` directly into `dst` (at least 35 bytes available)
    /// and returns `signLen + writtenBytes`. Used by cold double path and `writeFiniteFloat`.
    @inline(never)
    @_optimize(size)
    private static func formatDecimalGeneral(
        signLen: Int,
        digits: UInt64,
        exp10 initialExp10: Int,
        fixedMaxExp: Int,
        into dst: UnsafeMutableRawPointer
    ) -> Int {
        let table = UnsafeRawPointer(JSONWriter.digitPairsTable.utf8Start)
        let start = dst.advanced(by: 1)
        var exp10 = initialExp10
        let top: UInt32
        let lo: UInt32
        if digits >= 100_000_000 {
            let hi64 = digits / 100_000_000
            top = UInt32(truncatingIfNeeded: hi64)
            lo = UInt32(truncatingIfNeeded: digits &- hi64 &* 100_000_000)
            if lo == 0 {
                exp10 &+= 8
            }
        } else {
            top = UInt32(truncatingIfNeeded: digits)
            lo = 0
        }
        var p = writeUpTo9(top, at: start, table: table)
        if lo != 0 {
            let hi4 = UInt32(truncatingIfNeeded: (UInt64(lo) &* 1_759_218_605) &>> 44)
            let lo4 = lo &- hi4 &* 10_000
            p = write4Padded(hi4, at: p, table: table)
            p = write4Padded(lo4, at: p, table: table)
        }

        let totalLen = start.distance(to: p)
        let sciExp = exp10 &+ totalLen &- 1

        // Trim trailing '0' bytes backwards (keep at least 1 digit).
        while p > start.advanced(by: 1) && p.load(fromByteOffset: -1, as: UInt8.self) == UInt8(ascii: "0") {
            p = p.advanced(by: -1)
        }
        let sigLen = start.distance(to: p)

        return formatDecimalColdTail(
            signLen: signLen,
            dst: dst,
            sigLen: sigLen,
            sciExp: sciExp,
            fixedMaxExp: fixedMaxExp
        )
    }

    /// Cold tail-callable formatter for all decimal layouts outside the hot 1..3-int-digit fractional
    /// path (`sciExp ∈ 0...2 && sciExp + 1 < sigLen`): covers `intDigits >= 4`, exact integers
    /// (`intDigits >= sigLen`), `|v| < 1` fixed (`-4 <= sciExp < 0`), and scientific notation.
    /// Digits must already be written at `dst[1 ..< 1 + sigLen]`.
    @inline(never)
    @_optimize(size)
    private static func formatDecimalColdTail(
        signLen: Int,
        dst: UnsafeMutableRawPointer,
        sigLen: Int,
        sciExp: Int,
        fixedMaxExp: Int
    ) -> Int {
        if sciExp >= 0 && sciExp < fixedMaxExp {
            let intDigits = sciExp &+ 1
            if intDigits < sigLen {
                for i in 0..<intDigits {
                    dst.storeBytes(of: dst.load(fromByteOffset: i &+ 1, as: UInt8.self), toByteOffset: i, as: UInt8.self)
                }
                dst.storeBytes(of: UInt8(ascii: "."), toByteOffset: intDigits, as: UInt8.self)
                return signLen &+ sigLen &+ 1
            } else {
                // Fixed-point integer (omits trailing `.0`).
                for i in 0..<sigLen {
                    dst.storeBytes(of: dst.load(fromByteOffset: i &+ 1, as: UInt8.self), toByteOffset: i, as: UInt8.self)
                }
                for i in sigLen..<intDigits {
                    dst.storeBytes(of: UInt8(ascii: "0"), toByteOffset: i, as: UInt8.self)
                }
                return signLen &+ intDigits
            }
        }

        if sciExp >= -4 && sciExp < 0 {
            let leadZeros = -1 &- sciExp // 0...3
            let prefixLen = 2 &+ leadZeros // 2...5
            var i = sigLen &- 1
            while i >= 0 {
                dst.storeBytes(of: dst.load(fromByteOffset: i &+ 1, as: UInt8.self), toByteOffset: prefixLen &+ i, as: UInt8.self)
                i &-= 1
            }
            dst.storeBytes(of: UInt8(ascii: "0"), toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "."), toByteOffset: 1, as: UInt8.self)
            for z in 0..<leadZeros {
                dst.storeBytes(of: UInt8(ascii: "0"), toByteOffset: 2 &+ z, as: UInt8.self)
            }
            return signLen &+ prefixLen &+ sigLen
        }

        // Scientific notation: `d[.dddd]e[+-]dd[d]`
        let table = UnsafeRawPointer(JSONWriter.digitPairsTable.utf8Start)
        dst.storeBytes(of: dst.load(fromByteOffset: 1, as: UInt8.self), toByteOffset: 0, as: UInt8.self)
        var pos: Int
        if sigLen > 1 {
            dst.storeBytes(of: UInt8(ascii: "."), toByteOffset: 1, as: UInt8.self)
            pos = sigLen &+ 1
        } else {
            pos = 1
        }
        dst.storeBytes(of: UInt8(ascii: "e"), toByteOffset: pos, as: UInt8.self)
        let absExp: Int
        if sciExp < 0 {
            dst.storeBytes(of: UInt8(ascii: "-"), toByteOffset: pos &+ 1, as: UInt8.self)
            absExp = 0 &- sciExp
        } else {
            dst.storeBytes(of: UInt8(ascii: "+"), toByteOffset: pos &+ 1, as: UInt8.self)
            absExp = sciExp
        }
        pos &+= 2
        if absExp < 100 {
            storePair(absExp, at: dst.advanced(by: pos), table: table)
            return signLen &+ pos &+ 2
        } else {
            let hundreds = absExp / 100
            let rem = absExp &- hundreds &* 100
            dst.storeBytes(of: UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: hundreds), toByteOffset: pos, as: UInt8.self)
            storePair(rem, at: dst.advanced(by: pos &+ 1), table: table)
            return signLen &+ pos &+ 3
        }
    }

    /// Cold tail-callable path for subnormal `Double`s (`rawExp == 0`) and decimal exponents
    /// outside the fast `e ∈ 0...26` `pow5Norm` range.
    @inline(never)
    @_optimize(size)
    private static func writeFiniteDoubleCold(bits: UInt64, into dst: UnsafeMutableRawPointer) -> Int {
        let signLen = Int(bits &>> 63)
        dst.storeBytes(of: UInt8(ascii: "-"), as: UInt8.self)
        let writePtr = dst.advanced(by: signLen)

        let rawExp = Int(bits &>> 52) & 0x7FF
        let mant = bits & 0x000F_FFFF_FFFF_FFFF
        let c: UInt64
        let q: Int
        let lowerCloser: Bool
        if rawExp != 0 {
            c = (1 &<< 52) | mant
            q = rawExp &- 1075
            lowerCloser = (mant == 0) && (rawExp > 1)
        } else {
            c = mant
            q = -1074
            lowerCloser = false
        }

        let acceptBounds = (c & 1) == 0
        let cb = c &<< 2
        let cbl = cb &- (lowerCloser ? 1 : 2)
        let cbr = cb &+ 2
        let k = lowerCloser ? floorLog10Pow2MinusLog10_4Over3(q) : floorLog10Pow2(q)
        let e = 0 &- k
        let r = floorLog2Pow10(e)
        let h = UInt64(q &+ r &+ 2)

        let vb: UInt64
        let vbl: UInt64
        let vbr: UInt64
        if UInt(bitPattern: e) <= 26 {
            let g1 = pow5Norm[e]
            vb = ropFast(g1: g1, cp: cb &<< h)
            vbl = ropFast(g1: g1, cp: cbl &<< h)
            vbr = ropFast(g1: g1, cp: cbr &<< h)
        } else {
            let (g1, g0) = lookupMultiplierSlow(e)
            vb = ropFull(g1: g1, g0: g0, cp: cb &<< h)
            vbl = ropFull(g1: g1, g0: g0, cp: cbl &<< h)
            vbr = ropFull(g1: g1, g0: g0, cp: cbr &<< h)
        }

        let (digits, exp10) = selectDecimal(vb: vb, vbl: vbl, vbr: vbr, acceptBounds: acceptBounds, k: k)
        return formatDecimalGeneral(signLen: signLen, digits: digits, exp10: exp10, fixedMaxExp: 16, into: writePtr)
    }

    // MARK: - Public Entry Points

    /// Formats a finite `Double` directly into `dst` (caller must guarantee at least 36 bytes available)
    /// and returns the number of ASCII bytes written.
    ///
    /// Structured as a true leaf function on the hot path (normal doubles with `e ∈ 0...26` and
    /// 1..3 integer digits): zero callee-save spills, zero stack frame, and direct tail calls (`b`)
    /// to cold subnormal / general-exponent / scientific formatters.
    @usableFromInline
    @inline(never)
    internal static func writeFiniteDouble(_ value: Double, into dst: UnsafeMutableRawPointer) -> Int {
        let bits = value.bitPattern
        let mag = bits & 0x7FFF_FFFF_FFFF_FFFF
        if _slowPath(mag == 0) {
            let signLen = Int(bits &>> 63)
            dst.storeBytes(of: UInt8(ascii: "-"), toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "0"), toByteOffset: signLen, as: UInt8.self)
            return 1 &+ signLen
        }

        let rawExp = Int(bits &>> 52) & 0x7FF
        if _slowPath(rawExp == 0) {
            return writeFiniteDoubleCold(bits: bits, into: dst)
        }

        let mant = bits & 0x000F_FFFF_FFFF_FFFF
        let c = (1 &<< 52) | mant
        let q = rawExp &- 1075
        let lowerCloser = (mant == 0) && (rawExp > 1)
        let acceptBounds = (c & 1) == 0
        let cb = c &<< 2
        let cbl = cb &- (lowerCloser ? 1 : 2)
        let cbr = cb &+ 2
        let k = lowerCloser ? floorLog10Pow2MinusLog10_4Over3(q) : floorLog10Pow2(q)
        let e = 0 &- k
        if _slowPath(UInt(bitPattern: e) > 26) {
            return writeFiniteDoubleCold(bits: bits, into: dst)
        }

        let r = floorLog2Pow10(e)
        let h = UInt64(q &+ r &+ 2)
        let g1 = pow5Norm[e]
        let vb = ropFast(g1: g1, cp: cb &<< h)
        let vbl = ropFast(g1: g1, cp: cbl &<< h)
        let vbr = ropFast(g1: g1, cp: cbr &<< h)
        let (digits, initialExp10) = selectDecimal(vb: vb, vbl: vbl, vbr: vbr, acceptBounds: acceptBounds, k: k)

        let signLen = Int(bits &>> 63)
        dst.storeBytes(of: UInt8(ascii: "-"), as: UInt8.self)
        let writePtr = dst.advanced(by: signLen)

        let table = UnsafeRawPointer(JSONWriter.digitPairsTable.utf8Start)
        let start = writePtr.advanced(by: 1)
        var exp10 = initialExp10
        let top: UInt32
        let lo: UInt32
        if _fastPath(digits >= 100_000_000) {
            let hi64 = digits / 100_000_000
            top = UInt32(truncatingIfNeeded: hi64)
            lo = UInt32(truncatingIfNeeded: digits &- hi64 &* 100_000_000)
            if _slowPath(lo == 0) {
                exp10 &+= 8
            }
        } else {
            top = UInt32(truncatingIfNeeded: digits)
            lo = 0
        }
        var p = writeUpTo9(top, at: start, table: table)
        if _fastPath(lo != 0) {
            let hi4 = UInt32(truncatingIfNeeded: (UInt64(lo) &* 1_759_218_605) &>> 44)
            let lo4 = lo &- hi4 &* 10_000
            p = write4Padded(hi4, at: p, table: table)
            p = write4Padded(lo4, at: p, table: table)
        }

        let totalLen = start.distance(to: p)
        let sciExp = exp10 &+ totalLen &- 1

        // Trim trailing '0' bytes backwards (keep at least 1 digit).
        while p > start.advanced(by: 1) && p.load(fromByteOffset: -1, as: UInt8.self) == UInt8(ascii: "0") {
            p = p.advanced(by: -1)
        }
        let sigLen = start.distance(to: p)

        let intDigits = sciExp &+ 1
        if _fastPath(UInt(bitPattern: sciExp) <= 2 && intDigits < sigLen) {
            if intDigits == 2 {
                let w = writePtr.loadUnaligned(fromByteOffset: 1, as: UInt16.self)
                writePtr.storeBytes(of: w, toByteOffset: 0, as: UInt16.self)
            } else if intDigits == 1 {
                writePtr.storeBytes(of: writePtr.load(fromByteOffset: 1, as: UInt8.self), toByteOffset: 0, as: UInt8.self)
            } else {
                let w = writePtr.loadUnaligned(fromByteOffset: 1, as: UInt16.self)
                writePtr.storeBytes(of: w, toByteOffset: 0, as: UInt16.self)
                writePtr.storeBytes(of: writePtr.load(fromByteOffset: 3, as: UInt8.self), toByteOffset: 2, as: UInt8.self)
            }
            writePtr.storeBytes(of: UInt8(ascii: "."), toByteOffset: intDigits, as: UInt8.self)
            return signLen &+ sigLen &+ 1
        }

        return formatDecimalColdTail(
            signLen: signLen,
            dst: writePtr,
            sigLen: sigLen,
            sciExp: sciExp,
            fixedMaxExp: 16
        )
    }

    /// Formats a finite `Float` directly into `dst` (caller must guarantee at least 36 bytes available)
    /// and returns the number of ASCII bytes written.
    @usableFromInline
    @inline(never)
#if hasFeature(Embedded)
    @_optimize(size)
#endif
    internal static func writeFiniteFloat(_ value: Float, into dst: UnsafeMutableRawPointer) -> Int {
        let bits = value.bitPattern
        let mag = bits & 0x7FFF_FFFF
        if _slowPath(mag == 0) {
            let signLen = Int(bits &>> 31)
            dst.storeBytes(of: UInt8(ascii: "-"), toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(ascii: "0"), toByteOffset: signLen, as: UInt8.self)
            return 1 &+ signLen
        }

        let signLen = Int(bits &>> 31)
        dst.storeBytes(of: UInt8(ascii: "-"), as: UInt8.self)
        let writePtr = dst.advanced(by: signLen)

        let rawExp = Int(bits &>> 23) & 0xFF
        let mant = UInt64(bits & 0x007F_FFFF)
        let c: UInt64
        let q: Int
        let lowerCloser: Bool
        if _fastPath(rawExp != 0) {
            c = (1 &<< 23) | mant
            q = rawExp &- 150
            lowerCloser = (mant == 0) && (rawExp > 1)
        } else {
            c = mant
            q = -149
            lowerCloser = false
        }

        let acceptBounds = (c & 1) == 0
        let cb = c &<< 2
        let cbl = cb &- (lowerCloser ? 1 : 2)
        let cbr = cb &+ 2
        let k = lowerCloser ? floorLog10Pow2MinusLog10_4Over3(q) : floorLog10Pow2(q)
        let e = 0 &- k
        let r = floorLog2Pow10(e)
        let h = UInt64(q &+ r &+ 2)

        let vb: UInt64
        let vbl: UInt64
        let vbr: UInt64
        if _fastPath(UInt(bitPattern: e) <= 26) {
            let g1 = pow5Norm[e]
            vb = ropFast(g1: g1, cp: cb &<< h)
            vbl = ropFast(g1: g1, cp: cbl &<< h)
            vbr = ropFast(g1: g1, cp: cbr &<< h)
        } else {
            let (g1, g0) = lookupMultiplierSlow(e)
            vb = ropFull(g1: g1, g0: g0, cp: cb &<< h)
            vbl = ropFull(g1: g1, g0: g0, cp: cbl &<< h)
            vbr = ropFull(g1: g1, g0: g0, cp: cbr &<< h)
        }

        let (digits, exp10) = selectDecimal(vb: vb, vbl: vbl, vbr: vbr, acceptBounds: acceptBounds, k: k)
        return formatDecimalGeneral(signLen: signLen, digits: digits, exp10: exp10, fixedMaxExp: 8, into: writePtr)
    }
}
