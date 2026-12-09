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
        .init(
            kind: .typeMismatch(
                expectedTypeDescription: expectedTypeDescription,
                actualValueDescription: actualValueDescription
            ),
            codingPath: codingPath,
            debugDescription: "Expected to decode \(expectedTypeDescription) but found \(actualValueDescription) instead",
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
        keyNotFound(
            key.description,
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
        .init(
            kind: .keyNotFound(
                expectedKey: .stringKey(key)
            ),
            codingPath: codingPath,
            debugDescription: "No value associated with key \"\(key)\".",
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
        let name: String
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
                let span = Span<UInt8>(_unsafeStart: ptr.advanced(by: start), count: sliceLen)
                name = String(copying: UTF8Span(unchecked: span, isKnownASCII: false))
            } else {
                name = ""
            }
        } else {
            name = missingBit <= 0 ? nulSeparatedNames.withUTF8SpanForCodable { String(copying: $0) } : ""
        }
        throw CodingError.dataCorrupted(debugDescription: "Missing required field '\(name)'")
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
        var result = ""
        var space: String {
            result.isEmpty ? "" : " "
        }
        if let line {
            result += "Line: \(line)"
        }
        if let column {
            result += space + "Column: \(column)"
        }
        if let byteOffset {
            result += space + "Offset: \(byteOffset)"
        }
        return result
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Decoding: CustomDebugStringConvertible {
    @inline(never)
    @_optimize(size)
    public var debugDescription: String {
        var components: [String] = []
        
        // Add the main error kind description
        switch kind {
        case .typeMismatch(let expectedTypeDescription, let actualValueDescription):
            components.append("Type mismatch: expected \(expectedTypeDescription), found \(actualValueDescription)")
        case .keyNotFound(let expectedKey):
            components.append("Key not found: \(expectedKey)")
        case .valueNotFound(let expectedTypeDescription):
            components.append("Value not found for type: \(expectedTypeDescription)")
        case .unknownKey(let key):
            components.append("Unknown key: \(key)")
        case .dataCorrupted:
            components.append("Data corrupted")
        case .unsupportedType(let expectedTypeDescription):
            components.append("Unsupported type: \(expectedTypeDescription)")
        case .custom(let description):
            components.append("Custom error: \(description)")
        }
        
        // Add coding path if available
        if let codingPath = codingPath {
            components.append("at path: \(codingPath)")
        }
        
        // Add debug description if available and different from the main description
        if let debugDesc = self.userDebugDescription, !debugDesc.isEmpty {
            components.append("(\(debugDesc))")
        }
        
        // Add source location if available
        if let sourceLocation = sourceLocation {
            components.append("at \(sourceLocation.debugDescription)")
        }
        
        // Add underlying error if available
        if let underlyingError = underlyingError {
            components.append("underlying: \(underlyingError.description)")
        }
        
        return "DecodingError: \(components.joined(separator: ", "))"
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension CodingError._Encoding: CustomDebugStringConvertible {
    @inline(never)
    @_optimize(size)
    public var debugDescription: String {
        var components: [String] = []
        
        // Add the main error kind description
        switch kind {
        case .invalidValue(let valueDescription):
            components.append("Invalid value: \(valueDescription)")
        case .unsupportedType(let expectedTypeDescription):
            components.append("Unsupported type: \(expectedTypeDescription)")
        case .custom(let description):
            components.append("Custom error: \(description)")
        }
        
        // Add coding path if available
        if let codingPath = codingPath {
            components.append("at path: \(codingPath)")
        }
        
        // Add debug description if available and different from the main description
        if let debugDesc = self.userDebugDescription, !debugDesc.isEmpty {
            components.append("(\(debugDesc))")
        }
        
        // Add underlying error if available
        if let underlyingError = underlyingError {
            components.append("underlying: \(underlyingError.description)")
        }
        
        return "EncodingError: \(components.joined(separator: ", "))"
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
