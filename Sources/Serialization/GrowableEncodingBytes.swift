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

// MARK: - GrowableEncodingBytes

// NOTE: Public so encoder entry points can hand the output buffer to callers without copying. Open question:
// keep it public or replace with a span-based result API?
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@safe @frozen
public struct GrowableEncodingBytes: ~Copyable {
    @usableFromInline
    internal var _pointer: UnsafeMutableRawPointer?
    
    @usableFromInline
    internal var _capacity: Int
    
    @usableFromInline
    internal var _count: Int

    @usableFromInline
    internal var _ownsStorage: Bool
    
//    @export(implementation)
    deinit {
        if _ownsStorage, let pointer = unsafe _pointer {
            unsafe Self._deallocate(pointer)
        }
    }
}

// MARK: - Initializers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
    @inlinable
    public init() {
        unsafe self._pointer = nil
        self._capacity = 0
        self._count = 0
        self._ownsStorage = true
    }
    
//    @export(implementation)
    @inlinable
    public init(capacity: Int) {
        // A negative capacity request is treated as zero (like `Array.reserveCapacity`) rather than trapping.
        let capacity = Swift.max(capacity, 0)
        if capacity > 0 {
            unsafe self._pointer = Self._allocate(size: capacity)
        } else {
            unsafe self._pointer = nil
        }
        self._count = 0
        self._capacity = capacity
        self._ownsStorage = true
    }

    /// Initializes a stack-backed buffer that avoids heap allocation until growth exceeds `capacity`.
    /// Callers must ensure the backing memory outlives this `GrowableEncodingBytes` instance and must
    /// never transfer ownership via `deconstruct()`.
    @inlinable
    @inline(__always)
    internal init(_unsafeStackBuffer base: UnsafeMutableRawPointer, capacity: Int) {
        assert(capacity > 0)
        unsafe self._pointer = base
        self._capacity = capacity
        self._count = 0
        self._ownsStorage = false
    }
}

// MARK: - Deconstruction

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    /// Consumes this buffer and transfers ownership of its backing storage to the caller.
    ///
    /// When `storage.baseAddress` is non-`nil`, the caller owns the allocation and must release it
    /// exactly once using C `free(_:)` (for example `Data(bytesNoCopy: pointer, count: count, deallocator: .free)`)
    /// on platforms with libc, or ``GrowableEncodingBytes/deallocate(_:)`` on all platforms.
    /// When `storage.baseAddress` is `nil`, no allocation exists and nothing should be freed.
    @inlinable
    public consuming func deconstruct() -> (
        storage: UnsafeMutableRawBufferPointer, count: Int
    ) {
        // Handing a stack buffer to a caller who will free it is memory corruption, so this
        // must hold in release builds too.
        precondition(_ownsStorage, "deconstruct() requires heap-owned storage")
        let result = unsafe (
            UnsafeMutableRawBufferPointer(start: _pointer, count: capacity),
            count
        )
        discard self
        return unsafe result
    }

    /// Releases a buffer pointer previously obtained from ``deconstruct()``.
    ///
    /// On platforms with C libc (Darwin, Linux, Android, Windows, WASI), this calls C `free(_:)`,
    /// matching Foundation's `Data.Deallocator.free`.
    @inlinable
    public static func deallocate(_ pointer: UnsafeMutableRawPointer) {
        unsafe Self._deallocate(pointer)
    }

    /// Frees any pre-allocated backing storage if no bytes were written, leaving `_pointer == nil`.
    @inlinable
    @inline(__always)
    internal mutating func _releaseIfEmpty() {
        if _slowPath(self._count == 0 && self._ownsStorage && (unsafe self._pointer != nil)) {
            self.reallocate(capacity: 0)
        }
    }
}

// MARK: - Helpers

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    @inlinable
    @inline(__always)
    internal func _pointer(at offset: Int) -> UnsafeMutableRawPointer {
        assert(unsafe _pointer != nil && offset < capacity && offset >= 0)
        return unsafe _pointer.unsafelyUnwrapped.advanced(by: offset)
    }
    
//    @export(implementation)
    @inlinable
    @inline(__always)
    internal var _startPointer: UnsafeMutableRawPointer {
        unsafe _pointer(at: 0)
    }
    
