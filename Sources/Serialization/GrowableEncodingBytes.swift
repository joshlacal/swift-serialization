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
    
//    @export(implementation)
    deinit {
        if let pointer = unsafe _pointer {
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
    }
}

// MARK: - Deconstruction

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension GrowableEncodingBytes {
//    @export(implementation)
    @inlinable
    public consuming func deconstruct() -> (
        storage: UnsafeMutableRawBufferPointer, count: Int
    ) {
        let result = unsafe (
            UnsafeMutableRawBufferPointer(start: _pointer, count: capacity),
            count
        )
        discard self
        return unsafe result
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
        // Mirror malloc behavior of allocating with an alignment large enough for all primitive integers
        return UnsafeMutableRawPointer.allocate(byteCount: size, alignment: MemoryLayout<UInt128>.alignment)
    }
    
    @usableFromInline
    internal static func _reallocate(
        _ pointer: inout UnsafeMutableRawPointer,
        newCapacity: Int,
        initializedCount: Int
    ) {
        assert(newCapacity > 0)
        assert(initializedCount <= newCapacity)
        // NOTE: Allocate+copy+free rather than realloc: the buffer comes from `UnsafeMutableRawPointer.allocate`
        // with explicit alignment, which has no portable in-place growth API. Open question: worth a platform realloc fast path?
        let newPointer = unsafe Self._allocate(size: newCapacity)
        unsafe newPointer.copyMemory(from: pointer, byteCount: initializedCount)
        unsafe Self._deallocate(pointer)
        unsafe pointer = newPointer
    }
    
    @usableFromInline
    internal static func _deallocate(_ pointer: UnsafeMutableRawPointer) {
        unsafe pointer.deallocate()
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
