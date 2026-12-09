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

// MARK: CommonEncodable primitive types

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeString(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int8: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int16: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int32: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int64: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int128: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt8: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt16: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt32: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt64: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt128: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Float: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Double: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Bool: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Dictionary: CommonEncodable where Key: CodingStringKeyRepresentable, Value: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeDictionary(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Array: CommonEncodable where Element: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeArray(self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Optional: CommonEncodable where Wrapped: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        switch self {
        case .none: try encoder.encodeNil()
        case .some(let wrapped): try wrapped.encode(to: &encoder)
        }
    }
}

// MARK: RawRepresentable extension

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension RawRepresentable where Self: CommonEncodable, RawValue: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encode(rawValue)
    }
}

// MARK: stdlib adoptions

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension InlineArray: CommonEncodable where Element: CommonEncodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: count) { arrayEncoder throws(CodingError.Encoding) in
            for i in indices {
                try arrayEncoder.encode(self[i])
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Range: CommonEncodable where Bound: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: 2) { arrayEncoder throws(CodingError.Encoding) in
            try arrayEncoder.encode(lowerBound)
            try arrayEncoder.encode(upperBound)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension PartialRangeUpTo: CommonEncodable where Bound: CommonEncodable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        try encoder.encodeArray(elementCount: 1) { arrayEncoder throws(CodingError.Encoding) in
            try arrayEncoder.encode(upperBound)
        }
    }
}

// NOTE: Adoption covers the stdlib types above. Open question: which further stdlib types (ClosedRange,
// PartialRangeFrom/Through, Set, CollectionOfOne, ...) should get CommonEncodable conformances, and with what shape?
