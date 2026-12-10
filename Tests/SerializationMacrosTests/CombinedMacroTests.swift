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

import SwiftSyntaxMacros
import SwiftSyntaxMacrosTestSupport
import SwiftSyntaxMacrosGenericTestSupport
import Testing
import SIMDSerializationMacros

/// Tests that verify correct behavior when multiple codable macros are stacked
/// on a single type. When peers are present:
/// - The first macro lexically generates a shared base `CodingFields` enum
/// - Each macro generates its own wrapper struct (e.g. `JSONCodingFields`, `CommonCodingFields`)
///   that holds a `base: CodingFields` value and conforms to the format-specific field protocol.
/// - encode/decode use wrapper struct field references.
@Suite("Combined Codable Macros")
struct CombinedMacroTests {

    // MARK: - @JSONCodable @CommonCodable (JSON first)

    @Test func jsonCodableAndCommonCodable() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            struct Person {
                let name: String
                let age: Int
            }
            """,
            expandedSource: #"""
            struct Person {
                let name: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum CodingFields {
                    case name
                    case age
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 3:
                            if _NewCodableMacroSupport.loadU24(_base) == 0x656761 {
                    return .age
                }
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "name":
                            .name
                        case "age":
                            .age
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var name: String? = nil
                var age: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Person {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.name else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.age else {
                    _missingIdx = 1
                    break _check
                }
                        return Person(name: _p0, age: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0age")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(32)
                            try structEncoder._encodePreformatted("\"age\":", value: self.age)
                            try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                        }
                    } else {
                        try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(32)
                            try structEncoder._encodePreformatted("\"name\":", value: self.name)
                            try structEncoder._encodePreformatted(",\"age\":", value: self.age)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &_s.name, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                guard try _d._trySpecField("\"age\":", into: &_s.age, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x2
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self).base {
                            case .name:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.name)
                }
                            case .age:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.age)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field.base {
                        case .name:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.name = try _valueDecoder.decode(String.self)
                        case .age:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.age = try _valueDecoder.decode(Int.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields(.name), value: self.name)
                        try structEncoder.encode(field: CommonCodingFields(.age), value: self.age)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Person {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField!.base {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .age:
                                age = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let name else {
                            _missingIdx = 0
                            break _check
                }
                guard let age else {
                    _missingIdx = 1
                    break _check
                }
                            return Person(name: name, age: age)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0age")
                    }
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    // MARK: - @CommonCodable @JSONCodable (Common first — order independence)

    @Test func commonCodableAndJSONCodable() {
        AssertMacroExpansion(
            """
            @CommonCodable @JSONCodable
            struct Person {
                let name: String
                let age: Int
            }
            """,
            expandedSource: #"""
            struct Person {
                let name: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum CodingFields {
                    case name
                    case age
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 3:
                            if _NewCodableMacroSupport.loadU24(_base) == 0x656761 {
                    return .age
                }
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "name":
                            .name
                        case "age":
                            .age
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields(.name), value: self.name)
                        try structEncoder.encode(field: CommonCodingFields(.age), value: self.age)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Person {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField!.base {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .age:
                                age = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let name else {
                            _missingIdx = 0
                            break _check
                }
                guard let age else {
                    _missingIdx = 1
                    break _check
                }
                            return Person(name: name, age: age)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0age")
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var name: String? = nil
                var age: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Person {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.name else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.age else {
                    _missingIdx = 1
                    break _check
                }
                        return Person(name: _p0, age: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0age")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(32)
                            try structEncoder._encodePreformatted("\"age\":", value: self.age)
                            try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                        }
                    } else {
                        try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(32)
                            try structEncoder._encodePreformatted("\"name\":", value: self.name)
                            try structEncoder._encodePreformatted(",\"age\":", value: self.age)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &_s.name, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                guard try _d._trySpecField("\"age\":", into: &_s.age, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x2
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self).base {
                            case .name:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.name)
                }
                            case .age:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.age)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field.base {
                        case .name:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.name = try _valueDecoder.decode(String.self)
                        case .age:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.age = try _valueDecoder.decode(Int.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    // MARK: - Mixed partial macros

    @Test func jsonEncodableAndCommonDecodable() {
        AssertMacroExpansion(
            """
            @JSONEncodable @CommonDecodable
            struct Item {
                let name: String
                let value: Int
            }
            """,
            expandedSource: #"""
            struct Item {
                let name: String
                let value: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                enum CodingFields {
                    case name
                    case value
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .value:
                            "value"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                        case 5:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x65756c61756c6176 {
                    return .value
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "name":
                            .name
                        case "value":
                            .value
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                struct JSONCodingFields: JSONOptimizedEncodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(34)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"value\":", value: self.value)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                struct CommonCodingFields: StaticStringDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Item {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var value: Int?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField!.base {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .value:
                                value = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let name else {
                            _missingIdx = 0
                            break _check
                }
                guard let value else {
                    _missingIdx = 1
                    break _check
                }
                            return Item(name: name, value: value)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0value")
                    }
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    @Test func commonEncodableAndJSONDecodable() {
        AssertMacroExpansion(
            """
            @CommonEncodable @JSONDecodable
            struct Item {
                let name: String
                let value: Int
            }
            """,
            expandedSource: #"""
            struct Item {
                let name: String
                let value: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                enum CodingFields {
                    case name
                    case value
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .value:
                            "value"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                        case 5:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x65756c61756c6176 {
                    return .value
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "name":
                            .name
                        case "value":
                            .value
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                struct CommonCodingFields: StaticStringEncodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields(.name), value: self.name)
                        try structEncoder.encode(field: CommonCodingFields(.value), value: self.value)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                struct JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var name: String? = nil
                var value: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Item {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.name else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.value else {
                    _missingIdx = 1
                    break _check
                }
                        return Item(name: _p0, value: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0value")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Item {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &_s.name, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                guard try _d._trySpecField("\"value\":", into: &_s.value, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x2
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self).base {
                            case .name:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.name)
                }
                            case .value:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.value)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field.base {
                        case .name:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.name = try _valueDecoder.decode(String.self)
                        case .value:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.value = try _valueDecoder.decode(Int.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    // MARK: - Empty struct with both macros

    @Test func emptyStructWithBothMacros() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            struct Empty {
            }
            """,
            expandedSource: """
            struct Empty {
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Empty: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 0) { _ throws(CodingError.Encoding) in
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Empty: JSONDecodable {
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Empty {
                    try decoder.decodeStruct { _ throws(CodingError.Decoding) in
                        Empty()
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Empty: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 0) { _ throws(CodingError.Encoding) in
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Empty: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Empty {
                    try decoder.decodeStruct { _ throws(CodingError.Decoding) in
                        Empty()
                    }
                }
            }
            """,
            macros: combinedTestMacros
        )
    }

    // MARK: - Custom CodingKey with both macros

    @Test func customCodingKeyWithBothMacros() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            struct Post {
                @CodingKey("date_published") let publishDate: String
                let title: String
            }
            """,
            expandedSource: #"""
            struct Post {
                let publishDate: String
                let title: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post {
                enum CodingFields {
                    case publishDate
                    case title
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .publishDate:
                            "date_published"
                        case .title:
                            "title"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x656c74696c746974 {
                    return .title
                }
                        case 14:
                            if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6275705f65746164) | (_NewCodableMacroSupport.loadU64(_base, offset: 6) ^ 0x64656873696c6275)) == 0 {
                    return .publishDate
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "date_published":
                            .publishDate
                        case "title":
                            .title
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var publishDate: String? = nil
                var title: String? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Post {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.publishDate else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.title else {
                    _missingIdx = 1
                    break _check
                }
                        return Post(publishDate: _p0, title: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "date_published\0title")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(44)
                        try structEncoder._encodePreformatted("\"date_published\":", value: self.publishDate)
                        try structEncoder._encodePreformatted(",\"title\":", value: self.title)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Post {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"date_published\":", into: &_s.publishDate, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                guard try _d._trySpecField("\"title\":", into: &_s.title, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x2
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self).base {
                            case .publishDate:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.publishDate)
                }
                            case .title:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.title)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Post {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field.base {
                        case .publishDate:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.publishDate = try _valueDecoder.decode(String.self)
                        case .title:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.title = try _valueDecoder.decode(String.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields(.publishDate), value: self.publishDate)
                        try structEncoder.encode(field: CommonCodingFields(.title), value: self.title)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Post {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var publishDate: String?
                        var title: String?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField!.base {
                            case .publishDate:
                                publishDate = try valueDecoder.decode(String.self)
                            case .title:
                                title = try valueDecoder.decode(String.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let publishDate else {
                            _missingIdx = 0
                            break _check
                }
                guard let title else {
                    _missingIdx = 1
                    break _check
                }
                            return Post(publishDate: publishDate, title: title)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "date_published\0title")
                    }
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    // MARK: - Enum with both macros

    @Test func enumWithBothMacros() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            enum Direction {
                case north
                case south
            }
            """,
            expandedSource: """
            enum Direction {
                case north
                case south
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction {
                enum CodingFields {
                    case north
                    case south

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .north:
                            "north"
                        case .south:
                            "south"
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields? {
                        switch _count {
                        case 5:
                            switch _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) {
                            case 0x6874726f74726f6e:
                            return .north
                            case 0x6874756f74756f73:
                            return .south
                            default:
                            break
                            }
                        default:
                            break
                        }
                        return nil
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "north":
                            .north
                        case "south":
                            .south
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        if let _matched = CodingFields._fieldRawBytes(_base, count: _count) {
                            return .init(_matched)
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .north:
                        try encoder._encodeEnumCaseSafe("north")
                    case .south:
                        try encoder._encodeEnumCaseSafe("south")
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction: JSONDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Direction {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField!.base {
                        case .north:
                            .north
                        case .south:
                            .south
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            if let _matched = CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count) {
                                return .init(_matched)
                            }
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .north:
                        try encoder.encodeEnumCase(CommonCodingFields(.north))
                    case .south:
                        try encoder.encodeEnumCase(CommonCodingFields(.south))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction: CommonDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Direction {
                    var _codingField: CommonCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField!.base {
                        case .north:
                            .north
                        case .south:
                            .south
                        }
                    }
                }
            }
            """,
            macros: combinedTestMacros
        )
    }

    // MARK: - Enum with associated values and both macros

    @Test func enumWithAssociatedValuesAndBothMacros() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            enum Shape {
                case circle(radius: Double)
                case point
            }
            """,
            expandedSource: """
            enum Shape {
                case circle(radius: Double)
                case point
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape {
                enum CodingFields {
                    case circle
                    case point

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .circle:
                            "circle"
                        case .point:
                            "point"
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields? {
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x746e696f6e696f70 {
                            return .point
                        }
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x656c637263726963 {
                            return .circle
                        }
                        default:
                            break
                        }
                        return nil
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "circle":
                            .circle
                        case "point":
                            .point
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                    }

                    enum CircleFields {
                        case radius

                        @inline(__always)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }

                        #if _endian(little)
                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CircleFields? {
                            switch _count {
                            case 6:
                                if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x7375696469646172 {
                                return .radius
                            }
                            default:
                                break
                            }
                            return nil
                        }
                        #endif

                        @_optimize(size)
                        static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CircleFields {
                            switch comparator {
                            case "radius":
                                .radius
                            default:
                                try CodingError._throwUnknownKey(key)
                            }
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        if let _matched = CodingFields._fieldRawBytes(_base, count: _count) {
                            return .init(_matched)
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct CircleFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                        var base: CodingFields.CircleFields
                        init(_ base: CodingFields.CircleFields) {
                            self.base = base
                        }

                        @_optimize(size)
                        var staticString: StaticString {
                            base.staticString
                        }

                        @inline(__always)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> CircleFields {
                            #if _endian(little)
                            if let _matched = CodingFields.CircleFields._fieldRawBytes(_base, count: _count) {
                                return .init(_matched)
                            }
                            try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                            #else
                            let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                            return .init(try CodingFields.CircleFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                            #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var radius: Double?
                            var _field: CircleFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(CircleFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field!.base {
                                case .radius:
                                    radius = try valueDecoder.decode(Double.self)
                                }
                            }
                            guard let radius else {
                                try CodingError._throwMissingRequiredFields()
                            }
                            return .circle(radius: radius)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .circle(let radius):
                        try encoder._encodeEnumCaseSafe("circle", associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.CircleFields(.radius), value: radius)
                        }
                    case .point:
                        try encoder._encodeEnumCaseSafe("point")
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape: JSONDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Shape {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField!.base {
                        case .circle:
                            try JSONCodingFields.CircleFields.decode(from: &valuesDecoder)
                        case .point:
                            .point
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            if let _matched = CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count) {
                                return .init(_matched)
                            }
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }

                    struct CircleFields: StaticStringCodingField {
                        var base: CodingFields.CircleFields
                        init(_ base: CodingFields.CircleFields) {
                            self.base = base
                        }

                        @inline(__always)
                        var staticString: StaticString {
                            base.staticString
                        }

                        @_optimize(size)
                        func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                            try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                        }

                        @inline(__always)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CircleFields {
                            #if _endian(little)
                            if _fastPath(key.isKnownASCII) {
                                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                                let _buf = _cmp.buffer
                                if let _matched = CodingFields.CircleFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count) {
                                    return .init(_matched)
                                }
                                try CodingError._throwUnknownKey(key)
                            }
                            #endif
                            return .init(try CodingFields.CircleFields.field(for: key, comparator: UTF8SpanComparator(key)))
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some CommonStructDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var radius: Double?
                            var _field: CircleFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(CircleFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field!.base {
                                case .radius:
                                    radius = try valueDecoder.decode(Double.self)
                                }
                            }
                            guard let radius else {
                                try CodingError._throwMissingRequiredFields()
                            }
                            return .circle(radius: radius)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .circle(let radius):
                        try encoder.encodeEnumCase(CommonCodingFields(.circle), associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: CommonCodingFields.CircleFields(.radius), value: radius)
                        }
                    case .point:
                        try encoder.encodeEnumCase(CommonCodingFields(.point))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape: CommonDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                    var _codingField: CommonCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField!.base {
                        case .circle:
                            try CommonCodingFields.CircleFields.decode(from: &valuesDecoder)
                        case .point:
                            .point
                        }
                    }
                }
            }
            """,
            macros: combinedTestMacros
        )
    }

    // MARK: - @CodableBy with both macros

    @Test func codableByWithBothMacros() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            struct Event {
                @CodableBy(.dateFormat(.iso8601))
                let timestamp: Date
                let name: String
            }
            """,
            expandedSource: #"""
            struct Event {
                let timestamp: Date
                let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event {
                enum CodingFields {
                    case timestamp
                    case name
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .timestamp:
                            "timestamp"
                        case .name:
                            "name"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                        case 9:
                            if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6d617473656d6974) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x706d617473656d69)) == 0 {
                    return .timestamp
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "timestamp":
                            .timestamp
                        case "name":
                            .name
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var timestamp: Date? = nil
                var name: String? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Event {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.timestamp else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.name else {
                    _missingIdx = 1
                    break _check
                }
                        return Event(timestamp: _p0, name: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "timestamp\0name")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(38)
                            try structEncoder._encodePreformatted("\"name\":", value: self.name)
                            try structEncoder._encodePreformatted(",\"timestamp\":") { valueEncoder throws(CodingError.Encoding) in
                                try valueEncoder.encode(self.timestamp, using: .dateFormat(.iso8601))
                            }
                        }
                    } else {
                        try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(38)
                            try structEncoder._encodePreformatted("\"timestamp\":") { valueEncoder throws(CodingError.Encoding) in
                                try valueEncoder.encode(self.timestamp, using: .dateFormat(.iso8601))
                            }
                            try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Event {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self).base {
                            case .timestamp:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    _s.timestamp = try _d.decode(using: .dateFormat(.iso8601))
                }
                            case .name:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.name)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Event {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field.base {
                        case .timestamp:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.timestamp = try _valueDecoder.decode(using: .dateFormat(.iso8601))
                        case .name:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.name = try _valueDecoder.decode(String.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields(.timestamp)) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.timestamp, using: .dateFormat(.iso8601))
                        }
                        try structEncoder.encode(field: CommonCodingFields(.name), value: self.name)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Event: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Event {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var timestamp: Date?
                        var name: String?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField!.base {
                            case .timestamp:
                                timestamp = try valueDecoder.decode(using: .dateFormat(.iso8601))
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let timestamp else {
                            _missingIdx = 0
                            break _check
                }
                guard let name else {
                    _missingIdx = 1
                    break _check
                }
                            return Event(timestamp: timestamp, name: name)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "timestamp\0name")
                    }
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    @Test func codableByComplexWithBothMacros() {
        AssertMacroExpansion(
            """
            @JSONCodable @CommonCodable
            struct Schedule {
                @CodableBy([.losslessStringConversion : [.dateFormat(.iso8601)]])
                let events: [(Int, [Date])]
            }
            """,
            expandedSource: #"""
            struct Schedule {
                let events: [(Int, [Date])]
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule {
                enum CodingFields {
                    case events
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .events:
                            "events"
                        case .unknown:
                            fatalError()
                        }
                    }

                    #if _endian(little)
                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x73746e656e657665 {
                    return .events
                }
                        default:
                            break
                        }
                        return .unknown
                    }
                    #endif

                    @_optimize(size)
                    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                        switch comparator {
                        case "events":
                            .events
                        default:
                            .unknown
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule {
                struct JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var events: [(Int, [Date])]? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Schedule {
                            guard let _p0 = self.events else {
                        try CodingError._throwMissingRequiredField("events")
                    }
                    return Schedule(events: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(19)
                        try structEncoder._encodePreformatted("\"events\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.events, using: .dictionary(key: .losslessStringConversion(), value: .array(.dateFormat(.iso8601))))
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Schedule {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self).base {
                            case .events:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    _s.events = try _d.decode(using: .dictionary(key: .losslessStringConversion(), value: .array(.dateFormat(.iso8601))))
                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Schedule {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field.base {
                        case .events:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.events = try _valueDecoder.decode(using: .dictionary(key: .losslessStringConversion(), value: .array(.dateFormat(.iso8601))))
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule {
                struct CommonCodingFields: StaticStringCodingField {
                    var base: CodingFields
                    init(_ base: CodingFields) {
                        self.base = base
                    }

                    @inline(__always)
                    var staticString: StaticString {
                        base.staticString
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                            let _buf = _cmp.buffer
                            return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                        }
                        #endif
                        return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields(.events)) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.events, using: .dictionary(key: .losslessStringConversion(), value: .array(.dateFormat(.iso8601))))
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Schedule: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Schedule {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var events: [(Int, [Date])]?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField!.base {
                            case .events:
                                events = try valueDecoder.decode(using: .dictionary(key: .losslessStringConversion(), value: .array(.dateFormat(.iso8601))))
                            case .unknown:
                                break
                            }
                        }
                        guard let events else {
                try CodingError._throwMissingRequiredField("events")
                        }
                        return Schedule(events: events)
                    }
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    // MARK: - Same-format split macros (@JSONEncodable @JSONDecodable)

    @Test func jsonEncodableAndJsonDecodable() {
        AssertMacroExpansion(
            """
            @JSONEncodable @JSONDecodable
            struct Person {
                let name: String
                let age: Int
            }
            """,
            expandedSource: #"""
            struct Person {
                let name: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case name
                    case age
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 3:
                    if _NewCodableMacroSupport.loadU24(_base) == 0x656761 {
                    return .age
                }
                case 4:
                    if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 3:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "age", count: 3) {
                    return .age
                }
                case 4:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "name", count: 4) {
                    return .name
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var name: String? = nil
                var age: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Person {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.name else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.age else {
                    _missingIdx = 1
                    break _check
                }
                        return Person(name: _p0, age: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0age")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(32)
                            try structEncoder._encodePreformatted("\"age\":", value: self.age)
                            try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                        }
                    } else {
                        try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(32)
                            try structEncoder._encodePreformatted("\"name\":", value: self.name)
                            try structEncoder._encodePreformatted(",\"age\":", value: self.age)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &_s.name, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                guard try _d._trySpecField("\"age\":", into: &_s.age, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x2
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.name)
                }
                            case .age:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.age)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return try _s._finish()
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .name:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.name = try _valueDecoder.decode(String.self)
                        case .age:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.age = try _valueDecoder.decode(Int.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }

    @Test func commonEncodableAndCommonDecodable() {
        AssertMacroExpansion(
            """
            @CommonEncodable @CommonDecodable
            struct Person {
                let name: String
                let age: Int
            }
            """,
            expandedSource: #"""
            struct Person {
                let name: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum CommonCodingFields: StaticStringCodingField {
                    case name
                    case age
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @_optimize(size)
                    func matches(_ key: UTF8Span) -> Bool {
                        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
                    }

                    @inline(never)
                    @_optimize(size)
                    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                case "age":
                    .age
                default:
                    .unknown
                }
                    }

                    @inline(never)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
                            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
                            case 3:
                                if _NewCodableMacroSupport.loadU24(_base) == 0x656761 {
                            return .age
                        }
                            case 4:
                                if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                            return .name
                        }
                            default:
                        break
                            }
                        }
                        return .unknown
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.age, value: self.age)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Person {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .age:
                                age = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let name else {
                            _missingIdx = 0
                            break _check
                }
                guard let age else {
                    _missingIdx = 1
                    break _check
                }
                            return Person(name: name, age: age)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "name\0age")
                    }
                }
            }
            """#,
            macros: combinedTestMacros
        )
    }
}

private let combinedTestMacros: [String: Macro.Type] = [
    "JSONCodable": JSONCodableMacro.self,
    "JSONEncodable": JSONEncodableMacro.self,
    "JSONDecodable": JSONDecodableMacro.self,
    "CommonCodable": CommonCodableMacro.self,
    "CommonEncodable": CommonEncodableMacro.self,
    "CommonDecodable": CommonDecodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "CodableDefault": CodableDefaultMacro.self,
    "CodableBy": CodableByMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
]
