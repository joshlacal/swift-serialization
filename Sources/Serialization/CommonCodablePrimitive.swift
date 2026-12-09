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

/// An internal enum representing all the types that `CommonDecoder` supports.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
internal enum CommonCodablePrimitive {
    case bool(Bool)
    case int64(Int64)
    case uint64(UInt64)
    case int128(Int128)
    case uint128(UInt128)
    case double(Double)
    case string(String)
    case bytes([UInt8])
    case null
    case dictionary([(key: String, value: CommonCodablePrimitive)])
    case array([CommonCodablePrimitive])
}

/// This visitor captures raw values from `decodeAny` as `CommonCodablePrimitive` values
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
internal struct CommonPrimitiveVisitor: CommonDecodingVisitor {
    typealias DecodedValue = CommonCodablePrimitive
    
    init() {}
    
    func visit(_ value: Bool) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .bool(value)
    }
    
    func visit(_ value: Int) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .int64(Int64(value))
    }
    
    func visit(_ value: Int8) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .int64(Int64(value))
    }
    
    func visit(_ value: Int16) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .int64(Int64(value))
    }
    
    func visit(_ value: Int32) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .int64(Int64(value))
    }
    
    func visit(_ value: Int64) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .int64(value)
    }
    
    func visit(_ value: Int128) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .int128(value)
    }
    
    func visit(_ value: UInt) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .uint64(UInt64(value))
    }
    
    func visit(_ value: UInt8) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .uint64(UInt64(value))
    }
    
    func visit(_ value: UInt16) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .uint64(UInt64(value))
    }
    
    func visit(_ value: UInt32) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .uint64(UInt64(value))
    }
    
    func visit(_ value: UInt64) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .uint64(value)
    }
    
    func visit(_ value: UInt128) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .uint128(value)
    }
    
    func visit(_ value: Float) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .double(Double(value))
    }
    
    func visit(_ value: Double) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .double(value)
    }
    
    func visitString(_ value: String) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .string(value)
    }
    
    func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        let string = String(copying: buffer)
        return .string(string)
    }
    
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .bytes(array)
    }
    
    @_optimize(size)
    func visit(decoder: inout some CommonStructDecoder & ~Escapable) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        var result: [(key: String, value: CommonCodablePrimitive)] = []
        
        try decoder.decodeEachKeyAndValue { key, valueDecoder throws(CodingError.Decoding) in
            let elementVisitor = CommonPrimitiveVisitor()
            let element = try valueDecoder.decodeAny(elementVisitor)
            result.append((key: key, value: element))
            return false
        }
        
        return .dictionary(result)
    }
    
    @_optimize(size)
    func visit(decoder: inout some CommonArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> CommonCodablePrimitive {
        var result: [CommonCodablePrimitive] = []
        
        try decoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
            let elementVisitor = CommonPrimitiveVisitor()
            let element = try elementDecoder.decodeAny(elementVisitor)
            result.append(element)
        }
        
        return .array(result)
    }
    
    func visitNone() throws(CodingError.Decoding) -> CommonCodablePrimitive {
        return .null
    }
}

