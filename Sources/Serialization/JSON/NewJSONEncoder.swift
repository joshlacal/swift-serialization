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

// NOTE: Sorted-key output is not implemented (pretty printing is, via `Options.pretty`). Open question:
// add a `sortedKeys` option (requires buffering each object's members before writing) or leave key
// order to the caller's encode order?

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct NewJSONEncoder {
    @frozen
    public struct Options {
        /// The strategy to use for non-JSON-conforming floating-point values (IEEE 754 infinity and NaN).
        @frozen
        public enum NonConformingFloatEncodingStrategy : Sendable {
            /// Throw upon encountering non-conforming values. This is the default strategy.
            case `throw`
            
            /// Encode the values using the given representation strings.
            case convertToString(positiveInfinity: String, negativeInfinity: String, nan: String)
            
            private func _positiveInfinityOrThrow() throws(CodingError.Encoding) -> String {
                switch self {
                case .throw: throw CodingError.invalidEncodedValue(valueDescription: "infinity")
                case .convertToString(let positiveInfinity, _, _):
                    return positiveInfinity
                }
            }
            
            private func _negativeInfinityOrThrow() throws(CodingError.Encoding) -> String {
                switch self {
                case .throw: throw CodingError.invalidEncodedValue(valueDescription: "-infinity")
                case .convertToString(_, let negativeInfinity, _):
                    return negativeInfinity
                }
            }
            
            private func _nanOrThrow() throws(CodingError.Encoding) -> String {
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
        var assumesTopLevelDictionary = false // NOTE: Not implemented; setting it has no effect. Open question: implement brace-less top-level objects or remove the option.
        @usableFromInline
        internal var nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy
        @usableFromInline
        internal var withoutEscapingSlashes: Bool
        @usableFromInline
        internal var pretty: Bool
        @usableFromInline
        internal var initialCapacity: Int
        
        public init(assumesTopLevelDictionary: Bool = false,
                    nonConformingFloatEncodingStrategy: NonConformingFloatEncodingStrategy = .throw,
                    withoutEscapingSlashes: Bool = false,
                    pretty: Bool = false,
                    initialCapacity: Int = 0
        ) {
            self.assumesTopLevelDictionary = assumesTopLevelDictionary
            self.nonConformingFloatEncodingStrategy = nonConformingFloatEncodingStrategy
            self.withoutEscapingSlashes = withoutEscapingSlashes
            self.pretty = pretty
            self.initialCapacity = initialCapacity
        }
    }
    
    @usableFromInline
    let options: Options
    
    @inlinable
    public init(options: Options = .init()) {
        self.options = options
    }
    
    // NOTE: These `GrowableEncodingBytes`-returning entry points are public so callers can take ownership of the
    // output buffer without a copy. Open question: keep them public or expose only the span-based form below?
    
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
    
    // NOTE: Open question: replace this closure-based form with a span-returning interface once lifetime
    // dependence on a returned owner is expressible.
    @inlinable
    public func encode<T: ~Copyable>(_ value: borrowing some JSONEncodable & ~Copyable, _ resultSpanClosure: (RawSpan) throws(CodingError.Encoding) -> T) throws(CodingError.Encoding) -> T {
        if _fastPath(self.options.initialCapacity <= 512) {
            return try withUnsafeTemporaryAllocation(byteCount: 512, alignment: 16) { rawBuf throws(CodingError.Encoding) in
                var rootNodeArray: InlineArray = [JSONDirectEncoder.CodingPathNode.root]
                var nodeSpan = rootNodeArray.mutableSpan
                return try nodeSpan.withUnsafeMutableBufferPointer { ptr throws(CodingError.Encoding) in
                    var inner = JSONDirectEncoder(
                        options: self.options,
                        topCodingPathNode: ptr.baseAddress!,
                        stackBuffer: rawBuf.baseAddress.unsafelyUnwrapped,
                        stackCapacity: 512
                    )
                    try value.encode(to: &inner)
                    let bytes = inner.takeBytes()
                    return try resultSpanClosure(bytes.span.bytes)
                }
            }
        }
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
        if _fastPath(self.options.initialCapacity <= 512) {
            return try withUnsafeTemporaryAllocation(byteCount: 512, alignment: 16) { rawBuf throws(CodingError.Encoding) in
                var rootNodeArray: InlineArray = [JSONDirectEncoder.CodingPathNode.root]
                var nodeSpan = rootNodeArray.mutableSpan
                return try nodeSpan.withUnsafeMutableBufferPointer { ptr throws(CodingError.Encoding) in
                    var inner = JSONDirectEncoder(
                        options: self.options,
                        topCodingPathNode: ptr.baseAddress!,
                        stackBuffer: rawBuf.baseAddress.unsafelyUnwrapped,
                        stackCapacity: 512
                    )
                    try value.encode(to: &inner)
                    let bytes = inner.takeBytes()
                    return try resultSpanClosure(bytes.span.bytes)
                }
            }
        }
        let bytes: GrowableEncodingBytes = try self.encode(value)
        return try resultSpanClosure(bytes.span.bytes)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UnsafeMutablePointer<JSONDirectEncoder.CodingPathNode> {
    @inlinable
    @inline(__always)
    mutating func unwindToParent() {
        assert(self.pointee.parent != nil, "Can't unwind coding path past root")
        self = self.pointee.parent.unsafelyUnwrapped
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct JSONDirectEncoder: CommonEncoder, ~Copyable, ~Escapable {
    @frozen
    @usableFromInline
    struct CodingPathNode {
        @usableFromInline var parent: UnsafeMutablePointer<CodingPathNode>?
        /// 0 = root, 1 = array, 2 = emptyDictionary, 3 = borrowedDictionary, 4 = ownedDictionary.
        @usableFromInline var kind: UInt8
        @usableFromInline var arrayIndexOrCount: Int
        @usableFromInline var borrowedKeyBase: UnsafePointer<UInt8>?
        @usableFromInline var ownedKey: String?

        @inlinable
        @inline(__always)
        init(
            parent: UnsafeMutablePointer<CodingPathNode>?,
            kind: UInt8,
            arrayIndexOrCount: Int,
            borrowedKeyBase: UnsafePointer<UInt8>?,
            ownedKey: String?
        ) {
            self.parent = parent
            self.kind = kind
            self.arrayIndexOrCount = arrayIndexOrCount
            self.borrowedKeyBase = borrowedKeyBase
            self.ownedKey = ownedKey
        }

        @inlinable
        @inline(__always)
        static var root: Self {
            Self(parent: nil, kind: 0, arrayIndexOrCount: 0, borrowedKeyBase: nil, ownedKey: nil)
        }

        @inlinable
        @inline(__always)
        static func array(_ index: Int, parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            Self(parent: parent, kind: 1, arrayIndexOrCount: index, borrowedKeyBase: nil, ownedKey: nil)
        }

        @inlinable
        @inline(__always)
        static func emptyDictionary(parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            Self(parent: parent, kind: 2, arrayIndexOrCount: 0, borrowedKeyBase: nil, ownedKey: nil)
        }

        @inlinable
        @inline(__always)
        static func newDictionaryNode(withParent parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            .emptyDictionary(parent: parent)
        }
        
        @inlinable
        @inline(__always)
        static func newArrayNode(withParent parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            .array(-1, parent: parent)
        }

        /// Sets a borrowed UTF-8 key buffer on a dictionary node.
        ///
        /// The caller must keep `key`'s backing storage alive for as long as this node holds `key`
        /// and must call `clearDictionaryKey()` before `key` becomes invalid.
        @inlinable
        @inline(__always)
        mutating func setBorrowedDictionaryKey(_ key: UnsafeBufferPointer<UInt8>) {
            assert(kind == 2 || kind == 3, "Wrong node type")
            kind = 3
            borrowedKeyBase = key.baseAddress
            arrayIndexOrCount = key.count
        }

        /// Clears a borrowed key without touching `ownedKey` (avoids an ARC release barrier
        /// so LLVM can dead-store-eliminate coding-path tracking around non-throwing fields).
        @inlinable
        @inline(__always)
        mutating func clearBorrowedDictionaryKey() {
            assert(kind == 2 || kind == 3, "Wrong node type")
            kind = 2
            borrowedKeyBase = nil
            arrayIndexOrCount = 0
        }

        /// Sets an owned key on a dictionary node so the key safely outlives the key-encoding call.
        @inlinable
        @inline(__always)
        mutating func setOwnedDictionaryKey(_ key: String) {
            assert(kind >= 2, "Wrong node type")
            kind = 4
            borrowedKeyBase = nil
            arrayIndexOrCount = 0
            ownedKey = key
        }

        /// Drops the current key of a dictionary node (releasing any owned key or clearing any borrowed pointer).
        @inlinable
        @inline(__always)
        mutating func clearDictionaryKey() {
            if _slowPath(kind == 4) {
                ownedKey = nil
            }
            if kind >= 2 {
                kind = 2
                borrowedKeyBase = nil
                arrayIndexOrCount = 0
            }
        }

        @inlinable
        @inline(__always)
        mutating func incrementArrayIndex() {
            assert(kind == 1, "Wrong node type")
            arrayIndexOrCount &+= 1
        }

        func printCodingPathAddrs() {
            switch kind {
            case 0:
                print("root")
            case 1:
                if let parent {
                    parent.pointee.printCodingPathAddrs()
                    print("array: \(parent)")
                }
            default:
                if let parent {
                    parent.pointee.printCodingPathAddrs()
                    print("dict: \(parent)")
                }
            }
        }
        
        var pathComponents: [CodingPath.Component] {
            switch kind {
            case 0:
                return []
            case 1:
                var components = parent.unsafelyUnwrapped.pointee.pathComponents
                if arrayIndexOrCount != -1 {
                    components.append(.index(arrayIndexOrCount))
                }
                return components
            case 2:
                return parent.unsafelyUnwrapped.pointee.pathComponents
            case 3:
                // The buffer holds the key's unescaped UTF-8 (from a validated UTF8Span), not JSON text.
                var components = parent.unsafelyUnwrapped.pointee.pathComponents
                let buffer = UnsafeBufferPointer(start: borrowedKeyBase, count: arrayIndexOrCount)
                components.append(.stringKey(String(decoding: buffer, as: UTF8.self)))
                return components
            default:
                var components = parent.unsafelyUnwrapped.pointee.pathComponents
                components.append(.stringKey(ownedKey ?? ""))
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
        let writer = JSONWriter(
            pretty: options.pretty,
            withoutEscapingSlashes: options.withoutEscapingSlashes,
            initialCapacity: options.initialCapacity
        )
        self.state = State(writer: writer, options: options, depth: 0, topCodingPathNode: topCodingPathNode)
    }

    @inlinable
    @_lifetime(immortal)
    internal init(
        options: Options,
        topCodingPathNode: UnsafeMutablePointer<CodingPathNode>,
        stackBuffer: UnsafeMutableRawPointer,
        stackCapacity: Int
    ) {
        let writer = JSONWriter(
            pretty: options.pretty,
            withoutEscapingSlashes: options.withoutEscapingSlashes,
            stackBuffer: stackBuffer,
            stackCapacity: stackCapacity
        )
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
        var data = self.state.writer.data
        data._releaseIfEmpty()
        return data
    }
    
    @inlinable
    public mutating func encodeNil() throws(CodingError.Encoding) {
        state.writer.data.reserveCapacity(state.writer.data._count &+ 4)
        JSONWriter._storeNull(at: state.writer.data._freePointer)
        state.writer.data._count &+= 4
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ bool: Bool) throws(CodingError.Encoding) {
        state.writer.data.reserveCapacity(state.writer.data._count &+ 5)
        let dst = state.writer.data._freePointer
        if bool {
            JSONWriter._storeTrue(at: dst)
            state.writer.data._count &+= 4
        } else {
            JSONWriter._storeFalse(at: dst)
            state.writer.data._count &+= 5
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int8) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int16) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int32) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int64) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int128) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt16) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt32) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt128) throws(CodingError.Encoding) {
        self.state.writer.writeInteger(value)
    }
    
    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _encodeNonConformingFloat<T: BinaryFloatingPoint>(_ value: T) throws(CodingError.Encoding) {
        let nonConforming: String?
        do {
            nonConforming = try state.options.nonConformingFloatEncodingStrategy.handleNonConformingFloat(value)
        } catch {
            throw Self._nonConformingFloatError(value, at: self.codingPath)
        }
        if let string = nonConforming {
            self.state.writer.serializeString(string, checkForEscapes: true)
        } else {
            throw Self._nonConformingFloatError(value, at: self.codingPath)
        }
    }

    @usableFromInline
    @inline(never)
    internal static func _nonConformingFloatError<T: BinaryFloatingPoint>(_ value: T, at codingPath: CodingPath) -> CodingError.Encoding {
        let description = value.isNaN ? "NaN" : (value < 0 ? "-infinity" : "infinity")
        return CodingError.invalidEncodedValue(valueDescription: description, at: codingPath)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Float) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7F80_0000) != 0x7F80_0000) {
            self.state.writer.writeFiniteFloat(value)
            return
        }
        try _encodeNonConformingFloat(value)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Double) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000) {
            self.state.writer.writeFiniteDouble(value)
            return
        }
        try _encodeNonConformingFloat(value)
    }
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encode(arbitraryPrecisionNumber: UTF8Span) throws(CodingError.Encoding) {
        self.state.writer.serializeSimpleStringContentsSpan(arbitraryPrecisionNumber)
    }

    /// Writes caller-validated raw JSON UTF-8 bytes directly to the output stream without quoting, escaping,
    /// or validation.
    ///
    /// - Important: The caller guarantees that `bytes` is exactly one complete, well-formed JSON value
    ///   (RFC 8259) encoded as valid UTF-8, with no leading or trailing bytes. Only emptiness is checked.
    ///   Passing anything else silently produces malformed output. Use this only for bytes produced by a
    ///   validating parser (for example `JSONDecoderProtocol.withRawJSONBytes(_:)`); otherwise use
    ///   `encodeValidatedRawJSON(_:)`.
    /// - Throws: `CodingError.Encoding` if `bytes` is empty.
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeUncheckedRawJSON(_ bytes: RawSpan) throws(CodingError.Encoding) {
        guard !bytes.isEmpty else {
            throw CodingError.invalidEncodedValue(valueDescription: "empty raw JSON", at: self.codingPath)
        }
        self.state.writer.write(buffer: bytes)
    }

    /// Writes caller-validated raw JSON UTF-8 bytes without validation; see the `RawSpan` overload for the contract.
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeUncheckedRawJSON(_ bytes: Span<UInt8>) throws(CodingError.Encoding) {
        try self.encodeUncheckedRawJSON(bytes.bytes)
    }

    /// Validates `bytes` as exactly one complete JSON value and writes it without re-escaping.
    ///
    /// Validation uses the strict `NewJSONDecoder` grammar: malformed JSON, invalid UTF-8, trailing commas,
    /// and any non-whitespace bytes after the value are rejected. Leading and trailing JSON whitespace is
    /// accepted and trimmed from the output. Validation runs in-place over `bytes` with zero heap allocations.
    /// - Throws: `CodingError.Encoding` (`invalidValue`) if `bytes` is not a single well-formed JSON value.
    @_lifetime(self: copy self)
    public mutating func encodeValidatedRawJSON(_ bytes: RawSpan) throws(CodingError.Encoding) {
        var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: bytes)
        let start: Int
        let end: Int
        do throws(JSONError) {
            _ = try reader.consumeWhitespaceAndPeek()
            start = reader.readOffset
            let allASCII = try reader.validateAndSkipValue(
                maxDepth: JSONParserDecoder.maximumRecursionDepth,
                allowTrailingCommas: false
            )
            end = reader.readOffset
            if !allASCII {
                let rawSlice = bytes.extracting(unchecked: start..<end)
                let byteSpan = Span<UInt8>(_bytes: rawSlice)
                do {
                    _ = try UTF8Span(validating: byteSpan)
                } catch {
                    throw JSONError.cannotConvertInputStringDataToUTF8(
                        location: .countingLinesAndColumns(upTo: start, in: bytes)
                    )
                }
            }
            if let nonWhitespace = try reader.consumeWhitespaceAndPeek(allowingEOF: true) {
                throw JSONError.unexpectedCharacter(
                    context: "after top-level values",
                    ascii: nonWhitespace,
                    location: reader.sourceLocation
                )
            }
        } catch {
            let decodingError = error.at(.init([]))
#if hasFeature(Embedded)
            throw CodingError.invalidEncodedValue(valueDescription: "invalid raw JSON", at: self.codingPath)
#else
            throw CodingError.invalidEncodedValue(
                valueDescription: "invalid raw JSON",
                at: self.codingPath,
                debugDescription: String(describing: decodingError)
            )
#endif
        }
        self.state.writer.write(buffer: bytes.extracting(unchecked: start..<end))
    }

    /// Validates `bytes` as exactly one complete JSON value and writes it; see the `RawSpan` overload.
    @_lifetime(self: copy self)
    public mutating func encodeValidatedRawJSON(_ bytes: Span<UInt8>) throws(CodingError.Encoding) {
        try self.encodeValidatedRawJSON(bytes.bytes)
    }

    /// Deprecated spelling of `encodeUncheckedRawJSON(_:)`; performs no validation.
    @available(*, deprecated, renamed: "encodeUncheckedRawJSON(_:)", message: "Bytes are not validated. Use encodeUncheckedRawJSON(_:) for parser-validated bytes or encodeValidatedRawJSON(_:) otherwise.")
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeRawJSON(_ bytes: RawSpan) throws(CodingError.Encoding) {
        try self.encodeUncheckedRawJSON(bytes)
    }

    /// Deprecated spelling of `encodeUncheckedRawJSON(_:)`; performs no validation.
    @available(*, deprecated, renamed: "encodeUncheckedRawJSON(_:)", message: "Bytes are not validated. Use encodeUncheckedRawJSON(_:) for parser-validated bytes or encodeValidatedRawJSON(_:) otherwise.")
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeRawJSON(_ bytes: Span<UInt8>) throws(CodingError.Encoding) {
        try self.encodeUncheckedRawJSON(bytes.bytes)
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
        // NOTE: Bytes are always encoded as an array of numbers (as musli does). Open question: add a bytes
        // encoding strategy (e.g. base64 by default) as an encoder option or a per-call parameter?
        let byteCount = span.byteCount
        if _fastPath(!state.writer.pretty) {
            guard state.depth < JSONWriter.maximumRecursionDepth else {
                throw JSONError.tooManyNestedArraysOrDictionaries().at(self.codingPath, encodingValueDescription: "bytes")
            }
            // Worst-case compact size: '[' + up to 4 bytes per UInt8 ("255,") + ']' (for byteCount > 0, max is 4*N + 1).
            let (scaled, mulOverflow) = byteCount.multipliedReportingOverflow(by: 4)
            if !mulOverflow {
                let (withBrackets, brOverflow) = scaled.addingReportingOverflow(2)
                if !brOverflow {
                    let (needed, addOverflow) = state.writer.data._count.addingReportingOverflow(withBrackets)
                    if !addOverflow {
                        state.writer.data.reserveCapacity(needed)
                        state.writer.data._appendUnchecked(._openbracket)
                        if byteCount > 0 {
                            span.withUnsafeBytes { rawBuf in
                                let ptr = rawBuf.baseAddress.unsafelyUnwrapped.assumingMemoryBound(to: UInt8.self)
                                state.writer._writeUInt8Reserved(ptr[0])
                                var i = 1
                                while i < byteCount {
                                    state.writer.data._appendUnchecked(._comma)
                                    state.writer._writeUInt8Reserved(ptr[i])
                                    i &+= 1
                                }
                            }
                        }
                        state.writer.data._appendUnchecked(._closebracket)
                        return
                    }
                }
            }
            // Overflow fallback (unrealistic byteCount > ~2^61): fall through to incremental writer.
        } else if byteCount > 0 {
            let (scaled, mulOverflow) = byteCount.multipliedReportingOverflow(by: 4)
            if !mulOverflow {
                let (needed, addOverflow) = state.writer.data._count.addingReportingOverflow(scaled)
                if !addOverflow {
                    state.writer.data.reserveCapacity(needed)
                }
            }
        }
        
        do {
            try state.writer.prepareForArray(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "bytes")
        }
        
        var isEmpty = true
        state.depth &+= 1
        defer {
            state.depth &-= 1
            state.writer.finishArray(empty: isEmpty)
        }
        
        span.withUnsafeBytes { bytes in
            var byteIter = bytes.makeIterator()
            guard let first = byteIter.next() else {
                return
            }
            
            isEmpty = false
            state.writer.prepareForArrayElement(first: true)
            state.writer.writeInteger(first)
            
            while let byte = byteIter.next() {
                state.writer.prepareForArrayElement(first: false)
                state.writer.writeInteger(byte)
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
        guard _fastPath(state.depth < JSONWriter.maximumRecursionDepth) else {
            throw _tooManyNestedError("dictionary")
        }
        state.writer.write(ascii: ._openbrace)

        var dictionaryNode: InlineArray = [
            CodingPathNode.emptyDictionary(parent: state.currentTopCodingPathNode)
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
            let wroteAnyKey = encoder.encodedFirstKey
            self = encoder.takeEncoder()
            state.depth -= 1
            if wroteAnyKey && self.state.writer.pretty {
                self.state.writer.decIndent()
            }
            
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
            
            throw error
        }
        
        let isEmpty = !encoder.encodedFirstKey
        self = encoder.takeEncoder()
        state.depth -= 1
        self.state.writer.finishObject(empty: isEmpty)
        
        withExtendedLifetime(nodeSpan) {
            state.currentTopCodingPathNode.unwindToParent()
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ closure: (inout ArrayEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
        guard _fastPath(state.depth < JSONWriter.maximumRecursionDepth) else {
            throw _tooManyNestedError("array")
        }
        state.writer.write(ascii: ._openbracket)
        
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
            let wroteAnyValue = encoder.encodedFirstValue
            self = encoder.takeEncoder()
            state.depth -= 1
            if wroteAnyValue && self.state.writer.pretty {
                self.state.writer.decIndent()
            }
            
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
            
            throw error
        }
        
        let isEmpty = !encoder.encodedFirstValue
        self = encoder.takeEncoder()
        state.depth -= 1
        self.state.writer.finishArray(empty: isEmpty)
        
        withExtendedLifetime(nodeSpan) {
            state.currentTopCodingPathNode.unwindToParent()
        }
    }
    
    // Overload for enums with no associated values.
    @_lifetime(self: copy self)
    public mutating func encodeEnumCase(_ name: UTF8Span) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty && state.depth &+ 1 < JSONWriter.maximumRecursionDepth) {
            name.span.withUnsafeBufferPointer { buf in
                let len = buf.count
                state.writer.data.reserveCapacity(state.writer.data._count &+ len &+ 7)
                state.writer.data._appendUnchecked(._openbrace)
                if len == 0 || buf.baseAddress == nil {
                    let lit: StaticString = "\"\":{}}"
                    state.writer.data._appendUnchecked(from: UnsafeRawPointer(lit.utf8Start), count: 6)
                } else {
                    state.writer._writeQuotedBytesReserved(
                        buf.baseAddress.unsafelyUnwrapped,
                        count: len,
                        escapeSlash: !state.writer.withoutEscapingSlashes,
                        appendColon: true
                    )
                    state.writer.data.reserveCapacity(state.writer.data._count &+ 3)
                    let dst = state.writer.data._freePointer
                    dst.storeBytes(of: ._openbrace, toByteOffset: 0, as: UInt8.self)
                    dst.storeBytes(of: ._closebrace, toByteOffset: 1, as: UInt8.self)
                    dst.storeBytes(of: ._closebrace, toByteOffset: 2, as: UInt8.self)
                    state.writer.data._count &+= 3
                }
            }
            return
        }
        do {
            try state.writer.prepareForObject(depth: state.depth)
        } catch {
            throw error.at(self.codingPath, encodingValueDescription: "enum case named \(String(copying: name))")
        }
        state.depth += 1
        state.writer.prepareForObjectKey(first: true)
        // NOTE: Case names are always escape-checked. Open question: add a `checkForEscapes:` parameter (as
        // `encode(key:checkForEscapes:)` has) so macro-generated ASCII case names can skip the scan?
        state.writer.serializeStringSpan(name, checkForEscapes: true)
        state.writer.prepareForObjectValue()
        do {
            try state.writer.prepareForObject(depth: state.depth)
        } catch {
            state.depth -= 1
            if state.writer.pretty {
                state.writer.decIndent()
            }
            throw error.at(self.codingPath, encodingValueDescription: "associated values for enum case named \(String(copying: name))")
        }
        state.writer.finishObject(empty: true)
        state.depth -= 1
        state.writer.finishObject(empty: false)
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
        // NOTE: Case names are always escape-checked. Open question: add a `checkForEscapes:` parameter (as
        // `encode(key:checkForEscapes:)` has) so macro-generated ASCII case names can skip the scan?
        state.writer.serializeStringSpan(name, checkForEscapes: true)
        
        state.writer.prepareForObjectValue()
        
        // Note: encodeStructFields will handle its own depth increment/decrement
        do {
            try self.encodeStructFields(count: associatedValueCount, associatedValueClosure)
        } catch {
            state.depth -= 1
            if state.writer.pretty {
                state.writer.decIndent()
            }
            throw error
        }
        
        state.depth -= 1
        state.writer.finishObject(empty: false)
    }
    
    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func _tooManyNestedError(_ description: StaticString) -> CodingError.Encoding {
        JSONError.tooManyNestedArraysOrDictionaries().at(self.codingPath, encodingValueDescription: String(describing: description))
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _encodeNonConformingFloatInArray<T: BinaryFloatingPoint>(
        at index: Int,
        value: T,
        enclosingFieldKey: StaticString? = nil,
        isPreformattedPrefix: Bool = false
    ) throws(CodingError.Encoding) {
        let dictNode = state.currentTopCodingPathNode
        if let enclosingFieldKey, enclosingFieldKey.hasPointerRepresentation {
            let keyBuf: UnsafeBufferPointer<UInt8>
            if isPreformattedPrefix {
                let slice = JSONWriter._rawKeySlice(fromPreformattedPrefix: enclosingFieldKey)
                keyBuf = UnsafeBufferPointer(start: slice.ptr, count: slice.count)
            } else {
                keyBuf = UnsafeBufferPointer(start: enclosingFieldKey.utf8Start, count: enclosingFieldKey.utf8CodeUnitCount)
            }
            dictNode.pointee.setBorrowedDictionaryKey(keyBuf)
        }
        var arrayNode: InlineArray = [
            CodingPathNode.array(index, parent: dictNode)
        ]
        var nodeSpan = arrayNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        do throws(CodingError.Encoding) {
            try _encodeNonConformingFloat(value)
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
            if enclosingFieldKey != nil {
                dictNode.pointee.clearBorrowedDictionaryKey()
            }
        } catch {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
            if enclosingFieldKey != nil {
                dictNode.pointee.clearBorrowedDictionaryKey()
            }
            throw error
        }
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactDoubleArray(_ array: [Double], enclosingFieldKey: StaticString? = nil, isPreformattedPrefix: Bool = false) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 16 &+ 64) : 16_777_216
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        var caught: CodingError.Encoding?
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if _slowPath(self.state.writer.data._capacity &- self.state.writer.data._count < 40) {
                    self.state.writer.data._grow(ensuringCapacity: self.state.writer.data._count &+ 40)
                }
                if i > 0 {
                    self.state.writer.data._appendUnchecked(._comma)
                }
                let v = base[i]
                if _fastPath((v.bitPattern & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000) {
                    self.state.writer.writeFiniteDoubleReserved(v)
                } else {
                    do throws(CodingError.Encoding) {
                        try self._encodeNonConformingFloatInArray(at: i, value: v, enclosingFieldKey: enclosingFieldKey, isPreformattedPrefix: isPreformattedPrefix)
                    } catch {
                        caught = error
                        return
                    }
                }
                i &+= 1
            }
        }
        if let caught { throw caught }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactFloatArray(_ array: [Float], enclosingFieldKey: StaticString? = nil, isPreformattedPrefix: Bool = false) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 12 &+ 64) : 12_582_912
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        var caught: CodingError.Encoding?
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if _slowPath(self.state.writer.data._capacity &- self.state.writer.data._count < 40) {
                    self.state.writer.data._grow(ensuringCapacity: self.state.writer.data._count &+ 40)
                }
                if i > 0 {
                    self.state.writer.data._appendUnchecked(._comma)
                }
                let v = base[i]
                if _fastPath((v.bitPattern & 0x7F80_0000) != 0x7F80_0000) {
                    self.state.writer.writeFiniteFloatReserved(v)
                } else {
                    do throws(CodingError.Encoding) {
                        try self._encodeNonConformingFloatInArray(at: i, value: v, enclosingFieldKey: enclosingFieldKey, isPreformattedPrefix: isPreformattedPrefix)
                    } catch {
                        caught = error
                        return
                    }
                }
                i &+= 1
            }
        }
        if let caught { throw caught }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactUInt64Array(_ array: [UInt64]) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 8 &+ 32) : 8_388_608
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if _slowPath(self.state.writer.data._capacity &- self.state.writer.data._count < 24) {
                    self.state.writer.data._grow(ensuringCapacity: self.state.writer.data._count &+ 24)
                }
                if i > 0 {
                    self.state.writer.data._appendUnchecked(._comma)
                }
                self.state.writer._writeUInt64Reserved(base[i])
                i &+= 1
            }
        }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactInt64Array(_ array: [Int64]) throws(CodingError.Encoding) {
        var caught: CodingError.Encoding?
        array.withUnsafeBufferPointer { buf in
            do throws(CodingError.Encoding) {
                try self._encodeCompactInt64Buffer(buf)
            } catch { caught = error }
        }
        if let caught { throw caught }
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactIntArray(_ array: [Int]) throws(CodingError.Encoding) {
        #if _pointerBitWidth(_64)
        var caught: CodingError.Encoding?
        array.withUnsafeBufferPointer { buf in
            let rebounded = UnsafeBufferPointer(
                start: buf.baseAddress.map { UnsafeRawPointer($0).assumingMemoryBound(to: Int64.self) },
                count: buf.count
            )
            do throws(CodingError.Encoding) {
                try self._encodeCompactInt64Buffer(rebounded)
            } catch { caught = error }
        }
        if let caught { throw caught }
        #else
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 8 &+ 32) : 8_388_608
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if _slowPath(self.state.writer.data._capacity &- self.state.writer.data._count < 24) {
                    self.state.writer.data._grow(ensuringCapacity: self.state.writer.data._count &+ 24)
                }
                if i > 0 {
                    self.state.writer.data._appendUnchecked(._comma)
                }
                let v = Int64(base[i])
                if _fastPath(v >= 0) {
                    self.state.writer._writeUInt64Reserved(UInt64(bitPattern: v))
                } else {
                    self.state.writer.data._appendUnchecked(._minus)
                    self.state.writer._writeUInt64Reserved(0 &- UInt64(bitPattern: v))
                }
                i &+= 1
            }
        }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
        #endif
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactInt64Buffer(_ buf: UnsafeBufferPointer<Int64>) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = buf.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 8 &+ 32) : 8_388_608
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        let base = buf.baseAddress.unsafelyUnwrapped
        var i = 0
        while i < count {
            if _slowPath(state.writer.data._capacity &- state.writer.data._count < 24) {
                state.writer.data._grow(ensuringCapacity: state.writer.data._count &+ 24)
            }
            if i > 0 {
                state.writer.data._appendUnchecked(._comma)
            }
            let v = base[i]
            if _fastPath(v >= 0) {
                state.writer._writeUInt64Reserved(UInt64(bitPattern: v))
            } else {
                state.writer.data._appendUnchecked(._minus)
                state.writer._writeUInt64Reserved(0 &- UInt64(bitPattern: v))
            }
            i &+= 1
        }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactUInt32Array(_ array: [UInt32]) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 6 &+ 32) : 6_291_456
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if _slowPath(self.state.writer.data._capacity &- self.state.writer.data._count < 24) {
                    self.state.writer.data._grow(ensuringCapacity: self.state.writer.data._count &+ 24)
                }
                if i > 0 {
                    self.state.writer.data._appendUnchecked(._comma)
                }
                self.state.writer._writeUInt64Reserved(UInt64(base[i]))
                i &+= 1
            }
        }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactInt32Array(_ array: [Int32]) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 1_048_576 ? (count &* 6 &+ 32) : 6_291_456
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if _slowPath(self.state.writer.data._capacity &- self.state.writer.data._count < 24) {
                    self.state.writer.data._grow(ensuringCapacity: self.state.writer.data._count &+ 24)
                }
                if i > 0 {
                    self.state.writer.data._appendUnchecked(._comma)
                }
                let v = Int64(base[i])
                if _fastPath(v >= 0) {
                    self.state.writer._writeUInt64Reserved(UInt64(bitPattern: v))
                } else {
                    self.state.writer.data._appendUnchecked(._minus)
                    self.state.writer._writeUInt64Reserved(0 &- UInt64(bitPattern: v))
                }
                i &+= 1
            }
        }
        state.writer.data.reserveCapacity(state.writer.data._count &+ 1)
        state.writer.data._appendUnchecked(._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactStringArray(_ array: [String]) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("array")
        }
        let count = array.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbracket)
            state.writer.data._appendUnchecked(._closebracket)
            return
        }
        let est = count <= 262_144 ? (count &* 12 &+ 16) : 3_145_728
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbracket)
        array.withUnsafeBufferPointer { buf in
            let base = buf.baseAddress.unsafelyUnwrapped
            var i = 0
            while i < count {
                if i > 0 {
                    self.state.writer.write(ascii: ._comma)
                }
                self.state.writer.serializeString(base[i], checkForEscapes: true)
                i &+= 1
            }
        }
        state.writer.write(ascii: ._closebracket)
    }

    @usableFromInline
    @_lifetime(self: copy self)
    internal mutating func _encodeCompactStringStringDictionary(_ dictionary: [String: String]) throws(CodingError.Encoding) {
        guard state.depth < JSONWriter.maximumRecursionDepth else {
            throw _tooManyNestedError("dictionary")
        }
        let count = dictionary.count
        if count == 0 {
            state.writer.data.reserveCapacity(state.writer.data._count &+ 2)
            state.writer.data._appendUnchecked(._openbrace)
            state.writer.data._appendUnchecked(._closebrace)
            return
        }
        let est = count <= 131_072 ? (count &* 24 &+ 16) : 3_145_728
        state.writer.data.reserveCapacity(state.writer.data._count &+ est)
        state.writer.data._appendUnchecked(._openbrace)
        var first = true
        for (key, value) in dictionary {
            if !first {
                state.writer.write(ascii: ._comma)
            }
            first = false
            state.writer.serializeString(key, checkForEscapes: true)
            state.writer.write(ascii: ._colon)
            state.writer.serializeString(value, checkForEscapes: true)
        }
        state.writer.write(ascii: ._closebrace)
    }

    // Concrete primitive array & [String: String] overloads (zero metatype checks, zero closures).

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [Double]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactDoubleArray(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [Float]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactFloatArray(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [UInt64]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactUInt64Array(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [Int64]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactInt64Array(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [Int]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactIntArray(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [UInt32]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactUInt32Array(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [Int32]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactInt32Array(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [UInt8]) throws(CodingError.Encoding) {
        try encodeBytes(array.span.bytes)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ array: [String]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactStringArray(array)
            return
        }
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for v in array { try arrayEncoder.encode(v) }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ dictionary: [String: String]) throws(CodingError.Encoding) {
        if _fastPath(!state.writer.pretty) {
            try _encodeCompactStringStringDictionary(dictionary)
            return
        }
        try encodeDictionary { dictEncoder throws(CodingError.Encoding) in
            for (key, value) in dictionary {
                try dictEncoder.encode(key: key, value: value)
            }
        }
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
    @frozen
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
    @frozen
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
            encodedFirstKey = true
            innerEncoder.state.currentTopCodingPathNode.pointee.clearDictionaryKey()
            defer {
                innerEncoder.state.currentTopCodingPathNode.pointee.clearDictionaryKey()
            }
            try DictionaryKeyEncoder.withWrapper(&innerEncoder, closure: keyEncoder)
            
            innerEncoder.state.writer.prepareForObjectValue()
            try valueEncoder(&innerEncoder)
        }
        
        @inline(__always)
        @_alwaysEmitIntoClient
        @_lifetime(self: copy self)
        public mutating func encode(key: UTF8Span, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            try self.encode(key: key, checkForEscapes: true, valueEncoder: valueEncoder)
        }
        
        @inline(__always)
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(key: UTF8Span, checkForEscapes: Bool, valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void) throws(CodingError.Encoding) {
            try key.span.withUnsafeBufferPointer { keyBuffer throws(CodingError.Encoding) in
                innerEncoder.state.writer.writeObjectKeyBuffer(
                    keyBuffer.baseAddress,
                    count: keyBuffer.count,
                    first: !encodedFirstKey,
                    checkForEscapes: checkForEscapes
                )
                encodedFirstKey = true
                innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
                defer {
                    innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey()
                }
                try valueEncoder(&innerEncoder)
            }
        }
        
        @inlinable
        public var codingPath: CodingPath {
            innerEncoder.codingPath
        }
    }
   
    @frozen
    public struct DictionaryKeyEncoder: CommonEncoder, ~Copyable, ~Escapable {
        @usableFromInline
        var innerEncoder: JSONDirectEncoder
        
        @inlinable
        @_lifetime(copy innerEncoder)
        init(innerEncoder: consuming JSONDirectEncoder) {
            self.innerEncoder = innerEncoder
        }
        
        // NOTE: These would ideally be `Never` (keys cannot be containers), but CommonEncoder requires concrete
        // types. Encoding a container as a key is rejected by the default throwing implementations.
        public typealias ArrayEncoder = JSONDirectEncoder.ArrayEncoder
        public typealias DictionaryEncoder = JSONDirectEncoder.DictionaryEncoder
        public typealias StructEncoder = JSONDirectEncoder.StructEncoder

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeString(_ string: String) throws(CodingError.Encoding) {
            try innerEncoder.encodeString(string)
            innerEncoder.state.currentTopCodingPathNode.pointee.setOwnedDictionaryKey(string)
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encodeString(_ span: UTF8Span) throws(CodingError.Encoding) {
            try innerEncoder.encodeString(span)
            innerEncoder.state.currentTopCodingPathNode.pointee.setOwnedDictionaryKey(String(copying: span))
        }
        
        // Integer keys are written as quoted decimal strings, matching Foundation's JSONEncoder.
        @usableFromInline
        @_lifetime(self: copy self)
        internal mutating func _encodeIntegerKey<T: FixedWidthInteger>(_ value: T) {
            innerEncoder.state.writer.write(ascii: 0x22)
            value.withDecimalDescriptionUTF8Span { span in
                self.innerEncoder.state.writer.serializeSimpleStringContentsSpan(span)
                self.innerEncoder.state.currentTopCodingPathNode.pointee.setOwnedDictionaryKey(String(copying: span))
            }
            innerEncoder.state.writer.write(ascii: 0x22)
        }

        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: Int) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: Int8) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: Int16) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: Int32) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: Int64) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: Int128) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt16) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt32) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        @inlinable
        @_lifetime(self: copy self)
        public mutating func encode(_ value: UInt128) throws(CodingError.Encoding) { _encodeIntegerKey(value) }
        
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
        let staticKey = field.staticString
        if _fastPath(staticKey.hasPointerRepresentation) {
            let keyBuffer = UnsafeBufferPointer(start: staticKey.utf8Start, count: staticKey.utf8CodeUnitCount)
            innerEncoder.state.writer.writeObjectKeyBuffer(
                keyBuffer.baseAddress,
                count: keyBuffer.count,
                first: !encodedFirstKey,
                checkForEscapes: false
            )
            encodedFirstKey = true
            innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
            defer {
                innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey()
            }
            try valueEncoder(&innerEncoder)
            return
        }
        try field.withUTF8Span { span throws(CodingError.Encoding) in
            try self.encode(key: span, checkForEscapes: false, valueEncoder: valueEncoder)
        }
    }

    // MARK: - Direct Primitive Field Overloads (Item 13: Zero CodingPathNode Churn & Zero Double UTF8Span Unwrap)

    // --- JSONOptimizedEncodingField (StaticString, checkForEscapes: false) ---

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: borrowing String) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, stringValue: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Bool) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, boolValue: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int8) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int16) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int32) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int128) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int128Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt8) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt16) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt32) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt128) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint128Value: value)
        encodedFirstKey = true
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _encodeNonConformingFloatField<T: BinaryFloatingPoint>(
        _ key: StaticString,
        checkForEscapes: Bool,
        value: T
    ) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
        encodedFirstKey = true
        if key.hasPointerRepresentation {
            let keyBuffer = UnsafeBufferPointer(start: key.utf8Start, count: key.utf8CodeUnitCount)
            innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
            defer {
                innerEncoder.state.currentTopCodingPathNode.pointee.clearDictionaryKey()
            }
            try innerEncoder._encodeNonConformingFloat(value)
        } else {
            var caughtError: CodingError.Encoding?
            key.withUTF8Buffer { keyBuffer in
                innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
                defer {
                    innerEncoder.state.currentTopCodingPathNode.pointee.clearDictionaryKey()
                }
                do throws(CodingError.Encoding) {
                    try innerEncoder._encodeNonConformingFloat(value)
                } catch {
                    caughtError = error
                }
            }
            if let caughtError {
                throw caughtError
            }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Double) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000) {
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, finiteDoubleValue: value)
            encodedFirstKey = true
            return
        }
        try _encodeNonConformingFloatField(field.staticString, checkForEscapes: false, value: value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Float) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7F80_0000) != 0x7F80_0000) {
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, finiteFloatValue: value)
            encodedFirstKey = true
            return
        }
        try _encodeNonConformingFloatField(field.staticString, checkForEscapes: false, value: value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Double?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
        case .some(let v):
            try encode(field: field, value: v)
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Float?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
        case .some(let v):
            try encode(field: field, value: v)
        }
    }

    // Concrete primitive collection fields on JSONOptimizedEncodingField (tiny outlined fast paths).

    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _encodeOptimizedFieldFallback<T: JSONEncodable>(
        _ key: StaticString,
        value: T
    ) throws(CodingError.Encoding) {
        if key.hasPointerRepresentation {
            let keyBuffer = UnsafeBufferPointer(start: key.utf8Start, count: key.utf8CodeUnitCount)
            innerEncoder.state.writer.writeObjectKeyBuffer(keyBuffer.baseAddress, count: keyBuffer.count, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
            defer { innerEncoder.state.currentTopCodingPathNode.pointee.clearDictionaryKey() }
            try value.encode(to: &innerEncoder)
        } else {
            try key.withUTF8SpanForCodable { span throws(CodingError.Encoding) in
                try self.encode(key: span, checkForEscapes: false) { enc throws(CodingError.Encoding) in
                    try value.encode(to: &enc)
                }
            }
        }
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldDoubleArray(_ key: StaticString, value: [Double]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactDoubleArray(value, enclosingFieldKey: key)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldFloatArray(_ key: StaticString, value: [Float]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactFloatArray(value, enclosingFieldKey: key)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldUInt64Array(_ key: StaticString, value: [UInt64]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactUInt64Array(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldInt64Array(_ key: StaticString, value: [Int64]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactInt64Array(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldIntArray(_ key: StaticString, value: [Int]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactIntArray(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldUInt32Array(_ key: StaticString, value: [UInt32]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactUInt32Array(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldInt32Array(_ key: StaticString, value: [Int32]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactInt32Array(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldUInt8Array(_ key: StaticString, value: [UInt8]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder.encodeBytes(value.span.bytes)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldStringArray(_ key: StaticString, value: [String]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactStringArray(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodeFieldStringStringDictionary(_ key: StaticString, value: [String: String]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && key.hasPointerRepresentation && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writeObjectKeyBuffer(key.utf8Start, count: key.utf8CodeUnitCount, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
            try innerEncoder._encodeCompactStringStringDictionary(value)
            return
        }
        try _encodeOptimizedFieldFallback(key, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [Double]) throws(CodingError.Encoding) {
        try _encodeFieldDoubleArray(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [Float]) throws(CodingError.Encoding) {
        try _encodeFieldFloatArray(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [UInt64]) throws(CodingError.Encoding) {
        try _encodeFieldUInt64Array(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [UInt64]?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
            encodedFirstKey = true
        case .some(let v):
            try _encodeFieldUInt64Array(field.staticString, value: v)
        }
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [Int64]) throws(CodingError.Encoding) {
        try _encodeFieldInt64Array(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [Int]) throws(CodingError.Encoding) {
        try _encodeFieldIntArray(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [UInt32]) throws(CodingError.Encoding) {
        try _encodeFieldUInt32Array(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [Int32]) throws(CodingError.Encoding) {
        try _encodeFieldInt32Array(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [UInt8]) throws(CodingError.Encoding) {
        try _encodeFieldUInt8Array(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [String]) throws(CodingError.Encoding) {
        try _encodeFieldStringArray(field.staticString, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: [String: String]) throws(CodingError.Encoding) {
        try _encodeFieldStringStringDictionary(field.staticString, value: value)
    }

    // Optional primitive fields on JSONOptimizedEncodingField (non-throwing, skips CodingPathNode).
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: borrowing String?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, stringValue: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Bool?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, boolValue: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: Int64(v))
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int32?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: Int64(v))
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: Int64?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, int64Value: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt32?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: UInt64(v))
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some JSONOptimizedEncodingField, value: UInt64?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writeObjectFieldNil(field.staticString, first: !encodedFirstKey, checkForEscapes: false)
        case .some(let v):
            innerEncoder.state.writer.writeObjectField(field.staticString, first: !encodedFirstKey, checkForEscapes: false, uint64Value: v)
        }
        encodedFirstKey = true
    }

    // --- Explicit StaticString keys (no default on checkForEscapes to avoid literal ambiguity with String) ---

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: borrowing String) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, stringValue: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: Bool) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, boolValue: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: Int) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: Int64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, int64Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: UInt64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, uint64Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: Double) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000) {
            innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, finiteDoubleValue: value)
            encodedFirstKey = true
            return
        }
        try _encodeNonConformingFloatField(key, checkForEscapes: checkForEscapes, value: value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: StaticString, checkForEscapes: Bool, value: Float) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7F80_0000) != 0x7F80_0000) {
            innerEncoder.state.writer.writeObjectField(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes, finiteFloatValue: value)
            encodedFirstKey = true
            return
        }
        try _encodeNonConformingFloatField(key, checkForEscapes: checkForEscapes, value: value)
    }

    // --- General EncodingField / String / UTF8Span keys with non-throwing primitives ---

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: UTF8Span, checkForEscapes: Bool = true, value: borrowing String) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
        encodedFirstKey = true
        innerEncoder.state.writer.serializeString(value, checkForEscapes: true)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: UTF8Span, checkForEscapes: Bool = true, value: Bool) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
        encodedFirstKey = true
        if value { innerEncoder.state.writer.write("true") } else { innerEncoder.state.writer.write("false") }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: UTF8Span, checkForEscapes: Bool = true, value: Int) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: UTF8Span, checkForEscapes: Bool = true, value: Int64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: UTF8Span, checkForEscapes: Bool = true, value: UInt64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: checkForEscapes)
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: String, value: borrowing String) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: true)
        encodedFirstKey = true
        innerEncoder.state.writer.serializeString(value, checkForEscapes: true)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: String, value: Bool) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: true)
        encodedFirstKey = true
        if value { innerEncoder.state.writer.write("true") } else { innerEncoder.state.writer.write("false") }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: String, value: Int) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: true)
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: String, value: Int64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: true)
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(key: String, value: UInt64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writeObjectKey(key, first: !encodedFirstKey, checkForEscapes: true)
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some EncodingField, value: borrowing String) throws(CodingError.Encoding) {
        field.withUTF8Span { span in
            self.innerEncoder.state.writer.writeObjectKey(span, first: !self.encodedFirstKey, checkForEscapes: true)
        }
        encodedFirstKey = true
        innerEncoder.state.writer.serializeString(value, checkForEscapes: true)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some EncodingField, value: Bool) throws(CodingError.Encoding) {
        field.withUTF8Span { span in
            self.innerEncoder.state.writer.writeObjectKey(span, first: !self.encodedFirstKey, checkForEscapes: true)
        }
        encodedFirstKey = true
        if value { innerEncoder.state.writer.write("true") } else { innerEncoder.state.writer.write("false") }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(field: some EncodingField, value: Int) throws(CodingError.Encoding) {
        field.withUTF8Span { span in
            self.innerEncoder.state.writer.writeObjectKey(span, first: !self.encodedFirstKey, checkForEscapes: true)
        }
        encodedFirstKey = true
        innerEncoder.state.writer.writeInteger(value)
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

    // MARK: - Preformatted Compact Wire-Key Prefix Field Encoders (Wave 2M)

    @inlinable
    @inline(__always)
    @_lifetime(self: copy self)
    public mutating func _reserveCompactCapacity(_ additionalBytes: Int) {
        if _fastPath(!innerEncoder.state.writer.pretty) {
            innerEncoder.state.writer.data.reserveCapacity(innerEncoder.state.writer.data._count &+ additionalBytes)
        }
    }

    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _encodeNonConformingFloatPreformattedField<T: BinaryFloatingPoint>(
        _ prefix: StaticString,
        value: T
    ) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedKey(prefix)
        encodedFirstKey = true
        let slice = JSONWriter._rawKeySlice(fromPreformattedPrefix: prefix)
        let keyBuffer = UnsafeBufferPointer(start: slice.ptr, count: slice.count)
        innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
        defer {
            innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey()
        }
        try innerEncoder._encodeNonConformingFloat(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: borrowing String) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, stringValue: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Bool) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, boolValue: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int8) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int16) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int32) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, int64Value: Int64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, int64Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int128) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, int128Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt8) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt16) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt32) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: UInt64(value))
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt128) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedField(prefix, uint128Value: value)
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Double) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000) {
            innerEncoder.state.writer.writePreformattedField(prefix, finiteDoubleValue: value)
            encodedFirstKey = true
            return
        }
        try _encodeNonConformingFloatPreformattedField(prefix, value: value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Float) throws(CodingError.Encoding) {
        if _fastPath((value.bitPattern & 0x7F80_0000) != 0x7F80_0000) {
            innerEncoder.state.writer.writePreformattedField(prefix, finiteFloatValue: value)
            encodedFirstKey = true
            return
        }
        try _encodeNonConformingFloatPreformattedField(prefix, value: value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: borrowing String?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, stringValue: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Bool?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, boolValue: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, int64Value: Int64(v))
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int32?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, int64Value: Int64(v))
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Int64?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, int64Value: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt32?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: UInt64(v))
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: UInt64?) throws(CodingError.Encoding) {
        switch value {
        case .none: innerEncoder.state.writer.writePreformattedFieldNil(prefix)
        case .some(let v): innerEncoder.state.writer.writePreformattedField(prefix, uint64Value: v)
        }
        encodedFirstKey = true
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Double?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writePreformattedFieldNil(prefix)
            encodedFirstKey = true
        case .some(let v):
            try _encodePreformatted(prefix, value: v)
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: Float?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writePreformattedFieldNil(prefix)
            encodedFirstKey = true
        case .some(let v):
            try _encodePreformatted(prefix, value: v)
        }
    }

    // Concrete primitive collections with preformatted prefixes (outlined in NewCodable).

    @usableFromInline
    @inline(never)
    @_optimize(size)
    @_lifetime(self: copy self)
    internal mutating func _encodePreformattedFallback<T: JSONEncodable>(
        _ prefix: StaticString,
        value: T
    ) throws(CodingError.Encoding) {
        try _encodePreformatted(prefix) { enc throws(CodingError.Encoding) in
            try value.encode(to: &enc)
        }
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedDoubleArray(_ prefix: StaticString, value: [Double]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactDoubleArray(value, enclosingFieldKey: prefix, isPreformattedPrefix: true)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedFloatArray(_ prefix: StaticString, value: [Float]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactFloatArray(value, enclosingFieldKey: prefix, isPreformattedPrefix: true)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedUInt64Array(_ prefix: StaticString, value: [UInt64]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactUInt64Array(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedInt64Array(_ prefix: StaticString, value: [Int64]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactInt64Array(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedIntArray(_ prefix: StaticString, value: [Int]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactIntArray(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedUInt32Array(_ prefix: StaticString, value: [UInt32]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactUInt32Array(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedInt32Array(_ prefix: StaticString, value: [Int32]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactInt32Array(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedUInt8Array(_ prefix: StaticString, value: [UInt8]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder.encodeBytes(value.span.bytes)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedStringArray(_ prefix: StaticString, value: [String]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactStringArray(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @usableFromInline @_lifetime(self: copy self)
    internal mutating func _encodePreformattedStringStringDictionary(_ prefix: StaticString, value: [String: String]) throws(CodingError.Encoding) {
        if _fastPath(!innerEncoder.state.writer.pretty && innerEncoder.state.depth < JSONWriter.maximumRecursionDepth) {
            innerEncoder.state.writer.writePreformattedKey(prefix)
            encodedFirstKey = true
            try innerEncoder._encodeCompactStringStringDictionary(value)
            return
        }
        try _encodePreformattedFallback(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [Double]) throws(CodingError.Encoding) {
        try _encodePreformattedDoubleArray(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [Float]) throws(CodingError.Encoding) {
        try _encodePreformattedFloatArray(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [UInt64]) throws(CodingError.Encoding) {
        try _encodePreformattedUInt64Array(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [UInt64]?) throws(CodingError.Encoding) {
        switch value {
        case .none:
            innerEncoder.state.writer.writePreformattedFieldNil(prefix)
            encodedFirstKey = true
        case .some(let v):
            try _encodePreformattedUInt64Array(prefix, value: v)
        }
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [Int64]) throws(CodingError.Encoding) {
        try _encodePreformattedInt64Array(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [Int]) throws(CodingError.Encoding) {
        try _encodePreformattedIntArray(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [UInt32]) throws(CodingError.Encoding) {
        try _encodePreformattedUInt32Array(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [Int32]) throws(CodingError.Encoding) {
        try _encodePreformattedInt32Array(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [UInt8]) throws(CodingError.Encoding) {
        try _encodePreformattedUInt8Array(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [String]) throws(CodingError.Encoding) {
        try _encodePreformattedStringArray(prefix, value: value)
    }

    @inline(__always) @_alwaysEmitIntoClient @_lifetime(self: copy self)
    public mutating func _encodePreformatted(_ prefix: StaticString, value: [String: String]) throws(CodingError.Encoding) {
        try _encodePreformattedStringStringDictionary(prefix, value: value)
    }

    /// Outlined prefix-write + coding-path wrapper for nested structs, arrays, and `@CodableBy` strategies.
    @inline(never)
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted(
        _ prefix: StaticString,
        valueEncoder: (inout JSONDirectEncoder) throws(CodingError.Encoding) -> Void
    ) throws(CodingError.Encoding) {
        innerEncoder.state.writer.writePreformattedKey(prefix)
        encodedFirstKey = true
        let slice = JSONWriter._rawKeySlice(fromPreformattedPrefix: prefix)
        let keyBuffer = UnsafeBufferPointer(start: slice.ptr, count: slice.count)
        innerEncoder.state.currentTopCodingPathNode.pointee.setBorrowedDictionaryKey(keyBuffer)
        defer {
            innerEncoder.state.currentTopCodingPathNode.pointee.clearBorrowedDictionaryKey()
        }
        try valueEncoder(&innerEncoder)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted<T: JSONEncodable & ~Copyable>(
        _ prefix: StaticString,
        value: borrowing T
    ) throws(CodingError.Encoding) {
        try self._encodePreformatted(prefix) { encoder throws(CodingError.Encoding) in
            try encoder.encode(value)
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted<T: JSONEncodable & CommonEncodable & ~Copyable>(
        _ prefix: StaticString,
        value: borrowing T
    ) throws(CodingError.Encoding) {
        try self._encodePreformatted(prefix) { encoder throws(CodingError.Encoding) in
            @_transparent func asJSON<TAsJSON: JSONEncodable & ~Copyable>(_ v: borrowing TAsJSON) throws(CodingError.Encoding) {
                try encoder.encode(v)
            }
            try asJSON(value)
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted<T: CommonEncodable & ~Copyable>(
        _ prefix: StaticString,
        value: borrowing T
    ) throws(CodingError.Encoding) {
        try self._encodePreformatted(prefix) { encoder throws(CodingError.Encoding) in
            try encoder.encode(value)
        }
    }

#if !hasFeature(Embedded)
    @_disfavoredOverload
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func _encodePreformatted<T: Encodable>(
        _ prefix: StaticString,
        value: T
    ) throws(CodingError.Encoding) {
        try self._encodePreformatted(prefix) { encoder throws(CodingError.Encoding) in
            try encoder.encode(value)
        }
    }
#endif
    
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
    @frozen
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

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int64) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Int) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: UInt8) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        innerEncoder.state.writer.writeInteger(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Bool) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        if value { innerEncoder.state.writer.write("true") } else { innerEncoder.state.writer.write("false") }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: borrowing String) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        innerEncoder.state.writer.serializeString(value, checkForEscapes: true)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Double) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        if _fastPath((value.bitPattern & 0x7FF0_0000_0000_0000) != 0x7FF0_0000_0000_0000) {
            innerEncoder.state.writer.writeFiniteDouble(value)
            return
        }
        try innerEncoder._encodeNonConformingFloat(value)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode(_ value: Float) throws(CodingError.Encoding) {
        innerEncoder.state.writer.prepareForArrayElement(first: !encodedFirstValue)
        encodedFirstValue = true
        innerEncoder.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
        if _fastPath((value.bitPattern & 0x7F80_0000) != 0x7F80_0000) {
            innerEncoder.state.writer.writeFiniteFloat(value)
            return
        }
        try innerEncoder._encodeNonConformingFloat(value)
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

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray<Element: CommonEncodable>(_ array: [Element]) throws(CodingError.Encoding) {
        try encodeArray { arrayEncoder throws(CodingError.Encoding) in
            for element in array {
                try arrayEncoder.encode(element)
            }
        }
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [Double]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [Float]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [UInt64]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [Int64]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [Int]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [UInt32]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [Int32]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeArray(_ array: [String]) throws(CodingError.Encoding) {
        try self.encode(array)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeDictionary(_ dictionary: [String: String]) throws(CodingError.Encoding) {
        try self.encode(dictionary)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encodeDictionary<Key: CodingStringKeyRepresentable, Value: CommonEncodable>(_ dictionary: [Key: Value]) throws(CodingError.Encoding) {
        try encodeDictionary(elementCount: dictionary.count) { dictEncoder throws(CodingError.Encoding) in
            for (key, value) in dictionary {
                try key.withCodingStringUTF8Span { keySpan throws(CodingError.Encoding) in
                    try dictEncoder.encode(key: keySpan, value: value)
                }
            }
        }
    }
    
    @_lifetime(self: copy self)
    public mutating func encodeBytes(_ bytes: some Sequence<UInt8>, count: Int?) throws(CodingError.Encoding) {
        // NOTE: Always encodes an array of numbers; see the bytes-encoding-strategy open question on encodeBytes(_: RawSpan).
        var encodeError: CodingError.Encoding?
        let done: Void? = bytes.withContiguousStorageIfAvailable { buf in
            do throws(CodingError.Encoding) {
                try self.encodeBytes(RawSpan(_unsafeElements: buf))
            } catch {
                encodeError = error
            }
        }
        if let encodeError { throw encodeError }
        if done != nil { return }
        if let count, count > 0 {
            let (scaled, mulOverflow) = count.multipliedReportingOverflow(by: 4)
            if !mulOverflow {
                let (withBrackets, brOverflow) = scaled.addingReportingOverflow(2)
                if !brOverflow {
                    let (needed, addOverflow) = state.writer.data._count.addingReportingOverflow(withBrackets)
                    if !addOverflow {
                        state.writer.data.reserveCapacity(needed)
                    }
                }
            }
        }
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
    
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func encode<T: CommonEncodable & ~Copyable>(_ value: borrowing T) throws(CodingError.Encoding) {
        try value.encode(to: &self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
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
    @inline(__always)
    @_lifetime(self: copy self)
    private mutating func _encodeExistentialJSONEncodable<T: JSONEncodable>(_ value: T) throws(CodingError.Encoding) {
        try value.encode(to: &self)
    }

    @_disfavoredOverload
    @_lifetime(self: copy self)
    public mutating func encode<T: Encodable>(_ value: T) throws(CodingError.Encoding) {
        if let jsonEncodable = value as? any JSONEncodable {
            try _encodeExistentialJSONEncodable(jsonEncodable)
            return
        }
        do {
            let encoder = AdaptorEncoder<JSONPrimitive>(
                encoderContext: .init(userInfo: [:], options: state.options),
                lazyRootCodingPathNode: UnsafePointer(state.currentTopCodingPathNode)
            )
            defer { encoder._lazyRootCodingPathNode = nil }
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
