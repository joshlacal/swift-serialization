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
@usableFromInline
@frozen
internal enum CBORError: Swift.Error {
    case unexpectedEndOfInput(offset: Int)
    case nonCanonicalInteger(offset: Int)
    case invalidAdditionalInfo(info: UInt8, offset: Int)
    case indefiniteLengthNotAllowed(offset: Int)
    case unexpectedBreak(offset: Int)
    case invalidUTF8String(offset: Int)
    case nonStringMapKey(offset: Int)
    case nonCanonicalMapKeyOrder(offset: Int)
    case duplicateOrCollidingMapKey(offset: Int)
    case floatNotAllowed(offset: Int)
    case nonFiniteFloatNotAllowed(offset: Int)
    case disallowedTag(tag: UInt64, offset: Int)
    case invalidTag42CID(offset: Int)
    case depthLimitExceeded(offset: Int)
    case nodeLimitExceeded(offset: Int)
    case containerElementLimitExceeded(offset: Int)
    case integerOutOfRange(offset: Int)
    case trailingBytes(offset: Int)
    case typeMismatch(expected: String, actual: String, offset: Int)
    case invalidLength(offset: Int)
    case invalidSimpleValue(value: UInt8, offset: Int)
    case oddMapPairs(offset: Int)

    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal func at(_ path: CodingPath) -> CodingError.Decoding {
        let (description, offset) = Self.extractInfo(self)
        if case let .typeMismatch(expected, actual, _) = self {
            return CodingError.typeMismatch(
                expectedTypeDescription: expected,
                actualValueDescription: actual,
                at: path,
                sourceLocation: .init(byteOffset: offset)
            )
        }
        return CodingError.dataCorrupted(
            at: path,
            debugDescription: description,
            sourceLocation: .init(byteOffset: offset)
        )
    }

    @inline(never)
    @_optimize(size)
    private static func extractInfo(_ err: CBORError) -> (String, Int) {
        switch err {
        case .unexpectedEndOfInput(let offset):
            return ("Unexpected end of CBOR input", offset)
        case .nonCanonicalInteger(let offset):
            return ("Non-canonical CBOR integer/length encoding", offset)
        case .invalidAdditionalInfo(let info, let offset):
            return ("Invalid CBOR additional info \(info)", offset)
        case .indefiniteLengthNotAllowed(let offset):
            return ("Indefinite-length CBOR items are not allowed", offset)
        case .unexpectedBreak(let offset):
            return ("Unexpected CBOR break byte (0xff)", offset)
        case .invalidUTF8String(let offset):
            return ("Invalid UTF-8 in CBOR text string", offset)
        case .nonStringMapKey(let offset):
            return ("CBOR map key must be a text string", offset)
        case .nonCanonicalMapKeyOrder(let offset):
            return ("CBOR map keys are not in strictly increasing canonical order", offset)
        case .duplicateOrCollidingMapKey(let offset):
            return ("Duplicate or canonically colliding CBOR map key", offset)
        case .floatNotAllowed(let offset):
            return ("Floating-point values are not allowed in DAG-CBOR", offset)
        case .nonFiniteFloatNotAllowed(let offset):
            return ("Non-finite floating-point value is not allowed", offset)
        case .disallowedTag(let tag, let offset):
            return ("Disallowed CBOR tag \(tag)", offset)
        case .invalidTag42CID(let offset):
            return ("Tag 42 payload must be a byte string starting with 0x00 and length > 1", offset)
        case .depthLimitExceeded(let offset):
            return ("CBOR nesting depth limit exceeded", offset)
        case .nodeLimitExceeded(let offset):
            return ("CBOR node count limit exceeded", offset)
        case .containerElementLimitExceeded(let offset):
            return ("CBOR container element count limit exceeded", offset)
        case .integerOutOfRange(let offset):
            return ("CBOR integer is out of representable range", offset)
        case .trailingBytes(let offset):
            return ("Unexpected trailing bytes after CBOR value", offset)
        case .typeMismatch(_, _, let offset):
            return ("CBOR type mismatch", offset)
        case .invalidLength(let offset):
            return ("CBOR length exceeds remaining input bytes", offset)
        case .invalidSimpleValue(let value, let offset):
            return ("Invalid CBOR simple value \(value)", offset)
        case .oddMapPairs(let offset):
            return ("Indefinite-length CBOR map terminated with odd number of items", offset)
        }
    }
}
