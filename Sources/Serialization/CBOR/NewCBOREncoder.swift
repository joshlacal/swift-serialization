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

#if !hasFeature(Embedded)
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
#endif

// MARK: - NewCBOREncoder Top-Level Entry Points

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension NewCBOREncoder {
    @_disfavoredOverload
    @inlinable
    public func encode(_ value: borrowing some CBOREncodable & ~Copyable) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        var opts = self.options
        var rootNode = CBORDirectEncoder.CodingPathNode.root
        return try withUnsafePointer(to: &opts) { optsPtr throws(CodingError.Encoding) in
            try withUnsafeMutablePointer(to: &rootNode) { rootPtr throws(CodingError.Encoding) in
                var state = CBORDirectEncoder.State(optionsPtr: optsPtr, topCodingPathNode: rootPtr)
                try withUnsafeMutablePointer(to: &state) { statePtr throws(CodingError.Encoding) in
                    var inner = CBORDirectEncoder(statePtr: statePtr)
                    try value.encode(to: &inner)
                }
                return state.takeBytes()
            }
        }
    }

    @inlinable
    public func encode(_ value: borrowing some CBOREncodable & CommonEncodable & ~Copyable) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        @_transparent func asCBOR<TAsCBOR: CBOREncodable & ~Copyable>(_ value: borrowing TAsCBOR) throws(CodingError.Encoding) -> GrowableEncodingBytes {
            try self.encode(value)
        }
        return try asCBOR(value)
    }

    @_disfavoredOverload
    @inlinable
    public func encode(_ value: borrowing some CommonEncodable & ~Copyable) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        var opts = self.options
        var rootNode = CBORDirectEncoder.CodingPathNode.root
        return try withUnsafePointer(to: &opts) { optsPtr throws(CodingError.Encoding) in
            try withUnsafeMutablePointer(to: &rootNode) { rootPtr throws(CodingError.Encoding) in
                var state = CBORDirectEncoder.State(optionsPtr: optsPtr, topCodingPathNode: rootPtr)
                try withUnsafeMutablePointer(to: &state) { statePtr throws(CodingError.Encoding) in
                    var inner = CBORDirectEncoder(statePtr: statePtr)
                    try value.encode(to: &inner)
                }
                return state.takeBytes()
            }
        }
    }

    @inlinable
    public func encode<T: ~Copyable>(
        _ value: borrowing some CBOREncodable & ~Copyable,
        _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T
    ) throws(CodingError.Encoding) -> T {
        if _fastPath(self.options.initialCapacity <= 512) {
            return try withUnsafeTemporaryAllocation(byteCount: 512, alignment: 16) { rawBuf throws(CodingError.Encoding) in
                var opts = self.options
                var rootNode = CBORDirectEncoder.CodingPathNode.root
                return try withUnsafePointer(to: &opts) { optsPtr throws(CodingError.Encoding) in
                    try withUnsafeMutablePointer(to: &rootNode) { rootPtr throws(CodingError.Encoding) in
                        var state = CBORDirectEncoder.State(
                            optionsPtr: optsPtr,
                            topCodingPathNode: rootPtr,
                            stackBuffer: rawBuf.baseAddress.unsafelyUnwrapped,
                            stackCapacity: 512
                        )
                        try withUnsafeMutablePointer(to: &state) { statePtr throws(CodingError.Encoding) in
                            var inner = CBORDirectEncoder(statePtr: statePtr)
                            try value.encode(to: &inner)
                        }
                        let bytes = state.takeBytes()
                        return try resultSpanClosure(bytes.span.bytes)
                    }
                }
            }
        }
        let bytes: GrowableEncodingBytes = try self.encode(value)
        return try resultSpanClosure(bytes.span.bytes)
    }

    @inlinable
    public func encode<T: ~Copyable>(
        _ value: borrowing some CBOREncodable & CommonEncodable & ~Copyable,
        _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T
    ) throws(CodingError.Encoding) -> T {
        @_transparent func asCBOR<TAsCBOR: CBOREncodable & ~Copyable>(_ value: borrowing TAsCBOR) throws(CodingError.Encoding) -> T {
            try self.encode(value, resultSpanClosure)
        }
        return try asCBOR(value)
    }

    @inlinable
    public func encode<T: ~Copyable>(
        _ value: borrowing some CommonEncodable & ~Copyable,
        _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T
    ) throws(CodingError.Encoding) -> T {
        if _fastPath(self.options.initialCapacity <= 512) {
            return try withUnsafeTemporaryAllocation(byteCount: 512, alignment: 16) { rawBuf throws(CodingError.Encoding) in
                var opts = self.options
                var rootNode = CBORDirectEncoder.CodingPathNode.root
                return try withUnsafePointer(to: &opts) { optsPtr throws(CodingError.Encoding) in
                    try withUnsafeMutablePointer(to: &rootNode) { rootPtr throws(CodingError.Encoding) in
                        var state = CBORDirectEncoder.State(
                            optionsPtr: optsPtr,
                            topCodingPathNode: rootPtr,
                            stackBuffer: rawBuf.baseAddress.unsafelyUnwrapped,
                            stackCapacity: 512
                        )
                        try withUnsafeMutablePointer(to: &state) { statePtr throws(CodingError.Encoding) in
                            var inner = CBORDirectEncoder(statePtr: statePtr)
                            try value.encode(to: &inner)
                        }
                        let bytes = state.takeBytes()
                        return try resultSpanClosure(bytes.span.bytes)
                    }
                }
            }
        }
        let bytes: GrowableEncodingBytes = try self.encode(value)
        return try resultSpanClosure(bytes.span.bytes)
    }

    @inlinable
    public func withEncoder(
        _ closure: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        var opts = self.options
        var rootNode = CBORDirectEncoder.CodingPathNode.root
        return try withUnsafePointer(to: &opts) { optsPtr throws(CodingError.Encoding) in
            try withUnsafeMutablePointer(to: &rootNode) { rootPtr throws(CodingError.Encoding) in
                var state = CBORDirectEncoder.State(optionsPtr: optsPtr, topCodingPathNode: rootPtr)
                try withUnsafeMutablePointer(to: &state) { statePtr throws(CodingError.Encoding) in
                    var inner = CBORDirectEncoder(statePtr: statePtr)
                    try closure(&inner)
                }
                return state.takeBytes()
            }
        }
    }

#if !hasFeature(Embedded)
    @_disfavoredOverload
    @inlinable
    public func encode<T: Encodable>(_ value: T) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        let context = CBORPrimitive.EncoderContext(userInfo: [:], options: self.options)
        let adaptor = AdaptorEncoder<CBORPrimitive>(encoderContext: context, codingPath: [])
        do {
            try value.encode(to: adaptor)
        } catch {
            throw CodingError.invalidEncodedValue(
                valueDescription: "\(T.self)",
                debugDescription: "Failed to encode \(T.self) via AdaptorEncoder: \(error)"
            )
        }
        return try self.encode(adaptor.encodedValue)
    }

    @_disfavoredOverload
    @inlinable
    public func encode<T: Encodable, R: ~Copyable>(
        _ value: T,
        _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> R
    ) throws(CodingError.Encoding) -> R {
        let context = CBORPrimitive.EncoderContext(userInfo: [:], options: self.options)
        let adaptor = AdaptorEncoder<CBORPrimitive>(encoderContext: context, codingPath: [])
        do {
            try value.encode(to: adaptor)
        } catch {
            throw CodingError.invalidEncodedValue(
                valueDescription: "\(T.self)",
                debugDescription: "Failed to encode \(T.self) via AdaptorEncoder: \(error)"
            )
        }
        return try self.encode(adaptor.encodedValue, resultSpanClosure)
    }
#endif
}

