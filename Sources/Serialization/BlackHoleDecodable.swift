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
enum BlackHoleDecodable {
    case blackhole
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension BlackHoleDecodable: JSONDecodable {
    @usableFromInline
    @_optimize(size)
    static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> BlackHoleDecodable {
        try decoder.state.skipValue()
        return .blackhole
    }

    @usableFromInline
    @_optimize(size)
    static func decode<D>(from decoder: inout D) throws(CodingError.Decoding) -> BlackHoleDecodable where D : JSONDecoderProtocol, D : ~Escapable {
        try decoder.decodeAny(BlackHoleVisitor())
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
struct BlackHoleVisitor: JSONDecodingVisitor {
    typealias DecodedValue = BlackHoleDecodable
        
    @_optimize(size)
    func visit(decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> DecodedValue {
        try decoder.decodeEachField { _ in
            // Do nothing.
        } andValue: { valueDecoder throws(CodingError.Decoding) in
            _ = try valueDecoder.decode(BlackHoleDecodable.self)
        }
        
        return .blackhole
    }
    
    @_optimize(size)
    func visit(decoder: inout some JSONArrayDecoder & ~Escapable) throws(CodingError.Decoding) -> DecodedValue {
        try decoder.decodeEachElement { valueDecoder throws(CodingError.Decoding) in
            _ = try valueDecoder.decode(BlackHoleDecodable.self)
        }
        
        return .blackhole
    }
    
    @_optimize(size) func visit<T: FixedWidthInteger>(_ integer: T) throws(CodingError.Decoding) -> BlackHoleDecodable { .blackhole }
    @_optimize(size) func visit<T: BinaryFloatingPoint>(_ number: T) throws(CodingError.Decoding) -> BlackHoleDecodable { .blackhole }
    
    var prefersArbitraryPrecisionNumbers: Bool { true }
    
    @_optimize(size) func visitArbitraryPrecisionNumber(_ span: UTF8Span) throws(CodingError.Decoding) -> DecodedValue { .blackhole }
    @_optimize(size) func visitArbitraryPrecisionNumber(_ string: String) throws(CodingError.Decoding) -> DecodedValue { .blackhole }
    @_optimize(size) func visitUTF8Bytes(_ buffer: UTF8Span) throws(CodingError.Decoding) -> BlackHoleDecodable { .blackhole }
    @_optimize(size) func visitString(_ string: String) throws(CodingError.Decoding) -> BlackHoleDecodable { .blackhole }
    @_optimize(size) func visit(_ bool: Bool) throws(CodingError.Decoding) -> BlackHoleDecodable { .blackhole }
    @_optimize(size) func visitNone() throws(CodingError.Decoding) -> BlackHoleDecodable { .blackhole }
}
