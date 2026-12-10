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

/// Internal protocol conformed to by macro-generated field enums/wrappers so
/// raw-byte decoders (`JSONParserDecoder`, `CBORParserDecoder`) can match unescaped
/// UTF-8 key bytes directly from the input buffer without constructing a `UTF8Span`
/// or `ParsedString` per field.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public protocol _RawKeyDecodingField: DecodingField {
    static func _fieldRawBytes(_ base: UnsafePointer<UInt8>, count: Int) throws(CodingError.Decoding) -> Self
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public typealias _JSONRawKeyDecodingField = _RawKeyDecodingField

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
public extension _RawKeyDecodingField {
    @inline(never)
    @_optimize(size)
    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> Self {
        let cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
        let buf = cmp.buffer
        let empty: StaticString = ""
        return try _fieldRawBytes(buf.baseAddress ?? empty.utf8Start, count: buf.count)
    }
}
