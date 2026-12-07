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

// MARK: CommonDecodable primitive types

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension String: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int8: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int16: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int32: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int64: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Int128: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt8: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt16: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt32: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt64: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UInt128: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Float: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Double: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Bool: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Optional: CommonDecodable where Wrapped: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        var result: Self = nil
        try decoder.decodeOptional { valueDecoder throws(CodingError.Decoding) in
            result = try valueDecoder.decode(Wrapped.self)
        }
        return result
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Array: CommonDecodable where Element: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self, sizeHint: 0)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Dictionary: CommonDecodable where Key: CodingStringKeyRepresentable, Value: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> Self {
        return try decoder.decode(Self.self, sizeHint: 0)
    }
}

// MARK: RawRepresentable extension

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension RawRepresentable where Self: CommonDecodable, RawValue: CommonDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CommonDecoder & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        let rawValue = try decoder.decode(RawValue.self)
        guard let result = Self(rawValue: rawValue) else {
            throw CodingError.dataCorrupted(debugDescription: "Invalid raw value \(rawValue) for type \(Self.self)")
        }
        return result
    }
}

// MARK: stdlib adoptions

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension InlineArray: CommonDecodable where Element: CommonDecodable & ~Copyable {
    @inline(__always)
    @_alwaysEmitIntoClient
    public static func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        try .init(initializingWith: { outputSpan throws(CodingError.Decoding) in
            try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
                var total = 0
                try arrayDecoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
                    total &+= 1
                    guard total <= Self.count else {
                        throw CodingError.dataCorrupted(debugDescription: "Expected exactly \(Self.count) elements for \(InlineArray<count, Element>.self) but found more")
                    }
                    let element = try elementDecoder.decode(Element.self)
                    outputSpan.append(element)
                }
                guard total == Self.count else {
                    throw CodingError.dataCorrupted(debugDescription: "Expected exactly \(Self.count) elements for \(InlineArray<count, Element>.self) but found \(total)")
                }
            }
        })
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Range: CommonDecodable where Bound: CommonDecodable {
    public static func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> Range {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            guard let lowerBound = try arrayDecoder.decodeNext(Bound.self) else {
                throw CodingError.valueNotFound(expectedTypeDescription: "\(Bound.self)", debugDescription: "\(Range<Bound>.self) is missing its lowerBound")
            }
            guard let upperBound = try arrayDecoder.decodeNext(Bound.self) else {
                throw CodingError.valueNotFound(expectedTypeDescription: "\(Bound.self)", debugDescription: "\(Range<Bound>.self) is missing its upperBound")
            }
            
            guard lowerBound <= upperBound else {
                throw CodingError.dataCorrupted(
                  debugDescription: "Cannot initialize \(Range.self) with a lowerBound (\(lowerBound)) greater than upperBound (\(upperBound))"
                )
            }
            return self.init(uncheckedBounds: (lower: lowerBound, upper: upperBound))
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension PartialRangeUpTo: CommonDecodable where Bound: CommonDecodable {
    public static func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> PartialRangeUpTo {
        try decoder.decodeArray { arrayDecoder throws(CodingError.Decoding) in
            guard let upperBound = try arrayDecoder.decodeNext(Bound.self) else {
                throw CodingError.valueNotFound(expectedTypeDescription: "\(Bound.self)", debugDescription: "\(PartialRangeUpTo<Bound>.self) is missing its upperBound")
            }
            return .init(upperBound)
        }
    }
}
