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
public enum CodingError {
    @frozen
    public struct Underlying: Error, Equatable, Sendable {
        public let description: String
        public let debugDescription: String?
        
        public init(description: String, debugDescription: String? = nil) {
            self.description = description
            self.debugDescription = debugDescription
        }
    }
    
//    public typealias Decoding = any Error
    public typealias Decoding = _Decoding

    @frozen
    public struct _Decoding: Error, Sendable {
        @usableFromInline
        final class Internals: Sendable {
            public let kind: Kind
            public let codingPath: CodingPath?
            public let userDebugDescription: String?
            public let underlyingError: CodingError.Underlying?
            public let sourceLocation: SourceLocation?
            
            public init(kind: Kind, codingPath: CodingPath? = nil, debugDescription: String? = nil, underlyingError: CodingError.Underlying? = nil, sourceLocation: SourceLocation? = nil) {
                self.kind = kind
                self.codingPath = codingPath
                self.userDebugDescription = debugDescription
                self.underlyingError = underlyingError
                self.sourceLocation = sourceLocation
            }
        }
        let internals: Internals
        
        public init(kind: Kind, codingPath: CodingPath? = nil, debugDescription: String? = nil, underlyingError: CodingError.Underlying? = nil, sourceLocation: SourceLocation? = nil) {
            self.internals = Internals(kind: kind, codingPath: codingPath, debugDescription: debugDescription, underlyingError: underlyingError, sourceLocation: sourceLocation)
        }
        
        public var kind: Kind { internals.kind }
        public var codingPath: CodingPath? { internals.codingPath }
        public var userDebugDescription: String? { internals.userDebugDescription }
        public var underlyingError: CodingError.Underlying? { internals.underlyingError }
        public var sourceLocation: SourceLocation? { internals.sourceLocation }
        
        @frozen
        public enum Kind: Sendable {
            case typeMismatch(expectedTypeDescription: String, actualValueDescription: String)
            case keyNotFound(expectedKey: CodingPath.Component)
            case valueNotFound(expectedTypeDescription: String)
            case unknownKey(CodingPath.Component)
            case dataCorrupted
            case unsupportedType(expectedTypeDescription: String)
            case custom(description: String)
        }
        
        @frozen
        public struct SourceLocation: Equatable, Sendable {
            public let line: Int?
            public let column: Int?
            public let byteOffset: Int?
            
            public init(line: Int? = nil, column: Int? = nil, byteOffset: Int? = nil) {
                self.line = line
                self.column = column
                self.byteOffset = byteOffset
            }
        }
    }
    
//    public typealias Encoding = any Error
    public typealias Encoding = _Encoding
    
    @frozen
    public struct _Encoding: Error, Sendable {
        @usableFromInline
        final class Internals: Sendable {
        public let kind: Kind
        public let codingPath: CodingPath?
        public let userDebugDescription: String?
        public let underlyingError: CodingError.Underlying?
        
        public init(kind: Kind, codingPath: CodingPath? = nil, debugDescription: String? = nil, underlyingError: CodingError.Underlying? = nil) {
            self.kind = kind
            self.codingPath = codingPath
            self.userDebugDescription = debugDescription
            self.underlyingError = underlyingError
        }
        }
        let internals: Internals
        
        public var kind: Kind { internals.kind }
        public var codingPath: CodingPath? { internals.codingPath }
        public var userDebugDescription: String? { internals.userDebugDescription }
        public var underlyingError: CodingError.Underlying? { internals.underlyingError }
        
        public init(kind: Kind, codingPath: CodingPath? = nil, debugDescription: String? = nil, underlyingError: CodingError.Underlying? = nil) {
            self.internals = .init(kind: kind, codingPath: codingPath, debugDescription: debugDescription, underlyingError: underlyingError)
        }
        
