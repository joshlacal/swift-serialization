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

#if canImport(Darwin)
import Darwin
#elseif canImport(Bionic)
import Bionic
#elseif canImport(Glibc)
import Glibc
#elseif canImport(Musl)
import Musl
#elseif canImport(ucrt)
import ucrt
#elseif canImport(WASILibc)
import WASILibc
#endif

#if canImport(CollectionsInternal)
internal import CollectionsInternal
#elseif canImport(BasicContainers)
internal import BasicContainers
#endif

// NOTE: Embedded Swift: open question whether to avoid any `final class` internals there, since Embedded does not pay the same typed-throws overhead. No class-based internals exist in this file today.

/// Streaming UTF-8 JSON decoder backing ``NewJSONDecoder``.
///
/// - Note: **Duplicate-key policy (fork deviation from upstream `d8815e97`):**
///   The `[Key: Value]` fast paths (`decode([Key: Value].self, sizeHint:)` for both
///   `JSONDecodable` and `CommonDecodable`) keep the **first occurrence** of duplicate keys while
///   still decoding and validating subsequent duplicate values, matching ``JSONPrimitiveDecoder``,
///   Swift Foundation's `JSONDecoder`, and Petrel's iOS 18↔26 backend parity contract. Pristine
///   upstream `swiftlang/swift-serialization` (`d8815e97`) overwrote with `result[key] = value`
///   (last-occurrence-wins).
///   Field-iteration loops on ``DictionaryDecoder`` (`decodeEachField`, `decodeEachKeyAndValue`,
///   `decodeEachKey`) yield every key-value pair in wire order without deduplicating so struct and
///   custom decoders choose their own duplicate policy (first-wins, last-wins, or rejection).
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public struct JSONParserDecoder: JSONDecoderProtocol, ~Escapable {
    @usableFromInline
    internal typealias Options = NewJSONDecoder.Options
    
    // Structures with container nesting deeper than this limit are not valid.
    @usableFromInline
    internal static var maximumRecursionDepth: Int { 512 }
    
    /// Bit 62 marks Mode 1 (`withWrappingDecoder` value-skip at `preValueOffset`);
    /// bit 62 clear with `>= 0` marks Mode 2 (`withWrappingDecoderSkippingPeekedField` field-skip
    /// at `keyOpenQuoteOffset`). Because `readOffset < 2^60`, the hot loop's single
    /// `readOffset == peekedMatchOffset` compare is false for both `-1` and Mode 1 hints.
    @usableFromInline internal static var _peekFlagMode1ValueSkip: Int { 1 &<< 62 }
    @usableFromInline internal static var _peekFlagIsLeading: Int { 1 &<< 61 }
    @usableFromInline internal static var _peekOffsetMask: Int { (1 &<< 60) &- 1 }

    @usableFromInline
    internal var state: ParserState
    
    @usableFromInline
    internal var midContainer: Bool

    /// Encoded match offset for the single field cached by `DictionaryDecoder.peekField`,
    /// or `-1` when no hint is active. Stored by value (no stack pointers) so LLVM keeps
    /// everything in registers with zero stack-canary overhead.
    @usableFromInline
    internal var peekedMatchOffset: Int

    @usableFromInline
    internal var peekedJumpOffset: Int
        
    @inlinable
    @inline(__always)
    @_lifetime(copy state)
    init(
        state: ParserState,
        midContainer: Bool = false,
        peekedMatchOffset: Int = -1,
        peekedJumpOffset: Int = -1
    ) {
        self.state = state
        self.midContainer = midContainer
        self.peekedMatchOffset = peekedMatchOffset
        self.peekedJumpOffset = peekedJumpOffset
    }
    
    @inlinable
    public var codingPath: CodingPath {
        state.currentTopCodingPathNode.pointee.path
    }
    
    public typealias StructDecoder = DictionaryDecoder
    public struct DictionaryDecoder: JSONDictionaryDecoder, ~Escapable {
        public typealias FieldDecoder = JSONParserDecoder.FieldDecoder
        public typealias ValueDecoder = JSONParserDecoder
        
        @usableFromInline
        var parserState: ParserState

        /// In an inner `midContainer` decoder: encoded Mode 1 (`postColon | bit62`) or Mode 2
        /// (`keyOpenQuoteOffset`) match target, or `-1`.
        /// In an outer decoder after `peekField`: `postColonOffset | bit62`.
        @usableFromInline
        var peekedMatchOffset: Int

        /// Target offset to jump to (`valueEnd` in Mode 1, or `skipAfterOffset` in Mode 2).
        @usableFromInline
        var peekedJumpOffset: Int

        /// Set only by `peekField` on an outer decoder: `keyOpenQuoteOffset | (isLeading ? bit61 : 0)`, or `-1`.
        @usableFromInline
        var peekedKeyAndLeading: Int

        @inlinable
        @inline(__always)
        @_lifetime(copy parserState)
        init(
            parserState: ParserState,
            midContainer: Bool,
            peekedMatchOffset: Int = -1,
            peekedJumpOffset: Int = -1
        ) throws(JSONError) {
            if !midContainer {
                guard parserState.depth < JSONParserDecoder.maximumRecursionDepth else {
                    throw JSONError.tooManyNestedArraysOrDictionaries()
                }
                self.parserState = parserState
                self.parserState.depth += 1
                self.peekedMatchOffset = -1
                self.peekedJumpOffset = -1
                self.peekedKeyAndLeading = -1

                let brace = try self.parserState.reader.consumeWhitespaceAndPeek()
                try self.parserState.reader.expectBeginningOfObject(brace)
                self.parserState.reader.moveReaderIndex(forwardBy: 1) // consume open brace
            } else {
                self.parserState = parserState
                self.peekedMatchOffset = peekedMatchOffset
                self.peekedJumpOffset = peekedJumpOffset
                self.peekedKeyAndLeading = -1
            }
        }
        
        @inlinable
        public var codingPath: CodingPath {
            parserState.currentTopCodingPathNode.pointee.path
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func decodeExpectedOrderField(required: Bool, matchingClosure: (UTF8Span) -> Bool, optimizedSafeStringKey: JSONSafeStringKey?, andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
            do throws(_JSONDecodingError) {
                // The dictionary could be empty.
                var nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                if _slowPath(parserState.reader.readOffset == peekedMatchOffset) {
                    let skipTo = peekedJumpOffset
                    peekedMatchOffset = -1
                    parserState.reader.readOffset = skipTo
                    nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                }
                if nextChar == ._closebrace {
                    return !required
                }
                
                _ = try parserState.reader.expectBeginningOfObjectKey(nextChar) ^^ .jsonError
                
                let savedPosition = parserState.reader.readOffset
                parserState.reader.moveReaderIndex(forwardBy: 1) // consume open quote
                let matches: Bool
                if let key = optimizedSafeStringKey {
                    if _fastPath(key.string.hasPointerRepresentation) {
                        matches = (try parserState.reader.matchExpectedString(key.string) ^^ .jsonError) && parserState.reader.read() == ._quote
                    } else {
                        let parsed = try parserState.reader.parsedStringContentAndTrailingQuote()
                        switch parsed {
                        case .span(let span):
                            matches = key.string.withUTF8SpanForCodable { keySpan in
                                DecodingFieldUTF8SpanRawByteEquivalanceComparator(span).matchesSpan(keySpan)
                            }
                        case .string(let str, _):
                            matches = str == key.string.description
                        }
                    }
                } else {
                    let parsed = try parserState.reader.parsedStringContentAndTrailingQuote()
                    switch parsed {
                    case .span(let span):
                        matches = matchingClosure(span)
                    case .string(let str, _):
                        matches = matchingClosure(str.utf8Span)
                    }
                }
                
                guard matches else {
                    parserState.reader.readOffset = savedPosition
                    return !required
                }
                
                let sourceKeyBytes: UnsafeRawBufferPointer = parserState.reader.bytes.extracting(unchecked: savedPosition+1..<parserState.reader.readOffset-1).withUnsafeBytes{ $0 }
                
                let colon = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                try parserState.reader.expectObjectKeyValueColon(colon) ^^ .jsonError
                parserState.reader.moveReaderIndex(forwardBy: 1) // consume colon
                
                // Cheating a bit, using the StaticString parameter for the key here.
                parserState.currentTopCodingPathNode.pointee.setDictionaryKey(sourceKeyBytes)
                
                let preValueOffset = self.parserState.reader.readOffset
                var valueDecoder = JSONParserDecoder(state: self.parserState)
                valueDecoder.state.copyRelevantState(from: self.parserState)
                try valueDecoderClosure(&valueDecoder) ^^ .decodingError
                if valueDecoder.state.reader.readOffset == preValueOffset {
                    try valueDecoder.state.skipValue() ^^ .decodingError
                }
                self.parserState.copyRelevantState(from: valueDecoder.state)
                
                // NOTE: `assumesTopLevelDictionary` is not implemented (see NewJSONDecoder.Options), so EOF here is always an error. Open question: should a brace-less top-level object end at EOF?
                let next = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                switch next {
                case ._comma:
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume comma (which *could* be a trailing comma)
                    _ = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                case ._closebrace:
                    break // Wait for something else to consume brace
                default:
                    throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: next, location: parserState.reader.sourceLocation))
                }
                
                return true
            } catch {
                switch error {
                case .json(let error):
                    throw error.at(self.codingPath)
                case .decoding(let error):
                    throw error
                }
            }
        }
        
        /// Iterates every key-value pair in wire order, including duplicate keys, so struct and
        /// custom decoders decide their own duplicate-field policy (first-wins, last-wins, or
        /// rejection).
        @inlinable
        @_lifetime(self: copy self)
        public mutating func decodeEachField(_ fieldDecoderClosure: (inout FieldDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecoderClosure: (inout JSONParserDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
            
            do throws(_JSONDecodingError) {
                // The dictionary could be empty.
                let nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                if nextChar == ._closebrace {
                    return
                }
                
                // A single decoder value that will be reused for each individual sub-value.
                var valueDecoder = JSONParserDecoder(state: self.parserState)
                var foundQuote = nextChar == ._quote
                var foundCloseBrace = false
                while !foundCloseBrace {
                    guard foundQuote else {
                        guard let byte = parserState.reader.peek() else {
                            throw .json(JSONError.unexpectedEndOfFile)
                        }
                        throw .json(JSONError.unexpectedCharacter(context: "at beginning of object key", ascii: byte, location: parserState.reader.sourceLocation))
                    }
                    if _slowPath(parserState.reader.readOffset == peekedMatchOffset) {
                        let skipTo = peekedJumpOffset
                        peekedMatchOffset = -1
                        parserState.reader.readOffset = skipTo
                        switch parserState.reader.bytes._loadByteUnchecked(skipTo) {
                        case ._quote: foundQuote = true
                        case ._closebrace: foundCloseBrace = true
                        default: foundQuote = false
                        }
                        continue
                    }
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume open quote
                    
                    let keyStart = parserState.reader.readOffset
                    do {
                        let key = try parserState.reader.parsedStringContentAndTrailingQuote()
                        var fieldDecoder = FieldDecoder(string: key)
                        try fieldDecoderClosure(&fieldDecoder) ^^ .decodingError
                    }
                    let rawKeyEnd = parserState.reader.readOffset &- 1
                    
                    let colon = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    try parserState.reader.expectObjectKeyValueColon(colon) ^^ .jsonError
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume colon
                    
                    let rawKeyBuf = parserState.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                    parserState.currentTopCodingPathNode.pointee.setDictionaryKey(rawKeyBuf)
                    
                    let preValueOffset = self.parserState.reader.readOffset
                    valueDecoder.state.copyRelevantState(from: self.parserState)
                    try valueDecoderClosure(&valueDecoder) ^^ .decodingError
                    if valueDecoder.state.reader.readOffset == preValueOffset {
                        if (preValueOffset | JSONParserDecoder._peekFlagMode1ValueSkip) == peekedMatchOffset {
                            valueDecoder.state.reader.readOffset = peekedJumpOffset
                            peekedMatchOffset = -1
                        } else {
                            try valueDecoder.state.skipValue() ^^ .decodingError
                        }
                    }
                    self.parserState.copyRelevantState(from: valueDecoder.state)
                    
                    // NOTE: `assumesTopLevelDictionary` is not implemented (see NewJSONDecoder.Options), so EOF here is always an error. Open question: should a brace-less top-level object end at EOF?
                    let next = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    switch next {
                    case ._comma:
                        parserState.reader.moveReaderIndex(forwardBy: 1) // consume comma (which *could* be a trailing comma)
                        
                        switch try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError {
                        case ._quote: foundQuote = true
                        case ._closebrace: foundCloseBrace = true
                        // Anything else after a comma is not a key; previously `foundQuote`
                        // stayed true from the prior key and the stray byte was consumed as
                        // an open quote (e.g. `{"a":1,x":2}` was accepted).
                        default: foundQuote = false
                        }
                    case ._closebrace:
                        foundCloseBrace = true
                    default:
                        throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: next, location: parserState.reader.sourceLocation))
                    }
                }
            } catch {
                switch error {
                case .json(let error):
                    throw error.at(self.codingPath)
                case .decoding(let error):
                    throw error
                }
            }
        }
        
        // NOTE: decodeKey/decodeEachField/decodeEachKeyAndValue intentionally duplicate the member loop so each stays a
        // single specialised loop; open question: can a shared @inline(__always) helper match their performance?
        @inlinable
        @_lifetime(self: copy self)
        public mutating func decodeEachKeyAndValue(_ closure: (String, inout ValueDecoder) throws(CodingError.Decoding) -> Bool) throws(CodingError.Decoding) {
            do throws(_JSONDecodingError) {
                // The dictionary could be empty.
                let nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                if nextChar == ._closebrace {
                    // NOTE: Repeated "flatten" passes over one object are unsupported: a second pass that sees `}` returns here
                    // without consuming it. Open question: should a third pass be detected and rejected explicitly?
                    return
                }
                
                // A single decoder value that will be reused for each individual sub-value.
                var valueDecoder = JSONParserDecoder(state: self.parserState)
                var foundQuote = nextChar == ._quote
                var foundCloseBrace = false
                while !foundCloseBrace {
                    guard foundQuote else {
                        guard let byte = parserState.reader.peek() else {
                            throw .json(JSONError.unexpectedEndOfFile)
                        }
                        throw .json(JSONError.unexpectedCharacter(context: "at beginning of object key", ascii: byte, location: parserState.reader.sourceLocation))
                    }
                    if _slowPath(parserState.reader.readOffset == peekedMatchOffset) {
                        let skipTo = peekedJumpOffset
                        peekedMatchOffset = -1
                        parserState.reader.readOffset = skipTo
                        switch parserState.reader.bytes._loadByteUnchecked(skipTo) {
                        case ._quote: foundQuote = true
                        case ._closebrace: foundCloseBrace = true
                        default: foundQuote = false
                        }
                        continue
                    }
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume open quote
                    
                    let keyStart = parserState.reader.readOffset
                    let key: String
                    do {
                        let parsed = try parserState.reader.parsedStringContentAndTrailingQuote()
                        switch parsed {
                        case .span(let span):
                            key = String(copying: span)
                        case .string(let str, _):
                            key = str
                        }
                    }
                    let rawKeyEnd = parserState.reader.readOffset &- 1
                    
                    let colon = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    try parserState.reader.expectObjectKeyValueColon(colon) ^^ .jsonError
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume colon
                    
                    // Update coding path with the key
                    let keyBuf = parserState.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                    parserState.currentTopCodingPathNode.pointee.setDictionaryKey(keyBuf)
                    
                    let preValueOffset = self.parserState.reader.readOffset
                    valueDecoder.state.copyRelevantState(from: self.parserState)
                    let stopped = try closure(key, &valueDecoder) ^^ .decodingError
                    if valueDecoder.state.reader.readOffset == preValueOffset {
                        try valueDecoder.state.skipValue() ^^ .decodingError
                    }
                    self.parserState.copyRelevantState(from: valueDecoder.state)
                    
                    // NOTE: `assumesTopLevelDictionary` is not implemented (see NewJSONDecoder.Options), so EOF here is always an error. Open question: should a brace-less top-level object end at EOF?
                    let next = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    switch next {
                    case ._comma:
                        parserState.reader.moveReaderIndex(forwardBy: 1) // consume comma (which *could* be a trailing comma)
                        
                        switch try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError {
                        case ._quote: foundQuote = true
                        case ._closebrace: foundCloseBrace = true
                        // Anything else after a comma is not a key; previously `foundQuote`
                        // stayed true from the prior key and the stray byte was consumed as
                        // an open quote (e.g. `{"a":1,x":2}` was accepted).
                        default: foundQuote = false
                        }
                    case ._closebrace:
                        foundCloseBrace = true
                    default:
                        throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: next, location: parserState.reader.sourceLocation))
                    }
                    
                    // If stopped, exit loop by returning early, before potentially consuming a close brace. Parser should be queued up to the next quote or the close brace.
                    if stopped { return }
                }
            } catch {
                switch error {
                case .json(let error):
                    throw error.at(self.codingPath)
                case .decoding(let error):
                    throw error
                }
            }
        }
        
        @_lifetime(self: copy self)
        public mutating func decodeKeyAndValue(_ closure: (String, inout JSONParserDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
            var key: String = ""
            return try self.decodeKey { keyDecoder throws(CodingError.Decoding) in
                key = try keyDecoder.decode(String.self)
            } andValue: { valueDecoder throws(CodingError.Decoding) in
                try closure(key, &valueDecoder)
            }
        }
        
        @inlinable
        @inline(__always)
        @_lifetime(self: copy self)
        public mutating func withWrappingDecoder<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
            var decoder = JSONParserDecoder(
                state: self.parserState,
                midContainer: true,
                peekedMatchOffset: self.peekedMatchOffset,
                peekedJumpOffset: self.peekedJumpOffset
            )
            let result = try closure(&decoder)
            self.parserState.copyRelevantState(from: decoder.state)
            return result
        }

        /// Inline minified fast path resolving the byte offset immediately following the peeked
        /// field's separator (`,` or `}`), outlining pretty-printed whitespace to a cold helper.
        @inlinable
        @inline(__always)
        internal func _resolveAfterPeekedValue(from valueEnd: Int) -> Int {
            let end = self.parserState.reader.endOffset
            if _fastPath(valueEnd < end) {
                let b = self.parserState.reader.bytes._loadByteUnchecked(valueEnd)
                if _fastPath(b == ._comma) {
                    let next = valueEnd &+ 1
                    if _fastPath(next < end) {
                        let b2 = self.parserState.reader.bytes._loadByteUnchecked(next)
                        if _fastPath(b2 > ._space) {
                            return next
                        }
                    }
                } else if b == ._closebrace {
                    return valueEnd
                }
            }
            return _resolveAfterPeekedValueSlow(from: valueEnd)
        }

        @usableFromInline
        @inline(never)
        internal func _resolveAfterPeekedValueSlow(from valueEnd: Int) -> Int {
            var sepReader = self.parserState.reader
            sepReader.readOffset = valueEnd
            guard let sep = try? sepReader.consumeWhitespaceAndPeek() else {
                return -1
            }
            if sep == ._comma {
                sepReader.moveReaderIndex(forwardBy: 1)
                guard (try? sepReader.consumeWhitespaceAndPeek()) != nil else {
                    return -1
                }
                return sepReader.readOffset
            } else if sep == ._closebrace {
                return sepReader.readOffset
            }
            return -1
        }

        @inlinable
        @inline(__always)
        @_lifetime(self: copy self)
        public mutating func withWrappingDecoderSkippingPeekedField<T>(_ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
            if _fastPath(self.peekedKeyAndLeading >= 0) {
                let afterOffset = self._resolveAfterPeekedValue(from: self.peekedJumpOffset)
                if _fastPath(afterOffset >= 0) {
                    if _fastPath((self.peekedKeyAndLeading & JSONParserDecoder._peekFlagIsLeading) != 0) {
                        // Fast path ($type-first, including $type-only and trailing comma):
                        // advance directly past the validated leading field and its comma (or to `}`).
                        var decoder = JSONParserDecoder(state: self.parserState, midContainer: true)
                        decoder.state.reader.readOffset = afterOffset
                        let result = try closure(&decoder)
                        self.parserState.copyRelevantState(from: decoder.state)
                        self.peekedKeyAndLeading = -1
                        self.peekedMatchOffset = -1
                        return result
                    }
                    let keyOffset = self.peekedKeyAndLeading & JSONParserDecoder._peekOffsetMask
                    var decoder = JSONParserDecoder(
                        state: self.parserState,
                        midContainer: true,
                        peekedMatchOffset: keyOffset,
                        peekedJumpOffset: afterOffset
                    )
                    let result = try closure(&decoder)
                    self.parserState.copyRelevantState(from: decoder.state)
                    self.peekedKeyAndLeading = -1
                    self.peekedMatchOffset = -1
                    return result
                }
            }
            var decoder = JSONParserDecoder(state: self.parserState, midContainer: true)
            let result = try closure(&decoder)
            self.parserState.copyRelevantState(from: decoder.state)
            return result
        }

        /// Looks ahead in the remaining fields of the current object for `key` and, if
        /// found, decodes its value with `valueDecoderClosure`. The read cursor is always
        /// restored to where it was on entry, whether the key is found, missing, or an
        /// error is thrown, so the caller decodes the whole object afterwards as usual.
        ///
        /// - Duplicate keys: the FIRST occurrence of `key` wins. This matches the
        ///   first-match-wins behaviour of the other keyed decoding paths.
        /// - Validation contract: values of fields *before* the match are skipped with
        ///   the non-validating `fastSkipValue` (structure and string boundaries only; no
        ///   number grammar, escape, control-character or UTF-8 checks). That is only
        ///   sound because the cursor is reset and the caller MUST then re-decode the
        ///   object through a validating path, which rejects any malformed bytes that
        ///   were skipped here. Callers must not treat a successful `peekField` as proof
        ///   that the object is well-formed.
        @inlinable
        @_lifetime(self: copy self)
        public mutating func peekField<T: ~Copyable>(
            key: StaticString,
            decodeValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
        ) throws(CodingError.Decoding) -> T? {
            let savedOffset = parserState.reader.readOffset
            self.peekedKeyAndLeading = -1
            self.peekedMatchOffset = -1
            do throws(_JSONDecodingError) {
                var nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                if nextChar == ._closebrace {
                    parserState.reader.readOffset = savedOffset
                    return nil
                }

                var valueDecoder = JSONParserDecoder(state: self.parserState)
                var isFirstField = true
                while true {
                    _ = try parserState.reader.expectBeginningOfObjectKey(nextChar) ^^ .jsonError
                    let keyOpenQuoteOffset = parserState.reader.readOffset
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume open quote

                    let keyStart = parserState.reader.readOffset
                    var matched = false
                    if _fastPath(key.hasPointerRepresentation) {
                        let keyLen = key.utf8CodeUnitCount
                        if keyLen == 0 {
                            if parserState.reader.peek() == ._quote {
                                parserState.reader.moveReaderIndex(forwardBy: 1)
                                matched = true
                            }
                        } else if parserState.reader.peek() == key.utf8Start[0],
                                  try (parserState.reader.matchExpectedString(key) ^^ .jsonError),
                                  parserState.reader.peek() == ._quote
                        {
                            parserState.reader.moveReaderIndex(forwardBy: 1) // consume close quote
                            matched = true
                        }
                        if !matched {
                            parserState.reader.readOffset = keyStart
                            let stopByte = try parserState.reader.skipUTF8StringTillQuoteOrBackslash() ^^ .jsonError
                            if _fastPath(stopByte == ._quote) {
                                parserState.reader.moveReaderIndex(forwardBy: 1) // consume close quote
                            } else {
                                // Rare escaped key (e.g. "\u0024type"): decode and compare.
                                parserState.reader.readOffset = keyStart
                                let parsed = try parserState.reader.parsedStringContentAndTrailingQuote()
                                switch parsed {
                                case .span(let span):
                                    matched = span.span.withUnsafeBufferPointer { buff in
                                        guard buff.count == keyLen else { return false }
                                        guard let base = buff.baseAddress else { return keyLen == 0 }
                                        return DecodingFieldUTF8SpanRawByteEquivalanceComparator._rawBytesEqual(key.utf8Start, base, count: keyLen)
                                    }
                                case .string(let s, _):
                                    matched = (s == key.description)
                                }
                            }
                        }
                    } else {
                        let parsed = try parserState.reader.parsedStringContentAndTrailingQuote()
                        switch parsed {
                        case .span(let span):
                            matched = key.withUTF8SpanForCodable { keySpan in
                                DecodingFieldUTF8SpanRawByteEquivalanceComparator(span).matchesSpan(keySpan)
                            }
                        case .string(let s, _):
                            matched = (s == key.description)
                        }
                    }
                    let rawKeyEnd = parserState.reader.readOffset &- 1

                    let colon = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    try parserState.reader.expectObjectKeyValueColon(colon) ^^ .jsonError
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume colon

                    if matched {
                        let postColonOffset = parserState.reader.readOffset
                        let keyBuf = parserState.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                        let savedNode = parserState.currentTopCodingPathNode.pointee
                        parserState.currentTopCodingPathNode.pointee.setDictionaryKey(keyBuf)
                        valueDecoder.state.copyRelevantState(from: self.parserState)
                        _ = try? valueDecoder.state.reader.consumeWhitespaceAndPeek()
                        let firstValueByteOffset = valueDecoder.state.reader.readOffset
                        let result: T
                        do throws(CodingError.Decoding) {
                            result = try valueDecoderClosure(&valueDecoder)
                        } catch {
                            let errWithPath = error.addingIfNecessary(codingPath: self.codingPath)
                            self.parserState.currentTopCodingPathNode.pointee = savedNode
                            throw .decoding(errWithPath)
                        }
                        self.parserState.currentTopCodingPathNode.pointee = savedNode

                        let valueEnd = valueDecoder.state.reader.readOffset
                        if _fastPath(valueEnd > firstValueByteOffset && postColonOffset <= JSONParserDecoder._peekOffsetMask) {
                            self.peekedKeyAndLeading = keyOpenQuoteOffset | (isFirstField ? JSONParserDecoder._peekFlagIsLeading : 0)
                            self.peekedMatchOffset = postColonOffset | JSONParserDecoder._peekFlagMode1ValueSkip
                            self.peekedJumpOffset = valueEnd
                        }

                        self.parserState.reader.readOffset = savedOffset
                        return result
                    }

                    isFirstField = false
                    let remainingDepth = max(0, JSONParserDecoder.maximumRecursionDepth - self.parserState.depth)
                    try parserState.reader.fastSkipValue(maxDepth: remainingDepth) ^^ .jsonError

                    let sep = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    switch sep {
                    case ._comma:
                        parserState.reader.moveReaderIndex(forwardBy: 1)
                        nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                        if nextChar == ._closebrace {
                            self.parserState.reader.readOffset = savedOffset
                            return nil
                        }
                    case ._closebrace:
                        self.parserState.reader.readOffset = savedOffset
                        return nil
                    default:
                        throw .json(JSONError.unexpectedCharacter(context: "in object during peekField", ascii: sep, location: parserState.reader.sourceLocation))
                    }
                }
            } catch {
                self.parserState.reader.readOffset = savedOffset
                switch error {
                case .json(let error):
                    throw error.at(self.codingPath)
                case .decoding(let error):
                    throw error
                }
            }
        }
        
        public func prepareIntermediateValueStorage() -> JSONIntermediateKeyValueStorage {
            .init(options: self.parserState.options[])
        }
        
        @inlinable
        @_lifetime(self: copy self)
        internal mutating func _finish() throws(CodingError.Decoding) {
            // In many cases we may have already fouund the close brace. If we haven't, then we have to decode and skip value any remaining values.
            if parserState.reader.peek() != ._closebrace {
                try self.decodeEachField { _ in /* do nothing */ } andValue: { _ in /* do nothing */ }
                assert(parserState.reader.peek() == ._closebrace)
            }
            parserState.reader.moveReaderIndex(forwardBy: 1) // consume close brace
            parserState.depth -= 1
        }
    }
    
    public struct FieldDecoder: JSONFieldDecoder, ~Escapable {
        @usableFromInline
        let string: ParserState.DocumentReader.ParsedString
        
        @inlinable
        @_lifetime(copy string)
        init(string: ParserState.DocumentReader.ParsedString) {
            self.string = string
        }
        
        @_alwaysEmitIntoClient
        @inlinable
        public func decode<T: DecodingField>(_: T.Type) throws(CodingError.Decoding) -> T {
            switch string {
            case .span(let span):
                return try T.field(for: span)
            case .string(let string, _):
                return try T.field(for: string)
            }
        }
        
        @_alwaysEmitIntoClient
        public func matches(_ field: some DecodingField) -> Bool {
            switch string {
            case .span(let span):
                field.matches(span)
            case .string(let string, _):
                field.matches(string)
            }
        }
        
        // NOTE: StaticString overload exists because the generic `matches(_: some DecodingField)` did not reliably inline.
        @_alwaysEmitIntoClient
        public func matches(_ key: StaticString) -> Bool {
            switch string {
            case .span(let span):
                return key ~= DecodingFieldUTF8SpanRawByteEquivalanceComparator(span)
            case .string(let string, _):
                return key.description == string
            }
        }
    }
    
    public struct ArrayDecoder: JSONArrayDecoder, ~Escapable {
        public typealias ElementDecoder = JSONParserDecoder
        
        @usableFromInline
        var innerParser: JSONParserDecoder
        @usableFromInline
        var hasNext: Bool
        
        @inlinable
        @_lifetime(copy parserState)
        init(parserState: ParserState, midContainer: Bool) throws(JSONError) {
            self.innerParser = .init(state: parserState)
            
            if !midContainer {
                // Check depth limit before creating container
                guard parserState.depth < JSONParserDecoder.maximumRecursionDepth else {
                    throw JSONError.tooManyNestedArraysOrDictionaries()
                }
                
                self.innerParser.state.depth += 1
                try innerParser.parseArrayBeginning()
            }
            hasNext = try innerParser.prepareForArrayElement(first: true, consumingCloseBracket: false)
        }
        
        @inlinable
        public var codingPath: CodingPath {
            innerParser.codingPath
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func decodeNext<T: ~Copyable>(_ closure: (inout JSONParserDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T? {
            do throws(_JSONDecodingError) {
                guard hasNext else {
                    return nil
                }
                self.innerParser.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
                let result = try closure(&innerParser) ^^ .decodingError
                hasNext = try innerParser.prepareForArrayElement(first: false, consumingCloseBracket: false) ^^ .jsonError
                return result
            } catch {
                switch error {
                case .json(let error):
                    throw error.at(self.codingPath)
                case .decoding(let error):
                    throw error
                }
            }
        }
        
        @inlinable
        @_lifetime(self: copy self)
        public mutating func decodeEachElement(_ closure: (inout ElementDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
            // noop for empty array
            guard hasNext else { return }
            do throws(_JSONDecodingError) {
                repeat {
                    self.innerParser.state.currentTopCodingPathNode.pointee.incrementArrayIndex()
                    try closure(&innerParser) ^^ .decodingError
                } while try self.innerParser.prepareForArrayElement(first: false, consumingCloseBracket: false) ^^ .jsonError
                hasNext = false
            } catch {
                switch error {
                case .json(let error):
                    throw error.at(self.codingPath)
                case .decoding(let error):
                    throw error
                }
            }
        }
        
        @inlinable
        @_lifetime(self: copy self)
        internal mutating func _finish() throws(CodingError.Decoding) {
            while let _ = try decodeNext(BlackHoleDecodable.self) { }
            self.innerParser.finishArray()
        }
    }
    


    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeStruct<T: ~Copyable>(_ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        var dictionaryNode: InlineArray = [
            CodingPathNode.newDictionaryNode(withParent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = dictionaryNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }
        
        do throws(_JSONDecodingError) {
            var decoder: StructDecoder
            do throws(JSONError) {
                decoder = try StructDecoder(
                    parserState: self.state,
                    midContainer: self.midContainer,
                    peekedMatchOffset: self.peekedMatchOffset,
                    peekedJumpOffset: self.peekedJumpOffset
                )
            } catch { throw .json(error) }
            let result = try closure(&decoder) ^^ .decodingError
            if !midContainer {
                try decoder._finish() ^^ .decodingError
            }
            self.state.copyRelevantState(from: decoder.parserState)
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeDictionary<T: ~Copyable>(_ closure: (inout DictionaryDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        try self.decodeStruct(closure)
    }
    
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeArray<T: ~Copyable>(_ closure: (inout ArrayDecoder) throws(CodingError.Decoding) -> T) throws(CodingError.Decoding) -> T {
        var arrayNode: InlineArray = [
            CodingPathNode.newArrayNode(withParent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = arrayNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }
        
        do throws(_JSONDecodingError) {
            var decoder: ArrayDecoder
            do throws(JSONError) { decoder = try ArrayDecoder(parserState: self.state, midContainer: self.midContainer) } catch { throw .json(error) }
            let result = try closure(&decoder) ^^ .decodingError
            // Elements the closure did not consume are drained and validated by `_finish()`
            // (covered by DecoderHardeningTests.unconsumedArrayElements).
            try decoder._finish() ^^ .decodingError
            self.state.copyRelevantState(from: decoder.innerParser.state)
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    // MARK: - Enum Decoding

    /// Decodes an enum case from `{"caseName":{...}}` format using a two-phase callback pattern.
    ///
    /// Phase 1: Parses the outer `{`, reads the case name key, and calls `caseDecoder`.
    /// Phase 2: Parses the `:`, then calls `valueDecoder` with a struct decoder for the
    /// associated values (which may be empty `{}`).
    @_lifetime(self: copy self)
    public mutating func decodeEnumCase<T: ~Copyable>(
        _ caseDecoder: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
        associatedValues valueDecoder: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        // Check depth limit before creating container
        guard state.depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation).at(self.codingPath)
        }

        // Set up coding path node for the enum wrapper dictionary
        var outerDictionaryNode: InlineArray = [
            CodingPathNode.newDictionaryNode(withParent: state.currentTopCodingPathNode)
        ]
        var outerNodeSpan = outerDictionaryNode.mutableSpan
        state.currentTopCodingPathNode = outerNodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(outerNodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }

        state.depth += 1
        defer { state.depth -= 1 }

        do throws(_JSONDecodingError) {
            // Parse opening brace
            let openBrace = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            guard openBrace == ._openbrace else {
                throw .json(JSONError.unexpectedCharacter(context: "expecting enum object", ascii: openBrace, location: state.reader.sourceLocation))
            }
            state.reader.moveReaderIndex(forwardBy: 1)

            // Parse the case name (key)
            let openQuote = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            guard openQuote == ._quote else {
                throw .json(JSONError.unexpectedCharacter(context: "expecting enum case name", ascii: openQuote, location: state.reader.sourceLocation))
            }
            state.reader.moveReaderIndex(forwardBy: 1)

            let caseName = try state.reader.parsedStringContentAndTrailingQuote()

            // Update coding path with case name
            state.currentTopCodingPathNode.pointee.setDictionaryKey(caseName.buffer)

            // Phase 1: decode the case field
            var fieldDecoder = FieldDecoder(string: caseName)
            try caseDecoder(&fieldDecoder) ^^ .decodingError

            // Parse colon
            let colon = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            guard colon == ._colon else {
                throw .json(JSONError.unexpectedCharacter(context: "after enum case name", ascii: colon, location: state.reader.sourceLocation))
            }
            state.reader.moveReaderIndex(forwardBy: 1)

            // Phase 2: decode associated values via struct decoder
            var innerDecoder: StructDecoder
            do throws(JSONError) { innerDecoder = try StructDecoder(parserState: state, midContainer: false) } catch { throw .json(error) }
            let result = try valueDecoder(&innerDecoder) ^^ .decodingError
            try innerDecoder._finish() ^^ .decodingError

            state.copyRelevantState(from: innerDecoder.parserState)

            // Parse closing brace of outer object
            let next = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            let foundCloseBrace: Bool
            switch next {
            case ._comma:
                state.reader.moveReaderIndex(forwardBy: 1)
                foundCloseBrace = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError == ._closebrace
            case ._closebrace:
                foundCloseBrace = true
            default:
                foundCloseBrace = false
            }

            guard foundCloseBrace else {
                throw .json(JSONError.unexpectedCharacter(context: "after enum object", ascii: next, location: state.reader.sourceLocation))
            }
            state.reader.moveReaderIndex(forwardBy: 1)

            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    internal mutating func parseDictionaryBeginning() throws(JSONError) {
        let byte = try state.reader.consumeWhitespaceAndPeek()
        try state.reader.expectBeginningOfObject(byte)
        state.reader.moveReaderIndex(forwardBy: 1) // Consume open brace.
    }
    
    @inlinable
    @_lifetime(self: copy self)
    internal mutating func prepareForDictKey(first: Bool) throws(JSONError) -> Bool {
        let byte = try state.reader.consumeWhitespaceAndPeek()
        switch (first, byte) {
        case (_, ._closebrace):
            state.reader.moveReaderIndex(forwardBy: 1) // Consume close brace.
            return false
        case (false, ._comma):
            state.reader.moveReaderIndex(forwardBy: 1) // Consume comma.
            let nextChar = try state.reader.consumeWhitespaceAndPeek()
            if try state.reader.expectBeginningOfObjectKey(nextChar, orEndOfObjectAfterTrailingQuote: true) == false {
                state.reader.moveReaderIndex(forwardBy: 1) // Consume close brace.
                return false
            }
            fallthrough // to quote
        case (true, ._quote):
            state.reader.moveReaderIndex(forwardBy: 1) // Consume quote.
            return true
        default:
            throw .unexpectedCharacter(context: "in object", ascii: byte, location: state.reader.sourceLocation)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    internal mutating func prepareForDictValue() throws(JSONError) {
        let colon = try state.reader.consumeWhitespaceAndPeek()
        try state.reader.expectObjectKeyValueColon(colon)
        state.reader.moveReaderIndex(forwardBy: 1) // consume colon
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode<Key: CodingStringKeyRepresentable, Value: JSONDecodable>(_: [Key:Value].Type, sizeHint: Int = 0) throws(CodingError.Decoding) -> [Key:Value] {
        guard state.depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation).at(self.codingPath)
        }
        state.depth += 1
        defer { state.depth -= 1 }

        var dictionaryNode: InlineArray = [
            CodingPathNode.newDictionaryNode(withParent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = dictionaryNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }

        do throws(_JSONDecodingError) {
            try parseDictionaryBeginning() ^^ .jsonError
            
            guard try prepareForDictKey(first: true) ^^ .jsonError else {
                return [:]
            }
            
            var result = [Key:Value]()
            if sizeHint > 0 {
                result.reserveCapacity(sizeHint)
            }
            
            repeat {
                let keyStart = state.reader.readOffset
                let parsed = try state.reader.parsedStringContentAndTrailingQuote()
                let rawKeyEnd = state.reader.readOffset &- 1
                let rawKeyBuf = state.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                state.currentTopCodingPathNode.pointee.setDictionaryKey(rawKeyBuf)
                let key = switch parsed {
                case .span(let span):
                    try Key.codingStringKeyVisitor.visitUTF8Bytes(span) ^^ .decodingError
                case .string(let string, _):
                    try Key.codingStringKeyVisitor.visitString(string) ^^ .decodingError
                }
                try prepareForDictValue() ^^ .jsonError
                let value = try self.decode(Value.self) ^^ .decodingError
                // Fork policy (vs. upstream d8815e97 last-wins `result[key] = value`):
                // keep the first occurrence after decoding/validating duplicate values.
                if result.index(forKey: key) == nil {
                    result[key] = value
                }
            } while try prepareForDictKey(first: false) ^^ .jsonError
            
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    internal mutating func parseArrayBeginning() throws(JSONError) {
        let byte = try state.reader.consumeWhitespaceAndPeek()
        try state.reader.expectBeginningOfArray(byte)
        state.reader.moveReaderIndex(forwardBy: 1) // Consume open bracket.
    }
    
    @inlinable
    @_lifetime(self: copy self)
    internal mutating func prepareForArrayElement(first: Bool, consumingCloseBracket: Bool = true) throws(JSONError) -> Bool {
        let byte = try state.reader.consumeWhitespaceAndPeek()
        switch (first, byte) {
        case (_, ._closebracket):
            if consumingCloseBracket {
                state.reader.moveReaderIndex(forwardBy: 1) // Consume close bracket
            }
            return false
        case (false, ._comma):
            state.reader.moveReaderIndex(forwardBy: 1) // Consume comma
            if try state.reader.consumeWhitespaceAndPeek() == ._closebracket {
                if consumingCloseBracket {
                    state.reader.moveReaderIndex(forwardBy: 1) // Consume close bracket
                }
                return false
            }
            return true
        case (true, _):
            return true
        default:
            throw .unexpectedCharacter(context: "in array", ascii: byte, location: state.reader.sourceLocation)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    internal mutating func finishArray() {
        assert(state.reader.peek() == ._closebracket)
        state.reader.moveReaderIndex(forwardBy: 1) // Consume close bracket
        state.depth -= 1
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode<Element: JSONDecodable>(_: [Element].Type, sizeHint: Int = 0) throws(CodingError.Decoding) -> [Element] {
        guard state.depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation).at(self.codingPath)
        }
        state.depth += 1
        defer { state.depth -= 1 }

        var arrayNode: InlineArray = [
            CodingPathNode.array(-1, parent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = arrayNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }

        do throws(_JSONDecodingError) {
            try parseArrayBeginning() ^^ .jsonError
            
            guard try prepareForArrayElement(first: true) ^^ .jsonError else {
                return []
            }
            
            var result = [Element]()
            if sizeHint > 0 {
                result.reserveCapacity(sizeHint)
            }
            
            repeat {
                state.currentTopCodingPathNode.pointee.incrementArrayIndex()
                
                let value = try self.decode(Element.self) ^^ .decodingError
                result.append(value)
            } while try prepareForArrayElement(first: false) ^^ .jsonError
            
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode<Element: JSONDecodableWithContext>(_: [Element].Type, context: inout Element.JSONDecodingContext, sizeHint: Int = 0) throws(CodingError.Decoding) -> [Element] {
        guard state.depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation).at(self.codingPath)
        }
        state.depth += 1
        defer { state.depth -= 1 }

        var arrayNode: InlineArray = [
            CodingPathNode.array(-1, parent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = arrayNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }

        do throws(_JSONDecodingError) {
            try parseArrayBeginning() ^^ .jsonError
            
            guard try prepareForArrayElement(first: true) ^^ .jsonError else {
                return []
            }
            
            var result = [Element]()
            if sizeHint > 0 {
                result.reserveCapacity(sizeHint)
            }
            
            repeat {
                state.currentTopCodingPathNode.pointee.incrementArrayIndex()
                
                let value = try Element.decode(from: &self, context: &context) ^^ .decodingError
                result.append(value)
            } while try prepareForArrayElement(first: false) ^^ .jsonError
            
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func _finishDecode() throws(CodingError.Decoding) {
        do throws(JSONError) {
            if let nonWhitespace = try state.reader.consumeWhitespaceAndPeek(allowingEOF: true) {
                throw JSONError.unexpectedCharacter(context: "after top-level values", ascii: nonWhitespace, location: state.reader.sourceLocation)
            }
        } catch {
            throw error.at(.init([]))
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder {
    /// Decodes a `JSONDecodable` value via its concrete `JSONParserDecoder` entry point,
    /// allowing models defined in other modules to specialize once in their defining module
    /// without `@inlinable`.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func decode<T: JSONDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self)
    }

    /// Decodes a `JSONDecodable` value using return-type inference via its concrete
    /// `JSONParserDecoder` entry point.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func decode<T: JSONDecodable & ~Copyable>() throws(CodingError.Decoding) -> T {
        try T.decode(from: &self)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_: Bool.Type) throws(CodingError.Decoding) -> Bool {
        do throws(_JSONDecodingError) {
            let byte = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            switch byte {
            case UInt8(ascii: "f"), UInt8(ascii: "t"):
                return try state.reader.readBool() ^^ .jsonError
            default:
                throw .decoding(state.decodingError(expectedTypeDescription: "boolean"))
            }
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Int.Type) throws(CodingError.Decoding) -> Int {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Int8.Type) throws(CodingError.Decoding) -> Int8 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Int16.Type) throws(CodingError.Decoding) -> Int16 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Int32.Type) throws(CodingError.Decoding) -> Int32 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Int64.Type) throws(CodingError.Decoding) -> Int64 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Int128.Type) throws(CodingError.Decoding) -> Int128 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: UInt.Type) throws(CodingError.Decoding) -> UInt {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: UInt8.Type) throws(CodingError.Decoding) -> UInt8 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: UInt16.Type) throws(CodingError.Decoding) -> UInt16 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: UInt32.Type) throws(CodingError.Decoding) -> UInt32 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: UInt64.Type) throws(CodingError.Decoding) -> UInt64 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: UInt128.Type) throws(CodingError.Decoding) -> UInt128 {
        do {
            try state.reader.consumeWhitespaceAndPeek()
        } catch {
            throw error.at(self.codingPath)
        }
        return try state.decode(hint)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Float.Type) throws(CodingError.Decoding) -> Float {
        do throws(_JSONDecodingError) {
            _ = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            return try state.decode(hint) ^^ .decodingError
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_ hint: Double.Type) throws(CodingError.Decoding) -> Double {
        do throws(_JSONDecodingError) {
            _ = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            return try state.decode(hint) ^^ .decodingError
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode(_: String.Type) throws(CodingError.Decoding) -> String {
        do throws(_JSONDecodingError) {
            let byte = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            switch byte {
            case ._quote:
                state.reader.moveReaderIndex(forwardBy: 1) // consume start quote.
                let startIndex = state.reader.readOffset
                let (stopByte, isASCII) = try state.reader.skipUTF8StringTillQuoteOrBackslashOrInvalidCharacterTrackingASCII() ^^ .jsonError
                if _fastPath(stopByte == ._quote) {
                    let contentEnd = state.reader.readOffset
                    state.reader.moveReaderIndex(forwardBy: 1)
                    let subspan = state.reader.bytes.extracting(unchecked: startIndex..<contentEnd)
                    if _fastPath(isASCII) {
                        return String(copying: UTF8Span(unchecked: .init(_bytes: subspan), isKnownASCII: true))
                    }
                    if state.reader.utf8Validated {
                        return String(copying: UTF8Span(unchecked: .init(_bytes: subspan), isKnownASCII: false))
                    }
                    guard let str = String._tryFromUTF8(subspan) else {
                        throw .json(.cannotConvertInputStringDataToUTF8(location: .countingLinesAndColumns(upTo: startIndex, in: state.reader.bytes)))
                    }
                    return str
                }
                var out = ""
                do throws(JSONError) {
                    _ = try state.reader._slowpath_parseStringAfterFirstStop(
                        startIndex: startIndex,
                        stopByte: stopByte,
                        firstChunkIsASCII: isASCII,
                        output: &out
                    )
                } catch {
                    throw .json(error)
                }
                return out
            default:
                throw .decoding(state.decodingError(expectedTypeDescription: "string"))
            }
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeString<V: DecodingStringVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue {
        do throws(_JSONDecodingError) {
            let byte = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            switch byte {
            case ._quote:
                state.reader.moveReaderIndex(forwardBy: 1) // consume start quote.
                let parsed = try state.reader.parsedStringContentAndTrailingQuote()
                switch parsed {
                case .span(let span):
                    return try visitor.visitUTF8Bytes(span) ^^ .decodingError
                case .string(let string, _):
                    return try visitor.visitString(string) ^^ .decodingError
                }
            default:
                throw .decoding(state.decodingError(expectedTypeDescription: "string"))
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
    
    @_lifetime(self: copy self)
    public mutating func decodeNumber() throws(CodingError.Decoding) -> JSONPrimitive.Number {
        do throws(_JSONDecodingError) {
            _ = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            let start = state.reader.readOffset
            let (_, containsExponent) = state.reader.skipNumber()
            let end = state.reader.readOffset
            guard end > start else {
                throw .decoding(state.decodingError(expectedTypeDescription: "number"))
            }
            try state.reader.validateSkippedNumber(from: start, to: end, containsExponent: containsExponent) ^^ .jsonError
            let span = state.reader.bytes.extracting(unchecked: start..<end)
            let utf8Span = UTF8Span(unchecked: .init(_bytes: span), isKnownASCII: true)
            return .init(extendedPrecisionRepresentation: String(copying: utf8Span))
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeNil() throws(CodingError.Decoding) -> Bool {
        do {
            let byte = try state.reader.consumeWhitespaceAndPeek()
            switch byte {
            case UInt8(ascii: "n"):
                return try state.reader.matchExpectedString("null")
            default:
                return false
            }
        } catch {
            throw error.at(self.codingPath)
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeOptional(_ closure: (inout Self) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
        if try self.decodeNil() {
            return
        }
        try closure(&self)
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func decodeAny<V: JSONDecodingVisitor & ~Copyable & ~Escapable>(_ visitor: borrowing V) throws(CodingError.Decoding) -> V.DecodedValue {
        if midContainer {
            return try self.decodeStruct { dictDecoder throws(CodingError.Decoding) in
                try visitor.visit(decoder: &dictDecoder)
            }
        }
        do throws(_JSONDecodingError) {
            let byte = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            let result: V.DecodedValue
            switch byte {
            case ._quote:
                result = try self.decodeString(visitor) ^^ .decodingError
            case ._openbrace:
                result = try self.decodeDictionary { dictDecoder throws(CodingError.Decoding) in
                    try visitor.visit(decoder: &dictDecoder)
                } ^^ .decodingError
            case ._openbracket:
                result = try self.decodeArray { seqDecoder throws(CodingError.Decoding) in
                    try visitor.visit(decoder: &seqDecoder)
                } ^^ .decodingError
            case UInt8(ascii: "f"), UInt8(ascii: "t"):
                let bool = try state.reader.readBool() ^^ .jsonError
                result = try visitor.visit(bool) ^^ .decodingError
            case UInt8(ascii: "n"):
                try state.reader.readNull() ^^ .jsonError
                result = try visitor.visitNone() ^^ .decodingError
            case UInt8(ascii: "-"):
                result = try state.decodeUnhintedNumber(visitor, isNegative: true) ^^ .decodingError
            case _asciiNumbers:
                result = try state.decodeUnhintedNumber(visitor, isNegative: false) ^^ .decodingError
            default:
                // Whitespace cannot reach here (consumeWhitespaceAndPeek skips it); any other
                // byte is not a valid start of a JSON value.
                throw .json(JSONError.unexpectedCharacter(ascii: byte, location: state.reader.sourceLocation))
            }
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    @_lifetime(self: copy self)
    public mutating func decodeJSONPrimitive() throws(CodingError.Decoding) -> JSONPrimitive {
        if midContainer {
            return try self.decodeStruct { structDecoder throws(CodingError.Decoding) in
                try JSONElementVisitor().visit(decoder: &structDecoder)
            }
        }
        return try decodeAny(JSONElementVisitor())
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func withRawJSONBytes<T: ~Copyable>(
        _ body: (Span<UInt8>) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        do throws(_JSONDecodingError) {
            if midContainer {
                let remainingDepth = max(1, Self.maximumRecursionDepth - self.state.depth + 1)
                let beforeStart = self.state.reader.readOffset
                _ = try self.state.reader.validateAndSkipRestOfObjectLeavingCloseBrace(
                    maxDepth: remainingDepth,
                    allowTrailingCommas: false
                ) ^^ .jsonError
                let closeBraceOffset = self.state.reader.readOffset
                if beforeStart > 0 && self.state.reader.bytes._loadByteUnchecked(beforeStart &- 1) == ._openbrace {
                    let start = beforeStart &- 1
                    let rawSpan = self.state.reader.bytes.extracting(unchecked: start..<(closeBraceOffset &+ 1))
                    let byteSpan = Span<UInt8>(_bytes: rawSpan)
                    return try body(byteSpan) ^^ .decodingError
                } else {
                    // Fallback if fields were already partially consumed before `withWrappingDecoder`:
                    // synthesize `{` + remaining object bytes + `}` while leaving readOffset AT `}`.
                    let innerSpan = self.state.reader.bytes.extracting(unchecked: beforeStart..<(closeBraceOffset &+ 1))
                    var assembled = [UInt8]()
                    assembled.reserveCapacity(innerSpan.byteCount &+ 1)
                    assembled.append(._openbrace)
                    innerSpan.withUnsafeBytes { buf in
                        assembled.append(contentsOf: buf)
                    }
                    return try body(assembled.span) ^^ .decodingError
                }
            } else {
                let remainingDepth = max(0, Self.maximumRecursionDepth - self.state.depth)
                _ = try self.state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                let start = self.state.reader.readOffset
                _ = try self.state.reader.validateAndSkipValue(
                    maxDepth: remainingDepth,
                    allowTrailingCommas: false
                ) ^^ .jsonError
                let end = self.state.reader.readOffset
                let rawSpan = self.state.reader.bytes.extracting(unchecked: start..<end)
                let byteSpan = Span<UInt8>(_bytes: rawSpan)
                return try body(byteSpan) ^^ .decodingError
            }
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }

    @inlinable
    @_lifetime(self: copy self)
    public mutating func tryDecode<T: ~Copyable>(
        _ closure: (inout Self) throws(CodingError.Decoding) -> T
    ) -> Result<T, CodingError.Decoding> {
        let savedOffset = self.state.reader.readOffset
        let savedDepth = self.state.depth
        let savedMidContainer = self.midContainer
        let savedPeekedMatchOffset = self.peekedMatchOffset
        let savedPeekedJumpOffset = self.peekedJumpOffset
        let savedNodePtr = self.state.currentTopCodingPathNode
        let savedNode = savedNodePtr.pointee
        do {
            return .success(try closure(&self))
        } catch {
            self.state.reader.readOffset = savedOffset
            self.state.depth = savedDepth
            self.midContainer = savedMidContainer
            self.peekedMatchOffset = savedPeekedMatchOffset
            self.peekedJumpOffset = savedPeekedJumpOffset
            self.state.currentTopCodingPathNode = savedNodePtr
            savedNodePtr.pointee = savedNode
            return .failure(error)
        }
    }

#if !hasFeature(Embedded)
    @_disfavoredOverload
    @_lifetime(self: copy self)
    public mutating func decode<T: Decodable>(_ t: T.Type) throws(CodingError.Decoding) -> T {
        // First decode into a JSONPrimitive
        let jsonValue = try self.decodeJSONPrimitive()
        
        // Create an AdaptorDecoder with the JSONPrimitive
        let decoder = AdaptorDecoder(
            value: jsonValue,
            decoderContext: JSONPrimitive.DecoderContext(
                userInfo: [:], // JSONParserDecoder doesn't currently track userInfo
                options: self.state.options[]
            ),
            codingPath: self.codingPath.toCodingKeys()
        )
        
        do {
            return try T(from: decoder)
        } catch let codingError as CodingError.Decoding {
            throw codingError
        } catch {
            throw CodingError.dataCorrupted(at: self.codingPath, debugDescription: String(describing: error))
        }
    }
#endif
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder {
    private struct JSONElementVisitor: JSONDecodingVisitor {
        typealias DecodedValue = JSONPrimitive

        func visit(decoder: inout some JSONArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> JSONPrimitive {
            var array = [JSONPrimitive]()
            try decoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
                let element = try elementDecoder.decodeJSONPrimitive()
                array.append(element)
            }
            return .array(array)
        }
        
        func visit(decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> JSONPrimitive {
            var elements = [(key: String, value: JSONPrimitive)]()
            try decoder.decodeEachKeyAndValue { key, valueDecoder throws(CodingError.Decoding) in
                elements.append((key: key, value: try valueDecoder.decodeJSONPrimitive()))
            }
            return .dictionary(elements)
        }
        
        var prefersArbitraryPrecisionNumbers: Bool { true }
        
        func visitArbitraryPrecisionNumber(_ span: UTF8Span) throws(CodingError.Decoding) -> JSONPrimitive {
            .number(.init(extendedPrecisionRepresentation: String(copying: span)))
        }
        
        func visitArbitraryPrecisionNumber(_ string: String) throws(CodingError.Decoding) -> JSONPrimitive {
            .number(.init(extendedPrecisionRepresentation: string))
        }
        
        func visitNone() throws(CodingError.Decoding) -> JSONPrimitive {
            .null
        }
        
        func visit(_ bool: Bool) throws(CodingError.Decoding) -> JSONPrimitive {
            .bool(bool)
        }
        
        func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> DecodedValue {
            return .string(String(copying: buffer))
        }
        
        func visitString(_ string: String) throws(CodingError.Decoding) -> DecodedValue {
            .string(string)
        }
    }
}

// CodingPathNode

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension UnsafeMutablePointer<JSONParserDecoder.CodingPathNode> {
    @inlinable
    @inline(__always)
    mutating func unwindToParent() {
        switch self.pointee {
        // Invariant: every unwind is paired with a prior push of an array/dictionary node by
        // this module; callers cannot construct an unbalanced path from input.
        case .root: fatalError("Can't unwind coding path past root")
        case .array(_, parent: let ptr): self = ptr
        case .dictionary(_, parent: let ptr): self = ptr
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder {
    // Note: This is a distinct type from JSONParserEncoder.CodingPathNode, because we track dictionary strings as, eventually, RawSpans instead of Strings (ideally) or UTF8Spans. The interpretation of the bytes is also different.
    @usableFromInline
    enum CodingPathNode {
        case root
        case array(Int, parent: UnsafeMutablePointer<CodingPathNode>)
        // NOTE: If CodingPathNode can become ~Escapable, `.dictionary` could hold the key bytes as a borrowed span and avoid
        // retain/release when materialising coding paths. Blocked on language support.
        case dictionary(UnsafeRawBufferPointer, parent: UnsafeMutablePointer<CodingPathNode>)
        // We could consider a "simpleDictionaryKey" case that tracks our knowledge of whether the string had escapes or not. However optimizing the CPU time of constructing the coding path is not paramount right now.
        
        @inlinable
        @inline(__always)
        static func newDictionaryNode(withParent parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            .dictionary(UnsafeRawBufferPointer(_empty: ()), parent: parent)
        }
        
        @inlinable
        @inline(__always)
        static func newArrayNode(withParent parent: UnsafeMutablePointer<CodingPathNode>) -> Self {
            .array(-1, parent: parent)
        }
        
        @inlinable
        @inline(__always)
        mutating func setDictionaryKey(_ key: UnsafeRawBufferPointer) {
            guard case .dictionary(_, let parent) = self else {
                // Invariant: only called on a node this module just created with newDictionaryNode.
                preconditionFailure("Wrong node type")
            }
            self = .dictionary(key, parent: parent)
        }
        
        @inlinable
        @inline(__always)
        mutating func incrementArrayIndex() {
            guard case .array(let idx, let parent) = self else {
                // Invariant: only called on a node this module just created with newArrayNode.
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
                var components = parentPtr.pointee.pathComponents
                if buffer.baseAddress != nil {
                    components.append(.stringKey(Self.decodedDictionaryKey(buffer)))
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

        static func decodedDictionaryKey(_ buffer: UnsafeRawBufferPointer) -> String {
            guard buffer.contains(._backslash) else {
                return String(decoding: buffer, as: UTF8.self)
            }

            // The stored contents exclude the closing quote required by the string parser.
            var source = UniqueArray<UInt8>()
            source.append(copying: buffer)
            source.append(._quote)
            var reader = ParserState.DocumentReader(bytes: source.span.bytes)
            do {
                let parsed = try reader.parsedStringContentAndTrailingQuote()
                if reader.isEOF, case .string(let key, _) = parsed {
                    return key
                }
            } catch {
                // Optimized field matching can bypass validation. Preserve its raw diagnostic key on failure.
            }
            return String(decoding: buffer, as: UTF8.self)
        }
        
        @usableFromInline
        var path: CodingPath {
            .init(self.pathComponents)
        }
    }
}

// CommonCodable

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder: CommonDecoder {
    /// Convenience: decode a JSONDecodable & CommonDecodable type using the JSONDecodable implementation.
    @inline(__always)
    @_alwaysEmitIntoClient
    @_lifetime(self: copy self)
    public mutating func decode<T: JSONDecodable & CommonDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        @_transparent func asJSON<TAsJSON: JSONDecodable & ~Copyable>(_ type: TAsJSON.Type) throws(CodingError.Decoding) -> TAsJSON {
            try decode(TAsJSON.self)
        }
        return try asJSON(type)
    }
    
    @_lifetime(self: copy self)
    public mutating func decode<T: CommonDecodable>(_ t: T.Type) throws(CodingError.Decoding) -> T where T: Copyable {
        try T.decode(from: &self)
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode<Key: CodingStringKeyRepresentable, Value: CommonDecodable>(_: [Key:Value].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Key:Value] {
        guard state.depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation).at(self.codingPath)
        }
        state.depth += 1
        defer { state.depth -= 1 }

        var dictionaryNode: InlineArray = [
            CodingPathNode.newDictionaryNode(withParent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = dictionaryNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }

        do throws(_JSONDecodingError) {
            try parseDictionaryBeginning() ^^ .jsonError
            
            guard try prepareForDictKey(first: true) ^^ .jsonError else {
                return [:]
            }
            
            var result = [Key:Value]()
            if sizeHint > 0 {
                result.reserveCapacity(sizeHint)
            }
            
            repeat {
                let keyStart = state.reader.readOffset
                let parsed = try state.reader.parsedStringContentAndTrailingQuote()
                let rawKeyEnd = state.reader.readOffset &- 1
                let rawKeyBuf = state.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                state.currentTopCodingPathNode.pointee.setDictionaryKey(rawKeyBuf)
                let key = switch parsed {
                case .span(let span):
                    try Key.codingStringKeyVisitor.visitUTF8Bytes(span) ^^ .decodingError
                case .string(let string, _):
                    try Key.codingStringKeyVisitor.visitString(string) ^^ .decodingError
                }
                try prepareForDictValue() ^^ .jsonError
                let value = try self.decode(Value.self) ^^ .decodingError
                // Fork policy (vs. upstream d8815e97 last-wins `result[key] = value`):
                // keep the first occurrence after decoding/validating duplicate values.
                if result.index(forKey: key) == nil {
                    result[key] = value
                }
            } while try prepareForDictKey(first: false) ^^ .jsonError
            
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }
    
    @inlinable
    @_lifetime(self: copy self)
    public mutating func decode<Element: CommonDecodable>(_: [Element].Type, sizeHint: Int) throws(CodingError.Decoding) -> [Element] {
        guard state.depth < Self.maximumRecursionDepth else {
            throw JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation).at(self.codingPath)
        }
        state.depth += 1
        defer { state.depth -= 1 }

        var arrayNode: InlineArray = [
            CodingPathNode.array(-1, parent: state.currentTopCodingPathNode)
        ]
        var nodeSpan = arrayNode.mutableSpan
        state.currentTopCodingPathNode = nodeSpan.withUnsafeMutableBufferPointer {
            $0.baseAddress!
        }
        defer {
            withExtendedLifetime(nodeSpan) {
                state.currentTopCodingPathNode.unwindToParent()
            }
        }

        do throws(_JSONDecodingError) {
            try parseArrayBeginning() ^^ .jsonError
            
            guard try prepareForArrayElement(first: true) ^^ .jsonError else {
                return []
            }
            
            var result = [Element]()
            if sizeHint > 0 {
                result.reserveCapacity(sizeHint)
            }
            
            repeat {
                state.currentTopCodingPathNode.pointee.incrementArrayIndex()
                
                let value = try self.decode(Element.self) ^^ .decodingError
                result.append(value)
            } while try prepareForArrayElement(first: false) ^^ .jsonError
            
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }

    internal
    struct JSONBytesArrayIterator: DecodingBytesIterator, ~Copyable, ~Escapable {
        var state: ParserState
        var first = true
        var foundCloseBracket = false

        @_lifetime(copy incomingState)
        init(state incomingState: ParserState) {
            state = incomingState
        }
        
        @_lifetime(self: copy self)
        mutating func finish() throws(CodingError.Decoding) {
            // If the visitor stopped early, drain (and validate) the remaining elements so
            // the reader ends up just past the close bracket. Malformed or non-byte
            // elements surface as thrown decoding errors.
            while !foundCloseBracket {
                _ = try self.next()
            }
            state.reader.moveReaderIndex(forwardBy: 1) // Consume close bracket.
        }
        
        @_lifetime(self: copy self)
        mutating func next() throws(CodingError.Decoding) -> UInt8? {
            do throws(JSONError) {
                guard !foundCloseBracket else { return nil }
                
                switch try state.reader.consumeWhitespaceAndPeek() {
                case ._closebracket:
                    foundCloseBracket = true
                    return nil
                case ._comma where first == false:
                    state.reader.moveReaderIndex(forwardBy: 1) // Consume comma.
                    if try state.reader.consumeWhitespaceAndPeek() == ._closebracket {
                        foundCloseBracket = true
                        return nil
                    }
                case let byte where first == false:
                    // Elements after the first must be preceded by a comma (`[7 8]` is invalid).
                    throw JSONError.unexpectedCharacter(context: "in array", ascii: byte, location: state.reader.sourceLocation)
                default:
                    break
                }
            } catch {
                throw error.at(state.codingPath)
            }
            defer {
                first = false
            }
            return try state.decode(UInt8.self)
        }
    }
    
    struct JSONSpanByteIterator: JSONByteIterator, ~Copyable, ~Escapable {
        var bytes: RawSpan
        var offset: Int = 0

        @_lifetime(copy bytes)
        init(bytes: RawSpan) {
            self.bytes = bytes
        }

        mutating func nextByte() throws(JSONError) -> UInt8? {
            guard offset < bytes.byteCount else { return nil }
            let byte = bytes._loadByteUnchecked(offset)
            offset &+= 1
            return byte
        }

        mutating func finish() throws(JSONError) {}
    }

    struct JSONStringByteIterator: JSONByteIterator {
        var iterator: String.UTF8View.Iterator

        init(string: String) {
            self.iterator = string.utf8.makeIterator()
        }

        mutating func nextByte() throws(JSONError) -> UInt8? {
            self.iterator.next()
        }

        mutating func finish() throws(JSONError) {}
    }

    @_lifetime(self: copy self)
    public mutating func decodeBytes<V: DecodingBytesVisitor>(visitor: V) throws(CodingError.Decoding) -> V.DecodedValue {
        do throws(_JSONDecodingError) {
            // NOTE: NewJSONDecoder.Options has no data-decoding strategy; strings are always base64 and arrays are byte
            // lists. Open question: add a configurable strategy?
            let byte = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            switch byte {
            case ._quote:
                state.reader.moveReaderIndex(forwardBy: 1) // consume quote
                let parsed = try state.reader.parsedStringContentAndTrailingQuote()
                switch parsed {
                case .span(let span):
                    var b64Iterator = JSONBase64ByteIterator(iterator: JSONSpanByteIterator(bytes: span.span.bytes))
                    let result = try visitor.visitBytes(&b64Iterator) ^^ .decodingError
                    try b64Iterator.finish()
                    return result
                case .string(let string, _):
                    var b64Iterator = JSONBase64ByteIterator(iterator: JSONStringByteIterator(string: string))
                    let result = try visitor.visitBytes(&b64Iterator) ^^ .decodingError
                    try b64Iterator.finish()
                    return result
                }
            case ._openbracket:
                guard state.depth < Self.maximumRecursionDepth else {
                    throw .json(JSONError.tooManyNestedArraysOrDictionaries(location: state.reader.sourceLocation))
                }
                state.depth += 1
                defer { state.depth -= 1 }
                state.reader.moveReaderIndex(forwardBy: 1) // consume open bracket
                var iterator = JSONBytesArrayIterator(state: state)
                let result = try visitor.visitBytes(&iterator) ^^ .decodingError
                try iterator.finish() ^^ .decodingError
                self.state.copyRelevantState(from: iterator.state)
                return result
            default:
                throw .decoding(state.decodingError(expectedTypeDescription: "base64 string or integer array"))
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
    
    public var supportsDecodeAny: Bool {
        true
    }
    
    @_lifetime(self: copy self)
    public mutating func decodeAny<V: CommonDecodingVisitor>(_ visitor: V) throws(CodingError.Decoding) -> V.DecodedValue {
        if midContainer {
            return try self.decodeStruct { dictDecoder throws(CodingError.Decoding) in
                try visitor.visit(decoder: &dictDecoder)
            }
        }
        do throws(_JSONDecodingError) {
            let byte = try state.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            let result: V.DecodedValue
            switch byte {
            case ._quote:
                result = try self.decodeString(visitor) ^^ .decodingError
            case ._openbrace:
                result = try self.decodeDictionary { dictDecoder throws(CodingError.Decoding) in
                    try visitor.visit(decoder: &dictDecoder)
                } ^^ .decodingError
            case ._openbracket:
                result = try self.decodeArray { seqDecoder throws(CodingError.Decoding) in
                    try visitor.visit(decoder: &seqDecoder)
                } ^^ .decodingError
            case UInt8(ascii: "f"), UInt8(ascii: "t"):
                let bool = try state.reader.readBool() ^^ .jsonError
                result = try visitor.visit(bool) ^^ .decodingError
            case UInt8(ascii: "n"):
                try state.reader.readNull() ^^ .jsonError
                result = try visitor.visitNone() ^^ .decodingError
            case UInt8(ascii: "-"):
                result = try state.decodeUnhintedNumberCommon(visitor, isNegative: true) ^^ .decodingError
            case _asciiNumbers:
                result = try state.decodeUnhintedNumberCommon(visitor, isNegative: false) ^^ .decodingError
            default:
                // Whitespace cannot reach here (consumeWhitespaceAndPeek skips it); any other
                // byte is not a valid start of a JSON value.
                throw .json(JSONError.unexpectedCharacter(ascii: byte, location: state.reader.sourceLocation))
            }
            return result
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error
            }
        }
    }
    
    public mutating func decodePrimitive() throws(CodingError.Decoding) -> JSONPrimitive {
        try self.decodeJSONPrimitive()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder.FieldDecoder: CommonFieldDecoder {
    
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder.ArrayDecoder: CommonArrayDecoder {
    public var sizeHint: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder.StructDecoder: CommonStructDecoder {
    @_lifetime(self: copy self)
    public mutating func decodeExpectedOrderField(required: Bool, matchingClosure: (UTF8Span) -> Bool, andValue valueDecoderClosure: (inout JSONParserDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
        try self.decodeExpectedOrderField(required: required, matchingClosure: matchingClosure, optimizedSafeStringKey: nil, andValue: valueDecoderClosure)
    }
    
    public var sizeHint: Int? { nil }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONParserDecoder.DictionaryDecoder: CommonDictionaryDecoder {
    // NOTE: KeyDecoder is the full JSONParserDecoder; the parser requires an opening `"` before invoking the key
    // closure so non-string JSON keys are rejected. Open question: a dedicated string-only key decoder type.
    public typealias KeyDecoder = JSONParserDecoder
    
    @_lifetime(self: copy self)
    public mutating func decodeEachKey(_ keyDecodingClosure: (inout KeyDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecodingClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) {
        
        do throws(_JSONDecodingError) {
            
            // The dictionary could be empty.
            let nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            if nextChar == ._closebrace {
                return
            }
            _ = try parserState.reader.expectBeginningOfObjectKey(nextChar) ^^ .jsonError
            
            // A single decoder value that will be reused for each individual sub-key and sub-value.
            var decoder = JSONParserDecoder(state: self.parserState)
            var foundCloseBrace = false
            while !foundCloseBrace {
                let preKeyOffset = self.parserState.reader.readOffset
                decoder.state.copyRelevantState(from: self.parserState)
                try keyDecodingClosure(&decoder) ^^ .decodingError
                if decoder.state.reader.readOffset == preKeyOffset {
                    try decoder.state.skipValue() ^^ .decodingError
                }
                let postKeyOffset = decoder.state.reader.readOffset
                self.parserState.copyRelevantState(from: decoder.state)
                
                let colon = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                guard colon == ._colon else {
                    throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: colon, location: parserState.reader.sourceLocation))
                }
                parserState.reader.moveReaderIndex(forwardBy: 1) // consume colon

                let keyStart = preKeyOffset &+ 1
                let rawKeyEnd = postKeyOffset &- 1
                if rawKeyEnd >= keyStart {
                    let keyBuf = parserState.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                    parserState.currentTopCodingPathNode.pointee.setDictionaryKey(keyBuf)
                }
                
                let preValueOffset = self.parserState.reader.readOffset
                decoder.state.copyRelevantState(from: self.parserState)
                try valueDecodingClosure(&decoder) ^^ .decodingError
                if decoder.state.reader.readOffset == preValueOffset {
                    try decoder.state.skipValue() ^^ .decodingError
                }
                self.parserState.copyRelevantState(from: decoder.state)
                
                // NOTE: `assumesTopLevelDictionary` is not implemented (see NewJSONDecoder.Options), so EOF here is always an error. Open question: should a brace-less top-level object end at EOF?
                let next = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                switch next {
                case ._comma:
                    parserState.reader.moveReaderIndex(forwardBy: 1) // consume comma (which *could* be a trailing comma)
                    let nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
                    if try parserState.reader.expectBeginningOfObjectKey(nextChar, orEndOfObjectAfterTrailingQuote: true) ^^ .jsonError == false {
                        foundCloseBrace = true
                    }
                case ._closebrace:
                    foundCloseBrace = true
                default:
                    throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: next, location: parserState.reader.sourceLocation))
                }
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
    
    @_lifetime(self: copy self)
    public mutating func decodeKey(_ keyDecodingClosure: (inout KeyDecoder) throws(CodingError.Decoding) -> Void, andValue valueDecodingClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void) throws(CodingError.Decoding) -> Bool {
        
        do throws(_JSONDecodingError) {
            // The dictionary could be empty.
            let nextChar = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            if nextChar == ._closebrace {
                return false
            }
            _ = try parserState.reader.expectBeginningOfObjectKey(nextChar) ^^ .jsonError
            
            // A single decoder value that will be reused for each individual sub-key and sub-value.
            var decoder = JSONParserDecoder(state: self.parserState)
            
            let preKeyOffset = self.parserState.reader.readOffset
            decoder.state.copyRelevantState(from: self.parserState)
            try keyDecodingClosure(&decoder) ^^ .decodingError
            if decoder.state.reader.readOffset == preKeyOffset {
                try decoder.state.skipValue() ^^ .decodingError
            }
            let postKeyOffset = decoder.state.reader.readOffset
            self.parserState.copyRelevantState(from: decoder.state)
            
            let colon = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            guard colon == ._colon else {
                throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: colon, location: parserState.reader.sourceLocation))
            }
            parserState.reader.moveReaderIndex(forwardBy: 1) // consume colon

            let keyStart = preKeyOffset &+ 1
            let rawKeyEnd = postKeyOffset &- 1
            if rawKeyEnd >= keyStart {
                let keyBuf = parserState.reader.bytes.extracting(unchecked: keyStart..<rawKeyEnd).withUnsafeBytes { $0 }
                parserState.currentTopCodingPathNode.pointee.setDictionaryKey(keyBuf)
            }
            
            let preValueOffset = self.parserState.reader.readOffset
            decoder.state.copyRelevantState(from: self.parserState)
            try valueDecodingClosure(&decoder) ^^ .decodingError
            if decoder.state.reader.readOffset == preValueOffset {
                try decoder.state.skipValue() ^^ .decodingError
            }
            self.parserState.copyRelevantState(from: decoder.state)
            
            // NOTE: `assumesTopLevelDictionary` is not implemented (see NewJSONDecoder.Options), so EOF here is always an error. Open question: should a brace-less top-level object end at EOF?
            let next = try parserState.reader.consumeWhitespaceAndPeek() ^^ .jsonError
            switch next {
            case ._comma:
                parserState.reader.moveReaderIndex(forwardBy: 1) // consume comma (which *could* be a trailing comma)
            case ._closebrace:
                break
            default:
                throw .json(JSONError.unexpectedCharacter(context: "in object", ascii: next, location: parserState.reader.sourceLocation))
            }
            
            return true
        } catch {
            switch error {
            case .json(let error):
                throw error.at(self.codingPath)
            case .decoding(let error):
                throw error.addingIfNecessary(codingPath: self.codingPath)
            }
        }
    }

}


