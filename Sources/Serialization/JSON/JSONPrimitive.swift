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
public enum JSONPrimitive {
    case string(String)
    case number(Number)
    case bool(Bool)
    case null

    case dictionary([(key: String, value: JSONPrimitive)])
    case array([JSONPrimitive])

    /// A JSON number, stored as its exact source text so no precision is lost.
    ///
    /// `init(extendedPrecisionRepresentation:)` does not validate its argument (it is the cheap path
    /// used by the parser, which has already validated the text). Every read (`subscript`, `visit`)
    /// and every encode re-validates the text against the RFC 8259 number grammar and throws for
    /// anything malformed, so a hand-built `Number("--45")` can never be read back as a value or
    /// written out as invalid JSON.
    public struct Number {
        let string: String

        public init(extendedPrecisionRepresentation: String) {
            self.string = extendedPrecisionRepresentation
        }

        // NOTE: Open API question: add typed initializers (e.g. from `BinaryInteger` / finite
        // `BinaryFloatingPoint`) or an alternative non-textual storage? Today callers format the text
        // themselves, as `JSONPrimitive.init(_:context:)` does for the adaptor encoder.

        /// Reads the number as an integer of type `T`.
        ///
        /// Integral text (`"42"`) is parsed directly. Text with a fraction or exponent (`"1e2"`,
        /// `"4.0"`) is accepted only when it denotes an integer exactly representable as both a
        /// `Double` and a `T`; magnitudes at or above 2^53 are rejected because the `Double`
        /// round-trip may already have rounded them. Throws `JSONError.numberIsNotRepresentableInSwift`
        /// for malformed text or values that do not fit.
        @inline(never)
        @_optimize(size)
        internal func _parseFixedWidthInteger64<T: FixedWidthInteger>(_ type: T.Type) throws(JSONError) -> T {
            try Self.validate(string)
            let span = string.utf8Span.span.bytes
            var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: span)
            switch try reader.parseInteger(as: T.self) {
            case .pureInteger(let integer):
                return integer
            case .retryAsFloatingPoint:
                return try Self._slowpath_integerFromFloatingPoint(&reader, string: string)
            case .notANumber:
                throw .numberIsNotRepresentableInSwift(parsed: string)
            }
        }

