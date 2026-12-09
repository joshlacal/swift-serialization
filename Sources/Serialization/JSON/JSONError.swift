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
@frozen
@usableFromInline
enum JSONError: Swift.Error {
    @usableFromInline
    typealias SourceLocation = CodingError._Decoding.SourceLocation
    
    case cannotConvertEntireInputDataToUTF8
    case cannotConvertInputStringDataToUTF8(location: SourceLocation)
    case unexpectedCharacter(context: String? = nil, ascii: UInt8, location: SourceLocation)
    case unexpectedEndOfFile
    case tooManyNestedArraysOrDictionaries(location: SourceLocation? = nil)
    case invalidHexDigitSequence(String, location: SourceLocation)
    case invalidEscapedNullValue(location: SourceLocation)
    case invalidSpecialValue(expected: String, location: SourceLocation)
    case unexpectedEscapedCharacter(ascii: UInt8, location: SourceLocation)
    case unescapedControlCharacterInString(ascii: UInt8, location: SourceLocation)
    case expectedLowSurrogateUTF8SequenceAfterHighSurrogate(location: SourceLocation)
    case couldNotCreateUnicodeScalarFromUInt32(location: SourceLocation, unicodeScalarValue: UInt32)
    case numberWithLeadingZero(location: SourceLocation)
    case numberIsNotRepresentableInSwift(parsed: String)
    case singleFragmentFoundButNotAllowed

    // JSON5

    case unterminatedBlockComment

    @usableFromInline
    @_optimize(size)
    var debugDescription : String {
        Self.extractJSONErrorInfo(from: self).0
    }

