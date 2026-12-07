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

// TODO: Sorting
// TODO: Pretty

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public struct NewJSONEncoder {
    public struct Options {
        /// The strategy to use for non-JSON-conforming floating-point values (IEEE 754 infinity and NaN).
        public enum NonConformingFloatEncodingStrategy : Sendable {
            /// Throw upon encountering non-conforming values. This is the default strategy.
            case `throw`
            
            /// Encode the values using the given representation strings.
            case convertToString(positiveInfinity: String, negativeInfinity: String, nan: String)
            
            private func _positiveInfinityOrThrow() throws(CodingError.Encoding) -> String {
                // TODO: How to add codingPath?
                switch self {
                case .throw: throw CodingError.invalidEncodedValue(valueDescription: "infinity")
                case .convertToString(let positiveInfinity, _, _):
                    return positiveInfinity
                }
            }
            
            private func _negativeInfinityOrThrow() throws(CodingError.Encoding) -> String {
                // TODO: How to add codingPath?
                switch self {
                case .throw: throw CodingError.invalidEncodedValue(valueDescription: "-infinity")
                case .convertToString(_, let negativeInfinity, _):
                    return negativeInfinity
                }
            }
            
            private func _nanOrThrow() throws(CodingError.Encoding) -> String {
                // TODO: How to add codingPath?
                switch self {
                case .throw: throw CodingError.invalidEncodedValue(valueDescription: "NaN")
                case .convertToString(_, _, let nan):
                    return nan
                }
            }
            
            @usableFromInline
            @inline(__always)
            internal func handleNonConformingFloat<T: BinaryFloatingPoint>(_ value: T) throws(CodingError.Encoding) -> String? {
                switch value {
                case T.infinity:
                    return try _positiveInfinityOrThrow()
                case -T.infinity:
                    return try _negativeInfinityOrThrow()
                default:
                    if value.isNaN {
                        return try _nanOrThrow()
                    }
                    return nil
                }
            }
        }
        
        @usableFromInline
        var assumesTopLevelDictionary = false // TODO: Unimplemented
        @usableFromInline
        internal var nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy
        @usableFromInline
        internal var withoutEscapingSlashes: Bool
        @usableFromInline
        internal var pretty: Bool
        
        // WORKAROUND: Nontrivial (existential container) field to work around
        // sil_movechecking_bug_missed_copy compiler bug.
        // Remove once the compiler bug is fixed.
        private let _compilerWorkaround: (any Sendable)? = nil
        
        public init(assumesTopLevelDictionary: Bool = false,
                    nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy = .throw,
                    withoutEscapingSlashes: Bool = false,
                    pretty: Bool = false
        ) {
            self.assumesTopLevelDictionary = assumesTopLevelDictionary
            self.nonConformingFloatEncodingStrategy = nonConformingFloatEncodingStrategy
            self.withoutEscapingSlashes = withoutEscapingSlashes
            self.pretty = pretty
        }
    }
    
    @usableFromInline
    let options: Options
    
    @inlinable
    public init(options: Options = .init()) {
        self.options = options
    }
    
    // TODO: Temporarily public
    
    @_disfavoredOverload
    @inlinable
    public func encode(_ value: borrowing some JSONEncodable & ~Copyable) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        var rootNodeArray: InlineArray = [JSONDirectEncoder.CodingPathNode.root]
        var nodeSpan = rootNodeArray.mutableSpan
        return try nodeSpan.withUnsafeMutableBufferPointer { ptr throws(CodingError.Encoding) in
            var inner = JSONDirectEncoder(options: self.options, topCodingPathNode: ptr.baseAddress!)
            try value.encode(to: &inner)
            return inner.takeBytes()
        }
    }
    
    @_disfavoredOverload
    @inlinable
    public func encode(_ value: borrowing some CommonEncodable & ~Copyable) throws(CodingError.Encoding) -> GrowableEncodingBytes {
        var rootNodeArray: InlineArray = [JSONDirectEncoder.CodingPathNode.root]
        var nodeSpan = rootNodeArray.mutableSpan
        return try nodeSpan.withUnsafeMutableBufferPointer { ptr throws(CodingError.Encoding) in
            var inner = JSONDirectEncoder(options: self.options, topCodingPathNode: ptr.baseAddress!)
            try value.encode(to: &inner)
            return inner.takeBytes()
        }
    }
    
    // TODO: Replace with a more desirable span-based interface
    @inlinable
    public func encode<T: ~Copyable>(_ value: borrowing some JSONEncodable & ~Copyable, _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T) throws(CodingError.Encoding) -> T {
        let bytes: GrowableEncodingBytes = try self.encode(value)
        return try resultSpanClosure(bytes.span.bytes)
    }
    
    @inlinable
    public func encode<T: ~Copyable>(_ value: borrowing some JSONEncodable & CommonEncodable & ~Copyable, _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T) throws(CodingError.Encoding) -> T {
        @_transparent func asJSON<TAsJSON: JSONEncodable & ~Copyable>(_ value: borrowing TAsJSON) throws(CodingError.Encoding) -> T {
            try self.encode(value, resultSpanClosure)
        }
        return try asJSON(value)
    }
    
    @inlinable
    public func encode<T: ~Copyable>(_ value: borrowing some CommonEncodable & ~Copyable, _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T) throws(CodingError.Encoding) -> T {
        let bytes: GrowableEncodingBytes = try self.encode(value)
        return try resultSpanClosure(bytes.span.bytes)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UnsafeMutablePointer<JSONDirectEncoder.CodingPathNode> {
    @inlinable
    @inline(__always)
    mutating func unwindToParent() {
        switch self.pointee {
        case .root: fatalError("Can't unwind coding path past root")
        case .array(_, parent: let ptr): self = ptr
        case .dictionary(_, parent: let ptr): self = ptr
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public struct JSONDirectEncoder: CommonEncoder, ~Copyable, ~Escapable {
    @usableFromInline
    enum CodingPathNode {
        case root
        case array(Int, parent: UnsafeMutablePointer<CodingPathNode>)
        // TODO: If/when we can make CodingPathNode: ~Escapable, I believe we can have `.dictionary` contain a `String` instead of a UTF8Span, which will avoid the cost of BOTH retain/release AND `.utf8Span`.
        case dictionary(UnsafeBufferPointer<UInt8>, parent: UnsafeMutablePointer<CodingPathNode>)
        
        @inlinable
        @inline(__always)
        static func newDictionaryNode(withParent parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            .dictionary(UnsafeBufferPointer(_empty: ()), parent: parent)
        }
        
        @inlinable
        @inline(__always)
        static func newArrayNode(withParent parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            .array(-1, parent: parent)
        }

        @inlinable
        @inline(__always)
        mutating func setDictionaryKey(_ key: UTF8Span) {
            guard case .dictionary(_, let parent) = self else {
                preconditionFailure("Wrong node type")
            }
            key.span.withUnsafeBufferPointer {
                self = .dictionary($0, parent: parent)
            }
        }

        @inlinable
        @inline(__always)
        mutating func incrementArrayIndex() {
            guard case .array(let idx, let parent) = self else {
                preconditionFailure("Wrong node type")
            }
            self = .array(idx + 1, parent: parent)
        }

        func printCodingPathAddrs() {
            switch self {
            case .root:
                print("root")
            case .array(_, let parent):
                parent.pointee.printCodingPathAddrs()
                print("array: \(parent)")
            case .dictionary(_, let parent):
                parent.pointee.printCodingPathAddrs()
                print("dict: \(parent)")
            }
        }
        
        var pathComponents: [CodingPath.Component] {
            switch self {
            case .root: return []
            case .dictionary(let buffer, let parentPtr):
                // TODO: Actually parse the JSON
                var components = parentPtr.pointee.pathComponents
                if buffer.baseAddress != nil {
                    components.append(.stringKey(String._tryFromUTF8(buffer)!))
                }
                return components
            case .array(let index, let parentPtr):
                var components = parentPtr.pointee.pathComponents
                if index != -1 {
                    components.append(.index(index))
                }
                return components
            }
        }
        
        @usableFromInline
        var path: CodingPath {
            .init(self.pathComponents)
        }
    }

    @usableFromInline
    typealias Options = NewJSONEncoder.Options

    @usableFromInline
    internal var state: State
    
    @inlinable
    @_lifetime(immortal)
    internal init(options: Options, topCodingPathNode: UnsafeMutablePointer<CodingPathNode>) {
        let writer = JSONWriter(pretty: options.pretty, withoutEscapingSlashes: options.withoutEscapingSlashes)
        self.state = State(writer: writer, options: options, depth: 0, topCodingPathNode: topCodingPathNode)
    }
    
    @inlinable
    @_lifetime(copy state)
    internal init(state: consuming State) {
        self.state = state
    }
    
    @inlinable
    public var codingPath: CodingPath {
        state.currentTopCodingPathNode.pointee.path
    }

    public func printCodingPathAddrs() {
        self.state.currentTopCodingPathNode.pointee.printCodingPathAddrs()
    }
    
    @inlinable
    consuming func takeBytes() -> GrowableEncodingBytes {
        return self.state.writer.data
    }
    
    @inlinable
    public mutating func encodeNil() throws(CodingError.Encoding) {
        state.writer.write("null")
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ bool: Bool) throws(CodingError.Encoding) {
        if bool {
            state.writer.write("true")
        } else {
            state.writer.write("false")
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int8) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int16) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int32) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int64) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int128) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt16) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt32) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt128) throws(CodingError.Encoding) {
        value.withDecimalDescriptionSpan { self.state.writer.serializeSimpleStringContentsSpan($0) }
    }
    
    @usableFromInline
    @inline(__always)
    @_lifetime(self: copy self)
    internal mutating func encodeFloat<T: BinaryFloatingPoint & CustomStringConvertible>(_ value: T) throws(CodingError.Encoding) {
        if let string = try state.options.nonConformingFloatEncodingStrategy.handleNonConformingFloat(value) {
            self.state.writer.serializeString(string, checkForEscapes: false)
        } else {
            var description = value.description
            if description.hasSuffix(".0") {
                description.removeLast(2)
            }
            self.state.writer.serializeSimpleStringContents(description)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Float) throws(CodingError.Encoding) {
        try encodeFloat(value)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Double) throws(CodingError.Encoding) {
        try encodeFloat(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(arbitraryPrecisionNumber: UTF8Span) throws(CodingError.Encoding) {
        self.state.writer.serializeSimpleStringContentsSpan(arbitraryPrecisionNumber)
    }

    /// Writes pre-validated raw JSON UTF-8 bytes directly to the output stream without quoting or escaping.
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeRawJSON(_ bytes: RawSpan) throws(CodingError.Encoding) {
        guard !bytes.isEmpty else {
            throw CodingError.invalidEncodedValue(valueDescription: "empty raw JSON", at: self.codingPath)
        }
        self.state.writer.write(buffer: bytes)
    }

    /// Writes pre-validated raw JSON UTF-8 bytes directly to the output stream without quoting or escaping.
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeRawJSON(_ bytes: Span<UInt8>) throws(CodingError.Encoding) {
        try self.encodeRawJSON(bytes.bytes)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeString(_ string: String) throws(CodingError.Encoding) {
        state.writer.serializeString(string, checkForEscapes: true)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeString(_ span: UTF8Span) throws(CodingError.Encoding) {
        state.writer.serializeStringSpan(span, checkForEscapes: true)
    }
    
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ span: RawSpan) throws(CodingError.Encoding) {
        // TODO: Do we still need a "bytes encoding strategy"? TBH, this should probably be base64 by default? Would this be specified by a parameter, or globally on the encoder?
        // musli encodes bytes as an array. There's no configuration option. It probably relies on an attribute to force a base64 string.
        
        do {
            try state.writer.prepareForArray(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "bytes")
        }
        
        state.depth &+= 1
        defer {
            state.depth &-= 1
            state.writer.finishArray()
        }
        
        try span.withUnsafeBytes { bytes throws(CodingError.Encoding) in
            var byteIter = bytes.makeIterator()
            guard let first = byteIter.next() else {
                return
            }
            
            state.writer.prepareForArrayElement(first: true)
            try self.encode(first)
            
            while let byte = byteIter.next() {
                state.writer.prepareForArrayElement(first: false)
                try self.encode(byte)
            }
        }
    }
    
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ bytes: [UInt8]) throws(CodingError.Encoding) {
        try self.encodeBytes(bytes.span.bytes)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeDictionary(_ closure: (inout DictionaryEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        do {
            try state.writer.prepareForObject(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "dictionary")
        }

        var dictionaryNode: InlineArray = [
            CodingPathNode.dictionary(UnsafeBufferPointer(_empty: ()), parent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = dictionaryNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }

        state.depth += 1
        var encoder = DictionaryEncoder(wrappingEncoder: self)
        
        do {
            try closure(&encoder)
        } catch {
            self = encoder.takeEncoder()
            state.depth -= 1
            
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
            
            throw error
        }
        
        self = encoder.takeEncoder()
        state.depth -= 1
        self.state.writer.finishObject()
        
        withExtendedLifetime(nodeSpan) {
            state.currentTopCodingPathNode.unwindToParent()
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ closure: (inout ArrayEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        do {
            try state.writer.prepareForArray(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "array")
        }
        
        var arrayNode: InlineArray = [
            CodingPathNode.array(-1, parent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = arrayNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        
        state.depth += 1
        var encoder = ArrayEncoder(wrappingEncoder: self)
        
        do {
            try closure(&encoder)
        } catch {
            self = encoder.takeEncoder()
            state.depth -= 1
            
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
            
            throw error
        }
        
        self = encoder.takeEncoder()
        state.depth -= 1
        self.state.writer.finishArray()
        
        withExtendedLifetime(nodeSpan) {
            state.currentTopCodingPathNode.unwindToParent()
        }
    }
    
    // Overload for enums with no associated values.
    @_lifetime(self: copy self)
    public mutating func encodeEnumCase(_ name: UTF8Span) throws(CodingError.Encoding) {
        do {
            try state.writer.prepareForObject(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "enum case named \(String(copying: name))")
        }
        state.depth += 1
        state.writer.prepareForObjectKey(first: true)
        state.writer.serializeStringSpan(name, checkForEscapes: true) // TODO: Make this parameterizable.
        state.writer.prepareForObjectValue()
        do {
            try state.writer.prepareForObject(depth: state.depth)
        } catch {
            state.depth -= 1
            throw error.at(self.codingPath, encodingValueDescription: "associated values for enum case named \(String(copying: name))")
        }
        state.writer.finishObject()
        state.depth -= 1
        state.writer.finishObject()
    }
    
    @_lifetime(self: copy self)
    public mutating func encodeEnumCase(_ name: UTF8Span, associatedValueCount: Int, _ associatedValueClosure: (inout StructEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        do {
            try state.writer.prepareForObject(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "enum case named \(String(copying: name))")
        }
        state.depth += 1
        state.writer.prepareForObjectKey(first: true)
        state.writer.serializeStringSpan(name, checkForEscapes: true) // TODO: Make this parameterizable.
        
        state.writer.prepareForObjectValue()
        
        // Note: encodeStructFields will handle its own depth increment/decrement
        try self.encodeStructFields(count: associatedValueCount, associatedValueClosure)
        
        state.depth -= 1
        state.writer.finishObject()
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode<Key: CodingStringKeyRepresentable, Value: JSONEncodable>(_ dictionary: [Key:Value]) throws(CodingError.Encoding) -> Void {
        try encodeDictionary { dictEncoder throws(CodingError.Encoding) in
            for (key, value) in dictionary {
                try key.withCodingStringUTF8Span { utf8Span throws(CodingError.Encoding) in
                    try dictEncoder.encode(key: utf8Span, value: value)
                }
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode<Key: CodingStringKeyRepresentable, Value: JSONEncodable & CommonEncodable>(_ dictionary: [Key:Value]) throws(CodingError.Encoding) -> Void {
        try encodeDictionary { dictEncoder throws(CodingError.Encoding) in
            for (key, value) in dictionary {
                try key.withCodingStringUTF8Span { utf8Span throws(CodingError.Encoding) in
                    try dictEncoder.encode(key: utf8Span) { valueEncoder throws(CodingError.Encoding) in
                        @_transparent func asJSON<TAsJSON: JSONEncodable & ~Copyable>(_ jsonValue: borrowing TAsJSON) throws(CodingError.Encoding) {
                            try valueEncoder.encode(jsonValue)
                        }
                        try asJSON(value)
                    }
                }
            }
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder {
    @usableFromInline
    struct State: ~Copyable, ~Escapable {
        @usableFromInline
        let options: Options
        @usableFromInline
        var writer: JSONWriter
        @usableFromInline
        var depth: Int
        @usableFromInline
        var currentTopCodingPathNode: UnsafeMutablePointer<CodingPathNode>
        
        @inlinable
        @_lifetime(copy writer)
        init(writer: consuming JSONWriter, options: Options, depth: Int, topCodingPathNode: UnsafeMutablePointer<CodingPathNode>) {
            self.writer = writer
            self.options = options
            self.depth = depth
            self.currentTopCodingPathNode = topCodingPathNode
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder {
    public struct DictionaryEncoder: CommonDictionaryEncoder, CommonStructEncoder, ~Copyable, ~Escapable {
        public typealias KeyEncoder = DictionaryKeyEncoder
        public typealias ValueEncoder = JSONDirectEncoder
        
        @usableFromInline
        var innerEncoder: JSONDirectEncoder
        @usableFromInline
        var encodedFirstKey: Bool = false
        
        @inlinable
        @_lifetime(copy wrappingEncoder)
        init(wrappingEncoder: consuming JSONDirectEncoder) {
            self.innerEncoder = wrappingEncoder
        }
        
        @inlinable
        @_lifetime(copy self)
        consuming func takeEncoder() -> JSONDirectEncoder {
            return innerEncoder
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeKey(keyEncoder: (inout JSONDirectEncoder.DictionaryKeyEncoder) throws(CodingError.Encoding) -> Void, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            innerEncoder.state.writer.prepareForObjectKey(first: !encodedFirstKey)
            try DictionaryKeyEncoder.withWrapper(&innerEncoder, closure: keyEncoder)
            
            encodedFirstKey = true
            
            innerEncoder.state.writer.prepareForObjectValue()
            try valueEncoder(&innerEncoder)
        }
        
        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode(key: UTF8Span, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            try self.encode(key: key, checkForEscapes: true, valueEncoder: valueEncoder)
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(key: UTF8Span, checkForEscapes: Bool, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
            encodedFirstKey = true
            innerEncoder.state.currentTopCodingPathNode.pointee.setDictionaryKey(key)
            try valueEncoder(&innerEncoder)
        }
        
        @inlinable
        public var codingPath: CodingPath {
            innerEncoder.codingPath
        }
    }
   
    public struct DictionaryKeyEncoder: CommonEncoder, ~Copyable, ~Escapable {
        @usableFromInline
        var innerEncoder: JSONDirectEncoder
        
        @inlinable
        @_lifetime(copy innerEncoder)
        init(innerEncoder: consuming JSONDirectEncoder) {
            self.innerEncoder = innerEncoder
        }
        
        // TODO: Would prefer Never
        public typealias ArrayEncoder = JSONDirectEncoder.ArrayEncoder
        public typealias DictionaryEncoder = JSONDirectEncoder.DictionaryEncoder
        public typealias StructEncoder = JSONDirectEncoder.StructEncoder

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeString(_ string: String) throws(CodingError.Encoding) {
            try innerEncoder.encodeString(string)
            innerEncoder.state.currentTopCodingPathNode.pointee.setDictionaryKey(string.utf8Span)
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeString(_ span: UTF8Span) throws(CodingError.Encoding) {
            try innerEncoder.encodeString(span)
            innerEncoder.state.currentTopCodingPathNode.pointee.setDictionaryKey(span)
        }
        
        // TODO: Integer implementations.
        
        @inlinable
        public var codingPath: CodingPath {
            innerEncoder.codingPath
        }
        
        @inlinable
        @inline(__always)
        @_lifetime(encoder: copy encoder)
        static func withWrapper(_ encoder: inout JSONDirectEncoder, closure: (inout DictionaryKeyEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            var wrapper = DictionaryKeyEncoder(innerEncoder: encoder)
            do {
                try closure(&wrapper)
                encoder = wrapper.innerEncoder
            } catch {
                encoder = wrapper.innerEncoder
                throw error
            }
        }
    }
   
    public typealias StructEncoder = DictionaryEncoder
}

// MARK: - Convenience Extensions for DictionaryEncoder

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder.DictionaryEncoder {
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: String, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try self.encode(key: key.utf8Span, checkForEscapes: true, valueEncoder: valueEncoder)
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some EncodingField, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try field.withUTF8Span { span throws(CodingError.Encoding) in
            try self.encode(key: span, checkForEscapes: true, valueEncoder: valueEncoder)
        }
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try field.withUTF8Span { span throws(CodingError.Encoding) in
            try self.encode(key: span, checkForEscapes: false, valueEncoder: valueEncoder)
        }
    }
    
    /// Convenience: encode a JSONEncodable value for a key.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & ~Copyable>(key: UTF8Span, checkForEscapes: Bool = true, value: borrowing T) throws(CodingError.Encoding) {
        try self.encode(key: key, checkForEscapes: checkForEscapes) { encoder throws(CodingError.Encoding) in try encoder.encode(value) }
    }
    
    /// Convenience: encode a JSONEncodable value for a key.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & ~Copyable>(key: String, value: borrowing T) throws(CodingError.Encoding) {
        try self.encode(key: key.utf8Span, checkForEscapes: true, value: value)
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & ~Copyable>(field: some EncodingField, value: borrowing T) throws(CodingError.Encoding) {
        try self.encode(field: field) { encoder throws(CodingError.Encoding) in try encoder.encode(value) }
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & ~Copyable>(field: some JSONOptimizedEncodingField, value: borrowing T) throws(CodingError.Encoding) {
        try self.encode(field: field) { encoder throws(CodingError.Encoding) in try encoder.encode(value) }
    }
    
#if !hasFeature(Embedded)
    /// Convenience: encode an Encodable value for a key.
    @_disfavoredOverload
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: Encodable>(key: UTF8Span, checkForEscapes: Bool = true, value: T) throws(CodingError.Encoding) {
        try self.encode(key: key, checkForEscapes: checkForEscapes) { encoder throws(CodingError.Encoding) in try encoder.encode(value) }
    }
    
    /// Convenience: encode an Encodable value for a key.
    @_disfavoredOverload
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: Encodable>(key: String, value: T) throws(CodingError.Encoding) {
        try self.encode(key: key.utf8Span, checkForEscapes: true, value: value)
    }
#endif
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder {
    public struct ArrayEncoder: CommonArrayEncoder, ~Copyable, ~Escapable {
        @usableFromInline
        var innerEncoder: JSONDirectEncoder
        @usableFromInline
        var encodedFirstValue: Bool
        
        @inlinable
        @_lifetime(copy state)
        init(encodedFirstValue: Bool = false, state: consuming State) {
            self.innerEncoder = JSONDirectEncoder(state: state)
            self.encodedFirstValue = encodedFirstValue
        }
        
        @inlinable
        @_lifetime(copy wrappingEncoder)
        init(encodedFirstValue: Bool = false, wrappingEncoder: consuming JSONDirectEncoder) {
            self.innerEncoder = wrappingEncoder
            self.encodedFirstValue = encodedFirstValue
        }
        
        @inlinable
        @_lifetime(copy self)
        consuming func takeEncoder() -> JSONDirectEncoder {
            return innerEncoder
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeElement(_ elementEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
            encodedFirstValue = true
            
            innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
            try elementEncoder(&innerEncoder)
        }

        @inlinable
        public var codingPath: CodingPath {
            innerEncoder.codingPath
        }
    }
}

// MARK: - Convenience Extensions for ArrayEncoder

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder.ArrayEncoder {
    /// Convenience: encode a JSONEncodable value.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        try self.encodeElement { encoder throws(CodingError.Encoding) in try encoder.encode(value) }
    }
    
#if !hasFeature(Embedded)
    /// Convenience: encode an Encodable value.
        @_disfavoredOverload
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: Encodable>(_ value: T) throws(CodingError.Encoding) {
        try self.encodeElement { encoder throws(CodingError.Encoding) in try encoder.encode(value) }
    }
#endif
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder {
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeStructFields(count: Int?, _ closure: (inout StructEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try self.encodeDictionary(elementCount: count, closure)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeDictionary(elementCount _: Int?, _ closure: (inout DictionaryEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try self.encodeDictionary(closure)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeArray(elementCount _: Int?, _ closure: (inout ArrayEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        try self.encodeArray(closure)
    }
    
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ bytes: some Sequence<UInt8>, count: Int?) throws(CodingError.Encoding) {
        // TODO: Use JSON Data encoding policy.
        try self.encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for byte in bytes {
                try arrayEncoder.encode(byte)
            }
        }
    }
}

// MARK: - Convenience Extensions for Context-based Encoding

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder {
    /// Convenience: encode a JSONEncodable value using its default implementation.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        try value.encode(to: &self)
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & CommonEncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        @_transparent func asJSON<TAsJSON: JSONEncodable & ~Copyable>(_ jsonValue: borrowing TAsJSON) throws(CodingError.Encoding) {
            try self.encode(jsonValue)
        }
        return try asJSON(value)
    }
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodable & CommonEncodable>(_ value: borrowing T) throws(CodingError.Encoding) {
        @_transparent func asJSON<TAsJSON: JSONEncodable>(_ jsonValue: borrowing TAsJSON) throws(CodingError.Encoding) {
            try self.encode(jsonValue)
        }
        return try asJSON(value)
    }
    
    @_lifetime(self: copy self)
    public mutating func encode<T: CommonEncodable>(_ value: borrowing T) throws(CodingError.Encoding) {
        try value.encode(to: &self)
    }
    
    /// Convenience: encode using an explicit context (inout version for stateful contexts).
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodableWithContext & ~Copyable>(_ value: borrowing T, context: inout T.JSONEncodingContext) throws(CodingError.Encoding) {
        try value.encode(to: &self, context: &context)
    }
    
    /// Convenience: encode using an explicit context (copyable version for static member syntax).
    /// This enables clean syntax: `encoder.encode(date, context: .iso8601)`
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: JSONEncodableWithContext & ~Copyable>(_ value: borrowing T, context: T.JSONEncodingContext) throws(CodingError.Encoding) where T.JSONEncodingContext: Copyable {
        try value.encode(to: &self, context: context)
    }
}

#if !hasFeature(Embedded)
// MARK: - Convenience Extension for Encodable support

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONDirectEncoder {
    @_disfavoredOverload
    @_lifetime(self: copy self)
    public mutating func encode<T: Encodable>(_ value: T) throws(CodingError.Encoding) {
        do {
            let encoder = AdaptorEncoder<JSONPrimitive>(encoderContext: .init(userInfo: [:], options: state.options), codingPath: self.codingPath.toCodingKeys())
            try encoder.encode(value)
            let encodedValue = encoder.encodedValue
            try encodedValue.encode(to: &self)
        } catch let codingError as CodingError.Encoding {
            throw codingError
        } catch {
            throw CodingError.invalidEncodedValue(valueDescription: String(describing: error), at: self.codingPath)
        }
    }
}
#endif