        @usableFromInline
        @inline(never)
        @_optimize(size)
        internal func _parseDouble() throws(JSONError) -> Double {
            try Self.validate(string)
            let span = string.utf8Span.span.bytes
            var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: span)
            return try reader.parseDouble()
        }

        @usableFromInline
        @inline(never)
        @_optimize(size)
        internal func _parseFloat() throws(JSONError) -> Float {
            try Self.validate(string)
            let span = string.utf8Span.span.bytes
            var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: span)
            return try reader.parseFloat()
        }

        @_optimize(size)
        public subscript<T: FixedWidthInteger>(_ : T.Type) -> T {
            get throws(JSONError) {
                if T.bitWidth <= 64 {
                    if T.isSigned {
                        let v = try _parseFixedWidthInteger64(Int64.self)
                        guard let exact = T(exactly: v) else {
                            throw .numberIsNotRepresentableInSwift(parsed: string)
                        }
                        return exact
                    } else {
                        let v = try _parseFixedWidthInteger64(UInt64.self)
                        guard let exact = T(exactly: v) else {
                            throw .numberIsNotRepresentableInSwift(parsed: string)
                        }
                        return exact
                    }
                }
                return try _parseFixedWidthInteger64(T.self)
            }
        }

        /// Reads the number as a floating point value of type `T`. Throws for malformed text and for
        /// values that overflow `T` to infinity.
        @_optimize(size)
        public subscript<T: BinaryFloatingPoint & LosslessStringConvertible>(_ : T.Type) -> T {
            get throws(JSONError) {
                try Self.validate(string)
                // Validated RFC 8259 text is always accepted by `T.init(_: String)`; it rejects only
                // forms (hex, `nan`, `inf`) that validation has already excluded.
                guard let value = T(string), value.isFinite else {
                    throw .numberIsNotRepresentableInSwift(parsed: string)
                }
                return value
            }
        }

        @inline(never)
        @_optimize(size)
        static func _slowpath_integerFromFloatingPoint<T: FixedWidthInteger>(
            _ reader: inout JSONParserDecoder.ParserState.DocumentReader,
            string: String
        ) throws(JSONError) -> T {
            // NOTE: Foundation's JSONDecoder retries through `Decimal` here, which also accepts integral
            // values above 2^53 written with a fraction/exponent (e.g. `1.0e20`). This package does not
            // depend on Foundation, so such values are rejected instead. Open question: worth a
            // dependency-free exact decimal path?
            let double = try reader.parseDouble()
            guard let integer = T(exactly: double),
                  double.magnitude < Double(sign: .plus, exponent: Double.significandBitCount + 1, significand: 1) else {
                throw .numberIsNotRepresentableInSwift(parsed: string)
            }
            return integer
        }

        /// Throws unless `string` is exactly one RFC 8259 number with nothing before or after it.
        /// Outlined so the read paths stay small; the parser-produced text always passes.
        @usableFromInline
        @inline(never)
        @_optimize(size)
        static func validate(_ string: String) throws(JSONError) {
            let span = string.utf8Span.span.bytes
            var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: span)
            do throws(JSONError) {
                try reader.validateAndSkipNumber()
            } catch {
                // Locations inside the number text would be meaningless to the caller, so report
                // the whole text instead.
                throw .numberIsNotRepresentableInSwift(parsed: string)
            }
            guard reader.readOffset == span.byteCount else {
                throw .numberIsNotRepresentableInSwift(parsed: string)
            }
        }

        /// Validates the number and hands it to `visitor` as the narrowest of `Int64` / `UInt64` /
        /// `Double` that represents it, matching `JSONParserDecoder`'s unhinted number path.
        ///
        /// NOTE: Integers outside the 64-bit ranges throw (as they do on the parser path) instead of
        /// degrading to `Double`. Open API question: should unhinted visits fall back to `Double`, or
        /// visit the smallest integer type that fits (default visitor implementations would promote)?
        @_optimize(size)
        internal func visit<Visitor: DecodingNumberVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing Visitor) throws(_JSONDecodingError) -> Visitor.DecodedValue {
            try Self.validate(string) ^^ .jsonError
            let span = string.utf8Span.span.bytes
            var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: span)
            // `parseInteger` consumes a leading `-` and restores it when returning
            // `.retryAsFloatingPoint`, so the floating point retry below sees the full text.
            if self.isNegative {
                if case let .pureInteger(integer) = try reader.parseInteger(as: Int64.self) ^^ .jsonError {
                    return try visitor.visit(integer) ^^ .decodingError
                }
            } else {
                if case let .pureInteger(integer) = try reader.parseInteger(as: UInt64.self) ^^ .jsonError {
                    return try visitor.visit(integer) ^^ .decodingError
                }
            }
            let double = try reader.parseDouble() ^^ .jsonError
            return try visitor.visit(double) ^^ .decodingError
        }

        /// The exact number text, as it appeared in the source document (or as it was constructed).
        ///
        /// NOTE: Open API question: rename to `full(Available)PrecisionRepresentation`?
        @_optimize(size)
        public var extendedPrecisionRepresentation: String {
            string
        }

        /// Whether the text starts with `-` (true for `-0` as well).
        ///
        /// NOTE: Open API question: make this public?
        @_optimize(size)
        var isNegative: Bool {
            let span = self.string.utf8Span.span
            guard !span.isEmpty else {
                return false
            }
            return span[unchecked: 0] == ._minus
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive: JSONDecodable {
    @_alwaysEmitIntoClient
    @inline(__always)
    public static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        try decoder.decodeJSONPrimitive()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive: JSONEncodable {
    @_optimize(size)
    public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
        switch self {
        case .null:
            try encoder.encodeNil()
        case .bool(let bool):
            try encoder.encode(bool)
        case .string(let string):
            try encoder.encode(string)
        case .number(let number):
            // The text is written verbatim (no width-dependent conversion), so it must be valid JSON.
            do throws(JSONError) {
                try JSONPrimitive.Number.validate(number.extendedPrecisionRepresentation)
            } catch {
                throw CodingError.invalidEncodedValue(
                    valueDescription: number.extendedPrecisionRepresentation,
                    at: encoder.codingPath,
                    debugDescription: "JSONPrimitive.Number text is not a valid JSON number"
                )
            }
            try encoder.encode(arbitraryPrecisionNumber: number.extendedPrecisionRepresentation.utf8Span)
        case .array(let array):
            try encoder.encodeArray { arrayEncoder throws(CodingError.Encoding) in
                for element in array {
                    try arrayEncoder.encode(element)
                }
            }
        case .dictionary(let dict):
            try encoder.encodeDictionary { dictEncoder throws(CodingError.Encoding) in
                for (key, value) in dict {
                    try dictEncoder.encode(key: key) { elementEncoder throws(CodingError.Encoding) in try elementEncoder.encode(value) }
                }
            }
        }
    }
}

/// Numbers compare by their exact text: `1`, `1.0` and `1e0` are different `Number`s.
///
/// NOTE: Open API question: should equality be numeric instead? That needs a canonical form for
/// values that do not fit any Swift numeric type.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive.Number: Equatable {

}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive: Equatable {
    /// Structural equality. Dictionaries are equal only if they hold the same key/value pairs in the
    /// same order (including duplicate keys), mirroring the ordered `[(key:value:)]` storage.
    ///
    /// NOTE: Open API question: should dictionary equality ignore member order (JSON objects are
    /// unordered per RFC 8259)? That is ambiguous with duplicate keys, so ordered equality is used.
    @inline(never)
    @_optimize(size)
    public static func == (lhs: JSONPrimitive, rhs: JSONPrimitive) -> Bool {
        switch (lhs, rhs) {
        case (.null, .null): true
        case (.bool(let b1), .bool(let b2)): b1 == b2
        case (.string(let s1), .string(let s2)): s1 == s2
        case (.number(let n1), .number(let n2)): n1 == n2
        case (.array(let a1), .array(let a2)): a1 == a2
        case (.dictionary(let d1), .dictionary(let d2)):
            d1.count == d2.count && zip(d1, d2).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        default: false
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive {
    /// A short description of the kind of value, for type-mismatch diagnostics
    /// (e.g. "Expected to decode Int but found a string instead.").
    @_optimize(size)
    var debugDataTypeDescription: String {
        switch self {
        case .string: "a string"
        case .number: "a number"
        case .bool: "bool"
        case .null: "null"
        case .dictionary: "a dictionary"
        case .array: "an array"
        }
    }
}

#if !hasFeature(Embedded)
// Adaptor Coding

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive: AdaptableDecodableValue {
    public struct DecoderContext: AdaptorDecoderContext {
        public let userInfo: [CodingUserInfoKey : Any]
        public let options: NewJSONDecoder.Options
    }

    public typealias ArrayIterator = [JSONPrimitive].Iterator

    @inline(never)
    @_optimize(size)
    private func typeMismatch(_ type: Any.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) -> DecodingError {
        DecodingError.typeMismatch(type, .init(
            codingPath: context.codingPath,
            debugDescription: "Expected to decode \(type) but found \(self.debugDataTypeDescription) instead."
        ))
    }

    @inline(never)
    @_optimize(size)
    private func numberNotRepresentable(_ number: Number, as type: Any.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) -> DecodingError {
        DecodingError.dataCorrupted(.init(
            codingPath: context.codingPath,
            debugDescription: "Parsed JSON number <\(number.extendedPrecisionRepresentation)> does not fit in \(type)."
        ))
    }

    @_optimize(size)
    private func decodeInteger<T: FixedWidthInteger>(_ type: T.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> T {
        guard case let .number(value) = self else {
            throw typeMismatch(type, context: context)
        }
        do throws(JSONError) {
            return try value[type]
        } catch {
            throw numberNotRepresentable(value, as: type, context: context)
        }
    }

    @_optimize(size)
    private func decodeFloatingPoint<T: BinaryFloatingPoint & LosslessStringConvertible>(_ type: T.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> T {
        switch self {
        case .number(let value):
            do throws(JSONError) {
                return try value[type]
            } catch {
                throw numberNotRepresentable(value, as: type, context: context)
            }
        case .string(let stringValue):
            if case let .convertFromString(positiveInfinity, negativeInfinity, nan) = context.decoderContext.options.nonConformingFloatDecodingStrategy {
                switch stringValue {
                case positiveInfinity: return .infinity
                case negativeInfinity: return -.infinity
                case nan: return .nan
                default: break
                }
            }
            throw typeMismatch(type, context: context)
        default:
            throw typeMismatch(type, context: context)
        }
    }

    @_optimize(size)
    public func decodeNil(context: AdaptorDecodableValueContext<JSONPrimitive>) -> Bool {
        guard case .null = self else {
            return false
        }
        return true
    }

    @_optimize(size)
    public func decode(_ type: Bool.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Bool {
        guard case let .bool(value) = self else {
            throw typeMismatch(type, context: context)
        }
        return value
    }

    @_optimize(size)
    public func decode(_ type: String.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> String {
        guard case let .string(value) = self else {
            throw typeMismatch(type, context: context)
        }
        return value
    }

    @_optimize(size) public func decode(_ type: Double.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Double { try decodeFloatingPoint(type, context: context) }
    @_optimize(size) public func decode(_ type: Float.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Float { try decodeFloatingPoint(type, context: context) }
    @_optimize(size) public func decode(_ type: Int.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Int { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: Int8.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Int8 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: Int16.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Int16 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: Int32.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Int32 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: Int64.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Int64 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: Int128.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> Int128 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: UInt.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> UInt { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: UInt8.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> UInt8 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: UInt16.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> UInt16 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: UInt32.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> UInt32 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: UInt64.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> UInt64 { try decodeInteger(type, context: context) }
    @_optimize(size) public func decode(_ type: UInt128.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> UInt128 { try decodeInteger(type, context: context) }

    @_optimize(size)
    public func decode<T>(_ type: T.Type, context: AdaptorDecodableValueContext<JSONPrimitive>) throws -> T where T : Decodable {
        return try context.withDecoder(for: self) {
            try type.init(from: $0)
        }
    }
    
    @_optimize(size)
    public func makeDictionary(context: AdaptorDecodableValueContext<Self>) throws -> [String : JSONPrimitive] {
        guard case let .dictionary(elements) = self else {
            throw typeMismatch([String: JSONPrimitive].self, context: context)
        }
        return Dictionary(elements, uniquingKeysWith: { (existing, new) in existing })
    }
    
    @_optimize(size)
    public func makeArrayIterator(context: AdaptorDecodableValueContext<Self>) throws -> (Array<JSONPrimitive>.Iterator, countHint: Int?) {
        guard case let .array(array) = self else {
            throw typeMismatch([JSONPrimitive].self, context: context)
        }
        return (array.makeIterator(), array.count)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive: AdaptorEncodableValue {
    public struct EncoderContext: AdaptorEncoderContext {
        public let userInfo: [CodingUserInfoKey : Any]
        
        public let options: NewJSONEncoder.Options
    }
    
    @_optimize(size) public init(_ value: Bool, context: AdaptorEncodableValueContext<Self>) { self = .bool(value) }
    @_optimize(size) public init(_ value: String, context: AdaptorEncodableValueContext<Self>) { self = .string(value) }
    // Swift's shortest round-trip `description` of a finite value is valid JSON number text once a
    // trailing `.0` is dropped (e.g. `1e-05`, `1e+20`, `-0`); non-finite values are routed through
    // the non-conforming float strategy first.
    @inline(never)
    @_optimize(size)
    private static func _stripTrailingDotZero(_ description: String) -> JSONPrimitive {
        let utf8 = description.utf8
        if utf8.count >= 2 {
            let last = utf8.index(before: utf8.endIndex)
            let prev = utf8.index(before: last)
            if utf8[prev] == UInt8(ascii: ".") && utf8[last] == UInt8(ascii: "0") {
                return .number(.init(extendedPrecisionRepresentation: String(description[..<prev])))
            }
        }
        return .number(.init(extendedPrecisionRepresentation: description))
    }

    @inline(never)
    @_optimize(size)
    private init<T: BinaryFloatingPoint & CustomStringConvertible>(floatingPoint value: T, context: AdaptorEncodableValueContext<Self>) throws {
        if let string = try context.encoderContext.options.nonConformingFloatEncodingStrategy.handleNonConformingFloat(value) {
            self = .string(string)
        } else {
            self = Self._stripTrailingDotZero(value.description)
        }
    }
    @inline(never)
    @_optimize(size)
    private init(_signed64 value: Int64) {
        self = .number(.init(extendedPrecisionRepresentation: value.description))
    }

    @inline(never)
    @_optimize(size)
    private init(_unsigned64 value: UInt64) {
        self = .number(.init(extendedPrecisionRepresentation: value.description))
    }

    @_optimize(size) public init(_ value: Double, context: AdaptorEncodableValueContext<Self>) throws { try self.init(floatingPoint: value, context: context) }
    @_optimize(size) public init(_ value: Float, context: AdaptorEncodableValueContext<Self>) throws { try self.init(floatingPoint: value, context: context) }
    @_optimize(size) public init(_ value: Int, context: AdaptorEncodableValueContext<Self>) { self.init(_signed64: Int64(value)) }
    @_optimize(size) public init(_ value: Int8, context: AdaptorEncodableValueContext<Self>) { self.init(_signed64: Int64(value)) }
    @_optimize(size) public init(_ value: Int16, context: AdaptorEncodableValueContext<Self>) { self.init(_signed64: Int64(value)) }
    @_optimize(size) public init(_ value: Int32, context: AdaptorEncodableValueContext<Self>) { self.init(_signed64: Int64(value)) }
    @_optimize(size) public init(_ value: Int64, context: AdaptorEncodableValueContext<Self>) { self.init(_signed64: value) }
    @_optimize(size) public init(_ value: Int128, context: AdaptorEncodableValueContext<Self>) { self = .number(.init(extendedPrecisionRepresentation: value.description)) }
    @_optimize(size) public init(_ value: UInt, context: AdaptorEncodableValueContext<Self>) { self.init(_unsigned64: UInt64(value)) }
    @_optimize(size) public init(_ value: UInt8, context: AdaptorEncodableValueContext<Self>) { self.init(_unsigned64: UInt64(value)) }
    @_optimize(size) public init(_ value: UInt16, context: AdaptorEncodableValueContext<Self>) { self.init(_unsigned64: UInt64(value)) }
    @_optimize(size) public init(_ value: UInt32, context: AdaptorEncodableValueContext<Self>) { self.init(_unsigned64: UInt64(value)) }
    @_optimize(size) public init(_ value: UInt64, context: AdaptorEncodableValueContext<Self>) { self.init(_unsigned64: value) }
    @_optimize(size) public init(_ value: UInt128, context: AdaptorEncodableValueContext<Self>) { self = .number(.init(extendedPrecisionRepresentation: value.description)) }
    
    @_optimize(size)
    public init(_ array: [JSONPrimitive]) {
        self = .array(array)
    }
    
    @_optimize(size)
    public init(_ dict: [String : JSONPrimitive]) {
        self = .dictionary(Array(dict))
    }
    
    @_optimize(size)
    public init<T: Encodable>(from value: T, context: AdaptorEncodableValueContext<Self>) throws {
        self = try context.withEncoder {
            try value.encode(to: $0)
            return $0.encodedValue
        }
    }
    
    @_optimize(size)
    public var array: [JSONPrimitive]? {
        guard case .array(let array) = self else {
            return nil
        }
        return array
    }
    
    @_optimize(size)
    public var dictionary: [String : JSONPrimitive]? {
        guard case .dictionary(let elements) = self else {
            return nil
        }
        return Dictionary(elements, uniquingKeysWith: { (existing, new) in existing })
    }
    
    
}
#endif

