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

#if canImport(CollectionsInternal)
internal import CollectionsInternal
#elseif canImport(OrderedCollections)
internal import OrderedCollections
#endif

/// Decoder reading from an already-materialized ``JSONPrimitive`` value tree.
///
/// - Note: **Duplicate-key policy:** `[Key: Value]` dictionary decoding keeps the **first
///   occurrence** (decoding and validating every pair before collapsing duplicates), matching
///   ``JSONParserDecoder`` in this fork (which intentionally differs from upstream
///   `swiftlang/swift-serialization` `d8815e97` last-occurrence-wins on its parser fast paths),
///   Swift Foundation's `JSONDecoder`, and Petrel's iOS 18↔26 backend parity contract.
///   ``StructDecoder`` also collapses duplicate keys to the first occurrence via
///   `OrderedDictionary` on construction, so its `decodeEachField`, `decodeEachKeyAndValue`, and
///   `decodeEachKey` loops visit each key once (whereas ``JSONParserDecoder`` yields every pair in
///   wire order and ``JSONPrimitive`` preserves all wire pairs).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct JSONPrimitiveDecoder: JSONDecoderProtocol {
    public typealias Options = NewJSONDecoder.Options
    
    // Structures with container nesting deeper than this limit are not valid.
    @usableFromInline
    internal static var maximumRecursionDepth: Int { 512 }
    
    @usableFromInline
    internal var value: JSONPrimitive
    
    @usableFromInline
    internal let options: Options
    
    @usableFromInline
    internal var depth: Int
    
    public internal(set) var codingPath: CodingPath
    
    public init(keysAndValues: JSONIntermediateKeyValueStorage, codingPath: CodingPath) {
        self.value = .dictionary(keysAndValues.storage)
        self.options = keysAndValues.options
        self.codingPath = codingPath
        self.depth = 0
    }
    
    /// Creates a decoder that reads from an already-materialized `JSONPrimitive` tree.
    public init(value: JSONPrimitive, options: Options = .init()) {
        self.value = value
        self.options = options
        self.codingPath = .init([])
        self.depth = 0
    }
    
    @usableFromInline
    internal init(value: JSONPrimitive, options: Options, codingPath: CodingPath) {
        self.value = value
        self.options = options
        self.codingPath = codingPath
        self.depth = 0
    }
    
    @usableFromInline
    internal init(value: JSONPrimitive, options: Options, codingPath: CodingPath, depth: Int) {
        self.value = value
        self.options = options
        self.codingPath = codingPath
        self.depth = depth
    }
    
    public struct StructDecoder: CommonDictionaryDecoder, CommonStructDecoder, JSONDictionaryDecoder {
        public typealias FieldDecoder = JSONPrimitiveDecoder.FieldDecoder
        public typealias ValueDecoder = JSONPrimitiveDecoder
        public typealias KeyDecoder = JSONPrimitiveDecoder
        
        internal var dictionary: OrderedDictionary<String, JSONPrimitive>
        internal var lastPeekedKey: String? = nil
        
        internal let options: Options
        internal let depth: Int
        
        public let sizeHint: Int?
        public let codingPath: CodingPath
        
        @_optimize(size)
        init(elements: some Sequence<(key: String, value: JSONPrimitive)>, options: Options, codingPath: CodingPath, depth: Int = 0) throws(CodingError.Decoding) {
            // Check depth limit before creating container
            guard depth < JSONPrimitiveDecoder.maximumRecursionDepth else {
                throw CodingError.dataCorrupted(at: codingPath, debugDescription: "Too many nested arrays or dictionaries")
            }
            
            // NOTE: Duplicate keys collapse to the FIRST occurrence here, so field-iteration APIs
            // (`decodeEachField`, `decodeEachKeyAndValue`) see each key once, whereas
            // `JSONParserDecoder` reports every occurrence. Keyed lookups (`peekField`,
            // expected-order fields) agree on first-wins. Open question: should iteration over a
            // `JSONPrimitive` expose duplicates too (would require dropping `OrderedDictionary`)?
            self.dictionary = OrderedDictionary(elements, uniquingKeysWith: { (existing, new) in existing })
            self.sizeHint = self.dictionary.count
            self.options = options
            self.codingPath = codingPath
            self.depth = depth + 1
        }
        
        init(dictionary: OrderedDictionary<String, JSONPrimitive>, options: Options, codingPath: CodingPath, depth: Int = 0) throws(CodingError.Decoding) {
            // Check depth limit before creating container
            guard depth < JSONPrimitiveDecoder.maximumRecursionDepth else {
                throw CodingError.dataCorrupted(at: codingPath, debugDescription: "Too many nested arrays or dictionaries")
            }
            
            self.dictionary = dictionary
            self.sizeHint = self.dictionary.count
            self.options = options
            self.codingPath = codingPath
            self.depth = depth + 1
        }
                
        @_optimize(size)
        public mutating func decodeEachField(_ fieldDecoderClosure: (inout FieldDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecoderClosure: (inout JSONPrimitiveDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
            var fieldDecoder = FieldDecoder(string: "")
            var valueDecoder = JSONPrimitiveDecoder(value: .null, options: self.options, codingPath: self.codingPath.appending(""), depth: self.depth)
            while let (key, value) = dictionary.elements.first {
                fieldDecoder.string = key
                valueDecoder.value = value
                valueDecoder.codingPath.replaceLast(with: key)
                try fieldDecoderClosure(&fieldDecoder)
                try valueDecoderClosure(&valueDecoder)
                dictionary.elements.removeFirst()
            }
        }
        
        @_optimize(size)
        public mutating func decodeExpectedOrderField(required: Bool, matchingClosure: (UTF8Span) -> Bool, optimizedSafeStringKey: JSONSafeStringKey?, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
            guard let (key, value) = dictionary.elements.first else {
                return !required
            }
            
            let matches: Bool
            if let safeStringKey = optimizedSafeStringKey {
                matches = key == safeStringKey.string.description
            } else {
                matches = matchingClosure(key.utf8Span)
            }
            
            guard matches else {
                return !required
            }
            
            var valueDecoder = JSONPrimitiveDecoder(value: value, options: self.options, codingPath: self.codingPath.appending(key), depth: self.depth)
            try valueDecoderClosure(&valueDecoder)
            dictionary.elements.removeFirst()
            
            return true
        }
        
        public mutating func decodeExpectedOrderField(required: Bool, matchingClosure: (UTF8Span) -> Bool, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
            return try decodeExpectedOrderField(required: required, matchingClosure: matchingClosure, optimizedSafeStringKey: nil, andValue: valueDecoderClosure)
        }

        @_optimize(size)
        public mutating func decodeEachKeyAndValue(_ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Bool) throws(CodingError.Decoding) {
            var valueDecoder = JSONPrimitiveDecoder(value: .null, options: self.options, codingPath: self.codingPath.appending(""), depth: self.depth)
            var stop = false
            while let (key, value) = dictionary.elements.first, !stop {
                valueDecoder.codingPath.replaceLast(with: key)
                valueDecoder.value = value
                stop = try closure(key, &valueDecoder)
                dictionary.elements.removeFirst()
            }
        }
        
        public mutating func decodeKeyAndValue(_ closure: (String, inout JSONPrimitiveDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
            guard let (key, value) = dictionary.elements.first else { return false }
            
            var valueDecoder = JSONPrimitiveDecoder(value: value, options: self.options, codingPath: self.codingPath.appending(key), depth: self.depth)
            try closure(key, &valueDecoder)
            dictionary.elements.removeFirst()
            
            return true
        }
        
        @_optimize(size)
        public mutating func decodeEachKey(_ keyDecodingClosure: (inout JSONPrimitiveDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecoderClosure: (inout JSONPrimitiveDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
            var decoder = JSONPrimitiveDecoder(value: .null, options: self.options, codingPath: self.codingPath.appending(""), depth: self.depth)
            while let (key, value) = dictionary.elements.first {
                decoder.codingPath.replaceLast(with: key)
                decoder.value = .string(key)
                try keyDecodingClosure(&decoder)
                
                decoder.value = value
                try valueDecoderClosure(&decoder)
                dictionary.elements.removeFirst()
            }
        }
        
        public mutating func decodeKey(_ keyDecodingClosure: (inout JSONPrimitiveDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecoderClosure: (inout JSONPrimitiveDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
            guard let (key, value) = dictionary.elements.first else { return false }
            
            var decoder = JSONPrimitiveDecoder(value: .string(key), options: self.options, codingPath: self.codingPath.appending(key), depth: self.depth)
            try keyDecodingClosure(&decoder)
            
            decoder.value = value
            try valueDecoderClosure(&decoder)
            dictionary.elements.removeFirst()
            
            return true
        }
        
        
        public mutating func withWrappingDecoder<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
            // The wrapped decoder sees every remaining field and takes ownership of them, exactly
            // like `JSONParserDecoder`'s wrapping decoder consumes the rest of the object: once it
            // returns, this struct decoder has no fields left to iterate.
            var subDecoder = JSONPrimitiveDecoder(value: .dictionary(Array(self.dictionary)), options: self.options, codingPath: self.codingPath, depth: self.depth)
            let result = try closure(&subDecoder)
            self.dictionary.removeAll()
            self.lastPeekedKey = nil
            return result
        }

        public mutating func withWrappingDecoderSkippingPeekedField<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
            var remaining = self.dictionary
            if let key = self.lastPeekedKey {
                remaining.removeValue(forKey: key)
            }
            var subDecoder = JSONPrimitiveDecoder(value: .dictionary(Array(remaining)), options: self.options, codingPath: self.codingPath, depth: self.depth)
            let result = try closure(&subDecoder)
            self.dictionary.removeAll()
            self.lastPeekedKey = nil
            return result
        }

        @_optimize(size)
        public mutating func peekField<T: ~Copyable>(
            key: StaticString,
            decodeValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
        ) throws(CodingError.Decoding) -> T? {
            self.lastPeekedKey = nil
            let keyStr = key.description
            guard let val = dictionary[keyStr] else { return nil }
            var valueDecoder = JSONPrimitiveDecoder(
                value: val,
                options: self.options,
                codingPath: self.codingPath.appending(keyStr),
                depth: self.depth
            )
            let result = try valueDecoderClosure(&valueDecoder)
            self.lastPeekedKey = keyStr
            return result
        }
        
        public func prepareIntermediateValueStorage() -> JSONIntermediateKeyValueStorage {
            .init(options: self.options)
        }
    }
    
    @frozen
    public struct FieldDecoder: CommonFieldDecoder, JSONFieldDecoder {
        @usableFromInline
        internal var string: String
        
        @_alwaysEmitIntoClient
        @inlinable
        public func decode<T: DecodingField>(_: T.Type) throws(CodingError.Decoding) -> T {
            return try T.field(for: string)
        }
        
        @inlinable
        public func matches(_ field: some DecodingField) -> Bool {
            return field.matches(self.string)
        }
        
        public func matches(_ key: StaticString) -> Bool {
            return key.description == self.string
        }

    }
    
    public struct ArrayDecoder: CommonArrayDecoder, JSONArrayDecoder {
        public typealias ElementDecoder = JSONPrimitiveDecoder
        
        let array: [JSONPrimitive]
        let options: NewJSONDecoder.Options
        let depth: Int
        public let codingPath: CodingPath
        var elementCodingPath: CodingPath
        var idx: Int = 0
        
        init(array: [JSONPrimitive], options: NewJSONDecoder.Options, codingPath: CodingPath, depth: Int = 0) throws(CodingError.Decoding) {
            // Check depth limit before creating container
            guard depth < JSONPrimitiveDecoder.maximumRecursionDepth else {
                throw CodingError.dataCorrupted(at: codingPath, debugDescription: "Too many nested arrays or dictionaries")
            }
            
            self.array = array
            self.options = options
            self.codingPath = codingPath
            self.elementCodingPath = codingPath.appending(index: -1)
            self.depth = depth + 1
        }
        
        public var sizeHint: Int? {
            array.count
        }
                
        public mutating func decodeNext<T: ~Copyable>(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T? {
            if idx == array.endIndex { return nil }
            let value = array[idx]
            // Zero-based, like `decodeEachElement` and `JSONParserDecoder`.
            self.elementCodingPath.replaceLast(withIndex: idx)
            idx += 1
            var decoder = JSONPrimitiveDecoder(value: value, options: options, codingPath: self.elementCodingPath, depth: self.depth)
            return try closure(&decoder)
        }
        
        public mutating func decodeEachElement(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
            var decoder = JSONPrimitiveDecoder(value: .null, options: options, codingPath: self.elementCodingPath, depth: self.depth)
            for value in array {
                decoder.codingPath.incrementLast()
                decoder.value = value
                try closure(&decoder)
            }
        }
    }

    public mutating func decodeStruct<T: ~Copyable>(_ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        guard case let .dictionary(elements) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "dictionary", at: self.codingPath)
        }

        var decoder = try StructDecoder(elements: elements, options: self.options, codingPath: self.codingPath, depth: self.depth)
        return try closure(&decoder)
    }
    
    public mutating func decodeArray<T: ~Copyable>(_ closure: (inout ArrayDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        guard case let .array(array) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "array", at: self.codingPath)
        }

        var decoder = try ArrayDecoder(array: array, options: self.options, codingPath: self.codingPath, depth: self.depth)
        return try closure(&decoder)
    }
    
    // MARK: - Enum Decoding

    /// Decodes an enum case from `{"caseName":{...}}` format using a two-phase callback pattern.
    @_optimize(size)
    public mutating func decodeEnumCase<T: ~Copyable>(
        _ caseDecoder: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
        associatedValues valueDecoder: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        guard self.depth < Self.maximumRecursionDepth else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries")
        }

        guard case let .dictionary(elements) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "dictionary", at: self.codingPath)
        }

        guard elements.count == 1 else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Expected exactly one key-value pair for enum case, has \(elements.count)")
        }

        // Safe: `elements.count == 1` was checked just above.
        let (caseName, caseValue) = elements.first!

        // Phase 1: decode the case field
        var fieldDecoder = FieldDecoder(string: caseName)
        try caseDecoder(&fieldDecoder)

        // Phase 2: decode associated values via struct decoder
        guard case let .dictionary(associatedElements) = caseValue else {
            throw caseValue.typeMismatchError(expectedTypeDescription: "dictionary", at: self.codingPath.appending(caseName))
        }

        var structDecoder = try StructDecoder(elements: associatedElements, options: self.options, codingPath: self.codingPath.appending(caseName), depth: self.depth + 1)
        return try valueDecoder(&structDecoder)
    }
        
    @_optimize(size)
    public mutating func decode<Key: CodingStringKeyRepresentable, Value: JSONDecodable>(_: [Key:Value].Type, sizeHint: Int = 0) throws(CodingError.Decoding) -> [Key:Value] {
        guard case let .dictionary(elements) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "dictionary", at: self.codingPath)
        }
        guard self.depth < Self.maximumRecursionDepth else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries")
        }
        
        let options = self.options
        var decoder = JSONPrimitiveDecoder(value: .null, options: options, codingPath: self.codingPath.appending(""), depth: self.depth + 1)
        let mapped = try elements.map { pair throws(CodingError.Decoding) in
            decoder.codingPath.replaceLast(with: pair.key)
            decoder.value = pair.value
            return (try Key.codingStringKeyVisitor.visitString(pair.key), try decoder.decode(Value.self))
        }
        return Dictionary(mapped, uniquingKeysWith: { (existing, new) in existing })
    }
        
    @_optimize(size)
    public mutating func decode<Element: JSONDecodable>(_: [Element].Type, sizeHint: Int = 0) throws(CodingError.Decoding) -> [Element] {
        guard case let .array(array) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "array", at: self.codingPath)
        }
        guard self.depth < Self.maximumRecursionDepth else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries")
        }
        
        let options = self.options
        var decoder = JSONPrimitiveDecoder(value: .null, options: options, codingPath: self.codingPath.appending(index: -1), depth: self.depth + 1)
        return try array.map { el throws(CodingError.Decoding) in
            decoder.codingPath.incrementLast()
            decoder.value = el
            return try decoder.decode(Element.self)
        }
    }
    
    @_optimize(size)
    public mutating func decode<Element: JSONDecodableWithContext>(_: [Element].Type, context: inout Element.JSONDecodingContext, sizeHint: Int = 0) throws(CodingError.Decoding) -> [Element] {
        guard case let .array(array) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "array", at: self.codingPath)
        }
        guard self.depth < Self.maximumRecursionDepth else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries")
        }
        
        let options = self.options
        var decoder = JSONPrimitiveDecoder(value: .null, options: options, codingPath: self.codingPath.appending(index: -1), depth: self.depth + 1)
        return try array.map { el throws(CodingError.Decoding) in
            decoder.codingPath.incrementLast()
            decoder.value = el
            return try decoder.decode(Element.self, context: &context)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitiveDecoder {
    public func decode(_: Bool.Type) throws(CodingError.Decoding) -> Bool {
        guard case let .bool(bool) = value else {
            throw value.typeMismatchError(expectedType: Bool.self, at: self.codingPath)
        }
        return bool
    }
    
    @_optimize(size)
    private func _decodeInteger<T: FixedWidthInteger>(_ hint: T.Type) throws(CodingError.Decoding) -> T {
        guard case let .number(number) = value else {
            throw value.typeMismatchError(expectedType: hint, at: self.codingPath)
        }
        do throws(JSONError) {
            return try number[hint]
        } catch {
            throw error.at(self.codingPath)
        }
    }

    @_optimize(size) public func decode(_ hint: Int.Type) throws(CodingError.Decoding) -> Int { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: Int8.Type) throws(CodingError.Decoding) -> Int8 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: Int16.Type) throws(CodingError.Decoding) -> Int16 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: Int32.Type) throws(CodingError.Decoding) -> Int32 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: Int64.Type) throws(CodingError.Decoding) -> Int64 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: UInt.Type) throws(CodingError.Decoding) -> UInt { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: UInt8.Type) throws(CodingError.Decoding) -> UInt8 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: UInt16.Type) throws(CodingError.Decoding) -> UInt16 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: UInt32.Type) throws(CodingError.Decoding) -> UInt32 { try _decodeInteger(hint) }
    @_optimize(size) public func decode(_ hint: UInt64.Type) throws(CodingError.Decoding) -> UInt64 { try _decodeInteger(hint) }

    @_optimize(size)
    public func decode(_ hint: Float.Type) throws(CodingError.Decoding) -> Float {
        guard case let .number(number) = value else {
            throw value.typeMismatchError(expectedType: hint, at: self.codingPath)
        }
        do throws(JSONError) {
            return try number._parseFloat()
        } catch {
            throw error.at(self.codingPath)
        }
    }

    @_optimize(size)
    public func decode(_ hint: Double.Type) throws(CodingError.Decoding) -> Double {
        guard case let .number(number) = value else {
            throw value.typeMismatchError(expectedType: hint, at: self.codingPath)
        }
        do throws(JSONError) {
            return try number._parseDouble()
        } catch {
            throw error.at(self.codingPath)
        }
    }
    
    public func decode(_: String.Type) throws(CodingError.Decoding) -> String {
        guard case let .string(string) = value else {
            throw value.typeMismatchError(expectedType: String.self, at: self.codingPath)
        }
        return string
    }
    
    public func decodeString<V: DecodingStringVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue {
        let string = try self.decode(String.self)
        return try visitor.visitString(string)
    }
    
    public func decodeNumber() throws(CodingError.Decoding) -> JSONPrimitive.Number {
        guard case let .number(number) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "number", at: self.codingPath)
        }
        return number
    }
    
    public func decodeNil() throws(CodingError.Decoding) -> Bool {
        return value == .null
    }
    
    public func decodeOptional(_ closure: (inout Self) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
        if try self.decodeNil() {
            return
        }
        var copy = self
        try closure(&copy)
    }
    
    func decodeUnhintedNumber<V: JSONDecodingVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V, number: JSONPrimitive.Number) throws(CodingError.Decoding) -> V.DecodedValue {
        // Check if the visitor wants arbitrary precision numbers
        if visitor.prefersArbitraryPrecisionNumbers {
            // A hand-built `Number` is unvalidated; never pass malformed text through as a number.
            do throws(JSONError) {
                try JSONPrimitive.Number.validate(number.extendedPrecisionRepresentation)
            } catch {
                throw error.at(self.codingPath)
            }
            return try visitor.visitArbitraryPrecisionNumber(number.extendedPrecisionRepresentation.utf8Span)
        }
        
        return try decodeUnhintedNumberCommon(visitor, number: number)
    }
    
    func decodeUnhintedNumberCommon<V: DecodingNumberVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V, number: JSONPrimitive.Number) throws(CodingError.Decoding) -> V.DecodedValue {
        do throws(_JSONDecodingError) {
            return try number.visit(visitor)
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    public func decodeAny<V: JSONDecodingVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue {
        switch value {
        case .string(let string):
            return try visitor.visitString(string)
        case .number(let number):
            return try decodeUnhintedNumber(visitor, number: number)
        case .null:
            return try visitor.visitNone()
        case .bool(let bool):
            return try visitor.visit(bool)
        case .dictionary(let elements):
            var decoder = try JSONPrimitiveDecoder.StructDecoder(elements: elements, options: self.options, codingPath: self.codingPath, depth: self.depth)
            return try visitor.visit(decoder: &decoder)
        case .array(let array):
            var decoder = try JSONPrimitiveDecoder.ArrayDecoder(array: array, options: self.options, codingPath: self.codingPath, depth: self.depth)
            return try visitor.visit(decoder: &decoder)
        }
    }
    
    public func decodeJSONPrimitive() -> JSONPrimitive {
        self.value
    }

    public mutating func withRawJSONBytes<T: ~Copyable>(
        _ body: (Span<UInt8>) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        let encoder = NewJSONEncoder(options: .init(withoutEscapingSlashes: true))
        let encoded: GrowableEncodingBytes
        do {
            encoded = try encoder.encode(self.value)
        } catch {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Failed to serialize JSONPrimitive to raw JSON bytes: \(error.debugDescription)")
        }
        return try body(encoded.span)
    }

    public mutating func tryDecode<T: ~Copyable>(
        _ closure: (inout Self) throws(CodingError.Decoding) -> T
    ) -> Result<T, CodingError.Decoding> {
        let saved = self
        do {
            return .success(try closure(&self))
        } catch {
            self = saved
            return .failure(error)
        }
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: JSONDecodable & CommonDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        @_transparent func asJSON<TAsJSON: JSONDecodable & ~Copyable>(_ type: TAsJSON.Type) throws(CodingError.Decoding) -> TAsJSON {
            try decode(TAsJSON.self)
        }
        return try asJSON(type)
    }
    
    public mutating func decode<T: CommonDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        return try T.decode(from: &self)
    }
    
#if !hasFeature(Embedded)
    @_disfavoredOverload
    public mutating func decode<T: Decodable>(_ t: T.Type) throws(CodingError.Decoding) -> T {
        // JSONPrimitiveDecoder already has a JSONPrimitive, so we can directly create an AdaptorDecoder
        let decoder = AdaptorDecoder(
            value: self.value,
            decoderContext: JSONPrimitive.DecoderContext(
                userInfo: [:], // JSONPrimitiveDecoder doesn't currently track userInfo
                options: self.options
            ),
            codingPath: self.codingPath.toCodingKeys()
        )
        
        do {
            return try T(from: decoder)
        } catch {
            throw CodingError.Decoding.wrapping(error, at: self.codingPath)
        }
    }
#endif
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitiveDecoder: CommonDecoder {
    // NOTE: Identical to `decodeStruct` because `DictionaryDecoder == StructDecoder` here. Open API
    // question: should `CommonDecoder` provide this as a default when the two associated types match?
    public mutating func decodeDictionary<T: ~Copyable>(_ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        try decodeStruct(closure)
    }
    
    // NOTE: Open question: these two overloads may need the `JSONDecodable & CommonDecodable`
    // disambiguation technique used by `decode(_:)` above, and/or `Decodable` element variants.
    public mutating func decode<Key: CodingStringKeyRepresentable & Hashable, Value: CommonDecodable>(_: [Key : Value].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Key : Value] {
        guard case let .dictionary(elements) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "dictionary", at: self.codingPath)
        }
        guard self.depth < Self.maximumRecursionDepth else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries")
        }
        
        let options = self.options
        var decoder = JSONPrimitiveDecoder(value: .null, options: options, codingPath: codingPath.appending(""), depth: self.depth + 1)
        let mapped = try elements.map { pair throws(CodingError.Decoding) in
            decoder.codingPath.replaceLast(with: pair.key)
            decoder.value = pair.value
            return (try Key.codingStringKeyVisitor.visitString(pair.key), try decoder.decode(Value.self))
        }
        return Dictionary(mapped, uniquingKeysWith: { (existing, new) in existing })
    }
    
    public mutating func decode<Element: CommonDecodable>(_: [Element].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Element] {
        guard case let .array(array) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "array", at: self.codingPath)
        }
        guard self.depth < Self.maximumRecursionDepth else {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries")
        }
        
        let options = self.options
        var decoder = JSONPrimitiveDecoder(value: .null, options: options, codingPath: codingPath.appending(index: -1), depth: self.depth + 1)
        return try array.map { el throws(CodingError.Decoding) in
            decoder.codingPath.incrementLast()
            decoder.value = el
            return try decoder.decode(Element.self)
        }
    }
    
    // `CommonDecoder`'s default is `false`; a materialized `JSONPrimitive` can always be visited.
    public var supportsDecodeAny: Bool {
        true
    }
    
    public mutating func decodeAny<V : CommonDecodingVisitor>(_ visitor: V) throws(CodingError.Decoding) -> V.DecodedValue {
        let result: V.DecodedValue
        switch self.value {
        case .string:
            result = try self.decodeString(visitor)
        case .dictionary:
            result = try self.decodeDictionary { dictDecoder throws(CodingError.Decoding) in
                try visitor.visit(decoder: &dictDecoder)
            }
        case .array:
            result = try self.decodeArray { seqDecoder throws(CodingError.Decoding) in
                try visitor.visit(decoder: &seqDecoder)
            }
        case .bool(let bool):
            result = try visitor.visit(bool)
        case .null:
            result = try visitor.visitNone()
        case .number(let number):
            result = try decodeUnhintedNumberCommon(visitor, number: number)
        }
        return result
    }
    
    struct JSONPrimitiveStringByteIterator: JSONByteIterator {
        var iterator: String.UTF8View.Iterator
        
        init(string: String) {
            self.iterator = string.utf8.makeIterator()
        }
        
        mutating func nextByte() -> UInt8? {
            self.iterator.next()
        }
        
        func finish() {}
    }
    
    struct JSONPrimitiveArrayByteIterator: DecodingBytesIterator {
        var iterator: [JSONPrimitive].Iterator
        
        mutating func next() throws(CodingError.Decoding) -> UInt8? {
            guard let nextValue = iterator.next() else {
                return nil
            }
            guard case .number(let number) = nextValue else {
                throw CodingError.typeMismatch(expectedTypeDescription: "\(UInt8.self)", actualValueDescription: nextValue.debugDataTypeDescription)
            }
            do throws(JSONError) {
                return try number[UInt8.self]
            } catch {
                throw CodingError.dataCorrupted(debugDescription: "Byte array element \(number.extendedPrecisionRepresentation) is not a UInt8")
            }
        }
    }
    
    
    public mutating func decodeBytes<V: DecodingBytesVisitor>(visitor: V) throws(CodingError.Decoding) -> V.DecodedValue {
        do throws(_JSONDecodingError) {
            switch self.value {
            case .string(let string):
                let rawSpan = string.utf8Span.span.bytes
                let srcCount = rawSpan.byteCount
                let maxDecoded = (srcCount &>> 2) &* 3
                if maxDecoded <= 256 {
                    let maybeValue: V.DecodedValue? = try rawSpan.withUnsafeBytes { srcBuf throws(CodingError.Decoding) in
                        try withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 256) { dstBuf throws(CodingError.Decoding) in
                            let decodedLen: Int
                            if srcCount == 0 {
                                decodedLen = 0
                            } else if let srcBase = srcBuf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                                      let dstBase = dstBuf.baseAddress {
                                decodedLen = JSONParserDecoder.ParserState.DocumentReader._decodeBase64SIMD16(src: srcBase, count: srcCount, dst: dstBase)
                            } else {
                                decodedLen = -1
                            }
                            guard decodedLen >= 0 else { return nil }
                            let outSpan = RawSpan(_unsafeBytes: UnsafeRawBufferPointer(start: dstBuf.baseAddress, count: decodedLen))
                            return try visitor.visitBytes(outSpan)
                        }
                    } ^^ .decodingError
                    if let value = maybeValue {
                        return value
                    }
                } else {
                    let dstBuf = UnsafeMutableBufferPointer<UInt8>.allocate(capacity: maxDecoded)
                    defer { dstBuf.deallocate() }
                    let decodedLen: Int = rawSpan.withUnsafeBytes { srcBuf in
                        guard let srcBase = srcBuf.baseAddress?.assumingMemoryBound(to: UInt8.self),
                              let dstBase = dstBuf.baseAddress else { return -1 }
                        return JSONParserDecoder.ParserState.DocumentReader._decodeBase64SIMD16(src: srcBase, count: srcCount, dst: dstBase)
                    }
                    if decodedLen >= 0 {
                        let outSpan = RawSpan(_unsafeBytes: UnsafeRawBufferPointer(start: dstBuf.baseAddress, count: decodedLen))
                        return try visitor.visitBytes(outSpan) ^^ .decodingError
                    }
                }
                var iterator = JSONBase64ByteIterator(iterator: JSONPrimitiveStringByteIterator(string: string))
                let result = try visitor.visitBytes(&iterator) ^^ .decodingError
                try iterator.finish()
                return result
            case .array(let array):
                guard self.depth < Self.maximumRecursionDepth else {
                    throw .decoding(CodingError.dataCorrupted(at: self.codingPath, debugDescription: "Too many nested arrays or dictionaries"))
                }
                var iterator = JSONPrimitiveArrayByteIterator(iterator: array.makeIterator())
                let result = try visitor.visitBytes(&iterator) ^^ .decodingError
                // Validate any elements the visitor did not read, so `[1, 2, "x"]` is never accepted.
                while (try iterator.next() ^^ .decodingError) != nil {}
                return result
            default:
                throw .decoding(self.value.typeMismatchError(expectedTypeDescription: "base64 string or byte array", at: self.codingPath))
            }
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }
    
    public typealias DictionaryDecoder = StructDecoder
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public struct JSONIntermediateKeyValueStorage {
    var storage: [(key: String, value: JSONPrimitive)] = .init()
    let options: NewJSONDecoder.Options
    
    internal init(options: NewJSONDecoder.Options) {
        self.options = options
    }
    
    public var isEmpty: Bool { storage.isEmpty }
    
    public mutating func append(_ pair: (key: String, value: JSONPrimitive)) {
        self.storage.append(pair)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONPrimitive {
    @usableFromInline
    @inline(never)
    @_optimize(size)
    func typeMismatchError<T>(expectedType: T.Type, at path: CodingPath) -> CodingError.Decoding {
        switch self {
        case .array(let array): CodingError.typeMismatch(expectedType: expectedType, actualValue: array, at: path)
        case .dictionary(let dict): CodingError.typeMismatch(expectedType: expectedType, actualValue: dict, at: path)
        case .bool(let bool): CodingError.typeMismatch(expectedType: expectedType, actualValue: bool, at: path)
        case .number(let number): CodingError.typeMismatch(expectedTypeDescription: "\(expectedType)", actualValueDescription: number.extendedPrecisionRepresentation, at: path)
        case .string(let string): CodingError.typeMismatch(expectedTypeDescription: "\(expectedType)", actualValueDescription: "\"\(string)\"", at: path)
        case .null: CodingError.typeMismatch(expectedTypeDescription: "\(expectedType)", actualValueDescription: "null", at: path)
        }
    }
    
    @usableFromInline
    @inline(never)
    @_optimize(size)
    func typeMismatchError(expectedTypeDescription: String, at path: CodingPath) -> CodingError.Decoding {
        switch self {
        case .array(let array): CodingError.typeMismatch(expectedTypeDescription: expectedTypeDescription, actualValueDescription: "\(array)", at: path)
        case .dictionary(let dict): CodingError.typeMismatch(expectedTypeDescription: expectedTypeDescription, actualValueDescription: "\(dict)", at: path)
        case .bool(let bool): CodingError.typeMismatch(expectedTypeDescription: expectedTypeDescription, actualValueDescription: bool.description, at: path)
        case .number(let number): CodingError.typeMismatch(expectedTypeDescription: expectedTypeDescription, actualValueDescription: number.extendedPrecisionRepresentation, at: path)
        case .string(let string): CodingError.typeMismatch(expectedTypeDescription: expectedTypeDescription, actualValueDescription: "\"\(string)\"", at: path)
        case .null: CodingError.typeMismatch(expectedTypeDescription: expectedTypeDescription, actualValueDescription: "null", at: path)
        }
    }
}