//    @export(implementation)
    @inlinable
    @inline(__always)
    internal var _freePointer: UnsafeMutableRawPointer {
        unsafe _pointer(at: count)
    }
    
    @usableFromInline
    internal static func _allocate(size: Int) -> UnsafeMutableRawPointer {
        assert(size > 0)
        #if !hasFeature(Embedded) && (canImport(Darwin) || canImport(Bionic) || canImport(Glibc) || canImport(Musl) || canImport(ucrt) || canImport(WASILibc))
        guard let ptr = malloc(size) else {
            fatalError("GrowableEncodingBytes failed to allocate \(size) bytes")
        }
        return ptr
        #else
        // Fallback when C malloc is unavailable (e.g. Embedded Swift without libc).
        return UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<UInt128>.alignment)
        #endif
    }
    
    @usableFromInline
    internal static func _reallocate(
        _ pointer: inout UnsafeMutableRawPointer,
        newCapacity: Int,
        initializedCount: Int
    ) {
        assert(newCapacity > 0)
        assert(initializedCount <= newCapacity)
        #if !hasFeature(Embedded) && (canImport(Darwin) || canImport(Bionic) || canImport(Glibc) || canImport(Musl) || canImport(ucrt) || canImport(WASILibc))
        guard let newPointer = realloc(pointer, newCapacity) else {
            fatalError("GrowableEncodingBytes failed to reallocate to \(newCapacity) bytes")
        }
        unsafe pointer = newPointer
        #else
        let newPointer = unsafe Self._allocate(size: newCapacity)
        unsafe newPointer.copyMemory(from: pointer, byteCount: initializedCount)
        unsafe Self._deallocate(pointer)
        unsafe pointer = newPointer
        #endif
    }
    
    @usableFromInline
    internal static func _deallocate(_ pointer: UnsafeMutableRawPointer) {
        #if !hasFeature(Embedded) && (canImport(Darwin) || canImport(Bionic) || canImport(Glibc) || canImport(Musl) || canImport(ucrt) || canImport(WASILibc))
        free(pointer)
        #else
        unsafe pointer.deallocate()
        #endif
    }
    
    @usableFromInline
    @inline(never)
    internal mutating func _grow(ensuringCapacity capacity: Int) {
        // Start at 512 B and double to avoid 20+ tiny reallocations on medium/large payloads.
        let doubled = self._capacity <= (Int.max >> 1) ? (self._capacity &* 2) : Int.max
        let newCapacity = max(512, max(doubled, capacity))
        self.reallocate(capacity: newCapacity)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes: @unchecked Sendable {}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    @inlinable
    @inline(__always)
    internal var capacity: Int {
        _assumeNonNegative(self._capacity)
    }
    
//    @export(implementation)
    @inlinable
    @inline(__always)
    internal var freeCapacity: Int {
        _assumeNonNegative(self._capacity &- count)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    public func copy() -> GrowableEncodingBytes {
        copy(capacity: count)
    }
    
//    @export(implementation)
    public func copy(capacity: Int) -> Self {
        // A capacity smaller than `count` is raised to `count` so no initialized bytes are dropped.
        var copy = Self(capacity: Swift.max(capacity, count))
        if count > 0 {
            unsafe copy._startPointer
                .copyMemory(from: _startPointer, byteCount: count)
        }
        copy._count = count
        return copy
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
    public var bytes: RawSpan {
        @_lifetime(borrow self)
//        @export(implementation)
        @inlinable
        @inline(__always)
        get {
            if let pointer = unsafe _pointer {
                let result = unsafe RawSpan(_unsafeStart: pointer, byteCount: count)
                return unsafe _overrideLifetime(result, borrowing: self)
            } else {
                return unsafe _overrideLifetime(RawSpan(), borrowing: self)
            }
        }
    }
    
    public var span: Span<UInt8> {
        @_lifetime(borrow self)
//        @export(implementation)
        @inlinable
        @inline(__always)
        get {
            unsafe bytes._unsafeView(as: UInt8.self)
        }
    }
    
    public var mutableBytes: MutableRawSpan {
        @_lifetime(&self)
//        @export(implementation)
        mutating get {
            if let pointer = unsafe _pointer {
                let result = unsafe MutableRawSpan(_unsafeStart: pointer, byteCount: count)
                return unsafe _overrideLifetime(result, mutating: &self)
            } else {
                return unsafe _overrideLifetime(MutableRawSpan(), mutating: &self)
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    @inlinable
    @inline(__always)
    public var count: Int {
        _assumeNonNegative(self._count)
    }
    
//    @export(implementation)
    @inlinable
    @inline(__always)
    public var isEmpty: Bool {
        self.count == 0
    }
}


// MARK: - Reallocation
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    public mutating func reallocate(capacity newCapacity: Int) {
        // A capacity smaller than `count` is raised to `count` so no initialized bytes are dropped.
        let newCapacity = Swift.max(newCapacity, count)
        if !_ownsStorage {
            if newCapacity > 0 {
                let newPointer = unsafe Self._allocate(size: newCapacity)
                if count > 0, let oldPointer = unsafe _pointer {
                    unsafe newPointer.copyMemory(from: oldPointer, byteCount: count)
                }
                unsafe _pointer = newPointer
                _capacity = newCapacity
                _ownsStorage = true
            } else {
                unsafe _pointer = nil
                _capacity = 0
                _ownsStorage = true
            }
            return
        }
        guard newCapacity != capacity else { return }
        
        if newCapacity > 0 {
            if var pointer = unsafe _pointer {
                unsafe Self._reallocate(&pointer, newCapacity: newCapacity, initializedCount: count)
                unsafe _pointer = pointer
            } else {
                unsafe _pointer = Self._allocate(size: newCapacity)
            }
        } else {
            // newCapacity == 0 and newCapacity >= count imply count == 0; newCapacity != capacity implies
            // capacity > 0, so _pointer is not nil here
            unsafe Self._deallocate(_pointer.unsafelyUnwrapped)
            unsafe _pointer = nil
        }
        _capacity = newCapacity
    }
    
//    @export(implementation)
    @inlinable
    @inline(__always)
    public mutating func reserveCapacity(_ n: Int) {
        guard capacity < n else { return }
        self._grow(ensuringCapacity: n)
    }
}

// MARK: - Append

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    @inlinable
    @inline(__always)
    public mutating func append(_ byte: UInt8) {
        let currentCount = self._count
        self.reserveCapacity(currentCount &+ 1)
        unsafe _pointer.unsafelyUnwrapped.storeBytes(of: byte, toByteOffset: currentCount, as: UInt8.self)
        self._count = currentCount &+ 1
    }
    
//    @export(implementation)
    @inlinable
    @inline(__always)
    public mutating func append(_ bytes: borrowing RawSpan) {
        let newBytes = bytes.byteCount
        guard newBytes > 0 else { return }
        
        let currentCount = self._count
        self.reserveCapacity(currentCount &+ newBytes)
        
        bytes.withUnsafeBytes { buffer in
            unsafe _pointer.unsafelyUnwrapped.advanced(by: currentCount).copyMemory(
                from: buffer.baseAddress.unsafelyUnwrapped,
                byteCount: newBytes
            )
        }
        self._count = currentCount &+ newBytes
    }

    @inlinable
    @inline(__always)
    internal mutating func _appendUnchecked(_ byte: UInt8) {
        let currentCount = self._count
        assert(unsafe _pointer != nil && currentCount < _capacity)
        unsafe _pointer.unsafelyUnwrapped.storeBytes(of: byte, toByteOffset: currentCount, as: UInt8.self)
        self._count = currentCount &+ 1
    }

    @inlinable
    @inline(__always)
    internal mutating func _appendUnchecked(from source: UnsafeRawPointer, count newBytes: Int) {
        guard newBytes > 0 else { return }
        let currentCount = self._count
        assert(unsafe _pointer != nil && currentCount &+ newBytes <= _capacity)
        unsafe _pointer.unsafelyUnwrapped.advanced(by: currentCount).copyMemory(from: source, byteCount: newBytes)
        self._count = currentCount &+ newBytes
    }
}