        @frozen
        public enum Kind: Equatable, Sendable {
            case invalidValue(valueDescription: String)
            case unsupportedType(expectedTypeDescription: String)
            case custom(description: String)
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding {
    @_optimize(size)
    public func addingIfNecessary(codingPath: CodingPath) -> Self {
        .init(kind: self.kind, codingPath: self.codingPath ?? codingPath, debugDescription: self.userDebugDescription, underlyingError: self.underlyingError, sourceLocation: self.sourceLocation)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Encoding {
    @_optimize(size)
    public func addingIfNecessary(codingPath: CodingPath) -> Self {
        .init(kind: self.kind, codingPath: self.codingPath ?? codingPath, debugDescription: self.userDebugDescription, underlyingError: self.underlyingError)
    }
}

/// Compact zero-interpolation UTF-8 builder for cold `CodingError` descriptions.
/// Avoids `DefaultStringInterpolation`, `[String].joined`, `Int.description`, and `_StringGutsSlice`
/// appends that otherwise pull `UTF16View`, `_StringBreadcrumbs`, and `repairUTF8` into Embedded builds.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct _ErrorUTF8Builder: ~Copyable {
    var bytes = GrowableEncodingBytes()

    @inline(never)
    @_optimize(size)
    mutating func append(_ ptr: UnsafePointer<UInt8>, count: Int) {
        guard count > 0 else { return }
        bytes.reserveCapacity(bytes._count &+ count)
        bytes._appendUnchecked(from: UnsafeRawPointer(ptr), count: count)
    }

    @inline(never)
    @_optimize(size)
    mutating func append(_ lit: StaticString) {
        if _fastPath(lit.hasPointerRepresentation) {
            append(lit.utf8Start, count: lit.utf8CodeUnitCount)
        } else {
            let v = lit.unicodeScalar.value
            if v < 0x80 {
                bytes.append(UInt8(truncatingIfNeeded: v))
            } else if v < 0x800 {
                bytes.append(UInt8(truncatingIfNeeded: 0xC0 | (v >> 6)))
                bytes.append(UInt8(truncatingIfNeeded: 0x80 | (v & 0x3F)))
            } else if v < 0x10000 {
                bytes.append(UInt8(truncatingIfNeeded: 0xE0 | (v >> 12)))
                bytes.append(UInt8(truncatingIfNeeded: 0x80 | ((v >> 6) & 0x3F)))
                bytes.append(UInt8(truncatingIfNeeded: 0x80 | (v & 0x3F)))
            } else {
                bytes.append(UInt8(truncatingIfNeeded: 0xF0 | (v >> 18)))
                bytes.append(UInt8(truncatingIfNeeded: 0x80 | ((v >> 12) & 0x3F)))
                bytes.append(UInt8(truncatingIfNeeded: 0x80 | ((v >> 6) & 0x3F)))
                bytes.append(UInt8(truncatingIfNeeded: 0x80 | (v & 0x3F)))
            }
        }
    }

    @inline(never)
    @_optimize(size)
    mutating func append(_ s: String) {
        let utf8 = s.utf8Span
        let span = utf8.span
        guard span.count > 0 else { return }
        span.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                self.append(base, count: buf.count)
            }
        }
    }

    @inline(never)
    @_optimize(size)
    mutating func append(_ value: Int) {
        var mag: UInt64
        if value < 0 {
            bytes.append(._minus)
            mag = 0 &- UInt64(bitPattern: Int64(value))
        } else {
            mag = UInt64(bitPattern: Int64(value))
        }
        var digits: InlineArray<20, UInt8> = .init(repeating: 0)
        var i = 20
        repeat {
            i &-= 1
            let q = mag / 10
            digits[i] = UInt8(ascii: "0") &+ UInt8(truncatingIfNeeded: mag &- q &* 10)
            mag = q
        } while mag != 0
        digits.span.withUnsafeBufferPointer { buf in
            if let base = buf.baseAddress {
                self.append(base.advanced(by: i), count: 20 &- i)
            }
        }
    }

    @inline(never)
    @_optimize(size)
    mutating func append(_ component: CodingPath.Component) {
        switch component {
        case .stringKey(let s):
            append(s)
        case .integerKey(let n):
            append(n)
        case .index(let n):
            append("Index ")
            append(n)
        }
    }

    @inline(never)
    @_optimize(size)
    mutating func append(_ path: CodingPath) {
        let pathStart = bytes._count
        for comp in path.components {
            let isFirst = bytes._count == pathStart
            switch comp {
            case .stringKey(let s):
                if !isFirst { bytes.append(._period) }
                append(s)
            case .integerKey(let n):
                if !isFirst { bytes.append(._period) }
                append(n)
            case .index(let n):
                bytes.append(._openbracket)
                append(n)
                bytes.append(._closebracket)
            }
        }
    }

    @inline(never)
    @_optimize(size)
    mutating func append(_ loc: CodingError._Decoding.SourceLocation) {
        let locStart = bytes._count
        if let line = loc.line {
            append("Line: ")
            append(line)
        }
        if let column = loc.column {
            if bytes._count > locStart { bytes.append(._space) }
            append("Column: ")
            append(column)
        }
        if let byteOffset = loc.byteOffset {
            if bytes._count > locStart { bytes.append(._space) }
            append("Offset: ")
            append(byteOffset)
        }
    }