    @usableFromInline
    @_optimize(size)
    var sourceLocation: SourceLocation? {
        switch self {
        case let .cannotConvertInputStringDataToUTF8(location), let .unexpectedCharacter(_, _, location):
            return location
        case let .tooManyNestedArraysOrDictionaries(location):
            return location
        case let .invalidHexDigitSequence(_, location), let .invalidEscapedNullValue(location), let .invalidSpecialValue(_, location):
            return location
        case let .unexpectedEscapedCharacter(_, location), let .unescapedControlCharacterInString(_, location), let .expectedLowSurrogateUTF8SequenceAfterHighSurrogate(location):
            return location
        case let .couldNotCreateUnicodeScalarFromUInt32(location, _), let .numberWithLeadingZero(location):
            return location
        default:
            return nil
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension JSONError {
    @usableFromInline
    @inline(never)
    @_optimize(size)
    func at(_ path: CodingPath) -> CodingError.Decoding {
        let (description, location) = Self.extractJSONErrorInfo(from: self)
        
        // NOTE: underlyingError stays nil: CodingError.Underlying is description-only and the JSONError's description
        // and source location are already carried by debugDescription/sourceLocation. Open question: populate it anyway?
        return CodingError.dataCorrupted(at: path, debugDescription: description, underlyingError: nil, sourceLocation: location)
    }
    
    @usableFromInline
    @inline(never)
    @_optimize(size)
    func at(_ path: CodingPath, encodingValueDescription: String) -> CodingError.Encoding {
        let (description, _) = Self.extractJSONErrorInfo(from: self)
        
        // NOTE: CodingError._Encoding has no underlyingError slot; the JSONError is conveyed only via debugDescription.
        return CodingError._Encoding.init(kind: .invalidValue(valueDescription: encodingValueDescription), codingPath: path, debugDescription: description)
    }
    
    @inline(never)
    @_optimize(size)
    private static func _formatByte(_ ascii: UInt8) -> String {
        if ascii < 0x80 {
            let single: InlineArray<1, UInt8> = [ascii]
            return String(copying: UTF8Span(unchecked: single.span, isKnownASCII: true))
        }
        let pair: InlineArray<2, UInt8> = [0xC0 | (ascii &>> 6), 0x80 | (ascii & 0x3F)]
        return String(copying: UTF8Span(unchecked: pair.span, isKnownASCII: false))
    }

    @inline(never)
    @_optimize(size)
    private static func _formatHex(_ value: UInt32) -> String {
        let digits: StaticString = "0123456789abcdef"
        var buf = InlineArray<8, UInt8>(repeating: 0)
        var v = value
        var idx = 8
        repeat {
            idx &-= 1
            buf[idx] = digits.utf8Start[Int(v & 0xF)]
            v &>>= 4
        } while v != 0
        return String(copying: UTF8Span(unchecked: buf.span.extracting(idx..<8), isKnownASCII: true))
    }

    @inline(never)
    @_optimize(size)
    private static func _join(_ a: StaticString, _ b: String, _ c: StaticString = "") -> String {
        var out = String(copying: UTF8Span(unchecked: Span<UInt8>(_unsafeStart: a.utf8Start, count: a.utf8CodeUnitCount), isKnownASCII: true))
        out.append(b)
        if c.utf8CodeUnitCount > 0 {
            out.append(String(copying: UTF8Span(unchecked: Span<UInt8>(_unsafeStart: c.utf8Start, count: c.utf8CodeUnitCount), isKnownASCII: true)))
        }
        return out
    }

    @inline(never)
    @_optimize(size)
    private static func extractJSONErrorInfo(from jsonError: JSONError) -> (String, CodingError._Decoding.SourceLocation?) {
        switch jsonError {
        case .cannotConvertEntireInputDataToUTF8:
            return ("Data conversion failure", nil)
        case .cannotConvertInputStringDataToUTF8(let location):
            return ("Data conversion failure", location)
        case .unexpectedCharacter(let context, let ascii, let location):
            var desc = _join("Unexpected character '", _formatByte(ascii), "'")
            if let context {
                desc.append(_join(" (", context, ")"))
            }
            return (desc, location)
        case .unexpectedEndOfFile:
            return ("Unexpected end of file", nil)
        case .tooManyNestedArraysOrDictionaries(let location):
            return ("Too many nested containers", location)
        case .invalidHexDigitSequence(let sequence, let location):
            return (_join("Invalid hex sequence '", sequence, "'"), location)
        case .invalidEscapedNullValue(let location):
            return ("Invalid escape sequence (null)", location)
        case .invalidSpecialValue(let expected, let location):
            return (_join("Invalid ", expected, " value"), location)
        case .unexpectedEscapedCharacter(let ascii, let location):
            return (_join("Invalid escape sequence '", _formatByte(ascii), "'"), location)
        case .unescapedControlCharacterInString(let ascii, let location):
            return (_join("Unescaped control character '0x", _formatHex(UInt32(ascii)), "'"), location)
        case .expectedLowSurrogateUTF8SequenceAfterHighSurrogate(let location):
            return ("Invalid UTF-8 sequence (surrogate pair)", location)
        case .couldNotCreateUnicodeScalarFromUInt32(let location, let value):
            return (_join("Invalid unicode scalar value '0x", _formatHex(value), "'"), location)
        case .numberWithLeadingZero(let location):
            return ("Invalid number: leading zero", location)
        case .numberIsNotRepresentableInSwift(let parsed):
            return (_join("Invalid number: ", parsed), nil)
        case .singleFragmentFoundButNotAllowed:
            return ("Invalid JSON structure (single fragment not allowed)", nil)
        case .unterminatedBlockComment:
            return ("Unterminated comment", nil)
        }
    }
}

// MARK: - Mixed Error Handling

// A typed union of the two error types that can be thrown during JSON decoding.
// This avoids the need for `any Error` existential catch blocks.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen @usableFromInline
enum _JSONDecodingError: Error {
    case json(JSONError)
    case decoding(CodingError.Decoding)
}

// Tag types for the `^^` operator. These allow syntax like `try expr ^^ .decodingError`
// by giving the compiler a concrete enum type to resolve the shorthand member
// expression against. This is a little more ergonomic than `try expr ^^ CodingError.Decoding.self`
// Ideally `^^` would be a postfix unary operator with the throws(X) type of the
// autoclosure used to disambiguate overloads, but that currently isn't implemented
// by the language.
@frozen @usableFromInline enum _LiftJSON { case jsonError }
@frozen @usableFromInline enum _LiftCoding { case decodingError }

// Operator for lifting typed-throw expressions into _JSONDecodingError.
// Uses CastingPrecedence (same as `as`/`is`) because `^^` is semantically
// behaving as a cast for the error type.
infix operator ^^: CastingPrecedence

// Lifts a `JSONError`-throwing expression into `_JSONDecodingError`.
// Usage: `try expr ^^ .jsonError`
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@inlinable @inline(__always)
func ^^ <T: ~Copyable>(
    _ body: @autoclosure () throws(JSONError) -> T,
    _ tag: _LiftJSON
) throws(_JSONDecodingError) -> T {
    do throws(JSONError) {
        return try body()
    } catch {
        throw .json(error)
    }
}

// Lifts a `CodingError.Decoding`-throwing expression into `_JSONDecodingError`.
// Usage: `try expr ^^ .decodingError`
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@inlinable @inline(__always)
func ^^ <T: ~Copyable>(
    _ body: @autoclosure () throws(CodingError.Decoding) -> T,
    _ tag: _LiftCoding
) throws(_JSONDecodingError) -> T {
    do throws(CodingError.Decoding) {
        return try body()
    } catch {
        throw .decoding(error)
    }
}