// MARK: - CBORDirectEncoder

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct CBORDirectEncoder: CommonEncoder, ~Copyable, ~Escapable {
    public typealias Options = NewCBOREncoder.Options

    @usableFromInline
    internal let statePtr: UnsafeMutablePointer<State>

    @inlinable
    internal var state: State {
        @inline(__always) _read { yield statePtr.pointee }
        @inline(__always) _modify { yield &statePtr.pointee }
    }

    @inlinable
    @_lifetime(immortal)
    internal init(statePtr: UnsafeMutablePointer<State>) {
        self.statePtr = statePtr
    }

    @inlinable
    public var codingPath: CodingPath {
        state.currentTopCodingPathNode.pointee.path
    }

    // MARK: - Wire Primitive Helpers

    @inlinable
    @inline(__always)
    internal static func _headerByteLength(for argument: UInt64) -> Int {
        if argument < 24 { return 1 }
        if argument <= 0xFF { return 2 }
        if argument <= 0xFFFF { return 3 }
        if argument <= 0xFFFF_FFFF { return 5 }
        return 9
    }

    @inlinable
    @inline(__always)
    internal static func _writeHeaderReserved(major: UInt8, argument: UInt64, to data: inout GrowableEncodingBytes) {
        let m = major &<< 5
        let count = data._count
        let dst = data._freePointer
        if _fastPath(argument < 24) {
            dst.storeBytes(of: m | UInt8(truncatingIfNeeded: argument), as: UInt8.self)
            data._count = count &+ 1
        } else if argument <= 0xFF {
            dst.storeBytes(of: m | 24, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(truncatingIfNeeded: argument), toByteOffset: 1, as: UInt8.self)
            data._count = count &+ 2
        } else if argument <= 0xFFFF {
            dst.storeBytes(of: m | 25, toByteOffset: 0, as: UInt8.self)
            var be = UInt16(truncatingIfNeeded: argument).bigEndian
            withUnsafeBytes(of: &be) { src in
                dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 2)
            }
            data._count = count &+ 3
        } else if argument <= 0xFFFF_FFFF {
            dst.storeBytes(of: m | 26, toByteOffset: 0, as: UInt8.self)
            var be = UInt32(truncatingIfNeeded: argument).bigEndian
            withUnsafeBytes(of: &be) { src in
                dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 4)
            }
            data._count = count &+ 5
        } else {
            dst.storeBytes(of: m | 27, toByteOffset: 0, as: UInt8.self)
            var be = argument.bigEndian
            withUnsafeBytes(of: &be) { src in
                dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 8)
            }
            data._count = count &+ 9
        }
    }

    @inlinable
    @inline(__always)
    internal static func _writeHeader(major: UInt8, argument: UInt64, to data: inout GrowableEncodingBytes) {
        data.reserveCapacity(data._count &+ 9)
        _writeHeaderReserved(major: major, argument: argument, to: &data)
    }

    @inlinable
    @inline(__always)
    internal static func _writeHeaderAt(_ dst: UnsafeMutableRawPointer, major: UInt8, argument: UInt64) {
        let m = major &<< 5
        if argument < 24 {
            dst.storeBytes(of: m | UInt8(truncatingIfNeeded: argument), as: UInt8.self)
        } else if argument <= 0xFF {
            dst.storeBytes(of: m | 24, toByteOffset: 0, as: UInt8.self)
            dst.storeBytes(of: UInt8(truncatingIfNeeded: argument), toByteOffset: 1, as: UInt8.self)
        } else if argument <= 0xFFFF {
            dst.storeBytes(of: m | 25, toByteOffset: 0, as: UInt8.self)
            var be = UInt16(truncatingIfNeeded: argument).bigEndian
            withUnsafeBytes(of: &be) { src in
                dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 2)
            }
        } else if argument <= 0xFFFF_FFFF {
            dst.storeBytes(of: m | 26, toByteOffset: 0, as: UInt8.self)
            var be = UInt32(truncatingIfNeeded: argument).bigEndian
            withUnsafeBytes(of: &be) { src in
                dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 4)
            }
        } else {
            dst.storeBytes(of: m | 27, toByteOffset: 0, as: UInt8.self)
            var be = argument.bigEndian
            withUnsafeBytes(of: &be) { src in
                dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 8)
            }
        }
    }

    @inlinable
    @inline(__always)
    internal static func _copySmallBytes(_ dst: UnsafeMutableRawPointer, from src: UnsafeRawPointer, count: Int) {
        if _fastPath(count <= 16) {
            if count >= 8 {
                let w0 = src.loadUnaligned(fromByteOffset: 0, as: UInt64.self)
                let w1 = src.loadUnaligned(fromByteOffset: count &- 8, as: UInt64.self)
                var lo = w0
                var hi = w1
                withUnsafeBytes(of: &lo) { dst.copyMemory(from: $0.baseAddress!, byteCount: 8) }
                withUnsafeBytes(of: &hi) { dst.advanced(by: count &- 8).copyMemory(from: $0.baseAddress!, byteCount: 8) }
            } else if count >= 4 {
                let w0 = src.loadUnaligned(fromByteOffset: 0, as: UInt32.self)
                let w1 = src.loadUnaligned(fromByteOffset: count &- 4, as: UInt32.self)
                var lo = w0
                var hi = w1
                withUnsafeBytes(of: &lo) { dst.copyMemory(from: $0.baseAddress!, byteCount: 4) }
                withUnsafeBytes(of: &hi) { dst.advanced(by: count &- 4).copyMemory(from: $0.baseAddress!, byteCount: 4) }
            } else if count >= 2 {
                let w0 = src.loadUnaligned(fromByteOffset: 0, as: UInt16.self)
                let w1 = src.loadUnaligned(fromByteOffset: count &- 2, as: UInt16.self)
                var lo = w0
                var hi = w1
                withUnsafeBytes(of: &lo) { dst.copyMemory(from: $0.baseAddress!, byteCount: 2) }
                withUnsafeBytes(of: &hi) { dst.advanced(by: count &- 2).copyMemory(from: $0.baseAddress!, byteCount: 2) }
            } else if count == 1 {
                dst.storeBytes(of: src.load(as: UInt8.self), as: UInt8.self)
            }
            return
        }
        dst.copyMemory(from: src, byteCount: count)
    }

    // MARK: - Cold Error Helpers

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _integerOutOfRangeError(_ description: String) -> CodingError.Encoding {
        CodingError.invalidEncodedValue(valueDescription: description, at: self.codingPath)
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _tooManyNestedError(_ description: StaticString) -> CodingError.Encoding {
        CodingError.invalidEncodedValue(
            valueDescription: String(copying: UTF8Span(unchecked: Span<UInt8>(_unsafeStart: description.utf8Start, count: description.utf8CodeUnitCount), isKnownASCII: true)),
            at: self.codingPath,
            debugDescription: "CBOR nesting depth exceeds maximumRecursionDepth (\(state.options.maximumRecursionDepth))"
        )
    }

    // MARK: - Nil & Bool

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeNil() throws(CodingError.Encoding) {
        state.data.append(0xF6)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ bool: Bool) throws(CodingError.Encoding) {
        state.data.append(bool ? 0xF5 : 0xF4)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeUndefined() throws(CodingError.Encoding) {
        guard state.options.profile != .dagCBOR else {
            throw CodingError.invalidEncodedValue(valueDescription: "undefined", at: self.codingPath, debugDescription: "CBOR undefined is not allowed in DAG-CBOR")
        }
        state.data.append(0xF7)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeSimple(_ value: UInt8) throws(CodingError.Encoding) {
        guard state.options.profile != .dagCBOR else {
            throw CodingError.invalidEncodedValue(valueDescription: "simple(\(value))", at: self.codingPath, debugDescription: "CBOR simple values are not allowed in DAG-CBOR")
        }
        if value < 20 {
            state.data.append(0xE0 | value)
        } else if value == 20 || value == 21 || value == 22 || value == 23 {
            state.data.append(0xE0 | value)
        } else if value >= 32 {
            state.data.reserveCapacity(state.data._count &+ 2)
            state.data._appendUnchecked(0xF8)
            state.data._appendUnchecked(value)
        } else {
            throw CodingError.invalidEncodedValue(valueDescription: "simple(\(value))", at: self.codingPath, debugDescription: "CBOR simple value 24..31 is invalid")
        }
    }

    // MARK: - Integers

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    internal mutating func _encodeSigned64(_ value: Int64) throws(CodingError.Encoding) {
        if _slowPath(state.options.safe53BitIntegersOnly) {
            if value < -9_007_199_254_740_991 || value > 9_007_199_254_740_991 {
                throw _integerOutOfRangeError("integer outside ±(2^53-1)")
            }
        }
        if value >= 0 {
            Self._writeHeader(major: 0, argument: UInt64(bitPattern: value), to: &state.data)
        } else {
            Self._writeHeader(major: 1, argument: ~UInt64(bitPattern: value), to: &state.data)
        }
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    internal mutating func _encodeUnsigned64(_ value: UInt64) throws(CodingError.Encoding) {
        if _slowPath(state.options.requireSigned64BitIntegers && value > UInt64(Int64.max)) {
            throw _integerOutOfRangeError("UInt64 > Int64.max")
        }
        if _slowPath(state.options.safe53BitIntegersOnly && value > 9_007_199_254_740_991) {
            throw _integerOutOfRangeError("integer > 2^53-1")
        }
        Self._writeHeader(major: 0, argument: value, to: &state.data)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeNegativeMagnitude(_ magnitude: UInt64) throws(CodingError.Encoding) {
        if _slowPath(state.options.requireSigned64BitIntegers && magnitude > UInt64(Int64.max)) {
            throw _integerOutOfRangeError("negative integer < Int64.min")
        }
        if _slowPath(state.options.safe53BitIntegersOnly && magnitude > 9_007_199_254_740_990) {
            throw _integerOutOfRangeError("integer < -(2^53-1)")
        }
        Self._writeHeader(major: 1, argument: magnitude, to: &state.data)
    }

    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: Int) throws(CodingError.Encoding) { try _encodeSigned64(Int64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: Int8) throws(CodingError.Encoding) { try _encodeSigned64(Int64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: Int16) throws(CodingError.Encoding) { try _encodeSigned64(Int64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: Int32) throws(CodingError.Encoding) { try _encodeSigned64(Int64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: Int64) throws(CodingError.Encoding) { try _encodeSigned64(value) }

    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int128) throws(CodingError.Encoding) {
        if value >= 0 {
            guard value <= Int128(UInt64.max) else {
                throw _integerOutOfRangeError("Int128 > UInt64.max")
            }
            try _encodeUnsigned64(UInt64(value))
        } else {
            let neg = -1 - value
            guard neg <= Int128(UInt64.max) else {
                throw _integerOutOfRangeError("Int128 < -2^64")
            }
            try _encodeNegativeMagnitude(UInt64(neg))
        }
    }

    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt) throws(CodingError.Encoding) { try _encodeUnsigned64(UInt64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) { try _encodeUnsigned64(UInt64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt16) throws(CodingError.Encoding) { try _encodeUnsigned64(UInt64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt32) throws(CodingError.Encoding) { try _encodeUnsigned64(UInt64(value)) }
    @inlinable @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) { try _encodeUnsigned64(value) }

    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt128) throws(CodingError.Encoding) {
        guard value <= UInt128(UInt64.max) else {
            throw _integerOutOfRangeError("UInt128 > UInt64.max")
        }
        try _encodeUnsigned64(UInt64(value))
    }

    // MARK: - Floating Point

    @usableFromInline
    @inline(__always)
    internal static func _float16BitsIfExact(_ value: Float) -> UInt16? {
        let bits = value.bitPattern
        let sign = (bits &>> 16) & 0x8000
        let exp = Int((bits &>> 23) & 0xFF)
        let mant = bits & 0x7F_FFFF

        if exp == 0xFF {
            if mant == 0 {
                return UInt16(truncatingIfNeeded: sign | 0x7C00)
            }
            return 0x7E00 // canonical quiet NaN
        }
        if exp == 0 {
            return mant == 0 ? UInt16(truncatingIfNeeded: sign) : nil
        }
        let unbiased = exp &- 127
        if unbiased >= -14 && unbiased <= 15 {
            guard (mant & 0x1FFF) == 0 else { return nil }
            let hExp = UInt32(unbiased &+ 15) &<< 10
            return UInt16(truncatingIfNeeded: sign | hExp | (mant &>> 13))
        }
        if unbiased >= -24 && unbiased <= -15 {
            let fullMant = 0x80_0000 | mant
            let shift = -1 &- unbiased
            let lowMask = (UInt32(1) &<< shift) &- 1
            guard (fullMant & lowMask) == 0 else { return nil }
            return UInt16(truncatingIfNeeded: sign | (fullMant &>> shift))
        }
        return nil
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _disallowFloatError() -> CodingError.Encoding {
        CodingError.invalidEncodedValue(
            valueDescription: "floating-point number",
            at: self.codingPath,
            debugDescription: "Floating-point values are not allowed in DAG-CBOR"
        )
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _writeFloat16Bits(_ bits: UInt16) {
        state.data.reserveCapacity(state.data._count &+ 3)
        let dst = state.data._freePointer
        dst.storeBytes(of: 0xF9, toByteOffset: 0, as: UInt8.self)
        var be = bits.bigEndian
        withUnsafeBytes(of: &be) { src in
            dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 2)
        }
        state.data._count &+= 3
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _writeFloat32(_ value: Float) {
        state.data.reserveCapacity(state.data._count &+ 5)
        let dst = state.data._freePointer
        dst.storeBytes(of: 0xFA, toByteOffset: 0, as: UInt8.self)
        var be = value.bitPattern.bigEndian
        withUnsafeBytes(of: &be) { src in
            dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 4)
        }
        state.data._count &+= 5
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _writeFloat64(_ value: Double) {
        state.data.reserveCapacity(state.data._count &+ 9)
        let dst = state.data._freePointer
        dst.storeBytes(of: 0xFB, toByteOffset: 0, as: UInt8.self)
        var be = value.bitPattern.bigEndian
        withUnsafeBytes(of: &be) { src in
            dst.advanced(by: 1).copyMemory(from: src.baseAddress!, byteCount: 8)
        }
        state.data._count &+= 9
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Float) throws(CodingError.Encoding) {
        if _slowPath(state.options.disallowFloats || state.options.profile == .dagCBOR) {
            throw _disallowFloatError()
        }
        if state.options.usePreferredFloatEncoding, let h = Self._float16BitsIfExact(value) {
            _writeFloat16Bits(h)
            return
        }
        _writeFloat32(value)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Double) throws(CodingError.Encoding) {
        if _slowPath(state.options.disallowFloats || state.options.profile == .dagCBOR) {
            throw _disallowFloatError()
        }
        if state.options.usePreferredFloatEncoding {
            if value.isNaN {
                _writeFloat16Bits(0x7E00)
                return
            }
            let f = Float(value)
            if Double(f) == value && ((f.bitPattern &>> 31) == UInt32(truncatingIfNeeded: value.bitPattern &>> 63)) {
                if let h = Self._float16BitsIfExact(f) {
                    _writeFloat16Bits(h)
                } else {
                    _writeFloat32(f)
                }
                return
            }
        }
        _writeFloat64(value)
    }

    // MARK: - Text Strings & Byte Strings

    @inlinable
    @inline(__always)
    internal static func _writeRawPayload(major: UInt8, ptr: UnsafeRawPointer?, count: Int, to data: inout GrowableEncodingBytes) {
        data.reserveCapacity(data._count &+ 9 &+ count)
        _writeHeaderReserved(major: major, argument: UInt64(bitPattern: Int64(count)), to: &data)
        if count > 0, let ptr {
            _copySmallBytes(data._freePointer, from: ptr, count: count)
            data._count &+= count
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeString(_ string: String) throws(CodingError.Encoding) {
        let done: Void? = string.utf8.withContiguousStorageIfAvailable { buf in
            Self._writeRawPayload(major: 3, ptr: buf.baseAddress, count: buf.count, to: &self.state.data)
        }
        if done != nil { return }
        try encodeString(string.utf8Span)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeString(_ span: UTF8Span) throws(CodingError.Encoding) {
        span.span.withUnsafeBytes { raw in
            Self._writeRawPayload(major: 3, ptr: raw.baseAddress, count: raw.count, to: &self.state.data)
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ span: RawSpan) throws(CodingError.Encoding) {
        span.withUnsafeBytes { raw in
            Self._writeRawPayload(major: 2, ptr: raw.baseAddress, count: raw.count, to: &self.state.data)
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ bytes: [UInt8]) throws(CodingError.Encoding) {
        bytes.withUnsafeBytes { raw in
            Self._writeRawPayload(major: 2, ptr: raw.baseAddress, count: raw.count, to: &self.state.data)
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ bytes: some Sequence<UInt8>, count: Int?) throws(CodingError.Encoding) {
        let done: Void? = bytes.withContiguousStorageIfAvailable { buf in
            Self._writeRawPayload(major: 2, ptr: buf.baseAddress, count: buf.count, to: &self.state.data)
        }
        if done != nil { return }
        var collected = [UInt8]()
        if let count, count > 0 { collected.reserveCapacity(count) }
        for b in bytes { collected.append(b) }
        try encodeBytes(collected)
    }

    // MARK: - Tags

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _validateTag(_ tag: UInt64) throws(CodingError.Encoding) {
        switch state.options.tagPolicy {
        case .any:
            return
        case .none:
            throw CodingError.invalidEncodedValue(valueDescription: "tag(\(tag))", at: self.codingPath, debugDescription: "CBOR tags are disallowed")
        case .only(let allowed):
            guard tag == allowed else {
                throw CodingError.invalidEncodedValue(valueDescription: "tag(\(tag))", at: self.codingPath, debugDescription: "CBOR tag \(tag) is disallowed (only \(allowed) allowed)")
            }
        case .dagCBORLinkOnly:
            guard tag == 42 else {
                throw CodingError.invalidEncodedValue(valueDescription: "tag(\(tag))", at: self.codingPath, debugDescription: "DAG-CBOR allows only tag 42")
            }
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeTag(
        _ tag: UInt64,
        _ body: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        guard _fastPath(state.depth < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("tag")
        }
        try _validateTag(tag)
        Self._writeHeader(major: 6, argument: tag, to: &state.data)
        let bodyStart = state.data._count
        state.depth &+= 1
        defer { state.depth &-= 1 }
        try body(&self)
        if state.options.tagPolicy == .dagCBORLinkOnly {
            let bodyCount = state.data._count &- bodyStart
            guard bodyCount >= 3 else {
                throw CodingError.invalidEncodedValue(valueDescription: "tag(42)", at: self.codingPath, debugDescription: "DAG-CBOR tag 42 must wrap a byte string starting with 0x00 and length > 1")
            }
            let b0 = state.data.bytes._loadByteUnchecked(bodyStart)
            guard (b0 &>> 5) == 2 else {
                throw CodingError.invalidEncodedValue(valueDescription: "tag(42)", at: self.codingPath, debugDescription: "DAG-CBOR tag 42 payload must be major-2 byte string")
            }
            let info = b0 & 0x1F
            let hdrLen = info < 24 ? 1 : (info == 24 ? 2 : (info == 25 ? 3 : (info == 26 ? 5 : 9)))
            guard bodyCount > hdrLen &+ 1, state.data.bytes._loadByteUnchecked(bodyStart &+ hdrLen) == 0x00 else {
                throw CodingError.invalidEncodedValue(valueDescription: "tag(42)", at: self.codingPath, debugDescription: "DAG-CBOR tag 42 byte string must begin with 0x00 multibase prefix and have length > 1")
            }
        }
    }

    /// Single-reservation tagged byte string encoder (e.g. 41-byte Tag-42 CID: `tag: 42, prefixByte: 0x00, cidBytes`).
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeTaggedBytes(
        tag: UInt64,
        prefixByte: UInt8? = nil,
        _ bytes: RawSpan
    ) throws(CodingError.Encoding) {
        // A tag adds a nesting level for decoders, exactly as `encodeTag` counts it.
        guard _fastPath(state.depth < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("tag")
        }
        try _validateTag(tag)
        let rawCount = bytes.byteCount
        let payloadCount = rawCount &+ (prefixByte != nil ? 1 : 0)
        if state.options.tagPolicy == .dagCBORLinkOnly {
            let validPrefix: Bool
            if let p = prefixByte {
                validPrefix = (p == 0x00 && payloadCount > 1)
            } else {
                validPrefix = (payloadCount > 1 && bytes._loadByteUnchecked(0) == 0x00)
            }
            guard validPrefix else {
                throw CodingError.invalidEncodedValue(
                    valueDescription: "tag(42)",
                    at: self.codingPath,
                    debugDescription: "DAG-CBOR tag 42 byte string must begin with 0x00 and have length > 1"
                )
            }
        }
        let tagHdrLen = Self._headerByteLength(for: tag)
        let bstrHdrLen = Self._headerByteLength(for: UInt64(bitPattern: Int64(payloadCount)))
        state.data.reserveCapacity(state.data._count &+ tagHdrLen &+ bstrHdrLen &+ payloadCount)
        Self._writeHeaderReserved(major: 6, argument: tag, to: &state.data)
        Self._writeHeaderReserved(major: 2, argument: UInt64(bitPattern: Int64(payloadCount)), to: &state.data)
        if let prefixByte {
            state.data._appendUnchecked(prefixByte)
        }
        if rawCount > 0 {
            bytes.withUnsafeBytes { raw in
                if let src = raw.baseAddress {
                    Self._copySmallBytes(self.state.data._freePointer, from: src, count: rawCount)
                    self.state.data._count &+= rawCount
                }
            }
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeTaggedBytes(
        tag: UInt64,
        prefixByte: UInt8? = nil,
        _ bytes: [UInt8]
    ) throws(CodingError.Encoding) {
        try encodeTaggedBytes(tag: tag, prefixByte: prefixByte, bytes.span.bytes)
    }

    // MARK: - Canonical Static Map Fast Paths

    /// Begins a CBOR map with an exact precomputed entry count and reserves `estimatedCapacity` payload bytes.
    /// Callers must emit exactly `count` key-value pairs in canonical order, then call `_endCanonicalMap()`.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _beginCanonicalMap(count: Int, estimatedCapacity: Int = 0) throws(CodingError.Encoding) {
        guard _fastPath(state.depth < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("map")
        }
        guard count >= 0 else {
            throw CodingError.invalidEncodedValue(valueDescription: "negative map count", at: self.codingPath)
        }
        state.depth &+= 1
        let arg = UInt64(bitPattern: Int64(count))
        let hdrLen = Self._headerByteLength(for: arg)
        // The header write below is unchecked, so its bytes must always be reserved. The payload
        // estimate is only a hint: clamp it so a huge or wrapping value can never shrink the
        // reservation below the header.
        let payloadHint = Swift.min(Swift.max(0, estimatedCapacity), 1 << 24)
        state.data.reserveCapacity(state.data._count &+ hdrLen &+ payloadHint)
        Self._writeHeaderReserved(major: 5, argument: arg, to: &state.data)
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _endCanonicalMap() {
        state.depth &-= 1
    }

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _withCanonicalMap(
        count: Int,
        estimatedCapacity: Int = 0,
        _ body: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        try _beginCanonicalMap(count: count, estimatedCapacity: estimatedCapacity)
        defer { _endCanonicalMap() }
        try body(&self)
    }

    /// Appends compile-time pre-framed CBOR bytes (such as a `[major3Header || keyUTF8]` key
    /// or a static `"$type"` key+value pair) directly into the output buffer.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _appendPreformattedCBOR(_ staticBytes: StaticString) {
        if _fastPath(staticBytes.hasPointerRepresentation) {
            let len = staticBytes.utf8CodeUnitCount
            guard len > 0 else { return }
            state.data.reserveCapacity(state.data._count &+ len)
            Self._copySmallBytes(state.data._freePointer, from: UnsafeRawPointer(staticBytes.utf8Start), count: len)
            state.data._count &+= len
        } else {
            state.data.append(UInt8(truncatingIfNeeded: staticBytes.unicodeScalar.value))
        }
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedBytes: StaticString) {
        _appendPreformattedCBOR(preframedBytes)
    }

    /// Validates a complete wire item against the destination encoder's policy and nesting budget,
    /// then appends it verbatim. Use this when forwarding bytes from another decoder or profile.
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeRawCBOR(_ bytes: RawSpan) throws(CodingError.Encoding) {
        let options = state.options
        let validation = NewCBORDecoder.Options(
            profile: options.profile,
            disallowFloats: options.disallowFloats,
            tagPolicy: options.tagPolicy,
            requireSigned64BitIntegers: options.requireSigned64BitIntegers,
            safe53BitIntegersOnly: options.safe53BitIntegersOnly,
            maximumRecursionDepth: max(0, options.maximumRecursionDepth) - state.depth,
            maximumNodeCount: .max,
            maximumContainerElements: .max
        )
        do {
            _ = try NewCBORDecoder.validateDAGCBOR(bytes, options: validation)
        } catch {
            throw CodingError.invalidEncodedValue(
                valueDescription: "raw CBOR",
                at: codingPath,
                debugDescription: error.debugDescription
            )
        }
        try _appendUncheckedRawCBOR(bytes)
    }

    /// Appends one already-validated CBOR / DAG-CBOR data item verbatim without parsing or re-encoding.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _appendUncheckedRawCBOR(_ bytes: RawSpan) throws(CodingError.Encoding) {
        let len = bytes.byteCount
        guard _fastPath(len > 0) else {
            throw CodingError.invalidEncodedValue(valueDescription: "empty raw CBOR", at: self.codingPath)
        }
        state.data.reserveCapacity(state.data._count &+ len)
        bytes.withUnsafeBytes { raw in
            if let src = raw.baseAddress {
                Self._copySmallBytes(self.state.data._freePointer, from: src, count: len)
                self.state.data._count &+= len
            }
        }
    }

    /// Appends one already-validated CBOR / DAG-CBOR data item verbatim; see the `RawSpan` overload for the contract.
    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _appendUncheckedRawCBOR(_ bytes: Span<UInt8>) throws(CodingError.Encoding) {
        try self._appendUncheckedRawCBOR(bytes.bytes)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: borrowing String) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encodeString(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Bool) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Int) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Int8) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Int16) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Int32) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Int64) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: UInt) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: UInt8) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: UInt16) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: UInt32) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: UInt64) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Double) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, value: Float) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encode(value)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, bytes: RawSpan) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encodeBytes(bytes)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(_ preframedKey: StaticString, bytes: [UInt8]) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try encodeBytes(bytes)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR<T: CBOREncodable & ~Copyable>(
        _ preframedKey: StaticString,
        value: borrowing T
    ) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try value.encode(to: &self)
    }

    @inlinable @inline(__always) @_lifetime(self: copy self)
    public mutating func _encodePreformattedCBOR(
        _ preframedKey: StaticString,
        _ valueClosure: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        _appendPreformattedCBOR(preframedKey)
        try valueClosure(&self)
    }

    // MARK: - Arrays

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeArray(
        elementCount: Int?,
        _ closure: (inout ArrayEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        guard _fastPath(state.depth < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("array")
        }
        let headerOffset = state.data._count
        let reservedHeaderLen: Int
        if let count = elementCount, count >= 0 {
            reservedHeaderLen = Self._headerByteLength(for: UInt64(bitPattern: Int64(count)))
        } else {
            reservedHeaderLen = 1
        }
        state.data.reserveCapacity(headerOffset &+ reservedHeaderLen)
        state.data._count = headerOffset &+ reservedHeaderLen

        let savedParent = state.currentTopCodingPathNode
        var arrayNode = CodingPathNode.array(-1, parent: savedParent)
        let statePtr = self.statePtr
        try withUnsafeMutablePointer(to: &arrayNode) { nodePtr throws(CodingError.Encoding) in
            statePtr.pointee.depth &+= 1
            var encoder = ArrayEncoder(statePtr: statePtr, codingPathNode: nodePtr)
            do throws(CodingError.Encoding) {
                try closure(&encoder)
            } catch {
                if encoder.hasPushedCodingPathNode {
                    statePtr.pointee.currentTopCodingPathNode = savedParent
                }
                statePtr.pointee.depth &-= 1
                // Drop the unwritten header slot and any partial elements, so a caller that
                // catches this error never leaves uninitialized bytes in the output.
                statePtr.pointee.data._count = headerOffset
                throw error
            }
            let actualCount = encoder.elementIndex &+ 1
            if encoder.hasPushedCodingPathNode {
                statePtr.pointee.currentTopCodingPathNode = savedParent
            }
            statePtr.pointee.depth &-= 1
            Self._finalizeContainerHeader(
                major: 4,
                actualCount: actualCount,
                headerOffset: headerOffset,
                reservedHeaderLen: reservedHeaderLen,
                data: &statePtr.pointee.data
            )
        }
    }

    @usableFromInline
    @inline(never)
    @_lifetime(self: copy self)
    internal mutating func _encodeArrayOutlined(_ closure: (inout ArrayEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try encodeArray(elementCount: nil, closure)
    }

    @inlinable
    @inline(__always)
    internal static func _finalizeContainerHeader(
        major: UInt8,
        actualCount: Int,
        headerOffset: Int,
        reservedHeaderLen: Int,
        data: inout GrowableEncodingBytes
    ) {
        let arg = UInt64(bitPattern: Int64(actualCount))
        let neededLen = _headerByteLength(for: arg)
        if _slowPath(neededLen != reservedHeaderLen) {
            let bodyStart = headerOffset &+ reservedHeaderLen
            let bodyLen = data._count &- bodyStart
            let delta = neededLen &- reservedHeaderLen
            if delta > 0 {
                data.reserveCapacity(data._count &+ delta)
            }
            if bodyLen > 0, let base = data._pointer {
                #if !hasFeature(Embedded)
                memmove(base.advanced(by: headerOffset &+ neededLen), base.advanced(by: bodyStart), bodyLen)
                #else
                let dst = base.advanced(by: headerOffset &+ neededLen).assumingMemoryBound(to: UInt8.self)
                let src = base.advanced(by: bodyStart).assumingMemoryBound(to: UInt8.self)
                if delta > 0 {
                    var i = bodyLen &- 1
                    while i >= 0 {
                        dst[i] = src[i]
                        i &-= 1
                    }
                } else {
                    var i = 0
                    while i < bodyLen {
                        dst[i] = src[i]
                        i &+= 1
                    }
                }
                #endif
            }
            data._count &+= delta
        }
        if let base = data._pointer {
            _writeHeaderAt(base.advanced(by: headerOffset), major: major, argument: arg)
        }
    }

    // MARK: - Maps / Dictionaries / Struct Fields

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeStructFields(
        count: Int?,
        _ closure: (inout StructEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        try encodeDictionary(elementCount: count, closure)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeDictionary(
        elementCount: Int?,
        _ closure: (inout DictionaryEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        guard _fastPath(state.depth < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("dictionary")
        }
        let headerOffset = state.data._count
        let reservedHeaderLen: Int
        if let count = elementCount, count >= 0 {
            reservedHeaderLen = Self._headerByteLength(for: UInt64(bitPattern: Int64(count)))
        } else {
            reservedHeaderLen = 1
        }
        state.data.reserveCapacity(headerOffset &+ reservedHeaderLen)
        state.data._count = headerOffset &+ reservedHeaderLen

        let savedParent = state.currentTopCodingPathNode
        var dictionaryNode = CodingPathNode.emptyDictionary(parent: savedParent)
        let statePtr = self.statePtr
        let sortKeys = (state.options.profile == .dagCBOR)
        try withUnsafeMutablePointer(to: &dictionaryNode) { nodePtr throws(CodingError.Encoding) in
            statePtr.pointee.currentTopCodingPathNode = nodePtr
            statePtr.pointee.depth &+= 1
            var encoder = DictionaryEncoder(statePtr: statePtr, trackCanonicalEntries: sortKeys)
            do throws(CodingError.Encoding) {
                try closure(&encoder)
            } catch {
                statePtr.pointee.depth &-= 1
                statePtr.pointee.currentTopCodingPathNode = savedParent
                // Drop the unwritten header slot and any partial entries (see encodeArray).
                statePtr.pointee.data._count = headerOffset
                throw error
            }
            statePtr.pointee.depth &-= 1
            statePtr.pointee.currentTopCodingPathNode = savedParent
            let actualCount = encoder.entryCount
            if sortKeys && actualCount > 1 {
                do throws(CodingError.Encoding) {
                    try Self._canonicalizeMapEntries(
                        entries: &encoder.entries,
                        sawNonASCII: encoder.sawNonASCIIKey,
                        headerOffset: headerOffset,
                        reservedHeaderLen: reservedHeaderLen,
                        data: &statePtr.pointee.data,
                        codingPath: self.codingPath
                    )
                } catch {
                    // A refused map (duplicate or colliding keys) must not leave its unwritten
                    // header slot behind for a caller that catches the error.
                    statePtr.pointee.data._count = headerOffset
                    throw error
                }
            } else {
                Self._finalizeContainerHeader(
                    major: 5,
                    actualCount: actualCount,
                    headerOffset: headerOffset,
                    reservedHeaderLen: reservedHeaderLen,
                    data: &statePtr.pointee.data
                )
            }
        }
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal static func _canonicalizeMapEntries(
        entries: inout [DictionaryEncoder._MapEntry],
        sawNonASCII: Bool,
        headerOffset: Int,
        reservedHeaderLen: Int,
        data: inout GrowableEncodingBytes,
        codingPath: CodingPath
    ) throws(CodingError.Encoding) {
        let count = entries.count
        let bodyEnd = data._count

        // The reorder below copies exactly the recorded entries over the body. Refuse a body
        // that is not one unbroken run of them, so no unrecorded byte can reach the output.
        var expectedStart = headerOffset &+ reservedHeaderLen
        for entry in entries {
            guard entry.entryStart == expectedStart, entry.entryEnd >= entry.entryStart else {
                throw CodingError.invalidEncodedValue(
                    valueDescription: "map body",
                    at: codingPath,
                    debugDescription: "map body is not a contiguous run of recorded entries"
                )
            }
            expectedStart = entry.entryEnd
        }
        guard expectedStart == bodyEnd else {
            throw CodingError.invalidEncodedValue(
                valueDescription: "map body",
                at: codingPath,
                debugDescription: "map body is not a contiguous run of recorded entries"
            )
        }

        let base = data._pointer!.assumingMemoryBound(to: UInt8.self)

        // Fast check: are entries already strictly increasing in canonical (keyLen, keyBytes) order?
        var alreadySorted = true
        for i in 1..<count {
            let prev = entries[i &- 1]
            let cur = entries[i]
            let cmp = _compareKeyBytes(
                base: base,
                aStart: prev.keyPayloadStart, aLen: prev.keyPayloadLen,
                bStart: cur.keyPayloadStart, bLen: cur.keyPayloadLen
            )
            if cmp == 0 {
                throw CodingError.invalidEncodedValue(
                    valueDescription: "duplicate map key",
                    at: codingPath,
                    debugDescription: "DAG-CBOR maps cannot contain duplicate keys"
                )
            }
            if cmp > 0 {
                alreadySorted = false
                break
            }
        }

        if !alreadySorted {
            entries.sort { a, b in
                _compareKeyBytes(
                    base: base,
                    aStart: a.keyPayloadStart, aLen: a.keyPayloadLen,
                    bStart: b.keyPayloadStart, bLen: b.keyPayloadLen
                ) < 0
            }
            for i in 1..<count {
                let prev = entries[i &- 1]
                let cur = entries[i]
                if _compareKeyBytes(
                    base: base,
                    aStart: prev.keyPayloadStart, aLen: prev.keyPayloadLen,
                    bStart: cur.keyPayloadStart, bLen: cur.keyPayloadLen
                ) == 0 {
                    throw CodingError.invalidEncodedValue(
                        valueDescription: "duplicate map key",
                        at: codingPath,
                        debugDescription: "DAG-CBOR maps cannot contain duplicate keys"
                    )
                }
            }
        }

        if _slowPath(sawNonASCII) {
            try _checkNonASCIICollisions(entries: entries, base: base, codingPath: codingPath)
        }

        let neededLen = _headerByteLength(for: UInt64(bitPattern: Int64(count)))
        let bodyStart = headerOffset &+ reservedHeaderLen
        let bodyLen = bodyEnd &- bodyStart

        if alreadySorted {
            _finalizeContainerHeader(
                major: 5,
                actualCount: count,
                headerOffset: headerOffset,
                reservedHeaderLen: reservedHeaderLen,
                data: &data
            )
            return
        }

        let delta = neededLen &- reservedHeaderLen
        if delta > 0 {
            data.reserveCapacity(bodyEnd &+ delta)
        }
        let updatedBase = data._pointer!.assumingMemoryBound(to: UInt8.self)

        func reorder(into scratch: UnsafeMutableRawPointer) {
            var dstOff = 0
            for entry in entries {
                let len = entry.entryEnd &- entry.entryStart
                scratch.advanced(by: dstOff).copyMemory(from: updatedBase.advanced(by: entry.entryStart), byteCount: len)
                dstOff &+= len
            }
            UnsafeMutableRawPointer(updatedBase.advanced(by: headerOffset &+ neededLen)).copyMemory(from: scratch, byteCount: bodyLen)
        }

        if bodyLen <= 1024 {
            withUnsafeTemporaryAllocation(byteCount: max(1, bodyLen), alignment: 8) { tmp in
                reorder(into: tmp.baseAddress!)
            }
        } else {
            let tmp = UnsafeMutableRawPointer.allocate(byteCount: bodyLen, alignment: 8)
            defer { tmp.deallocate() }
            reorder(into: tmp)
        }
        data._count = bodyEnd &+ delta
        _writeHeaderAt(UnsafeMutableRawPointer(updatedBase.advanced(by: headerOffset)), major: 5, argument: UInt64(bitPattern: Int64(count)))
    }

    @inline(__always)
    internal static func _compareKeyBytes(
        base: UnsafePointer<UInt8>,
        aStart: Int, aLen: Int,
        bStart: Int, bLen: Int
    ) -> Int {
        if aLen != bLen {
            return aLen < bLen ? -1 : 1
        }
        if aLen == 0 { return 0 }
        return CBORParserDecoder._compareRawBytes(base.advanced(by: aStart), base.advanced(by: bStart), count: aLen)
    }

    @inline(never)
    @_optimize(size)
    private static func _checkNonASCIICollisions(
        entries: [DictionaryEncoder._MapEntry],
        base: UnsafePointer<UInt8>,
        codingPath: CodingPath
    ) throws(CodingError.Encoding) {
        // Include ASCII peers because some non-ASCII keys normalize to ASCII.
        #if !hasFeature(Embedded)
        if entries.count > 16 {
            var seen = Set<String>(minimumCapacity: entries.count)
            for entry in entries {
                let key = String(copying: UTF8Span(
                    unchecked: Span<UInt8>(_unsafeStart: base.advanced(by: entry.keyPayloadStart), count: entry.keyPayloadLen),
                    isKnownASCII: entry.isASCII
                ))
                if !seen.insert(key).inserted {
                    throw CodingError.invalidEncodedValue(
                        valueDescription: key,
                        at: codingPath,
                        debugDescription: "DAG-CBOR map contains canonically equivalent Unicode keys"
                    )
                }
            }
            return
        }
        #endif
        for i in entries.indices {
            let first = entries[i]
            let lhs = UTF8Span(
                unchecked: Span<UInt8>(_unsafeStart: base.advanced(by: first.keyPayloadStart), count: first.keyPayloadLen),
                isKnownASCII: first.isASCII
            )
            for j in (i &+ 1)..<entries.count {
                let second = entries[j]
                if first.isASCII && second.isASCII { continue }
                let rhs = UTF8Span(
                    unchecked: Span<UInt8>(_unsafeStart: base.advanced(by: second.keyPayloadStart), count: second.keyPayloadLen),
                    isKnownASCII: second.isASCII
                )
                if lhs.isCanonicallyEquivalent(to: rhs) {
                    throw CodingError.invalidEncodedValue(
                        valueDescription: "canonically equivalent map keys",
                        at: codingPath,
                        debugDescription: "DAG-CBOR map contains canonically equivalent Unicode keys"
                    )
                }
            }
        }
    }

    // MARK: - Enum Case Encoding

    @_optimize(size)
    @_lifetime(self: copy self)
    public mutating func encodeEnumCase(_ name: UTF8Span) throws(CodingError.Encoding) {
        guard _fastPath(state.depth &+ 1 < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("enum case")
        }
        state.data.append(0xA1)
        try encodeString(name)
        state.data.append(0xA0)
    }

    @_optimize(size)
    @_lifetime(self: copy self)
    public mutating func encodeEnumCase(
        _ name: UTF8Span,
        associatedValueCount: Int,
        _ associatedValueClosure: (inout StructEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        guard _fastPath(state.depth < state.options.maximumRecursionDepth) else {
            throw _tooManyNestedError("enum case")
        }
        state.data.append(0xA1)
        try encodeString(name)
        state.depth &+= 1
        defer { state.depth &-= 1 }
        try encodeStructFields(count: associatedValueCount, associatedValueClosure)
    }

    // MARK: - Specialized Collection Overloads

    @usableFromInline
    @inline(__always)
    @_lifetime(self: copy self)
    internal mutating func _encodeByteSpanAsStrategy(_ bytes: RawSpan) throws(CodingError.Encoding) {
        if _fastPath(state.options.bytesCodingStrategy == .byteString) {
            try encodeBytes(bytes)
            return
        }
        try encodeArray(elementCount: bytes.byteCount) { arr throws(CodingError.Encoding) in
            try bytes.withUnsafeBytes { raw throws(CodingError.Encoding) in
                for byte in raw {
                    try arr.encode(byte)
                }
            }
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [UInt8]) throws(CodingError.Encoding) {
        try _encodeByteSpanAsStrategy(array.span.bytes)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<let N: Int>(_ array: borrowing InlineArray<N, UInt8>) throws(CodingError.Encoding) {
        try _encodeByteSpanAsStrategy(array.span.bytes)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<Element: CBOREncodable>(_ array: [Element]) throws(CodingError.Encoding) {
        try Element._encodeCBORArraySpan(array.span, to: &self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<Element: CBOREncodable & CommonEncodable>(_ array: [Element]) throws(CodingError.Encoding) {
        try Element._encodeCBORArraySpan(array.span, to: &self)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode<Key: CodingStringKeyRepresentable, Value: CBOREncodable>(_ dictionary: [Key: Value]) throws(CodingError.Encoding) {
        try encodeDictionary(elementCount: dictionary.count) { dictEncoder throws(CodingError.Encoding) in
            for (key, value) in dictionary {
                try key.withCodingStringUTF8Span { utf8Span throws(CodingError.Encoding) in
                    try dictEncoder.encode(key: utf8Span, value: value)
                }
            }
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode<Key: CodingStringKeyRepresentable, Value: CBOREncodable & CommonEncodable>(_ dictionary: [Key: Value]) throws(CodingError.Encoding) {
        try encodeDictionary(elementCount: dictionary.count) { dictEncoder throws(CodingError.Encoding) in
            for (key, value) in dictionary {
                try key.withCodingStringUTF8Span { utf8Span throws(CodingError.Encoding) in
                    try dictEncoder.encode(key: utf8Span) { valueEncoder throws(CodingError.Encoding) in
                        @_transparent func asCBOR<TAsCBOR: CBOREncodable & ~Copyable>(_ v: borrowing TAsCBOR) throws(CodingError.Encoding) {
                            try valueEncoder.encode(v)
                        }
                        try asCBOR(value)
                    }
                }
            }
        }
    }

    // MARK: - CommonEncoder Overload Support

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: CBOREncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        try value.encode(to: &self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: CBOREncodable & CommonEncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        @_transparent func asCBOR<TAsCBOR: CBOREncodable & ~Copyable>(_ v: borrowing TAsCBOR) throws(CodingError.Encoding) {
            try v.encode(to: &self)
        }
        try asCBOR(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: CommonEncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        try value.encode(to: &self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: CBOREncodableWithContext & ~Copyable>(_ value: borrowing T, context: inout T.CBOREncodingContext) throws(CodingError.Encoding) {
        try value.encode(to: &self, context: &context)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: CBOREncodableWithContext & ~Copyable>(_ value: borrowing T, context: T.CBOREncodingContext) throws(CodingError.Encoding) where T.CBOREncodingContext: Copyable {
        try value.encode(to: &self, context: context)
    }

#if !hasFeature(Embedded)
    @_disfavoredOverload
    @_optimize(size)
    @_lifetime(self: copy self)
    public mutating func encode(_ value: some Encodable) throws(CodingError.Encoding) {
        let adaptor = AdaptorEncoder<CBORPrimitive>(
            encoderContext: CBORPrimitive.EncoderContext(userInfo: [:], options: state.options),
            codingPath: self.codingPath.toCodingKeys()
        )
        do {
            try value.encode(to: adaptor)
        } catch let err as CodingError.Encoding {
            throw err
        } catch {
            throw CodingError.invalidEncodedValue(
                valueDescription: "\(value)",
                at: self.codingPath,
                debugDescription: String(describing: error)
            )
        }
        try adaptor.encodedValue.encode(to: &self)
    }
#endif
}

// MARK: - State & CodingPathNode

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORDirectEncoder {
    @frozen
    @usableFromInline
    struct State: ~Copyable {
        @usableFromInline let optionsPtr: UnsafePointer<Options>
        @usableFromInline var data: GrowableEncodingBytes
        @usableFromInline var depth: Int
        @usableFromInline var currentTopCodingPathNode: UnsafeMutablePointer<CodingPathNode>

        @inlinable
        var options: Options { optionsPtr.pointee }

        @inlinable
        init(optionsPtr: UnsafePointer<Options>, topCodingPathNode: UnsafeMutablePointer<CodingPathNode>) {
            self.optionsPtr = optionsPtr
            let cap = optionsPtr.pointee.initialCapacity
            self.data = cap > 0 ? GrowableEncodingBytes(capacity: cap) : GrowableEncodingBytes()
            self.depth = 0
            self.currentTopCodingPathNode = topCodingPathNode
        }

        @inlinable
        init(
            optionsPtr: UnsafePointer<Options>,
            topCodingPathNode: UnsafeMutablePointer<CodingPathNode>,
            stackBuffer: UnsafeMutableRawPointer,
            stackCapacity: Int
        ) {
            self.optionsPtr = optionsPtr
            self.data = GrowableEncodingBytes(_unsafeStackBuffer: stackBuffer, capacity: stackCapacity)
            self.depth = 0
            self.currentTopCodingPathNode = topCodingPathNode
        }

        @inlinable
        consuming func takeBytes() -> GrowableEncodingBytes {
            var bytes = self.data
            bytes._releaseIfEmpty()
            return bytes
        }
    }

    @frozen
    @usableFromInline
    struct CodingPathNode {
        @usableFromInline var kind: Int
        @usableFromInline var index: Int
        @usableFromInline var parent: UnsafeMutablePointer<CodingPathNode>?
        @usableFromInline var borrowedKeyBase: UnsafePointer<UInt8>?

        @usableFromInline
        @inline(__always)
        internal init(kind: Int, index: Int, parent: UnsafeMutablePointer<CodingPathNode>?, borrowedKeyBase: UnsafePointer<UInt8>?) {
            self.kind = kind
            self.index = index
            self.parent = parent
            self.borrowedKeyBase = borrowedKeyBase
        }

        @inlinable @inline(__always)
        static var root: Self { Self(kind: 0, index: 0, parent: nil, borrowedKeyBase: nil) }

        @inlinable @inline(__always)
        static func array(_ index: Int, parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            Self(kind: 1, index: index, parent: parent, borrowedKeyBase: nil)
        }

        @inlinable @inline(__always)
        static func emptyDictionary(parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            Self(kind: 2, index: 0, parent: parent, borrowedKeyBase: nil)
        }

        @inlinable @inline(__always)
        mutating func setBorrowedDictionaryKey(_ buf: UnsafeBufferPointer<UInt8>) {
            self.kind = 3
            self.index = buf.count
            self.borrowedKeyBase = buf.baseAddress
        }

        @inlinable @inline(__always)
        mutating func clearBorrowedDictionaryKey() {
            self.kind = 2
            self.index = 0
            self.borrowedKeyBase = nil
        }

        var pathComponents: [CodingPath.Component] {
            switch kind {
            case 0:
                return []
            case 1:
                var components = parent.unsafelyUnwrapped.pointee.pathComponents
                if index != -1 {
                    components.append(.index(index))
                }
                return components
            case 2:
                return parent.unsafelyUnwrapped.pointee.pathComponents
            default:
                var components = parent.unsafelyUnwrapped.pointee.pathComponents
                let keyString: String
                if let borrowedKeyBase, index > 0 {
                    let span = Span<UInt8>(_unsafeStart: borrowedKeyBase, count: index)
                    keyString = String(copying: UTF8Span(unchecked: span, isKnownASCII: false))
                } else {
                    keyString = ""
                }
                components.append(.stringKey(keyString))
                return components
            }
        }

        @usableFromInline
        var path: CodingPath { .init(self.pathComponents) }
    }
}

// MARK: - ArrayEncoder, DictionaryEncoder, DictionaryKeyEncoder

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORDirectEncoder {
    @frozen
    public struct ArrayEncoder: CommonArrayEncoder, ~Copyable, ~Escapable {
        public typealias ElementEncoder = CBORDirectEncoder

        @usableFromInline var innerEncoder: CBORDirectEncoder
        @usableFromInline let codingPathNode: UnsafeMutablePointer<CodingPathNode>
        @usableFromInline var elementIndex: Int = -1
        @usableFromInline var hasPushedCodingPathNode: Bool = false

        @inlinable
        @_lifetime(immortal)
        init(statePtr: UnsafeMutablePointer<State>, codingPathNode: UnsafeMutablePointer<CodingPathNode>) {
            self.innerEncoder = CBORDirectEncoder(statePtr: statePtr)
            self.codingPathNode = codingPathNode
        }

        @inlinable
        public var codingPath: CodingPath { innerEncoder.codingPath }

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeElement(_ elementEncoder: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            if _slowPath(!hasPushedCodingPathNode) {
                innerEncoder.state.currentTopCodingPathNode = codingPathNode
                hasPushedCodingPathNode = true
            }
            elementIndex &+= 1
            codingPathNode.pointee.index = elementIndex
            let elementStart = innerEncoder.state.data._count
            do throws(CodingError.Encoding) {
                try elementEncoder(&innerEncoder)
            } catch {
                // A caller may catch a failed element and keep going: drop its partial bytes
                // and do not count it.
                innerEncoder.state.data._count = elementStart
                elementIndex &-= 1
                throw error
            }
        }

        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: Double) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: Float) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: Int) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: Int64) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: Bool) throws(CodingError.Encoding) { try innerEncoder.encode(value); elementIndex &+= 1 }
        @inlinable @_lifetime(self: copy self)
        public mutating func encode(_ value: borrowing String) throws(CodingError.Encoding) { try innerEncoder.encodeString(value); elementIndex &+= 1 }

        @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
        public mutating func encode<T: CBOREncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
            try encodeElement { enc throws(CodingError.Encoding) in try value.encode(to: &enc) }
        }
    }

    @frozen
    public struct DictionaryEncoder: CommonDictionaryEncoder, CommonStructEncoder, ~Copyable, ~Escapable {
        public typealias KeyEncoder = DictionaryKeyEncoder
        public typealias ValueEncoder = CBORDirectEncoder

        @usableFromInline
        struct _MapEntry {
            let entryStart: Int
            let entryEnd: Int
            let keyPayloadStart: Int
            let keyPayloadLen: Int
            let isASCII: Bool

            @usableFromInline
            @inline(__always)
            internal init(entryStart: Int, entryEnd: Int, keyPayloadStart: Int, keyPayloadLen: Int, isASCII: Bool) {
                self.entryStart = entryStart
                self.entryEnd = entryEnd
                self.keyPayloadStart = keyPayloadStart
                self.keyPayloadLen = keyPayloadLen
                self.isASCII = isASCII
            }
        }

        @usableFromInline var innerEncoder: CBORDirectEncoder
        @usableFromInline let trackCanonicalEntries: Bool
        @usableFromInline var entryCount: Int = 0
        @usableFromInline var sawNonASCIIKey: Bool = false
        @usableFromInline var entries: [_MapEntry] = []

        @inlinable
        @_lifetime(immortal)
        init(statePtr: UnsafeMutablePointer<State>, trackCanonicalEntries: Bool) {
            self.innerEncoder = CBORDirectEncoder(statePtr: statePtr)
            self.trackCanonicalEntries = trackCanonicalEntries
        }

        @inlinable
        public var codingPath: CodingPath { innerEncoder.codingPath }

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeKey(
            keyEncoder: (inout DictionaryKeyEncoder) throws(CodingError.Encoding) -> Void,
            valueEncoder: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void
        ) throws(CodingError.Encoding) {
            let entryStart = innerEncoder.state.data._count
            innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey()
            defer { innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey() }

            var capturedKeyPayloadStart = -1
            var capturedKeyPayloadLen = 0
            var capturedIsASCII = true
            var capturedString: String? = nil

            // A caller may catch a failed entry and keep encoding the map. Drop the partial
            // key and value so the body stays a run of complete entries; otherwise the
            // canonical reorder copies bytes no recorded entry covers into the output.
            do throws(CodingError.Encoding) {
                try DictionaryKeyEncoder.withWrapper(
                    &innerEncoder,
                    capturedString: &capturedString,
                    keyPayloadStart: &capturedKeyPayloadStart,
                    keyPayloadLen: &capturedKeyPayloadLen,
                    isASCII: &capturedIsASCII,
                    closure: keyEncoder
                )

                if trackCanonicalEntries {
                    if capturedKeyPayloadStart < 0 {
                        let keyEnd = innerEncoder.state.data._count
                        if keyEnd > entryStart {
                            let b0 = innerEncoder.state.data.bytes._loadByteUnchecked(entryStart)
                            if (b0 &>> 5) == 3 {
                                let info = b0 & 0x1F
                                let hdrLen: Int
                                if info < 24 { hdrLen = 1 }
                                else if info == 24 { hdrLen = 2 }
                                else if info == 25 { hdrLen = 3 }
                                else if info == 26 { hdrLen = 5 }
                                else if info == 27 { hdrLen = 9 }
                                else { hdrLen = -1 }
                                if hdrLen > 0 && entryStart &+ hdrLen <= keyEnd {
                                    capturedKeyPayloadStart = entryStart &+ hdrLen
                                    capturedKeyPayloadLen = keyEnd &- capturedKeyPayloadStart
                                    var ascii = true
                                    for idx in capturedKeyPayloadStart..<keyEnd {
                                        if innerEncoder.state.data.bytes._loadByteUnchecked(idx) >= 0x80 {
                                            ascii = false
                                            break
                                        }
                                    }
                                    capturedIsASCII = ascii
                                }
                            }
                        }
                    }
                    guard capturedKeyPayloadStart >= 0 else {
                        throw CodingError.invalidEncodedValue(
                            valueDescription: "non-text map key",
                            at: innerEncoder.codingPath,
                            debugDescription: "DAG-CBOR map keys must be text strings"
                        )
                    }
                }

                if var ownedKey = capturedString {
                    try ownedKey.withUTF8 { keyBuf throws(CodingError.Encoding) in
                        innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuf)
                        defer { innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey() }
                        try valueEncoder(&innerEncoder)
                    }
                } else {
                    try valueEncoder(&innerEncoder)
                }
            } catch {
                innerEncoder.state.data._count = entryStart
                throw error
            }

            let entryEnd = innerEncoder.state.data._count
            entryCount &+= 1
            if trackCanonicalEntries {
                if !capturedIsASCII { sawNonASCIIKey = true }
                entries.append(_MapEntry(
                    entryStart: entryStart,
                    entryEnd: entryEnd,
                    keyPayloadStart: capturedKeyPayloadStart,
                    keyPayloadLen: capturedKeyPayloadLen,
                    isASCII: capturedIsASCII
                ))
            }
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode(
            key: UTF8Span,
            valueEncoder: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void
        ) throws(CodingError.Encoding) {
            try key.span.withUnsafeBufferPointer { keyBuffer throws(CodingError.Encoding) in
                let entryStart = innerEncoder.state.data._count
                let keyCount = keyBuffer.count
                let hdrLen = CBORDirectEncoder._headerByteLength(for: UInt64(bitPattern: Int64(keyCount)))
                let keyPayloadStart = entryStart &+ hdrLen
                CBORDirectEncoder._writeRawPayload(major: 3, ptr: keyBuffer.baseAddress, count: keyCount, to: &innerEncoder.state.data)

                innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
                defer { innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey() }
                do throws(CodingError.Encoding) {
                    try valueEncoder(&innerEncoder)
                } catch {
                    // Drop the key and partial value (see encodeKey).
                    innerEncoder.state.data._count = entryStart
                    throw error
                }

                let entryEnd = innerEncoder.state.data._count
                entryCount &+= 1
                if trackCanonicalEntries {
                    let ascii = key.isKnownASCII || keyBuffer.allSatisfy { $0 < 0x80 }
                    if !ascii { sawNonASCIIKey = true }
                    entries.append(_MapEntry(
                        entryStart: entryStart,
                        entryEnd: entryEnd,
                        keyPayloadStart: keyPayloadStart,
                        keyPayloadLen: keyCount,
                        isASCII: ascii
                    ))
                }
            }
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode(key: String, valueEncoder: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            try self.encode(key: key.utf8Span, valueEncoder: valueEncoder)
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode(field: some EncodingField, valueEncoder: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            try field.withUTF8Span { span throws(CodingError.Encoding) in
                try self.encode(key: span, valueEncoder: valueEncoder)
            }
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode(field: some StaticStringEncodingField, valueEncoder: (inout CBORDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            try field.withUTF8Span { span throws(CodingError.Encoding) in
                try self.encode(key: span, valueEncoder: valueEncoder)
            }
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode<T: CBOREncodable & ~Copyable>(key: UTF8Span, value: borrowing T) throws(CodingError.Encoding) {
            try self.encode(key: key) { enc throws(CodingError.Encoding) in try value.encode(to: &enc) }
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode<T: CBOREncodable & ~Copyable>(key: String, value: borrowing T) throws(CodingError.Encoding) {
            try self.encode(key: key.utf8Span, value: value)
        }

        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode<T: CBOREncodable & ~Copyable>(field: some EncodingField, value: borrowing T) throws(CodingError.Encoding) {
            try self.encode(field: field) { enc throws(CodingError.Encoding) in try value.encode(to: &enc) }
        }
    }

    @frozen
    public struct DictionaryKeyEncoder: CommonEncoder, ~Copyable, ~Escapable {
        public typealias ArrayEncoder = CBORDirectEncoder.ArrayEncoder
        public typealias DictionaryEncoder = CBORDirectEncoder.DictionaryEncoder
        public typealias StructEncoder = CBORDirectEncoder.StructEncoder

        @usableFromInline var innerEncoder: CBORDirectEncoder
        @usableFromInline var capturedString: String? = nil
        @usableFromInline var keyPayloadStart: Int = -1
        @usableFromInline var keyPayloadLen: Int = 0
        @usableFromInline var isASCII: Bool = true

        @inlinable
        @_lifetime(copy innerEncoder)
        init(innerEncoder: consuming CBORDirectEncoder) {
            self.innerEncoder = innerEncoder
        }

        @inlinable
        public var codingPath: CodingPath { innerEncoder.codingPath }

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeString(_ string: String) throws(CodingError.Encoding) {
            let start = innerEncoder.state.data._count
            try innerEncoder.encodeString(string)
            let end = innerEncoder.state.data._count
            let utf8Count = string.utf8.count
            self.keyPayloadStart = end &- utf8Count
            self.keyPayloadLen = utf8Count
            self.isASCII = string.utf8.allSatisfy { $0 < 0x80 }
            self.capturedString = string
            _ = start
        }

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeString(_ span: UTF8Span) throws(CodingError.Encoding) {
            try innerEncoder.encodeString(span)
            let end = innerEncoder.state.data._count
            let utf8Count = span.span.count
            self.keyPayloadStart = end &- utf8Count
            self.keyPayloadLen = utf8Count
            self.isASCII = span.isKnownASCII || span.span.withUnsafeBufferPointer { $0.allSatisfy { $0 < 0x80 } }
            self.capturedString = String(copying: span)
        }

        @usableFromInline
        @_optimize(size)
        @_lifetime(self: copy self)
        internal mutating func _encodeIntegerKey<T: FixedWidthInteger>(_ value: T) throws(CodingError.Encoding) {
            if innerEncoder.state.options.profile == .dagCBOR {
                var s = ""
                value.withDecimalDescriptionUTF8Span { span in
                    s = String(copying: span)
                }
                try encodeString(s)
            } else {
                if T.isSigned {
                    try innerEncoder._encodeSigned64(Int64(value))
                } else {
                    try innerEncoder._encodeUnsigned64(UInt64(value))
                }
            }
        }

        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: Int) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: Int8) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: Int16) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: Int32) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: Int64) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: Int128) throws(CodingError.Encoding) {
            if innerEncoder.state.options.profile == .dagCBOR {
                var s = ""
                value.withDecimalDescriptionUTF8Span { s = String(copying: $0) }
                try encodeString(s)
            } else {
                try innerEncoder.encode(value)
            }
        }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: UInt) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: UInt16) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: UInt32) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) { try _encodeIntegerKey(value) }
        @inlinable @_lifetime(self: copy self) public mutating func encode(_ value: UInt128) throws(CodingError.Encoding) {
            if innerEncoder.state.options.profile == .dagCBOR {
                var s = ""
                value.withDecimalDescriptionUTF8Span { s = String(copying: $0) }
                try encodeString(s)
            } else {
                try innerEncoder.encode(value)
            }
        }

        @inlinable
        @inline(__always)
        @_lifetime(encoder: copy encoder)
        static func withWrapper(
            _ encoder: inout CBORDirectEncoder,
            capturedString: inout String?,
            keyPayloadStart: inout Int,
            keyPayloadLen: inout Int,
            isASCII: inout Bool,
            closure: (inout DictionaryKeyEncoder) throws(CodingError.Encoding) -> Void
        ) throws(CodingError.Encoding) {
            var wrapper = DictionaryKeyEncoder(innerEncoder: CBORDirectEncoder(statePtr: encoder.statePtr))
            do {
                try closure(&wrapper)
                capturedString = wrapper.capturedString
                keyPayloadStart = wrapper.keyPayloadStart
                keyPayloadLen = wrapper.keyPayloadLen
                isASCII = wrapper.isASCII
            } catch {
                capturedString = wrapper.capturedString
                keyPayloadStart = wrapper.keyPayloadStart
                keyPayloadLen = wrapper.keyPayloadLen
                isASCII = wrapper.isASCII
                throw error
            }
        }
    }

    public typealias StructEncoder = DictionaryEncoder
}