    @inline(never)
    @_optimize(size)
    consuming func finish() -> String {
        guard bytes._count > 0, let ptr = bytes._pointer else { return "" }
        let span = Span<UInt8>(_unsafeStart: ptr.assumingMemoryBound(to: UInt8.self), count: bytes._count)
        return String(copying: UTF8Span(unchecked: span, isKnownASCII: false))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError {
    // NOTE: These embed a description of the decoded value in the error. Open question: should
    // errors avoid describing decoded values (they may carry user data into logs)?
    @_optimize(size)
    public static func typeMismatch<Expected, Value>(
        expectedType: Expected.Type,
        actualValue: Value,
    at codingPath: CodingPath? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        typeMismatch(
            expectedTypeDescription: "\(Expected.self)",
            actualValueDescription: "\(actualValue)",
            at: codingPath,
            sourceLocation: sourceLocation)
    }
    
    @_optimize(size)
    public static func typeMismatch(
        expectedTypeDescription: String,
        actualValueDescription: String,
        at codingPath: CodingPath? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        var b = _ErrorUTF8Builder()
        b.append("Expected to decode ")
        b.append(expectedTypeDescription)
        b.append(" but found ")
        b.append(actualValueDescription)
        b.append(" instead")
        return .init(
            kind: .typeMismatch(
                expectedTypeDescription: expectedTypeDescription,
                actualValueDescription: actualValueDescription
            ),
            codingPath: codingPath,
            debugDescription: b.finish(),
            underlyingError: nil,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func keyNotFound(
        _ key: CodingPath.Component,
        at codingPath: CodingPath? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        var b = _ErrorUTF8Builder()
        b.append(key)
        return keyNotFound(
            b.finish(),
            at: codingPath,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func keyNotFound(
        _ key: String,
        at codingPath: CodingPath? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        var b = _ErrorUTF8Builder()
        b.append("No value associated with key \"")
        b.append(key)
        b.append("\".")
        return .init(
            kind: .keyNotFound(
                expectedKey: .stringKey(key)
            ),
            codingPath: codingPath,
            debugDescription: b.finish(),
            underlyingError: nil,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func unknownKey(
        _ key: UTF8Span,
        at codingPath: CodingPath? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        .init(
            kind: .unknownKey(
                .stringKey(String(copying: key))
            ),
            codingPath: codingPath,
            debugDescription: nil,
            underlyingError: nil,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func valueNotFound<Expected: ~Copyable>(
        expectedType: Expected.Type,
        at codingPath: CodingPath? = nil,
        debugDescription: String? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        valueNotFound(
            expectedTypeDescription: "\(Expected.self)",
            at: codingPath,
            debugDescription: debugDescription,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func valueNotFound(
        expectedTypeDescription: String,
        at codingPath: CodingPath? = nil,
        debugDescription: String? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        .init(
            kind: .valueNotFound(
                expectedTypeDescription: expectedTypeDescription
            ),
            codingPath: codingPath,
            debugDescription: debugDescription,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func dataCorrupted(
        at codingPath: CodingPath? = nil,
        debugDescription: String? = nil,
        underlyingError: Underlying? = nil,
        sourceLocation: CodingError._Decoding.SourceLocation? = nil
    ) -> _Decoding {
        .init(
            kind: .dataCorrupted,
            codingPath: codingPath,
            debugDescription: debugDescription,
            underlyingError: underlyingError,
            sourceLocation: sourceLocation
        )
    }
    
    @_optimize(size)
    public static func invalidEncodedValue(
        valueDescription: String,
        at codingPath: CodingPath? = nil,
        debugDescription: String? = nil,
        underlyingError: Underlying? = nil,
    ) -> _Encoding {
        .init(
            kind: .invalidValue(valueDescription: valueDescription),
            codingPath: codingPath,
            debugDescription: debugDescription,
            underlyingError: underlyingError
        )
    }
    
    @_optimize(size)
    public static func unsupportedDecodingType(_ description: String) -> CodingError._Decoding {
        .unsupportedType(description)
    }
    
    @_optimize(size)
    public static func unsupportedEncodingType(_ description: String) -> CodingError._Encoding {
        .unsupportedType(description)
    }

    // MARK: - Outlined Cold Throw Helpers for Macro-Generated Decoders

    /// Throws a `dataCorrupted` error for a single missing required field.
    /// Outlined to avoid duplicating error construction across every macro-expanded type.
    /// Preserves all UTF-8 bytes of `fieldName`, including embedded NUL bytes.
    @inline(never)
    @_optimize(size)
    public static func _throwMissingRequiredField(_ fieldName: StaticString) throws(CodingError.Decoding) -> Never {
        try _throwMissingRequiredField(missingBit: -1, nulSeparatedNames: fieldName)
    }

    /// Throws a `dataCorrupted` error for the required field at `missingBit` within a
    /// NUL-delimited `StaticString` table of required field names. Passing `missingBit < 0`
    /// treats `nulSeparatedNames` as a single literal field name (preserving embedded NULs).
    @inline(never)
    @_optimize(size)
    public static func _throwMissingRequiredField(
        missingBit: Int,
        nulSeparatedNames: StaticString
    ) throws(CodingError.Decoding) -> Never {
        var b = _ErrorUTF8Builder()
        b.append("Missing required field '")
        if _fastPath(nulSeparatedNames.hasPointerRepresentation) {
            let ptr = nulSeparatedNames.utf8Start
            let len = nulSeparatedNames.utf8CodeUnitCount
            var start = 0
            var current = 0
            var i = 0
            if missingBit < 0 {
                i = len
            } else {
                while i < len {
                    if ptr[i] == 0 {
                        if current == missingBit {
                            break
                        }
                        current &+= 1
                        start = i &+ 1
                    }
                    i &+= 1
                }
            }
            let sliceLen = i &- start
            if sliceLen > 0 {
                b.append(ptr.advanced(by: start), count: sliceLen)
            }
        } else if missingBit <= 0 {
            b.append(nulSeparatedNames)
        }
        b.append("'")
        throw CodingError.dataCorrupted(debugDescription: b.finish())
    }

    /// Throws a `dataCorrupted` error for missing enum associated-value fields.
    @inline(never)
    @_optimize(size)
    public static func _throwMissingRequiredFields() throws(CodingError.Decoding) -> Never {
        throw CodingError.dataCorrupted(debugDescription: "Missing required fields")
    }

    /// Throws an `unknownKey` error for an unrecognized enum case or associated-value key.
    @inline(never)
    @_optimize(size)
    public static func _throwUnknownKey(_ key: UTF8Span) throws(CodingError.Decoding) -> Never {
        throw CodingError.unknownKey(key)
    }

    /// Throws an `unknownKey` error from raw validated UTF-8 bytes (used by `_JSONRawKeyDecodingField`).
    @inline(never)
    @_optimize(size)
    public static func _throwUnknownKey(rawBytes base: UnsafePointer<UInt8>, count: Int) throws(CodingError.Decoding) -> Never {
        let span = Span<UInt8>(_unsafeStart: base, count: count)
        throw CodingError.unknownKey(UTF8Span(unchecked: span, isKnownASCII: false))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Encoding {
    @_optimize(size)
    static func unsupportedType(_ description: String) -> CodingError._Encoding {
        return .init(kind: .unsupportedType(expectedTypeDescription: description))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding {
    @_optimize(size)
    static func unsupportedType(_ description: String) -> CodingError._Decoding {
        return .init(kind: .unsupportedType(expectedTypeDescription: description))
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding.SourceLocation {
    @_optimize(size)
    public static func countingLinesAndColumns(
      upTo location: Int, in fullSource: borrowing RawSpan
    ) -> Self {
        // Public entry point: clamp an out-of-range offset instead of trapping on caller input.
        let location = min(max(0, location), fullSource.byteCount)
        var index = 0
        var line = 1
        var col = 0
        let end = min(location + 1, fullSource.byteCount)
        while index < end {
            switch fullSource._loadByteUnchecked(index){
            case ._return:
                let next = index + 1
                if next <= location, next < fullSource.byteCount, fullSource._loadByteUnchecked(next) == ._newline {
                    index = next
                }
                line += 1
                col = 0
            case ._newline:
                line += 1
                col = 0
            default:
                col += 1
            }
            index &+= 1
        }
        return Self(line: line, column: col, byteOffset: location)
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding.SourceLocation: CustomDebugStringConvertible {
    @inline(never)
    @_optimize(size)
    public var debugDescription: String {
        var b = _ErrorUTF8Builder()
        b.append(self)
        return b.finish()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding: CustomDebugStringConvertible {
    @inline(never)
    @_optimize(size)
    public var debugDescription: String {
        var b = _ErrorUTF8Builder()
        b.append("DecodingError: ")
        switch kind {
        case .typeMismatch(let expectedTypeDescription, let actualValueDescription):
            b.append("Type mismatch: expected ")
            b.append(expectedTypeDescription)
            b.append(", found ")
            b.append(actualValueDescription)
        case .keyNotFound(let expectedKey):
            b.append("Key not found: ")
            b.append(expectedKey)
        case .valueNotFound(let expectedTypeDescription):
            b.append("Value not found for type: ")
            b.append(expectedTypeDescription)
        case .unknownKey(let key):
            b.append("Unknown key: ")
            b.append(key)
        case .dataCorrupted:
            b.append("Data corrupted")
        case .unsupportedType(let expectedTypeDescription):
            b.append("Unsupported type: ")
            b.append(expectedTypeDescription)
        case .custom(let description):
            b.append("Custom error: ")
            b.append(description)
        }
        if let codingPath = codingPath {
            b.append(", at path: ")
            b.append(codingPath)
        }
        if let debugDesc = self.userDebugDescription, !debugDesc.isEmpty {
            b.append(", (")
            b.append(debugDesc)
            b.append(")")
        }
        if let sourceLocation = sourceLocation {
            b.append(", at ")
            b.append(sourceLocation)
        }
        if let underlyingError = underlyingError {
            b.append(", underlying: ")
            b.append(underlyingError.description)
        }
        return b.finish()
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Encoding: CustomDebugStringConvertible {
    @inline(never)
    @_optimize(size)
    public var debugDescription: String {
        var b = _ErrorUTF8Builder()
        b.append("EncodingError: ")
        switch kind {
        case .invalidValue(let valueDescription):
            b.append("Invalid value: ")
            b.append(valueDescription)
        case .unsupportedType(let expectedTypeDescription):
            b.append("Unsupported type: ")
            b.append(expectedTypeDescription)
        case .custom(let description):
            b.append("Custom error: ")
            b.append(description)
        }
        if let codingPath = codingPath {
            b.append(", at path: ")
            b.append(codingPath)
        }
        if let debugDesc = self.userDebugDescription, !debugDesc.isEmpty {
            b.append(", (")
            b.append(debugDesc)
            b.append(")")
        }
        if let underlyingError = underlyingError {
            b.append(", underlying: ")
            b.append(underlyingError.description)
        }
        return b.finish()
    }
}

#if !hasFeature(Embedded)
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding {
    /// Converts an error thrown while decoding a traditional `Decodable` type (typically a
    /// `Swift.DecodingError` from an adaptor `Decoder`) into a `CodingError.Decoding`, keeping its
    /// kind, coding path and description. `CodingError.Decoding` values pass through unchanged
    /// (gaining `codingPath` only if they had none); any other error becomes `.custom`.
    @inline(never)
    @_optimize(size)
    public static func wrapping(_ error: any Error, at codingPath: CodingPath? = nil) -> Self {
        if let error = error as? CodingError._Decoding {
            return codingPath.map { error.addingIfNecessary(codingPath: $0) } ?? error
        }
        guard let decodingError = error as? DecodingError else {
            return .init(kind: .custom(description: String(describing: error)), codingPath: codingPath,
                         underlyingError: .init(description: String(describing: error)))
        }
        func path(_ context: DecodingError.Context) -> CodingPath? {
            guard !context.codingPath.isEmpty else { return codingPath }
            return CodingPath(context.codingPath.map { key -> CodingPath.Component in
                if let intValue = key.intValue, key.stringValue == "Index \(intValue)" {
                    return .index(intValue)
                } else if let intValue = key.intValue, key.stringValue == "\(intValue)" {
                    return .integerKey(intValue)
                }
                return .stringKey(key.stringValue)
            })
        }
        switch decodingError {
        case .typeMismatch(let type, let context):
            return .init(kind: .typeMismatch(expectedTypeDescription: "\(type)", actualValueDescription: "an incompatible value"),
                         codingPath: path(context), debugDescription: context.debugDescription)
        case .valueNotFound(let type, let context):
            return .init(kind: .valueNotFound(expectedTypeDescription: "\(type)"),
                         codingPath: path(context), debugDescription: context.debugDescription)
        case .keyNotFound(let key, let context):
            let component: CodingPath.Component = key.intValue.map { .integerKey($0) } ?? .stringKey(key.stringValue)
            return .init(kind: .keyNotFound(expectedKey: component),
                         codingPath: path(context), debugDescription: context.debugDescription)
        case .dataCorrupted(let context):
            return .init(kind: .dataCorrupted, codingPath: path(context), debugDescription: context.debugDescription)
        @unknown default:
            return .init(kind: .custom(description: String(describing: decodingError)), codingPath: codingPath)
        }
    }
}
#endif
