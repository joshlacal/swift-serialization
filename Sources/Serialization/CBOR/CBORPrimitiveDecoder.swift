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

/// Decoder reading from an already-materialized ``CBORPrimitive`` value tree.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct CBORPrimitiveDecoder: CBORDecoderProtocol {
    public typealias Options = NewCBORDecoder.Options

    @usableFromInline
    internal var value: CBORPrimitive

    @usableFromInline
    internal let options: Options

    @usableFromInline
    internal var depth: Int

    public internal(set) var codingPath: CodingPath

    @_optimize(size)
    public init(value: CBORPrimitive, options: Options = .init()) {
        self.value = value
        self.options = options
        self.codingPath = .init([])
        self.depth = 0
    }

    @usableFromInline
    @_optimize(size)
    internal init(value: CBORPrimitive, options: Options, codingPath: CodingPath) {
        self.value = value
        self.options = options
        self.codingPath = codingPath
        self.depth = 0
    }

    @usableFromInline
    @_optimize(size)
    internal init(value: CBORPrimitive, options: Options, codingPath: CodingPath, depth: Int) {
        self.value = value
        self.options = options
        self.codingPath = codingPath
        self.depth = depth
    }

    // MARK: - Struct / Dictionary Decoder

    public struct StructDecoder: CommonDictionaryDecoder, CommonStructDecoder, CBORDictionaryDecoder {
        public typealias FieldDecoder = CBORPrimitiveDecoder.FieldDecoder
        public typealias ValueDecoder = CBORPrimitiveDecoder
        public typealias KeyDecoder = CBORPrimitiveDecoder

        internal var elements: [(key: CBORPrimitive, value: CBORPrimitive)]
        internal var nextIndex: Int = 0
        internal var lastPeekedIndex: Int? = nil

        internal let options: Options
        internal let depth: Int

        public let sizeHint: Int?
        public let codingPath: CodingPath

        internal init(
            pairs: [(key: CBORPrimitive, value: CBORPrimitive)],
            options: Options,
            codingPath: CodingPath,
            depth: Int,
            skippingIndex: Int? = nil
        ) {
            self.elements = Self._filterAndDedup(pairs, skippingIndex: skippingIndex)
            self.options = options
            self.sizeHint = self.elements.count
            self.codingPath = codingPath
            self.depth = depth
        }

        private static func _filterAndDedup(
            _ pairs: [(key: CBORPrimitive, value: CBORPrimitive)],
            skippingIndex: Int?
        ) -> [(key: CBORPrimitive, value: CBORPrimitive)] {
            // Preserve non-text keys in order; collapse duplicate .textString keys (first-wins)
            // while omitting any peeked index requested to be skipped.
            // Above 16 pairs, use a Set so a large untrusted map costs O(N), not O(N²),
            // matching JSONPrimitiveDecoder.StructDecoder.
            if pairs.count > 16 {
                return _filterAndDedupLarge(pairs, skippingIndex: skippingIndex)
            }
            var seenTextKeys = [String]()
            var out = [(key: CBORPrimitive, value: CBORPrimitive)]()
            out.reserveCapacity(pairs.count)
            for (idx, pair) in pairs.enumerated() {
                if idx == skippingIndex { continue }
                if case .textString(let s) = pair.key {
                    if seenTextKeys.contains(s) { continue }
                    seenTextKeys.append(s)
                }
                out.append(pair)
            }
            return out
        }

        @inline(never)
        @_optimize(size)
        private static func _filterAndDedupLarge(
            _ pairs: [(key: CBORPrimitive, value: CBORPrimitive)],
            skippingIndex: Int?
        ) -> [(key: CBORPrimitive, value: CBORPrimitive)] {
            var seenTextKeys = Set<String>(minimumCapacity: pairs.count)
            var out = [(key: CBORPrimitive, value: CBORPrimitive)]()
            out.reserveCapacity(pairs.count)
            for (idx, pair) in pairs.enumerated() {
                if idx == skippingIndex { continue }
                if case .textString(let s) = pair.key {
                    if !seenTextKeys.insert(s).inserted { continue }
                }
                out.append(pair)
            }
            return out
        }

        private mutating func nextTextKeyPair() throws(CodingError.Decoding) -> (key: String, value: CBORPrimitive)? {
            guard nextIndex < elements.count else { return nil }
            let pair = elements[nextIndex]
            nextIndex &+= 1
            guard case .textString(let key) = pair.key else {
                throw CBORError.typeMismatch(
                    expected: "text string map key (major 3)",
                    actual: pair.key.debugDataTypeDescription,
                    offset: 0
                ).at(codingPath)
            }
            return (key, pair.value)
        }

        public mutating func decodeEachField(
            _ fieldDecoderClosure: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
            andValue valueDecoderClosure: (inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> Void
        ) throws(CodingError.Decoding) {
            while let (key, value) = try nextTextKeyPair() {
                var fieldDecoder = FieldDecoder(key: key)
                try fieldDecoderClosure(&fieldDecoder)
                var valueDecoder = CBORPrimitiveDecoder(
                    value: value,
                    options: options,
                    codingPath: codingPath.appending(key),
                    depth: depth
                )
                try valueDecoderClosure(&valueDecoder)
            }
        }

        public mutating func decodeEachKeyAndValue(
            _ closure: (String, inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> Bool
        ) throws(CodingError.Decoding) {
            while let (key, value) = try nextTextKeyPair() {
                var valueDecoder = CBORPrimitiveDecoder(
                    value: value,
                    options: options,
                    codingPath: codingPath.appending(key),
                    depth: depth
                )
                if try closure(key, &valueDecoder) {
                    return
                }
            }
        }

        public mutating func decodeKeyAndValue(
            _ closure: (String, inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> Void
        ) throws(CodingError.Decoding) -> Bool {
            guard let (key, value) = try nextTextKeyPair() else {
                return false
            }
            var valueDecoder = CBORPrimitiveDecoder(
                value: value,
                options: options,
                codingPath: codingPath.appending(key),
                depth: depth
            )
            try closure(key, &valueDecoder)
            return true
        }

        public mutating func decodeEachKey(
            _ keyDecodingClosure: (inout KeyDecoder) throws(CodingError.Decoding) -> Void,
            andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void
        ) throws(CodingError.Decoding) {
            while nextIndex < elements.count {
                let pair = elements[nextIndex]
                nextIndex &+= 1
                var keyDec = CBORPrimitiveDecoder(
                    value: pair.key,
                    options: options,
                    codingPath: codingPath,
                    depth: depth
                )
                try keyDecodingClosure(&keyDec)
                let nextPath: CodingPath
                if case .textString(let s) = pair.key {
                    nextPath = codingPath.appending(s)
                } else {
                    nextPath = codingPath
                }
                var valDec = CBORPrimitiveDecoder(
                    value: pair.value,
                    options: options,
                    codingPath: nextPath,
                    depth: depth
                )
                try valueDecoderClosure(&valDec)
            }
        }

        public mutating func decodeKey(
            _ keyDecodingClosure: (inout KeyDecoder) throws(CodingError.Decoding) -> Void,
            andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void
        ) throws(CodingError.Decoding) -> Bool {
            guard nextIndex < elements.count else { return false }
            let pair = elements[nextIndex]
            nextIndex &+= 1
            var keyDec = CBORPrimitiveDecoder(
                value: pair.key,
                options: options,
                codingPath: codingPath,
                depth: depth
            )
            try keyDecodingClosure(&keyDec)
            let nextPath: CodingPath
            if case .textString(let s) = pair.key {
                nextPath = codingPath.appending(s)
            } else {
                nextPath = codingPath
            }
            var valDec = CBORPrimitiveDecoder(
                value: pair.value,
                options: options,
                codingPath: nextPath,
                depth: depth
            )
            try valueDecoderClosure(&valDec)
            return true
        }

        public mutating func decodeExpectedOrderField(
            required: Bool,
            matchingClosure: (UTF8Span) -> Bool,
            andValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> Void
        ) throws(CodingError.Decoding) -> Bool {
            guard nextIndex < elements.count else {
                return !required
            }
            let pair = elements[nextIndex]
            guard case .textString(let key) = pair.key else {
                throw CBORError.typeMismatch(
                    expected: "text string map key (major 3)",
                    actual: pair.key.debugDataTypeDescription,
                    offset: 0
                ).at(codingPath)
            }
            let keyCopy = key
            guard matchingClosure(keyCopy.utf8Span) else {
                return !required
            }
            nextIndex &+= 1
            var valueDecoder = CBORPrimitiveDecoder(
                value: pair.value,
                options: options,
                codingPath: codingPath.appending(key),
                depth: depth
            )
            try valueDecoderClosure(&valueDecoder)
            return true
        }

        public mutating func withWrappingDecoder<T>(
            _ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
        ) throws(CodingError.Decoding) -> T {
            let savedIndex = nextIndex
            nextIndex = elements.count
            defer { nextIndex = savedIndex }
            var decoder = CBORPrimitiveDecoder(
                value: .map(elements),
                options: options,
                codingPath: codingPath,
                depth: depth &- 1
            )
            let result = try closure(&decoder)
            return result
        }

        public mutating func withWrappingDecoderSkippingPeekedField<T>(
            _ closure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
        ) throws(CodingError.Decoding) -> T {
            guard let peekIdx = lastPeekedIndex else {
                return try withWrappingDecoder(closure)
            }
            lastPeekedIndex = nil
            nextIndex = elements.count
            var remaining = [(key: CBORPrimitive, value: CBORPrimitive)]()
            remaining.reserveCapacity(elements.count &- 1)
            for (idx, pair) in elements.enumerated() where idx != peekIdx {
                remaining.append(pair)
            }
            var decoder = CBORPrimitiveDecoder(
                value: .map(remaining),
                options: options,
                codingPath: codingPath,
                depth: depth &- 1
            )
            return try closure(&decoder)
        }

        public mutating func peekField<T: ~Copyable>(
            key: StaticString,
            decodeValue valueDecoderClosure: (inout ValueDecoder) throws(CodingError.Decoding) -> T
        ) throws(CodingError.Decoding) -> T? {
            lastPeekedIndex = nil
            for (idx, pair) in elements.enumerated() {
                guard case .textString(let keyStr) = pair.key else { continue }
                let matches = key ~= DecodingFieldUTF8SpanRawByteEquivalanceComparator(keyStr.utf8Span)
                if matches {
                    lastPeekedIndex = idx
                    var decoder = CBORPrimitiveDecoder(
                        value: pair.value,
                        options: options,
                        codingPath: codingPath.appending(keyStr),
                        depth: depth
                    )
                    return try valueDecoderClosure(&decoder)
                }
            }
            return nil
        }
    }

    // MARK: - Field Decoder

    public struct FieldDecoder: CBORFieldDecoder {
        internal let key: String

        internal init(key: String) {
            self.key = key
        }

        public func decode<T: DecodingField>(_: T.Type) throws(CodingError.Decoding) -> T {
            let k = key
            return try T.field(for: k.utf8Span)
        }

        public func matches(_ field: some DecodingField) -> Bool {
            let k = key
            return field.matches(k.utf8Span)
        }

        public func matches(_ staticKey: StaticString) -> Bool {
            let k = key
            return staticKey ~= DecodingFieldUTF8SpanRawByteEquivalanceComparator(k.utf8Span)
        }
    }

    // MARK: - Array Decoder

    public struct ArrayDecoder: CommonArrayDecoder, CBORArrayDecoder {
        public typealias ElementDecoder = CBORPrimitiveDecoder

        internal let elements: [CBORPrimitive]
        internal var currentIndex: Int = 0
        internal let options: Options
        internal let depth: Int
        public let codingPath: CodingPath

        public var sizeHint: Int? { elements.count }

        internal init(
            elements: [CBORPrimitive],
            options: Options,
            codingPath: CodingPath,
            depth: Int
        ) {
            self.elements = elements
            self.options = options
            self.codingPath = codingPath
            self.depth = depth
        }

        public mutating func decodeNext<T: ~Copyable>(
            _ closure: (inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> T
        ) throws(CodingError.Decoding) -> T? {
            guard currentIndex < elements.count else { return nil }
            let idx = currentIndex
            currentIndex &+= 1
            var elemDecoder = CBORPrimitiveDecoder(
                value: elements[idx],
                options: options,
                codingPath: codingPath.appending(index: idx),
                depth: depth
            )
            return try closure(&elemDecoder)
        }

        public mutating func decodeEachElement(
            _ closure: (inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> Void
        ) throws(CodingError.Decoding) {
            while currentIndex < elements.count {
                let idx = currentIndex
                currentIndex &+= 1
                var elemDecoder = CBORPrimitiveDecoder(
                    value: elements[idx],
                    options: options,
                    codingPath: codingPath.appending(index: idx),
                    depth: depth
                )
                try closure(&elemDecoder)
            }
        }
    }

    // MARK: - Container Entry

    public mutating func decodeDictionary<T: ~Copyable>(
        _ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        try decodeStruct(closure)
    }

    public mutating func decodeStruct<T: ~Copyable>(
        _ closure: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        guard depth < options.maximumRecursionDepth else {
            throw CBORError.depthLimitExceeded(offset: 0).at(codingPath)
        }
        guard case .map(let pairs) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "a map", at: codingPath)
        }
        guard pairs.count <= options.maximumContainerElements else {
            throw CBORError.containerElementLimitExceeded(offset: 0).at(codingPath)
        }
        var dict = StructDecoder(
            pairs: pairs,
            options: options,
            codingPath: codingPath,
            depth: depth &+ 1
        )
        return try closure(&dict)
    }

    public mutating func decodeArray<T: ~Copyable>(
        _ closure: (inout ArrayDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        guard depth < options.maximumRecursionDepth else {
            throw CBORError.depthLimitExceeded(offset: 0).at(codingPath)
        }
        guard case .array(let elements) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "an array", at: codingPath)
        }
        guard elements.count <= options.maximumContainerElements else {
            throw CBORError.containerElementLimitExceeded(offset: 0).at(codingPath)
        }
        var arr = ArrayDecoder(
            elements: elements,
            options: options,
            codingPath: codingPath,
            depth: depth &+ 1
        )
        return try closure(&arr)
    }

    public mutating func decodeEnumCase<T: ~Copyable>(
        _ caseDecoder: (inout FieldDecoder) throws(CodingError.Decoding) -> Void,
        associatedValues valueDecoder: (inout StructDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        let path = codingPath
        return try decodeStruct { structDecoder throws(CodingError.Decoding) in
            var result: T? = nil
            var count = 0
            try structDecoder.decodeEachKeyAndValue { key, innerDecoder throws(CodingError.Decoding) in
                count &+= 1
                var fd = FieldDecoder(key: key)
                try caseDecoder(&fd)
                result = try innerDecoder.decodeStruct(valueDecoder)
                return true
            }
            guard count == 1, let decoded = result else {
                throw CodingError.dataCorrupted(
                    at: path,
                    debugDescription: "Expected single-key enum container in CBOR"
                )
            }
            return decoded
        }
    }

    public mutating func decode<Key: CodingStringKeyRepresentable, Value: CBORDecodable>(
        _: [Key: Value].Type,
        sizeHint: Int
    ) throws(CodingError.Decoding) -> [Key: Value] {
        try decodeStruct { structDecoder throws(CodingError.Decoding) in
            var dict = [Key: Value]()
            if let hint = structDecoder.sizeHint, hint > 0 {
                dict.reserveCapacity(hint)
            }
            try structDecoder.decodeEachKeyAndValue { keyStr, valDec throws(CodingError.Decoding) in
                let key = try Key.codingStringKeyVisitor.visitUTF8Bytes(keyStr.utf8Span)
                let decodedVal = try Value.decode(from: &valDec)
                if dict[key] == nil {
                    dict[key] = decodedVal
                }
                return false
            }
            return dict
        }
    }

    public mutating func decode<Key: CodingStringKeyRepresentable, Value: CommonDecodable>(
        _: [Key: Value].Type,
        sizeHint: Int
    ) throws(CodingError.Decoding) -> [Key: Value] {
        try decodeStruct { structDecoder throws(CodingError.Decoding) in
            var dict = [Key: Value]()
            if let hint = structDecoder.sizeHint, hint > 0 {
                dict.reserveCapacity(hint)
            }
            try structDecoder.decodeEachKeyAndValue { keyStr, valDec throws(CodingError.Decoding) in
                let key = try Key.codingStringKeyVisitor.visitUTF8Bytes(keyStr.utf8Span)
                let decodedVal = try Value.decode(from: &valDec)
                if dict[key] == nil {
                    dict[key] = decodedVal
                }
                return false
            }
            return dict
        }
    }

    public mutating func decode<Element: CBORDecodable>(
        _: [Element].Type,
        sizeHint: Int
    ) throws(CodingError.Decoding) -> [Element] {
        if let bytes = try Element._decodeCBORByteArray(from: &self) {
            return [Element](unsafeUninitializedCapacity: bytes.count) { buf, initializedCount in
                if !bytes.isEmpty {
                    bytes.withUnsafeBytes { src in
                        UnsafeMutableRawBufferPointer(buf).copyMemory(from: src)
                    }
                }
                initializedCount = bytes.count
            }
        }
        return try decodeArray { arrayDecoder throws(CodingError.Decoding) in
            var result = [Element]()
            let reserve = max(sizeHint, arrayDecoder.sizeHint ?? 0)
            if reserve > 0 {
                result.reserveCapacity(reserve)
            }
            try arrayDecoder.decodeEachElement { elemDec throws(CodingError.Decoding) in
                result.append(try Element.decode(from: &elemDec))
            }
            return result
        }
    }

    public mutating func decode<Element: CommonDecodable>(
        _: [Element].Type,
        sizeHint: Int
    ) throws(CodingError.Decoding) -> [Element] {
        #if !hasFeature(Embedded)
        if Element.self == UInt8.self, case .byteString(let bytes) = value {
            return unsafeBitCast(bytes, to: [Element].self)
        }
        #endif
        return try decodeArray { arrayDecoder throws(CodingError.Decoding) in
            var result = [Element]()
            let reserve = max(sizeHint, arrayDecoder.sizeHint ?? 0)
            if reserve > 0 {
                result.reserveCapacity(reserve)
            }
            try arrayDecoder.decodeEachElement { elemDec throws(CodingError.Decoding) in
                result.append(try Element.decode(from: &elemDec))
            }
            return result
        }
    }

    public mutating func decodeCBORInlineArray<let count: Int, Element: CBORDecodable & ~Copyable>(
        _: InlineArray<count, Element>.Type
    ) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        if let specialized = try Element._decodeCBORInlineByteArray(from: &self, InlineArray<count, Element>.self) {
            return specialized
        }
        let path = codingPath
        return try decodeArray { arrayDecoder throws(CodingError.Decoding) in
            var idx = 0
            let result = try InlineArray<count, Element> { _ throws(CodingError.Decoding) in
                guard let elem = try arrayDecoder.decodeNext({ el throws(CodingError.Decoding) -> Element in
                    idx &+= 1
                    return try Element.decode(from: &el)
                }) else {
                    throw CodingError.dataCorrupted(
                        at: path,
                        debugDescription: "CBOR array length mismatch: expected \(count) elements, got \(idx)"
                    )
                }
                return elem
            }
            if arrayDecoder.currentIndex < arrayDecoder.elements.count {
                throw CodingError.dataCorrupted(
                    at: path,
                    debugDescription: "CBOR array length mismatch: expected \(count) elements"
                )
            }
            return result
        }
    }

    public mutating func decodeInlineArray<let count: Int, Element: CommonDecodable & ~Copyable>(
        _: InlineArray<count, Element>.Type
    ) throws(CodingError.Decoding) -> InlineArray<count, Element> {
        let path = codingPath
        return try decodeArray { arrayDecoder throws(CodingError.Decoding) in
            var idx = 0
            let result = try InlineArray<count, Element> { _ throws(CodingError.Decoding) in
                guard let elem = try arrayDecoder.decodeNext({ el throws(CodingError.Decoding) -> Element in
                    idx &+= 1
                    return try Element.decode(from: &el)
                }) else {
                    throw CodingError.dataCorrupted(
                        at: path,
                        debugDescription: "CBOR array length mismatch: expected \(count) elements, got \(idx)"
                    )
                }
                return elem
            }
            if arrayDecoder.currentIndex < arrayDecoder.elements.count {
                throw CodingError.dataCorrupted(
                    at: path,
                    debugDescription: "CBOR array length mismatch: expected \(count) elements"
                )
            }
            return result
        }
    }

    public mutating func decode<Element: CBORDecodableWithContext>(
        _: [Element].Type,
        context: inout Element.CBORDecodingContext,
        sizeHint: Int
    ) throws(CodingError.Decoding) -> [Element] {
        guard depth < options.maximumRecursionDepth else {
            throw CBORError.depthLimitExceeded(offset: 0).at(codingPath)
        }
        guard case .array(let elements) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "an array", at: codingPath)
        }
        guard elements.count <= options.maximumContainerElements else {
            throw CBORError.containerElementLimitExceeded(offset: 0).at(codingPath)
        }
        var result = [Element]()
        result.reserveCapacity(elements.count)
        for (idx, elem) in elements.enumerated() {
            var elemDec = CBORPrimitiveDecoder(
                value: elem,
                options: options,
                codingPath: codingPath.appending(index: idx),
                depth: depth &+ 1
            )
            result.append(try Element.decode(from: &elemDec, context: &context))
        }
        return result
    }

    // MARK: - Primitive Scalar Decoding

    private func _decodeSigned<T: FixedWidthInteger & SignedInteger>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        switch value {
        case .unsigned(let u):
            if options.requireSigned64BitIntegers && u > UInt64(Int64.max) {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if options.safe53BitIntegersOnly && u > 9_007_199_254_740_991 {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            guard let exact = T(exactly: u) else {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            return exact
        case .negative(let n):
            if options.requireSigned64BitIntegers && n > UInt64(Int64.max) {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if options.safe53BitIntegersOnly && n > 9_007_199_254_740_990 {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if n <= UInt64(Int64.max) {
                let s = Int64(bitPattern: ~n)
                guard let exact = T(exactly: s) else {
                    throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
                }
                return exact
            } else {
                // -1 - n where n > Int64.max (only fits Int128)
                let val128 = -1 - Int128(n)
                guard let exact = T(exactly: val128) else {
                    throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
                }
                return exact
            }
        default:
            throw value.typeMismatchError(expectedType: T.self, at: codingPath)
        }
    }

    private func _decodeUnsigned<T: FixedWidthInteger & UnsignedInteger>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        switch value {
        case .unsigned(let u):
            if options.requireSigned64BitIntegers && u > UInt64(Int64.max) {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if options.safe53BitIntegersOnly && u > 9_007_199_254_740_991 {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            guard let exact = T(exactly: u) else {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            return exact
        case .negative:
            throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
        default:
            throw value.typeMismatchError(expectedType: T.self, at: codingPath)
        }
    }

    public mutating func decode(_: Bool.Type) throws(CodingError.Decoding) -> Bool {
        guard case .bool(let b) = value else {
            throw value.typeMismatchError(expectedType: Bool.self, at: codingPath)
        }
        return b
    }

    public mutating func decode(_ hint: Int.Type) throws(CodingError.Decoding) -> Int { try _decodeSigned(hint) }
    public mutating func decode(_ hint: Int8.Type) throws(CodingError.Decoding) -> Int8 { try _decodeSigned(hint) }
    public mutating func decode(_ hint: Int16.Type) throws(CodingError.Decoding) -> Int16 { try _decodeSigned(hint) }
    public mutating func decode(_ hint: Int32.Type) throws(CodingError.Decoding) -> Int32 { try _decodeSigned(hint) }
    public mutating func decode(_ hint: Int64.Type) throws(CodingError.Decoding) -> Int64 { try _decodeSigned(hint) }
    public mutating func decode(_ hint: Int128.Type) throws(CodingError.Decoding) -> Int128 { try _decodeSigned(hint) }

    public mutating func decode(_ hint: UInt.Type) throws(CodingError.Decoding) -> UInt { try _decodeUnsigned(hint) }
    public mutating func decode(_ hint: UInt8.Type) throws(CodingError.Decoding) -> UInt8 { try _decodeUnsigned(hint) }
    public mutating func decode(_ hint: UInt16.Type) throws(CodingError.Decoding) -> UInt16 { try _decodeUnsigned(hint) }
    public mutating func decode(_ hint: UInt32.Type) throws(CodingError.Decoding) -> UInt32 { try _decodeUnsigned(hint) }
    public mutating func decode(_ hint: UInt64.Type) throws(CodingError.Decoding) -> UInt64 { try _decodeUnsigned(hint) }
    public mutating func decode(_ hint: UInt128.Type) throws(CodingError.Decoding) -> UInt128 { try _decodeUnsigned(hint) }

    public mutating func decode(_ hint: Float.Type) throws(CodingError.Decoding) -> Float {
        try Float(decode(Double.self))
    }

    public mutating func decode(_ hint: Double.Type) throws(CodingError.Decoding) -> Double {
        if options.profile == .dagCBOR || options.disallowFloats {
            throw CBORError.floatNotAllowed(offset: 0).at(codingPath)
        }
        switch value {
        case .float(let d): return d
        case .unsigned(let u): return Double(u)
        case .negative(let n):
            if n <= UInt64(Int64.max) {
                return Double(Int64(bitPattern: ~n))
            }
            return -1.0 - Double(n)
        default:
            throw value.typeMismatchError(expectedType: Double.self, at: codingPath)
        }
    }

    public mutating func decode(_: String.Type) throws(CodingError.Decoding) -> String {
        guard case .textString(let s) = value else {
            throw value.typeMismatchError(expectedType: String.self, at: codingPath)
        }
        return s
    }

    public mutating func decodeString<V: DecodingStringVisitor & ~Copyable & ~Escapable>(
        _ visitor: borrowing V
    ) throws(CodingError.Decoding) -> V.DecodedValue {
        guard case .textString(let s) = value else {
            throw value.typeMismatchError(expectedType: String.self, at: codingPath)
        }
        return try visitor.visitString(s)
    }

    public mutating func decodeBytes<V: DecodingBytesVisitor>(
        visitor: V
    ) throws(CodingError.Decoding) -> V.DecodedValue {
        try _decodeBytesEscapable(visitor: visitor)
    }

    internal mutating func _decodeBytesEscapable<V: DecodingBytesVisitor & ~Copyable & ~Escapable>(
        visitor: borrowing V
    ) throws(CodingError.Decoding) -> V.DecodedValue {
        if case .byteString(let bytes) = value {
            return try visitor.visitBytes(bytes.span.bytes)
        }
        if case .array = value, options.bytesCodingStrategy == .array {
            var out = [UInt8]()
            try decodeArray { arr throws(CodingError.Decoding) in
                if let hint = arr.sizeHint, hint > 0 { out.reserveCapacity(hint) }
                try arr.decodeEachElement { el throws(CodingError.Decoding) in
                    out.append(try el.decode(UInt8.self))
                }
            }
            return try visitor.visitBytes(out.span.bytes)
        }
        throw value.typeMismatchError(expectedTypeDescription: "a byte string", at: codingPath)
    }

    public mutating func decodeNil() throws(CodingError.Decoding) -> Bool {
        if case .null = value { return true }
        return false
    }

    public mutating func decodeOptional(
        _ closure: (inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> Void
    ) throws(CodingError.Decoding) {
        if case .null = value { return }
        try closure(&self)
    }

    public mutating func decodeTag<T: ~Copyable>(
        _ closure: (UInt64, inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        guard depth < options.maximumRecursionDepth else {
            throw CBORError.depthLimitExceeded(offset: 0).at(codingPath)
        }
        guard case .tagged(let tag, let inner) = value else {
            throw value.typeMismatchError(expectedTypeDescription: "a CBOR tag (major 6)", at: codingPath)
        }
        switch options.tagPolicy {
        case .any:
            break
        case .none:
            throw CBORError.disallowedTag(tag: tag, offset: 0).at(codingPath)
        case .only(let allowedTag):
            guard tag == allowedTag else {
                throw CBORError.disallowedTag(tag: tag, offset: 0).at(codingPath)
            }
        case .dagCBORLinkOnly:
            guard tag == 42 else {
                throw CBORError.disallowedTag(tag: tag, offset: 0).at(codingPath)
            }
            guard case .byteString(let b) = inner, b.count > 1, b[0] == 0x00 else {
                throw CBORError.invalidTag42CID(offset: 0).at(codingPath)
            }
        }
        var innerDecoder = CBORPrimitiveDecoder(
            value: inner,
            options: options,
            codingPath: codingPath,
            depth: depth &+ 1
        )
        return try closure(tag, &innerDecoder)
    }

    public var supportsDecodeAny: Bool { true }

    public mutating func decodeAny<V: CBORDecodingVisitor & ~Copyable & ~Escapable>(
        _ visitor: borrowing V
    ) throws(CodingError.Decoding) -> V.DecodedValue {
        switch value {
        case .unsigned(let u):
            if options.requireSigned64BitIntegers && u > UInt64(Int64.max) {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if options.safe53BitIntegersOnly && u > 9_007_199_254_740_991 {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            return try visitor.visit(u)
        case .negative(let n):
            if options.requireSigned64BitIntegers && n > UInt64(Int64.max) {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if options.safe53BitIntegersOnly && n > 9_007_199_254_740_990 {
                throw CBORError.integerOutOfRange(offset: 0).at(codingPath)
            }
            if n <= UInt64(Int64.max) {
                return try visitor.visit(Int64(bitPattern: ~n))
            }
            return try visitor.visit(-1 - Int128(n))
        case .byteString(let bytes):
            return try visitor.visitBytes(bytes.span.bytes)
        case .textString(let s):
            return try visitor.visitString(s)
        case .array(let elements):
            guard depth < options.maximumRecursionDepth else {
                throw CBORError.depthLimitExceeded(offset: 0).at(codingPath)
            }
            var arr = ArrayDecoder(elements: elements, options: options, codingPath: codingPath, depth: depth &+ 1)
            return try visitor.visit(decoder: &arr)
        case .map(let pairs):
            guard depth < options.maximumRecursionDepth else {
                throw CBORError.depthLimitExceeded(offset: 0).at(codingPath)
            }
            var dict = StructDecoder(pairs: pairs, options: options, codingPath: codingPath, depth: depth &+ 1)
            return try visitor.visit(decoder: &dict)
        case .tagged(let tag, let inner):
            var innerDec = CBORPrimitiveDecoder(value: inner, options: options, codingPath: codingPath, depth: depth &+ 1)
            return try visitor.visitTag(tag, decoder: &innerDec)
        case .bool(let b):
            return try visitor.visit(b)
        case .null:
            return try visitor.visitNone()
        case .undefined:
            if options.profile == .dagCBOR {
                throw CBORError.invalidSimpleValue(value: 23, offset: 0).at(codingPath)
            }
            return try visitor.visitUndefined()
        case .simple(let s):
            if options.profile == .dagCBOR {
                throw CBORError.invalidSimpleValue(value: s, offset: 0).at(codingPath)
            }
            return try visitor.visitSimple(s)
        case .float(let d):
            if options.profile == .dagCBOR || options.disallowFloats {
                throw CBORError.floatNotAllowed(offset: 0).at(codingPath)
            }
            return try visitor.visit(d)
        }
    }

    public mutating func decodeAny<V: CommonDecodingVisitor>(
        _ visitor: V
    ) throws(CodingError.Decoding) -> V.DecodedValue {
        try decodeAny(_CBORCommonDecodingBridgeVisitor(inner: visitor))
    }

    public mutating func decodeCBORPrimitive() throws(CodingError.Decoding) -> CBORPrimitive {
        value
    }

    public mutating func withRawCBORBytes<T: ~Copyable>(
        _ body: (Span<UInt8>) throws(CodingError.Decoding) -> T
    ) throws(CodingError.Decoding) -> T {
        let encOpts = NewCBOREncoder.Options(
            profile: options.profile,
            disallowFloats: options.disallowFloats,
            requireSigned64BitIntegers: options.requireSigned64BitIntegers,
            safe53BitIntegersOnly: options.safe53BitIntegersOnly
        )
        let bytes: GrowableEncodingBytes
        do throws(CodingError.Encoding) {
            bytes = try NewCBOREncoder(options: encOpts).encode(value)
        } catch {
            throw CodingError.dataCorrupted(at: codingPath, debugDescription: error.debugDescription)
        }
        return try body(bytes.span)
    }

    public mutating func decodeRawCBORBytes() throws(CodingError.Decoding) -> [UInt8] {
        try withRawCBORBytes { span in
            span.withUnsafeBufferPointer { Array($0) }
        }
    }

    public mutating func tryDecode<T: ~Copyable>(
        _ closure: (inout CBORPrimitiveDecoder) throws(CodingError.Decoding) -> T
    ) -> Result<T, CodingError.Decoding> {
        var copy = self
        do throws(CodingError.Decoding) {
            let result = try closure(&copy)
            self = copy
            return .success(result)
        } catch {
            return .failure(error)
        }
    }

    // MARK: - Protocol Disambiguation Overloads

    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CBORDecodable & CommonDecodable & ~Copyable>(_ type: T.Type) throws(CodingError.Decoding) -> T {
        @_transparent func asCBOR<TAsCBOR: CBORDecodable & ~Copyable>(_ t: TAsCBOR.Type) throws(CodingError.Decoding) -> TAsCBOR {
            try TAsCBOR.decode(from: &self)
        }
        return try asCBOR(type)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CommonDecodable & ~Copyable>(_ t: T.Type) throws(CodingError.Decoding) -> T {
        try T.decode(from: &self)
    }

    @inline(__always)
    @_alwaysEmitIntoClient
    public mutating func decode<T: CommonDecodable>(_ t: T.Type) throws(CodingError.Decoding) -> T where T: Copyable {
        try T.decode(from: &self)
    }

#if !hasFeature(Embedded)
    @_disfavoredOverload
    public mutating func decode<T: Decodable>(_ t: T.Type) throws(CodingError.Decoding) -> T {
        let adaptor = AdaptorDecoder(
            value: self.value,
            decoderContext: CBORPrimitive.DecoderContext(userInfo: [:], options: self.options),
            codingPath: self.codingPath.toCodingKeys()
        )
        do {
            return try T(from: adaptor)
        } catch {
            throw CodingError.Decoding.wrapping(error, at: self.codingPath)
        }
    }
#endif
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CBORPrimitiveDecoder.FieldDecoder: CommonFieldDecoder {}
