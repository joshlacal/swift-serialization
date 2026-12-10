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

@Suite("@JSONCodable Macro")
struct JSONCodableMacroTests {

    @Test func basicStruct() {
        AssertMacroExpansion(
            """
            @JSONCodable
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
            macros: codableTestMacros
        )
    }

    @Test func optionalProperty() {
        AssertMacroExpansion(
            """
            @JSONCodable
            struct Item {
                let name: String
                let rating: Double?
            }
            """,
            expandedSource: #"""
            struct Item {
                let name: String
                let rating: Double?
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case name
                    case rating
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .rating:
                            "rating"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 4:
                    if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                case 6:
                    if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x676e697469746172 {
                    return .rating
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 4:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "name", count: 4) {
                    return .name
                }
                case 6:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "rating", count: 6) {
                    return .rating
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var name: String? = nil
                var rating: Double? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Item {
                            guard let _p0 = self.name else {
                        try CodingError._throwMissingRequiredField("name")
                    }
                    return Item(name: _p0, rating: self.rating)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(35)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"rating\":", value: self.rating)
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
                if _d._tryMatchSpecKey("\"rating\":", cursor: _c) {
                    _s.rating = try _d.decode(Double?.self)
                    _s._seen |= 0x2
                    _c.hasMore = try _d._advanceObjectField(&_c)
                }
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
                            case .rating:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    _s.rating = try _d.decode(Double?.self)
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
                        switch _field {
                        case .name:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.name = try _valueDecoder.decode(String.self)
                        case .rating:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.rating = try _valueDecoder.decode(Double?.self)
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
            macros: codableTestMacros
        )
    }

    @Test func customCodingKey() {
        AssertMacroExpansion(
            """
            @JSONCodable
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
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case publishDate
                    case title
                    case unknown

                    @inline(never)
                    @_optimize(size)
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

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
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
                #else
                switch _count {
                case 5:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "title", count: 5) {
                    return .title
                }
                case 14:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "date_published", count: 14) {
                    return .publishDate
                }
                default:
                    break
                }
                return .unknown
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
                            switch try _d._readFieldKey(JSONCodingFields.self) {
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
                        switch _field {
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
            """#,
            macros: codableTestMacros
        )
    }

    @Test func emptyStruct() {
        AssertMacroExpansion(
            """
            @JSONCodable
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
            """,
            macros: codableTestMacros
        )
    }

    @Test func defaultValue() {
        AssertMacroExpansion(
            """
            @JSONCodable
            struct Config {
                let name: String
                @CodableDefault("en") let locale: String
            }
            """,
            expandedSource: #"""
            struct Config {
                let name: String
                let locale: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case name
                    case locale
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .locale:
                            "locale"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 4:
                    if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                    return .name
                }
                case 6:
                    if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x656c616361636f6c {
                    return .locale
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 4:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "name", count: 4) {
                    return .name
                }
                case 6:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "locale", count: 6) {
                    return .locale
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var name: String? = nil
                var locale: String? = nil
                var _seen: UInt64 = 0
                        init() {
                }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(35)
                            try structEncoder._encodePreformatted("\"locale\":", value: self.locale)
                            try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                        }
                    } else {
                        try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(35)
                            try structEncoder._encodePreformatted("\"name\":", value: self.name)
                            try structEncoder._encodePreformatted(",\"locale\":", value: self.locale)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Config {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &_s.name, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                if try _d._trySpecField("\"locale\":", into: &_s.locale, cursor: &_c) {
                    _s._seen |= 0x2
                }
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
                            case .locale:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.locale)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let _p0 = _s.name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Config(name: _p0, locale: _s.locale ?? "en")
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Config {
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
                        case .locale:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.locale = try _valueDecoder.decode(String.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    guard let _p0 = _s.name else {
                try CodingError._throwMissingRequiredField("name")
                    }
                    return Config(name: _p0, locale: _s.locale ?? "en")
                }
            }
            """#,
            macros: codableTestMacros
        )
    }

    @Test func aliasFullRoundtrip() {
        AssertMacroExpansion(
            """
            @JSONCodable
            struct User {
                @DecodableAlias("user_name") let userName: String
            }
            """,
            expandedSource: #"""
            struct User {
                let userName: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case userName
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "userName"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 8:
                    if _NewCodableMacroSupport.loadU64(_base) == 0x656d614e72657375 {
                    return .userName
                }
                case 9:
                    if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6d616e5f72657375) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x656d616e5f726573)) == 0 {
                    return .userName
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 8:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "userName", count: 8) {
                    return .userName
                }
                case 9:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "user_name", count: 9) {
                    return .userName
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var userName: String? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> User {
                            guard let _p0 = self.userName else {
                        try CodingError._throwMissingRequiredField("userName")
                    }
                    return User(userName: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(21)
                        try structEncoder._encodePreformatted("\"userName\":", value: self.userName)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .userName:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.userName)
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .userName:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.userName = try _valueDecoder.decode(String.self)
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
            macros: codableTestMacros
        )
    }

