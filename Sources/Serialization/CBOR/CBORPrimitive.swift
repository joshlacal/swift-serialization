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

/// An untyped representation of any CBOR (RFC 8949 / DAG-CBOR) data item.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public indirect enum CBORPrimitive: Sendable {
    case unsigned(UInt64)
    /// Represents the CBOR major-1 negative integer `-1 - n`.
    case negative(UInt64)
    case byteString([UInt8])
    case textString(String)
    case array([CBORPrimitive])
    case map([(key: CBORPrimitive, value: CBORPrimitive)])
    case tagged(tag: UInt64, value: CBORPrimitive)
    case bool(Bool)
    case null
    case undefined
    case simple(UInt8)
    case float(Double)
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitive: Equatable {
    @inline(never)
    @_optimize(size)
    public static func == (lhs: CBORPrimitive, rhs: CBORPrimitive) -> Bool {
        switch (lhs, rhs) {
        case (.unsigned(let a), .unsigned(let b)): return a == b
        case (.negative(let a), .negative(let b)): return a == b
        case (.byteString(let a), .byteString(let b)): return a == b
        case (.textString(let a), .textString(let b)): return a == b
        case (.array(let a), .array(let b)): return a == b
        case (.map(let a), .map(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        case (.tagged(let t1, let v1), .tagged(let t2, let v2)):
            return t1 == t2 && v1 == v2
        case (.bool(let a), .bool(let b)): return a == b
        case (.null, .null): return true
        case (.undefined, .undefined): return true
        case (.simple(let a), .simple(let b)): return a == b
        case (.float(let a), .float(let b)): return a == b
        default: return false
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitive: CBORDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: CBORDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decodeCBORPrimitive()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitive: CBOREncodable {
    @_optimize(size)
    public func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
        switch self {
        case .unsigned(let v):
            try encoder.encode(v)
        case .negative(let n):
            try encoder._encodeNegativeMagnitude(n)
        case .byteString(let bytes):
            try encoder.encodeBytes(bytes)
        case .textString(let s):
            try encoder.encodeString(s)
        case .array(let items):
            try encoder.encodeArray(elementCount: items.count) { arrayEncoder throws(CodingError.Encoding) in
                for item in items {
                    try arrayEncoder.encode(item)
                }
            }
        case .map(let pairs):
            try encoder.encodeDictionary(elementCount: pairs.count) { dictEncoder throws(CodingError.Encoding) in
                for (k, v) in pairs {
                    try dictEncoder.encodeKey { keyEncoder throws(CodingError.Encoding) in
                        if case .textString(let s) = k {
                            try keyEncoder.encodeString(s)
                        } else {
                            try k.encode(to: &keyEncoder.innerEncoder)
                        }
                    } valueEncoder: { valEncoder throws(CodingError.Encoding) in
                        try v.encode(to: &valEncoder)
                    }
                }
            }
        case .tagged(let tag, let value):
            try encoder.encodeTag(tag) { inner throws(CodingError.Encoding) in
                try value.encode(to: &inner)
            }
        case .bool(let b):
            try encoder.encode(b)
        case .null:
            try encoder.encodeNil()
        case .undefined:
            try encoder._encodeUndefined()
        case .simple(let s):
            try encoder._encodeSimple(s)
        case .float(let d):
            try encoder.encode(d)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitive {
    @_optimize(size)
    internal var debugDataTypeDescription: String {
        switch self {
        case .unsigned: "an unsigned integer"
        case .negative: "a negative integer"
        case .byteString: "a byte string"
        case .textString: "a string"
        case .array: "an array"
        case .map: "a map"
        case .tagged(let tag, _): "a tagged value(\(tag))"
        case .bool: "bool"
        case .null: "null"
        case .undefined: "undefined"
        case .simple(let s): "simple(\(s))"
        case .float: "a float"
        }
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func typeMismatchError<T>(expectedType: T.Type, at path: CodingPath) -> CodingError.Decoding {
        typeMismatchError(expectedTypeDescription: "\(expectedType)", at: path)
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func typeMismatchError(expectedTypeDescription: String, at path: CodingPath) -> CodingError.Decoding {
        CodingError.typeMismatch(
            expectedTypeDescription: expectedTypeDescription,
            actualValueDescription: self.debugDataTypeDescription,
            at: path
        )
    }
}

#if !hasFeature(Embedded)
// MARK: - Adaptor Coding Support (for standard Encodable / Decodable)

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitive: AdaptableDecodableValue {
    public struct DecoderContext: AdaptorDecoderContext {
        public let userInfo: [CodingUserInfoKey: Any]
        public let options: NewCBORDecoder.Options
    }

    public typealias ArrayIterator = [CBORPrimitive].Iterator

    @inline(never)
    @_optimize(size)
    private func adaptorTypeMismatch(_ type: Any.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) -> DecodingError {
        DecodingError.typeMismatch(type, .init(
            codingPath: context.codingPath,
            debugDescription: "Expected to decode \(type) but found \(self.debugDataTypeDescription) instead."
        ))
    }

    @inline(never)
    @_optimize(size)
    private func adaptorNumberOverflow(_ type: Any.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) -> DecodingError {
        DecodingError.dataCorrupted(.init(
            codingPath: context.codingPath,
            debugDescription: "CBOR integer does not fit in \(type)."
        ))
    }

    @_optimize(size)
    private func decodeSigned64(_ type: Any.Type, min: Int64, max: Int64, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int64 {
        let opts = context.decoderContext.options
        switch self {
        case .unsigned(let u):
            if opts.requireSigned64BitIntegers && u > UInt64(Int64.max) {
                throw adaptorNumberOverflow(type, context: context)
            }
            if opts.safe53BitIntegersOnly && u > 9_007_199_254_740_991 {
                throw adaptorNumberOverflow(type, context: context)
            }
            guard max >= 0, u <= UInt64(bitPattern: max) else {
                throw adaptorNumberOverflow(type, context: context)
            }
            return Int64(bitPattern: u)
        case .negative(let n):
            if opts.safe53BitIntegersOnly && n > 9_007_199_254_740_990 {
                throw adaptorNumberOverflow(type, context: context)
            }
            guard n <= UInt64(Int64.max) else {
                throw adaptorNumberOverflow(type, context: context)
            }
            let signed = Int64(bitPattern: ~n)
            guard signed >= min && signed <= max else {
                throw adaptorNumberOverflow(type, context: context)
            }
            return signed
        default:
            throw adaptorTypeMismatch(type, context: context)
        }
    }

    @_optimize(size)
    private func decodeUnsigned64(_ type: Any.Type, max: UInt64, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt64 {
        let opts = context.decoderContext.options
        guard case .unsigned(let u) = self else {
            if case .negative = self {
                throw adaptorNumberOverflow(type, context: context)
            }
            throw adaptorTypeMismatch(type, context: context)
        }
        if opts.requireSigned64BitIntegers && u > UInt64(Int64.max) {
            throw adaptorNumberOverflow(type, context: context)
        }
        if opts.safe53BitIntegersOnly && u > 9_007_199_254_740_991 {
            throw adaptorNumberOverflow(type, context: context)
        }
        guard u <= max else {
            throw adaptorNumberOverflow(type, context: context)
        }
        return u
    }

    public func decodeNil(context: AdaptorDecodableValueContext<CBORPrimitive>) -> Bool {
        if case .null = self { return true }
        return false
    }

    public func decode(_ type: Bool.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Bool {
        guard case .bool(let b) = self else { throw adaptorTypeMismatch(type, context: context) }
        return b
    }

    public func decode(_ type: String.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> String {
        guard case .textString(let s) = self else { throw adaptorTypeMismatch(type, context: context) }
        return s
    }

    public func decode(_ type: Double.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Double {
        guard !context.decoderContext.options.disallowFloats else {
            throw DecodingError.dataCorrupted(.init(codingPath: context.codingPath, debugDescription: "Floats are disallowed in DAG-CBOR"))
        }
        guard case .float(let d) = self else { throw adaptorTypeMismatch(type, context: context) }
        return d
    }

    public func decode(_ type: Float.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Float {
        guard !context.decoderContext.options.disallowFloats else {
            throw DecodingError.dataCorrupted(.init(codingPath: context.codingPath, debugDescription: "Floats are disallowed in DAG-CBOR"))
        }
        guard case .float(let d) = self else { throw adaptorTypeMismatch(type, context: context) }
        return Float(d)
    }

    public func decode(_ type: Int.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int {
        Int(try decodeSigned64(type, min: Int64(Int.min), max: Int64(Int.max), context: context))
    }
    public func decode(_ type: Int8.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int8 {
        Int8(try decodeSigned64(type, min: Int64(Int8.min), max: Int64(Int8.max), context: context))
    }
    public func decode(_ type: Int16.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int16 {
        Int16(try decodeSigned64(type, min: Int64(Int16.min), max: Int64(Int16.max), context: context))
    }
    public func decode(_ type: Int32.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int32 {
        Int32(try decodeSigned64(type, min: Int64(Int32.min), max: Int64(Int32.max), context: context))
    }
    public func decode(_ type: Int64.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int64 {
        try decodeSigned64(type, min: Int64.min, max: Int64.max, context: context)
    }

    public func decode(_ type: Int128.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> Int128 {
        let opts = context.decoderContext.options
        switch self {
        case .unsigned(let u):
            if opts.requireSigned64BitIntegers && u > UInt64(Int64.max) {
                throw adaptorNumberOverflow(type, context: context)
            }
            if opts.safe53BitIntegersOnly && u > 9_007_199_254_740_991 {
                throw adaptorNumberOverflow(type, context: context)
            }
            return Int128(u)
        case .negative(let n):
            if opts.requireSigned64BitIntegers && n > UInt64(Int64.max) {
                throw adaptorNumberOverflow(type, context: context)
            }
            if opts.safe53BitIntegersOnly && n > 9_007_199_254_740_990 {
                throw adaptorNumberOverflow(type, context: context)
            }
            return -1 - Int128(n)
        default:
            throw adaptorTypeMismatch(type, context: context)
        }
    }

    public func decode(_ type: UInt.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt {
        UInt(try decodeUnsigned64(type, max: UInt64(UInt.max), context: context))
    }
    public func decode(_ type: UInt8.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt8 {
        UInt8(try decodeUnsigned64(type, max: UInt64(UInt8.max), context: context))
    }
    public func decode(_ type: UInt16.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt16 {
        UInt16(try decodeUnsigned64(type, max: UInt64(UInt16.max), context: context))
    }
    public func decode(_ type: UInt32.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt32 {
        UInt32(try decodeUnsigned64(type, max: UInt64(UInt32.max), context: context))
    }
    public func decode(_ type: UInt64.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt64 {
        try decodeUnsigned64(type, max: UInt64.max, context: context)
    }

    public func decode(_ type: UInt128.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> UInt128 {
        UInt128(try decodeUnsigned64(type, max: UInt64.max, context: context))
    }

    public func decode<T: Decodable>(_ type: T.Type, context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> T {
        let decoder = AdaptorDecoder(value: self, decoderContext: context.decoderContext, codingPath: context.codingPath)
        return try T(from: decoder)
    }

    public func makeDictionary(context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> [String: CBORPrimitive] {
        guard case .map(let pairs) = self else {
            throw adaptorTypeMismatch([String: CBORPrimitive].self, context: context)
        }
        var result = [String: CBORPrimitive]()
        result.reserveCapacity(pairs.count)
        for (k, v) in pairs {
            guard case .textString(let key) = k else {
                throw DecodingError.dataCorrupted(.init(codingPath: context.codingPath, debugDescription: "CBOR map key must be a text string"))
            }
            if result.index(forKey: key) == nil {
                result[key] = v
            }
        }
        return result
    }

    public func makeArrayIterator(context: AdaptorDecodableValueContext<CBORPrimitive>) throws -> ([CBORPrimitive].Iterator, countHint: Int?) {
        switch self {
        case .array(let elements):
            return (elements.makeIterator(), elements.count)
        case .byteString(let bytes):
            let promoted = bytes.map { CBORPrimitive.unsigned(UInt64($0)) }
            return (promoted.makeIterator(), promoted.count)
        default:
            throw adaptorTypeMismatch([CBORPrimitive].self, context: context)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitive: AdaptorEncodableValue {
    public struct EncoderContext: AdaptorEncoderContext {
        public let userInfo: [CodingUserInfoKey: Any]
        public let options: NewCBOREncoder.Options

        @inlinable
        public init(userInfo: [CodingUserInfoKey: Any] = [:], options: NewCBOREncoder.Options) {
            self.userInfo = userInfo
            self.options = options
        }
    }

    public init(_ value: Bool, context: AdaptorEncodableValueContext<CBORPrimitive>) throws { self = .bool(value) }
    public init(_ value: String, context: AdaptorEncodableValueContext<CBORPrimitive>) throws { self = .textString(value) }
    public init(_ value: Double, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        if context.encoderContext.options.disallowFloats || context.encoderContext.options.profile == .dagCBOR {
            throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Floats are disallowed in DAG-CBOR"))
        }
        self = .float(value)
    }
    public init(_ value: Float, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        if context.encoderContext.options.disallowFloats || context.encoderContext.options.profile == .dagCBOR {
            throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Floats are disallowed in DAG-CBOR"))
        }
        self = .float(Double(value))
    }
    public init(_ value: Int, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(Int64(value), context: context)
    }
    public init(_ value: Int8, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(Int64(value), context: context)
    }
    public init(_ value: Int16, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(Int64(value), context: context)
    }
    public init(_ value: Int32, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(Int64(value), context: context)
    }
    public init(_ value: Int64, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        if context.encoderContext.options.safe53BitIntegersOnly && (value < -9_007_199_254_740_991 || value > 9_007_199_254_740_991) {
            throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Integer outside 53-bit safe range"))
        }
        self = value >= 0 ? .unsigned(UInt64(bitPattern: value)) : .negative(~UInt64(bitPattern: value))
    }
    public init(_ value: Int128, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        if value >= 0 {
            guard value <= Int128(UInt64.max) else {
                throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Int128 exceeds UInt64.max"))
            }
            try self.init(UInt64(value), context: context)
        } else {
            let neg = -1 - value
            guard neg <= Int128(UInt64.max) else {
                throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Int128 below CBOR major-1 min"))
            }
            if context.encoderContext.options.requireSigned64BitIntegers && neg > Int128(Int64.max) {
                throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Int128 below Int64.min"))
            }
            if context.encoderContext.options.safe53BitIntegersOnly && neg > 9_007_199_254_740_990 {
                throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Integer outside 53-bit safe range"))
            }
            self = .negative(UInt64(neg))
        }
    }
    public init(_ value: UInt, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(UInt64(value), context: context)
    }
    public init(_ value: UInt8, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(UInt64(value), context: context)
    }
    public init(_ value: UInt16, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(UInt64(value), context: context)
    }
    public init(_ value: UInt32, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        try self.init(UInt64(value), context: context)
    }
    public init(_ value: UInt64, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        if context.encoderContext.options.requireSigned64BitIntegers && value > UInt64(Int64.max) {
            throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "UInt64 exceeds Int64.max"))
        }
        if context.encoderContext.options.safe53BitIntegersOnly && value > 9_007_199_254_740_991 {
            throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "Integer outside 53-bit safe range"))
        }
        self = .unsigned(value)
    }
    public init(_ value: UInt128, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        guard value <= UInt128(UInt64.max) else {
            throw EncodingError.invalidValue(value, .init(codingPath: context.codingPath, debugDescription: "UInt128 exceeds UInt64.max"))
        }
        try self.init(UInt64(value), context: context)
    }
    public init(_ array: [CBORPrimitive]) { self = .array(array) }
    public init(_ dict: [String: CBORPrimitive]) {
        self = .map(dict.map { (.textString($0.key), $0.value) })
    }
    public init<T: Encodable>(from value: T, context: AdaptorEncodableValueContext<CBORPrimitive>) throws {
        self = try context.withEncoder { encoder in
            try value.encode(to: encoder)
            return encoder.encodedValue
        }
    }

    public var array: [CBORPrimitive]? {
        if case .array(let a) = self { return a }
        return nil
    }
    public var dictionary: [String: CBORPrimitive]? {
        guard case .map(let pairs) = self else { return nil }
        var out = [String: CBORPrimitive]()
        out.reserveCapacity(pairs.count)
        for (k, v) in pairs {
            guard case .textString(let s) = k else { return nil }
            if out.index(forKey: s) == nil { out[s] = v }
        }
        return out
    }
}
#endif