#if !hasFeature(Embedded)
/// Conformance that allows decoding Decodable types in a CommonDecoder.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CommonCodablePrimitive: AdaptableDecodableValue {
    typealias ArrayIterator = Array<CommonCodablePrimitive>.Iterator
    
    func decodeNil(context: AdaptorDecodableValueContext<CommonCodablePrimitive>) -> Bool {
        if case .null = self {
            return true
        }
        return false
    }
    
    @_optimize(size)
    func decode(_ type: Bool.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Bool {
        if case .bool(let value) = self {
            return value
        }
        throw CodingError.dataCorrupted(debugDescription: "Expected Bool but found \(self)")
    }

    @inline(never)
    @_optimize(size)
    private func _throwIntDecodeError(_ typeName: StaticString) throws -> Never {
        switch self {
        case .int64(let value):
            throw CodingError.dataCorrupted(debugDescription: "Int64 value \(value) cannot be represented as \(typeName)")
        case .uint64(let value):
            throw CodingError.dataCorrupted(debugDescription: "UInt64 value \(value) cannot be represented as \(typeName)")
        case .int128(let value):
            throw CodingError.dataCorrupted(debugDescription: "Int128 value \(value) cannot be represented as \(typeName)")
        case .uint128(let value):
            throw CodingError.dataCorrupted(debugDescription: "UInt128 value \(value) cannot be represented as \(typeName)")
        default:
            throw CodingError.dataCorrupted(debugDescription: "Expected integer but found \(self)")
        }
    }

    @inline(never)
    @_optimize(size)
    private func _decodeSigned64(min: Int64, max: Int64, typeName: StaticString) throws -> Int64 {
        switch self {
        case .int64(let value):
            if value >= min && value <= max {
                return value
            }
        case .uint64(let value):
            if max >= 0 && value <= UInt64(bitPattern: max) {
                return Int64(bitPattern: value)
            }
        case .int128(let value):
            if value >= Int128(min) && value <= Int128(max) {
                return Int64(truncatingIfNeeded: value)
            }
        case .uint128(let value):
            if max >= 0 && value <= UInt128(UInt64(bitPattern: max)) {
                return Int64(truncatingIfNeeded: value)
            }
        default:
            break
        }
        try _throwIntDecodeError(typeName)
    }

    @inline(never)
    @_optimize(size)
    private func _decodeUnsigned64(max: UInt64, typeName: StaticString) throws -> UInt64 {
        switch self {
        case .int64(let value):
            if value >= 0 && UInt64(bitPattern: value) <= max {
                return UInt64(bitPattern: value)
            }
        case .uint64(let value):
            if value <= max {
                return value
            }
        case .int128(let value):
            if value >= 0 && value <= Int128(max) {
                return UInt64(truncatingIfNeeded: value)
            }
        case .uint128(let value):
            if value <= UInt128(max) {
                return UInt64(truncatingIfNeeded: value)
            }
        default:
            break
        }
        try _throwIntDecodeError(typeName)
    }
    
    @_optimize(size)
    func decode(_ type: Int.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Int {
        Int(truncatingIfNeeded: try _decodeSigned64(min: Int64(Int.min), max: Int64(Int.max), typeName: "Int"))
    }
    
    @_optimize(size)
    func decode(_ type: Int8.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Int8 {
        Int8(truncatingIfNeeded: try _decodeSigned64(min: Int64(Int8.min), max: Int64(Int8.max), typeName: "Int8"))
    }
    
    @_optimize(size)
    func decode(_ type: Int16.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Int16 {
        Int16(truncatingIfNeeded: try _decodeSigned64(min: Int64(Int16.min), max: Int64(Int16.max), typeName: "Int16"))
    }
    
    @_optimize(size)
    func decode(_ type: Int32.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Int32 {
        Int32(truncatingIfNeeded: try _decodeSigned64(min: Int64(Int32.min), max: Int64(Int32.max), typeName: "Int32"))
    }
    
    @_optimize(size)
    func decode(_ type: Int64.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Int64 {
        try _decodeSigned64(min: Int64.min, max: Int64.max, typeName: "Int64")
    }
    
    @_optimize(size)
    func decode(_ type: Int128.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Int128 {
        switch self {
        case .int64(let value):
            return Int128(value)
        case .uint64(let value):
            return Int128(value)
        case .int128(let value):
            return value
        case .uint128(let value):
            if let result = Int128(exactly: value) {
                return result
            }
        default:
            break
        }
        try _throwIntDecodeError("Int128")
    }
    
    @_optimize(size)
    func decode(_ type: UInt.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> UInt {
        UInt(truncatingIfNeeded: try _decodeUnsigned64(max: UInt64(UInt.max), typeName: "UInt"))
    }
    
    @_optimize(size)
    func decode(_ type: UInt8.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> UInt8 {
        UInt8(truncatingIfNeeded: try _decodeUnsigned64(max: UInt64(UInt8.max), typeName: "UInt8"))
    }
    
    @_optimize(size)
    func decode(_ type: UInt16.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> UInt16 {
        UInt16(truncatingIfNeeded: try _decodeUnsigned64(max: UInt64(UInt16.max), typeName: "UInt16"))
    }
    
    @_optimize(size)
    func decode(_ type: UInt32.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> UInt32 {
        UInt32(truncatingIfNeeded: try _decodeUnsigned64(max: UInt64(UInt32.max), typeName: "UInt32"))
    }
    
    @_optimize(size)
    func decode(_ type: UInt64.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> UInt64 {
        try _decodeUnsigned64(max: UInt64.max, typeName: "UInt64")
    }
    
    @_optimize(size)
    func decode(_ type: UInt128.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> UInt128 {
        switch self {
        case .int64(let value):
            if let result = UInt128(exactly: value) {
                return result
            }
        case .uint64(let value):
            return UInt128(value)
        case .int128(let value):
            if let result = UInt128(exactly: value) {
                return result
            }
        case .uint128(let value):
            return value
        default:
            break
        }
        try _throwIntDecodeError("UInt128")
    }
    
    @_optimize(size)
    func decode(_ type: Float.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Float {
        if case .double(let value) = self {
            guard let result = Float(exactly: value) else {
                throw CodingError.dataCorrupted(debugDescription: "Double value \(value) cannot be represented as Float")
            }
            return result
        }
        throw CodingError.dataCorrupted(debugDescription: "Expected Double but found \(self)")
    }
    
    @_optimize(size)
    func decode(_ type: Double.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> Double {
        if case .double(let value) = self {
            return value
        }
        throw CodingError.dataCorrupted(debugDescription: "Expected Double but found \(self)")
    }
    
    @_optimize(size)
    func decode(_ type: String.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> String {
        if case .string(let value) = self {
            return value
        }
        throw CodingError.dataCorrupted(debugDescription: "Expected String but found \(self)")
    }
    
    @_optimize(size)
    func decode<U: Decodable>(_ type: U.Type, context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> U {
        // For generic Decodable types, we need to recursively create an AdaptorDecoder
        let decoder = AdaptorDecoder(value: self, decoderContext: context.decoderContext, codingPath: context.codingPath)
        do {
            return try U(from: decoder)
        } catch {
            // Convert any error to CodingError.unsupportedDecodingType
            throw CodingError.dataCorrupted(debugDescription: "Failed to decode \(U.self): \(error)")
        }
    }
    
    // Fork deviation from upstream d8815e97 (which used last-wins `result[pair.key] = pair.value`):
    // keep the first occurrence to match JSONPrimitive.makeDictionary and Foundation JSONDecoder.
    @_optimize(size)
    func makeDictionary(context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> [String : CommonCodablePrimitive] {
        if case .dictionary(let keyValuePairs) = self {
            var result: [String: CommonCodablePrimitive] = [:]
            for pair in keyValuePairs {
                if result.index(forKey: pair.key) == nil {
                    result[pair.key] = pair.value
                }
            }
            return result
        }
        throw CodingError.dataCorrupted(debugDescription: "Expected dictionary but found \(self)")
    }
    
    @_optimize(size)
    func makeArrayIterator(context: AdaptorDecodableValueContext<CommonCodablePrimitive>) throws -> (Array<CommonCodablePrimitive>.Iterator, countHint: Int?) {
        if case .array(let elements) = self {
            return (elements.makeIterator(), elements.count)
        }
        throw CodingError.dataCorrupted(debugDescription: "Expected array but found \(self)")
    }
}
#endif