    @Test func aliasCombinedWithCodingKey() {
        AssertMacroExpansion(
            """
            @JSONCodable
            struct User {
                @CodingKey("user_name") @DecodableAlias("username") let userName: String
            }
            """,
            expandedSource: #"""
            struct User {
                let userName: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case userName
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "user_name"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 8:
                    if _NewCodableMacroSupport.loadU64(_base) == 0x656d616e72657375 {
                    return .userName
                }
                case 9:
                    if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6d616e5f72657375) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x656d616e5f726573)) == 0 {
                    return .userName
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 8:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "username", count: 8) {
                    return .userName
                }
                case 9:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "user_name", count: 9) {
                    return .userName
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var userName: String? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> User {
                            guard let _p0 = self.userName else {
                        try CodingError._throwMissingRequiredField("user_name")
                    }
                    return User(userName: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(22)
                        try structEncoder._encodePreformatted("\"user_name\":", value: self.userName)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .userName:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.userName)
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .userName:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.userName = try _valueDecoder.decode(String.self)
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
            macros: codableTestMacros
        )
    }

    @Test func publicStructEmitsPublicMembers() {
        AssertMacroExpansion(
            """
            @JSONCodable
            public struct Person {
                public let name: String
                public let age: Int
            }
            """,
            expandedSource: #"""
            public struct Person {
                public let name: String
                public let age: Int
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
                public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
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
                public static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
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
                public static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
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
            macros: codableTestMacros
        )
    }

    @Test func packageStructEmitsPackageMembers() {
        AssertMacroExpansion(
            """
            @JSONCodable
            package struct Person {
                package let name: String
            }
            """,
            expandedSource: #"""
            package struct Person {
                package let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case name
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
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
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Person {
                            guard let _p0 = self.name else {
                        try CodingError._throwMissingRequiredField("name")
                    }
                    return Person(name: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                package func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(17)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONDecodable {
                @inline(never)
                package static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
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
                package static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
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
            macros: codableTestMacros
        )
    }

    @Test func errorOnNonStruct() {
        AssertMacroExpansion(
            """
            @JSONCodable
            class NotAStruct {
                let name: String = ""
            }
            """,
            expandedSource: """
            class NotAStruct {
                let name: String = ""
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@JSONCodable can only be applied to structs or enums", line: 1, column: 1),
            ],
            macros: codableTestMacros
        )
    }

    // MARK: - Enum Tests

    @Test func enumNoAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONCodable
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
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case north
                    case south

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .north:
                            "north"
                        case .south:
                            "south"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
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
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "north", count: 5) {
                            return .north
                        }
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "south", count: 5) {
                            return .south
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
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
                        return switch _codingField! {
                        case .north:
                            .north
                        case .south:
                            .south
                        }
                    }
                }
            }
            """,
            macros: codableTestMacros
        )
    }

    @Test func enumWithAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONCodable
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
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case circle
                    case point

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .circle:
                            "circle"
                        case .point:
                            "point"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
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
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "point", count: 5) {
                            return .point
                        }
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "circle", count: 6) {
                            return .circle
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }

                    enum CircleFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                        case radius

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }

                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> CircleFields {
                        #if _endian(little)
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x7375696469646172 {
                            return .radius
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "radius", count: 6) {
                            return .radius
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var radius: Double?
                            var _field: CircleFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(CircleFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field! {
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
                            try valueEncoder.encode(field: JSONCodingFields.CircleFields.radius, value: radius)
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
                        return switch _codingField! {
                        case .circle:
                            try JSONCodingFields.CircleFields.decode(from: &valuesDecoder)
                        case .point:
                            .point
                        }
                    }
                }
            }
            """,
            macros: codableTestMacros
        )
    }

    @Test func publicEnumEmitsPublicMembers() {
        AssertMacroExpansion(
            """
            @JSONCodable
            public enum Shape {
                case circle(radius: Double)
                case point
            }
            """,
            expandedSource: """
            public enum Shape {
                case circle(radius: Double)
                case point
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case circle
                    case point

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .circle:
                            "circle"
                        case .point:
                            "point"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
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
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "point", count: 5) {
                            return .point
                        }
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "circle", count: 6) {
                            return .circle
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }

                    enum CircleFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                        case radius

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }

                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> CircleFields {
                        #if _endian(little)
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x7375696469646172 {
                            return .radius
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "radius", count: 6) {
                            return .radius
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var radius: Double?
                            var _field: CircleFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(CircleFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field! {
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
                public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .circle(let radius):
                        try encoder._encodeEnumCaseSafe("circle", associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.CircleFields.radius, value: radius)
                        }
                    case .point:
                        try encoder._encodeEnumCaseSafe("point")
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape: JSONDecodable {
                @_optimize(size)
                public static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Shape {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField! {
                        case .circle:
                            try JSONCodingFields.CircleFields.decode(from: &valuesDecoder)
                        case .point:
                            .point
                        }
                    }
                }
            }
            """,
            macros: codableTestMacros
        )
    }

    @Test func enumWithCustomCodingKey() {
        AssertMacroExpansion(
            """
            @JSONCodable
            enum Status {
                @CodingKey("in_progress") case inProgress
                case done
            }
            """,
            expandedSource: """
            enum Status {
                case inProgress
                case done
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case inProgress
                    case done

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .inProgress:
                            "in_progress"
                        case .done:
                            "done"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656e6f64 {
                            return .done
                        }
                        case 11:
                            if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x72676f72705f6e69) | (_NewCodableMacroSupport.loadU64(_base, offset: 3) ^ 0x73736572676f7270)) == 0 {
                            return .inProgress
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "done", count: 4) {
                            return .done
                        }
                        case 11:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "in_progress", count: 11) {
                            return .inProgress
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .inProgress:
                        try encoder._encodeEnumCaseSafe("in_progress")
                    case .done:
                        try encoder._encodeEnumCaseSafe("done")
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: JSONDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Status {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField! {
                        case .inProgress:
                            .inProgress
                        case .done:
                            .done
                        }
                    }
                }
            }
            """,
            macros: codableTestMacros
        )
    }

    @Test func enumWithDecodableAlias() {
        AssertMacroExpansion(
            """
            @JSONCodable
            enum Status {
                @DecodableAlias("in-progress") @CodingKey("in_progress") case inProgress
                case done
            }
            """,
            expandedSource: """
            enum Status {
                case inProgress
                case done
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case inProgress
                    case done

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .inProgress:
                            "in_progress"
                        case .done:
                            "done"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x656e6f64 {
                            return .done
                        }
                        case 11:
                            switch _NewCodableMacroSupport.loadU64(_base) {
                            case 0x72676f72705f6e69:
                                if _NewCodableMacroSupport.loadU64(_base, offset: 3) == 0x73736572676f7270 {
                                return .inProgress
                            }
                            case 0x72676f72702d6e69:
                                if _NewCodableMacroSupport.loadU64(_base, offset: 3) == 0x73736572676f7270 {
                                return .inProgress
                            }
                            default:
                            break
                            }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "done", count: 4) {
                            return .done
                        }
                        case 11:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "in_progress", count: 11) {
                            return .inProgress
                        }
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "in-progress", count: 11) {
                            return .inProgress
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .inProgress:
                        try encoder._encodeEnumCaseSafe("in_progress")
                    case .done:
                        try encoder._encodeEnumCaseSafe("done")
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: JSONDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Status {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField! {
                        case .inProgress:
                            .inProgress
                        case .done:
                            .done
                        }
                    }
                }
            }
            """,
            macros: codableTestMacros
        )
    }


    // MARK: - CodableBy tests

    @Test func codableBy() {
        AssertMacroExpansion(
        """
        @JSONCodable
        struct MyType {
            @CodableBy(.dateFormat(.iso8601))
            let foo: Date
        }
        """,
        expandedSource:
        #"""
        struct MyType {
            let foo: Date
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType {
            enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                case foo
                case unknown

                @inline(never)
                @_optimize(size)
                var staticString: StaticString {
                    switch self {
                    case .foo:
                        "foo"
                    case .unknown:
                        fatalError()
                    }
                }

                @inline(never)
                static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            switch _count {
            case 3:
                if _NewCodableMacroSupport.loadU24(_base) == 0x6f6f66 {
                return .foo
            }
            default:
                break
            }
            return .unknown
            #else
            switch _count {
            case 3:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "foo", count: 3) {
                return .foo
            }
            default:
                break
            }
            return .unknown
            #endif
                }

                struct _DecodeState: ~Copyable {
                    var foo: Date? = nil
            var _seen: UInt64 = 0
                    init() {
            }

                    @_optimize(size)
                    @inline(never)
                    consuming func _finish() throws(CodingError.Decoding) -> MyType {
                        guard let _p0 = self.foo else {
                    try CodingError._throwMissingRequiredField("foo")
                }
                return MyType(foo: _p0)
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                    structEncoder._reserveCompactCapacity(16)
                    try structEncoder._encodePreformatted("\"foo\":") { valueEncoder throws(CodingError.Encoding) in
                        try valueEncoder.encode(self.foo, using: .dateFormat(.iso8601))
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONDecodable {
            @inline(never)
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var _s = JSONCodingFields._DecodeState()
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .foo:
            if (_s._seen & 0x1) != 0 {
                try _d._skipUnknownValue(&_c)
            } else {
                _s._seen |= 0x1
                _s.foo = try _d.decode(using: .dateFormat(.iso8601))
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
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout JSONCodingFields._DecodeState,
                    _ _field: JSONCodingFields,
                    _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                ) throws(CodingError.Decoding) {
                    switch _field {
                    case .foo:
            if (_s._seen & 0x1) != 0 {
                return
            }
            _s._seen |= 0x1
            _s.foo = try _valueDecoder.decode(using: .dateFormat(.iso8601))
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
        macros: codableTestMacros)
    }

    @Test func codableByISO8601WithOptions() {
        AssertMacroExpansion(
        """
        @JSONCodable
        struct MyType {
            @CodableBy(.dateFormat(.iso8601(.init(includingFractionalSeconds: true))))
            let timestamp: Date
        }
        """,
        expandedSource:
        #"""
        struct MyType {
            let timestamp: Date
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType {
            enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                case timestamp
                case unknown

                @inline(never)
                @_optimize(size)
                var staticString: StaticString {
                    switch self {
                    case .timestamp:
                        "timestamp"
                    case .unknown:
                        fatalError()
                    }
                }

                @inline(never)
                static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            switch _count {
            case 9:
                if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6d617473656d6974) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x706d617473656d69)) == 0 {
                return .timestamp
            }
            default:
                break
            }
            return .unknown
            #else
            switch _count {
            case 9:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "timestamp", count: 9) {
                return .timestamp
            }
            default:
                break
            }
            return .unknown
            #endif
                }

                struct _DecodeState: ~Copyable {
                    var timestamp: Date? = nil
            var _seen: UInt64 = 0
                    init() {
            }

                    @_optimize(size)
                    @inline(never)
                    consuming func _finish() throws(CodingError.Decoding) -> MyType {
                        guard let _p0 = self.timestamp else {
                    try CodingError._throwMissingRequiredField("timestamp")
                }
                return MyType(timestamp: _p0)
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                    structEncoder._reserveCompactCapacity(22)
                    try structEncoder._encodePreformatted("\"timestamp\":") { valueEncoder throws(CodingError.Encoding) in
                        try valueEncoder.encode(self.timestamp, using: .dateFormat(.iso8601(.init(includingFractionalSeconds: true))))
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONDecodable {
            @inline(never)
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var _s = JSONCodingFields._DecodeState()
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .timestamp:
            if (_s._seen & 0x1) != 0 {
                try _d._skipUnknownValue(&_c)
            } else {
                _s._seen |= 0x1
                _s.timestamp = try _d.decode(using: .dateFormat(.iso8601(.init(includingFractionalSeconds: true))))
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
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout JSONCodingFields._DecodeState,
                    _ _field: JSONCodingFields,
                    _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                ) throws(CodingError.Decoding) {
                    switch _field {
                    case .timestamp:
            if (_s._seen & 0x1) != 0 {
                return
            }
            _s._seen |= 0x1
            _s.timestamp = try _valueDecoder.decode(using: .dateFormat(.iso8601(.init(includingFractionalSeconds: true))))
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
        macros: codableTestMacros)
    }

    @Test func codableByBase64() {
        AssertMacroExpansion(
        """
        @JSONCodable
        struct MyType {
            @CodableBy(.base64)
            let payload: Data
        }
        """,
        expandedSource:
        #"""
        struct MyType {
            let payload: Data
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType {
            enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                case payload
                case unknown

                @inline(never)
                @_optimize(size)
                var staticString: StaticString {
                    switch self {
                    case .payload:
                        "payload"
                    case .unknown:
                        fatalError()
                    }
                }

                @inline(never)
                static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            switch _count {
            case 7:
                if _NewCodableMacroSupport.loadPacked5to7(_base, count: 7) == 0x64616f6c6c796170 {
                return .payload
            }
            default:
                break
            }
            return .unknown
            #else
            switch _count {
            case 7:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "payload", count: 7) {
                return .payload
            }
            default:
                break
            }
            return .unknown
            #endif
                }

                struct _DecodeState: ~Copyable {
                    var payload: Data? = nil
            var _seen: UInt64 = 0
                    init() {
            }

                    @_optimize(size)
                    @inline(never)
                    consuming func _finish() throws(CodingError.Decoding) -> MyType {
                        guard let _p0 = self.payload else {
                    try CodingError._throwMissingRequiredField("payload")
                }
                return MyType(payload: _p0)
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                    structEncoder._reserveCompactCapacity(20)
                    try structEncoder._encodePreformatted("\"payload\":") { valueEncoder throws(CodingError.Encoding) in
                        try valueEncoder.encode(self.payload, using: .base64)
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONDecodable {
            @inline(never)
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var _s = JSONCodingFields._DecodeState()
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .payload:
            if (_s._seen & 0x1) != 0 {
                try _d._skipUnknownValue(&_c)
            } else {
                _s._seen |= 0x1
                _s.payload = try _d.decode(using: .base64)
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
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout JSONCodingFields._DecodeState,
                    _ _field: JSONCodingFields,
                    _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                ) throws(CodingError.Decoding) {
                    switch _field {
                    case .payload:
            if (_s._seen & 0x1) != 0 {
                return
            }
            _s._seen |= 0x1
            _s.payload = try _valueDecoder.decode(using: .base64)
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
        macros: codableTestMacros)
    }

    @Test func codableByMultipleFields() {
        AssertMacroExpansion(
        """
        @JSONCodable
        struct MyType {
            @CodableBy(.dateFormat(.iso8601))
            let createdAt: Date
            let name: String
            @CodableBy(.base64)
            let data: Data
        }
        """,
        expandedSource:
        #"""
        struct MyType {
            let createdAt: Date
            let name: String
            let data: Data
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType {
            enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                case createdAt
                case name
                case data
                case unknown

                @inline(never)
                @_optimize(size)
                var staticString: StaticString {
                    switch self {
                    case .createdAt:
                        "createdAt"
                    case .name:
                        "name"
                    case .data:
                        "data"
                    case .unknown:
                        fatalError()
                    }
                }

                @inline(never)
                static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            switch _count {
            case 4:
                switch _NewCodableMacroSupport.loadU32(_base) {
                case 0x656d616e:
                return .name
                case 0x61746164:
                return .data
                default:
                break
                }
            case 9:
                if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x4164657461657263) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x7441646574616572)) == 0 {
                return .createdAt
            }
            default:
                break
            }
            return .unknown
            #else
            switch _count {
            case 4:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "name", count: 4) {
                return .name
            }
                if _NewCodableMacroSupport.rawBytesEqual(_base, "data", count: 4) {
                return .data
            }
            case 9:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "createdAt", count: 9) {
                return .createdAt
            }
            default:
                break
            }
            return .unknown
            #endif
                }

                struct _DecodeState: ~Copyable {
                    var createdAt: Date? = nil
            var name: String? = nil
            var data: Data? = nil
            var _seen: UInt64 = 0
                    init() {
            }

                    @_optimize(size)
                    @inline(never)
                    consuming func _finish() throws(CodingError.Decoding) -> MyType {
                        let _missingIdx: Int
                _check: do {
                    guard let _p0 = self.createdAt else {
                    _missingIdx = 0
                    break _check
            }
            guard let _p1 = self.name else {
                _missingIdx = 1
                break _check
            }
            guard let _p2 = self.data else {
                _missingIdx = 2
                break _check
            }
                    return MyType(createdAt: _p0, name: _p1, data: _p2)
                }
                try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "createdAt\0name\0data")
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                if _slowPath(encoder._sortedKeys) {
                    try encoder._encodeStructFieldsSorted(count: 3) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(54)
                        try structEncoder._encodePreformatted("\"createdAt\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.createdAt, using: .dateFormat(.iso8601))
                        }
                        try structEncoder._encodePreformatted(",\"data\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.data, using: .base64)
                        }
                        try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                    }
                } else {
                    try encoder.encodeStructFields(count: 3) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(54)
                        try structEncoder._encodePreformatted("\"createdAt\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.createdAt, using: .dateFormat(.iso8601))
                        }
                        try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"data\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.data, using: .base64)
                        }
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONDecodable {
            @inline(never)
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var _s = JSONCodingFields._DecodeState()
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .createdAt:
            if (_s._seen & 0x1) != 0 {
                try _d._skipUnknownValue(&_c)
            } else {
                _s._seen |= 0x1
                _s.createdAt = try _d.decode(using: .dateFormat(.iso8601))
            }
                        case .name:
                            if (_s._seen & 0x2) != 0 {
                                try _d._skipUnknownValue(&_c)
                            } else {
                                _s._seen |= 0x2
                                try _d._decodeField(into: &_s.name)
                            }
                        case .data:
                            if (_s._seen & 0x4) != 0 {
                                try _d._skipUnknownValue(&_c)
                            } else {
                                _s._seen |= 0x4
                                _s.data = try _d.decode(using: .base64)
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
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout JSONCodingFields._DecodeState,
                    _ _field: JSONCodingFields,
                    _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                ) throws(CodingError.Decoding) {
                    switch _field {
                    case .createdAt:
            if (_s._seen & 0x1) != 0 {
                return
            }
            _s._seen |= 0x1
            _s.createdAt = try _valueDecoder.decode(using: .dateFormat(.iso8601))
                    case .name:
                        if (_s._seen & 0x2) != 0 {
                return
            }
                        _s._seen |= 0x2
                        _s.name = try _valueDecoder.decode(String.self)
                    case .data:
                        if (_s._seen & 0x4) != 0 {
                return
            }
                        _s._seen |= 0x4
                        _s.data = try _valueDecoder.decode(using: .base64)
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
        macros: codableTestMacros)
    }
    
    @Test func codableByComplex() {
        AssertMacroExpansion("""
            @JSONCodable
            struct CodableByDictionaryWithLosslessKeyAndArrayValue {
                @CodableBy([.pass : [.dateFormat(.iso8601)]])
                let schedule: [UInt8: [Date]]
            }
            """,
            expandedSource: #"""
            struct CodableByDictionaryWithLosslessKeyAndArrayValue {
                let schedule: [UInt8: [Date]]
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension CodableByDictionaryWithLosslessKeyAndArrayValue {
                enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                    case schedule
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .schedule:
                            "schedule"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 8:
                    if _NewCodableMacroSupport.loadU64(_base) == 0x656c756465686373 {
                    return .schedule
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 8:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "schedule", count: 8) {
                    return .schedule
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var schedule: [UInt8: [Date]]? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> CodableByDictionaryWithLosslessKeyAndArrayValue {
                            guard let _p0 = self.schedule else {
                        try CodingError._throwMissingRequiredField("schedule")
                    }
                    return CodableByDictionaryWithLosslessKeyAndArrayValue(schedule: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension CodableByDictionaryWithLosslessKeyAndArrayValue: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(21)
                        try structEncoder._encodePreformatted("\"schedule\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.schedule, using: .dictionary(key: .passthrough(), value: .array(.dateFormat(.iso8601))))
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension CodableByDictionaryWithLosslessKeyAndArrayValue: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> CodableByDictionaryWithLosslessKeyAndArrayValue {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .schedule:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    _s.schedule = try _d.decode(using: .dictionary(key: .passthrough(), value: .array(.dateFormat(.iso8601))))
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> CodableByDictionaryWithLosslessKeyAndArrayValue {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .schedule:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.schedule = try _valueDecoder.decode(using: .dictionary(key: .passthrough(), value: .array(.dateFormat(.iso8601))))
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
            macros: codableTestMacros)
    }

    // MARK: - CodableBy diagnostic tests

    @Test func codableByInvalidCollectionLiterals() {
        AssertMacroExpansion(
        """
        @JSONCodable
        struct BadStrategies {
            @CodableBy([.losslessStringConversion, .pass])
            let tooManyArray: [Int]
            @CodableBy([])
            let emptyArray: [Int]
            @CodableBy([:])
            let emptyDict: [Int:String]
            @CodableBy([.losslessStringConversion : .pass, .pass : .losslessStringConversion])
            let tooManyDict: [Int:String]
        }
        """,
        expandedSource:
        #"""
        struct BadStrategies {
            let tooManyArray: [Int]
            let emptyArray: [Int]
            let emptyDict: [Int:String]
            let tooManyDict: [Int:String]
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension BadStrategies {
            enum JSONCodingFields: JSONOptimizedCodingField, _JSONRawKeyDecodingField {
                case tooManyArray
                case emptyArray
                case emptyDict
                case tooManyDict
                case unknown

                @inline(never)
                @_optimize(size)
                var staticString: StaticString {
                    switch self {
                    case .tooManyArray:
                        "tooManyArray"
                    case .emptyArray:
                        "emptyArray"
                    case .emptyDict:
                        "emptyDict"
                    case .tooManyDict:
                        "tooManyDict"
                    case .unknown:
                        fatalError()
                    }
                }

                @inline(never)
                static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            switch _count {
            case 9:
                if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6369447974706d65) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x746369447974706d)) == 0 {
                return .emptyDict
            }
            case 10:
                if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x7272417974706d65) | (_NewCodableMacroSupport.loadU64(_base, offset: 2) ^ 0x7961727241797470)) == 0 {
                return .emptyArray
            }
            case 11:
                if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x44796e614d6f6f74) | (_NewCodableMacroSupport.loadU64(_base, offset: 3) ^ 0x74636944796e614d)) == 0 {
                return .tooManyDict
            }
            case 12:
                if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x41796e614d6f6f74) | (_NewCodableMacroSupport.loadU64(_base, offset: 4) ^ 0x7961727241796e61)) == 0 {
                return .tooManyArray
            }
            default:
                break
            }
            return .unknown
            #else
            switch _count {
            case 9:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "emptyDict", count: 9) {
                return .emptyDict
            }
            case 10:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "emptyArray", count: 10) {
                return .emptyArray
            }
            case 11:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "tooManyDict", count: 11) {
                return .tooManyDict
            }
            case 12:
                if _NewCodableMacroSupport.rawBytesEqual(_base, "tooManyArray", count: 12) {
                return .tooManyArray
            }
            default:
                break
            }
            return .unknown
            #endif
                }

                struct _DecodeState: ~Copyable {
                    var tooManyArray: [Int]? = nil
            var emptyArray: [Int]? = nil
            var emptyDict: [Int: String]? = nil
            var tooManyDict: [Int: String]? = nil
            var _seen: UInt64 = 0
                    init() {
            }

                    @_optimize(size)
                    @inline(never)
                    consuming func _finish() throws(CodingError.Decoding) -> BadStrategies {
                        let _missingIdx: Int
                _check: do {
                    guard let _p0 = self.tooManyArray else {
                    _missingIdx = 0
                    break _check
            }
            guard let _p1 = self.emptyArray else {
                _missingIdx = 1
                break _check
            }
            guard let _p2 = self.emptyDict else {
                _missingIdx = 2
                break _check
            }
            guard let _p3 = self.tooManyDict else {
                _missingIdx = 3
                break _check
            }
                    return BadStrategies(tooManyArray: _p0, emptyArray: _p1, emptyDict: _p2, tooManyDict: _p3)
                }
                try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "tooManyArray\0emptyArray\0emptyDict\0tooManyDict")
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension BadStrategies: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                if _slowPath(encoder._sortedKeys) {
                    try encoder._encodeStructFieldsSorted(count: 4) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(91)
                        try structEncoder._encodePreformatted("\"emptyArray\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.emptyArray, using: [])
                        }
                        try structEncoder._encodePreformatted(",\"emptyDict\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.emptyDict, using: [:])
                        }
                        try structEncoder._encodePreformatted(",\"tooManyArray\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.tooManyArray, using: [.losslessStringConversion, .pass])
                        }
                        try structEncoder._encodePreformatted(",\"tooManyDict\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.tooManyDict, using: [.losslessStringConversion : .pass, .pass : .losslessStringConversion])
                        }
                    }
                } else {
                    try encoder.encodeStructFields(count: 4) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(91)
                        try structEncoder._encodePreformatted("\"tooManyArray\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.tooManyArray, using: [.losslessStringConversion, .pass])
                        }
                        try structEncoder._encodePreformatted(",\"emptyArray\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.emptyArray, using: [])
                        }
                        try structEncoder._encodePreformatted(",\"emptyDict\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.emptyDict, using: [:])
                        }
                        try structEncoder._encodePreformatted(",\"tooManyDict\":") { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.tooManyDict, using: [.losslessStringConversion : .pass, .pass : .losslessStringConversion])
                        }
                    }
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension BadStrategies: JSONDecodable {
            @inline(never)
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> BadStrategies {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var _s = JSONCodingFields._DecodeState()
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .tooManyArray:
            if (_s._seen & 0x1) != 0 {
                try _d._skipUnknownValue(&_c)
            } else {
                _s._seen |= 0x1
                _s.tooManyArray = try _d.decode(using: [.losslessStringConversion, .pass])
            }
                        case .emptyArray:
                            if (_s._seen & 0x2) != 0 {
                                try _d._skipUnknownValue(&_c)
                            } else {
                                _s._seen |= 0x2
                                _s.emptyArray = try _d.decode(using: [])
                            }
                        case .emptyDict:
                            if (_s._seen & 0x4) != 0 {
                                try _d._skipUnknownValue(&_c)
                            } else {
                                _s._seen |= 0x4
                                _s.emptyDict = try _d.decode(using: [:])
                            }
                        case .tooManyDict:
                            if (_s._seen & 0x8) != 0 {
                                try _d._skipUnknownValue(&_c)
                            } else {
                                _s._seen |= 0x8
                                _s.tooManyDict = try _d.decode(using: [.losslessStringConversion : .pass, .pass : .losslessStringConversion])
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
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> BadStrategies {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout JSONCodingFields._DecodeState,
                    _ _field: JSONCodingFields,
                    _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                ) throws(CodingError.Decoding) {
                    switch _field {
                    case .tooManyArray:
            if (_s._seen & 0x1) != 0 {
                return
            }
            _s._seen |= 0x1
            _s.tooManyArray = try _valueDecoder.decode(using: [.losslessStringConversion, .pass])
                    case .emptyArray:
                        if (_s._seen & 0x2) != 0 {
                return
            }
                        _s._seen |= 0x2
                        _s.emptyArray = try _valueDecoder.decode(using: [])
                    case .emptyDict:
                        if (_s._seen & 0x4) != 0 {
                return
            }
                        _s._seen |= 0x4
                        _s.emptyDict = try _valueDecoder.decode(using: [:])
                    case .tooManyDict:
                        if (_s._seen & 0x8) != 0 {
                return
            }
                        _s._seen |= 0x8
                        _s.tooManyDict = try _valueDecoder.decode(using: [.losslessStringConversion : .pass, .pass : .losslessStringConversion])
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
        diagnostics: [
            DiagnosticSpec(message: "@CodableBy array literal must contain exactly one element (the element strategy)", line: 3, column: 16),
            DiagnosticSpec(message: "@CodableBy array literal must contain exactly one element (the element strategy)", line: 5, column: 16),
            DiagnosticSpec(message: "@CodableBy dictionary literal must contain exactly one key-value pair (the key and value strategies)", line: 7, column: 16),
            DiagnosticSpec(message: "@CodableBy dictionary literal must contain exactly one key-value pair (the key and value strategies)", line: 9, column: 16),
        ],
        macros: codableTestMacros)
    }
}

private let codableTestMacros: [String: Macro.Type] = [
    "JSONCodable": JSONCodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "CodableDefault": CodableDefaultMacro.self,
    "CodableBy": CodableByMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
]
