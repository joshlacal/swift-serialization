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
public protocol JSONEncodable: ~Copyable {
    func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding)
}

/// Types that can be encoded to JSON with a context.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONEncodableWithContext: ~Copyable {
    associatedtype JSONEncodingContext: ~Copyable & ~Escapable
    @_lifetime(encoder: copy encoder)
    func encode(to encoder: inout JSONDirectEncoder, context: inout JSONEncodingContext) throws(CodingError.Encoding)
}

// Convenience for Copyable contexts - allows static member syntax
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONEncodableWithContext where Self: ~Copyable, JSONEncodingContext: Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(encoder: copy encoder)
    public func encode(to encoder: inout JSONDirectEncoder, context: JSONEncodingContext) throws(CodingError.Encoding) {
        var mutableContext = context
        try self.encode(to: &encoder, context: &mutableContext)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONOptimizedEncodingField: StaticStringEncodingField, ~Escapable {
    // NOTE: Conformers promise their keys need no JSON escaping (the encoder skips the escape scan). This is not
    // checked; enforcing it would need compile-time evaluation of the StaticString. Open question: add a debug-only check?
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol JSONOptimizedCodingField: JSONOptimizedDecodingField, JSONOptimizedEncodingField, ~Escapable { }

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension JSONOptimizedCodingField where Self: ~Escapable {
#if hasFeature(Embedded)
    @inline(__always)
    @_alwaysEmitIntoClient
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString._withUTF8SpanFast(closure)
    }
#else
    @_optimize(size)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try self.staticString._withUTF8SpanOutlined(closure)
    }
#endif
}


// Adoptions:

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeString(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int8: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int16: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int32: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int64: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int128: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt8: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt16: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt32: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt64: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt128: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Float: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Double: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Bool: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Optional: JSONEncodable where Wrapped: JSONEncodable {
    @inlinable
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        switch self {
        case .none: try encoder.encodeNil()
        case .some(let wrapped): try wrapped.encode(to: &encoder)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Array: JSONEncodable where Element: JSONEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Dictionary: JSONEncodable where Key: CodingStringKeyRepresentable, Value: JSONEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

// MARK: RawRepresentable extension

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension RawRepresentable where Self: JSONEncodable, RawValue: JSONEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encode(rawValue)
    }
}

// MARK: stdlib adoptions

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension InlineArray: JSONEncodable where Element: JSONEncodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: count) { arrayEncoder throws(CodingError.Encoding) in
            for i in indices {
                try arrayEncoder.encode(self[i])
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Range: JSONEncodable where Bound: JSONEncodable {
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: 2) { arrayEncoder throws(CodingError.Encoding) in
            try arrayEncoder.encode(lowerBound)
            try arrayEncoder.encode(upperBound)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension PartialRangeUpTo: JSONEncodable where Bound: JSONEncodable {
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: 1) { arrayEncoder throws(CodingError.Encoding) in
            try arrayEncoder.encode(upperBound)
        }
    }
}
