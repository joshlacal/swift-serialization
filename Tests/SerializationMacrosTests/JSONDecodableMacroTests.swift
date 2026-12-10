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

@Suite("@JSONDecodable Macro")
struct JSONDecodableMacroTests {

    @Test func basicStruct() {
        AssertMacroExpansion(
            """
            @JSONDecodable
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
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            macros: decodableTestMacros
        )
    }

    @Test func optionalProperty() {
        AssertMacroExpansion(
            """
            @JSONDecodable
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
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            macros: decodableTestMacros
        )
    }

    @Test func allOptionalProperties() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Preferences {
                let theme: String?
                let fontSize: Int?
            }
            """,
            expandedSource: #"""
            struct Preferences {
                let theme: String?
                let fontSize: Int?
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Preferences {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case theme
                    case fontSize
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .theme:
                            "theme"
                        case .fontSize:
                            "fontSize"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 5:
                    if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x656d65686d656874 {
                    return .theme
                }
                case 8:
                    if _NewCodableMacroSupport.loadU64(_base) == 0x657a6953746e6f66 {
                    return .fontSize
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 5:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "theme", count: 5) {
                    return .theme
                }
                case 8:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "fontSize", count: 8) {
                    return .fontSize
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var theme: String? = nil
                var fontSize: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> Preferences {
                            return Preferences(theme: self.theme, fontSize: self.fontSize)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Preferences: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Preferences {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            if try _d._trySpecOptionalField("\"theme\":", into: &_s.theme, cursor: &_c) {
                            _s._seen |= 0x1
                }
                if _d._tryMatchSpecKey("\"fontSize\":", cursor: _c) {
                    _s.fontSize = try _d.decode(Int?.self)
                    _s._seen |= 0x2
                    _c.hasMore = try _d._advanceObjectField(&_c)
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .theme:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeOptionalField(into: &_s.theme)
                }
                            case .fontSize:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    _s.fontSize = try _d.decode(Int?.self)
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Preferences {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .theme:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.theme = try _valueDecoder.decode(String?.self)
                        case .fontSize:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.fontSize = try _valueDecoder.decode(Int?.self)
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
            macros: decodableTestMacros
        )
    }

    @Test func customCodingKey() {
        AssertMacroExpansion(
            """
            @JSONDecodable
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
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            macros: decodableTestMacros
        )
    }

    @Test func computedPropertySkipped() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Thing {
                let name: String
                var displayName: String {
                    get { name.uppercased() }
                }
            }
            """,
            expandedSource: """
            struct Thing {
                let name: String
                var displayName: String {
                    get { name.uppercased() }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Thing {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
                        consuming func _finish() throws(CodingError.Decoding) -> Thing {
                            guard let _p0 = self.name else {
                        try CodingError._throwMissingRequiredField("name")
                    }
                    return Thing(name: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Thing: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Thing {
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Thing {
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
            """,
            macros: decodableTestMacros
        )
    }

    @Test func staticPropertySkipped() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Config {
                static let defaultName = "test"
                let name: String
            }
            """,
            expandedSource: """
            struct Config {
                static let defaultName = "test"
                let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
                        consuming func _finish() throws(CodingError.Decoding) -> Config {
                            guard let _p0 = self.name else {
                        try CodingError._throwMissingRequiredField("name")
                    }
                    return Config(name: _p0)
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
            """,
            macros: decodableTestMacros
        )
    }

    @Test func lazyVarSkipped() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Cached {
                let name: String
                lazy var uppercasedName: String = name.uppercased()
            }
            """,
            expandedSource: """
            struct Cached {
                let name: String
                lazy var uppercasedName: String = name.uppercased()
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Cached {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
                        consuming func _finish() throws(CodingError.Decoding) -> Cached {
                            guard let _p0 = self.name else {
                        try CodingError._throwMissingRequiredField("name")
                    }
                    return Cached(name: _p0)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Cached: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Cached {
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Cached {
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
            """,
            macros: decodableTestMacros
        )
    }

    @Test func emptyStruct() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Empty {
            }
            """,
            expandedSource: """
            struct Empty {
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
            macros: decodableTestMacros
        )
    }

    @Test func errorOnNonStruct() {
        AssertMacroExpansion(
            """
            @JSONDecodable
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
                DiagnosticSpec(message: "@JSONDecodable can only be applied to structs or enums", line: 1, column: 1)
            ],
            macros: decodableTestMacros
        )
    }

    @Test func propertyWithoutTypeAnnotation() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Bad {
                let name = "default"
            }
            """,
            expandedSource: """
            struct Bad {
                let name = "default"
            }
            """,
            diagnostics: [
                DiagnosticSpec(message: "@JSONDecodable requires all stored properties to have explicit type annotations", line: 3, column: 9)
            ],
            macros: decodableTestMacros
        )
    }

    @Test func defaultValue() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Config {
                let name: String
                @CodableDefault("en") let locale: String
                @CodableDefault(0) let retryCount: Int
            }
            """,
            expandedSource: #"""
            struct Config {
                let name: String
                let locale: String
                let retryCount: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case name
                    case locale
                    case retryCount
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .locale:
                            "locale"
                        case .retryCount:
                            "retryCount"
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
                case 10:
                    if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x756f437972746572) | (_NewCodableMacroSupport.loadU64(_base, offset: 2) ^ 0x746e756f43797274)) == 0 {
                    return .retryCount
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
                case 10:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "retryCount", count: 10) {
                    return .retryCount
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
                var retryCount: Int? = nil
                var _seen: UInt64 = 0
                        init() {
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
                if try _d._trySpecField("\"retryCount\":", into: &_s.retryCount, cursor: &_c) {
                    _s._seen |= 0x4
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
                            case .retryCount:
                                if (_s._seen & 0x4) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x4
                                    try _d._decodeField(into: &_s.retryCount)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let _p0 = _s.name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Config(name: _p0, locale: _s.locale ?? "en", retryCount: _s.retryCount ?? 0)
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
                        case .retryCount:
                            if (_s._seen & 0x4) != 0 {
                    return
                }
                            _s._seen |= 0x4
                            _s.retryCount = try _valueDecoder.decode(Int.self)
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
                    return Config(name: _p0, locale: _s.locale ?? "en", retryCount: _s.retryCount ?? 0)
                }
            }
            """#,
            macros: decodableTestMacros
        )
    }

    @Test func allDefaultValues() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Defaults {
                @CodableDefault("hello") let greeting: String
                @CodableDefault(false) let verbose: Bool
            }
            """,
            expandedSource: #"""
            struct Defaults {
                let greeting: String
                let verbose: Bool
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Defaults {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case greeting
                    case verbose
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .greeting:
                            "greeting"
                        case .verbose:
                            "verbose"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 7:
                    if _NewCodableMacroSupport.loadPacked5to7(_base, count: 7) == 0x65736f6262726576 {
                    return .verbose
                }
                case 8:
                    if _NewCodableMacroSupport.loadU64(_base) == 0x676e697465657267 {
                    return .greeting
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 7:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "verbose", count: 7) {
                    return .verbose
                }
                case 8:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "greeting", count: 8) {
                    return .greeting
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var greeting: String? = nil
                var verbose: Bool? = nil
                var _seen: UInt64 = 0
                        init() {
                }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Defaults: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Defaults {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            if try _d._trySpecField("\"greeting\":", into: &_s.greeting, cursor: &_c) {
                            _s._seen |= 0x1
                }
                if try _d._trySpecField("\"verbose\":", into: &_s.verbose, cursor: &_c) {
                    _s._seen |= 0x2
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .greeting:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.greeting)
                }
                            case .verbose:
                                if (_s._seen & 0x2) != 0 {
                                    try _d._skipUnknownValue(&_c)
                                } else {
                                    _s._seen |= 0x2
                                    try _d._decodeField(into: &_s.verbose)
                                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Defaults(greeting: _s.greeting ?? "hello", verbose: _s.verbose ?? false)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Defaults {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .greeting:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.greeting = try _valueDecoder.decode(String.self)
                        case .verbose:
                            if (_s._seen & 0x2) != 0 {
                    return
                }
                            _s._seen |= 0x2
                            _s.verbose = try _valueDecoder.decode(Bool.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return Defaults(greeting: _s.greeting ?? "hello", verbose: _s.verbose ?? false)
                }
            }
            """#,
            macros: decodableTestMacros
        )
    }

    @Test func defaultWithCodingKey() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Setting {
                @CodingKey("max_retries") @CodableDefault(3) let maxRetries: Int
            }
            """,
            expandedSource: """
            struct Setting {
                let maxRetries: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Setting {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case maxRetries
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .maxRetries:
                            "max_retries"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 11:
                    if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x727465725f78616d) | (_NewCodableMacroSupport.loadU64(_base, offset: 3) ^ 0x736569727465725f)) == 0 {
                    return .maxRetries
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 11:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "max_retries", count: 11) {
                    return .maxRetries
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var maxRetries: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Setting: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Setting {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .maxRetries:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.maxRetries)
                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Setting(maxRetries: _s.maxRetries ?? 3)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Setting {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .maxRetries:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.maxRetries = try _valueDecoder.decode(Int.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return Setting(maxRetries: _s.maxRetries ?? 3)
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func defaultOnOptionalProperty() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct Prefs {
                @CodableDefault("en") let locale: String?
            }
            """,
            expandedSource: """
            struct Prefs {
                let locale: String?
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Prefs {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case locale
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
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
                        var locale: String? = nil
                var _seen: UInt64 = 0
                        init() {
                }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Prefs: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Prefs {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .locale:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeOptionalField(into: &_s.locale)
                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Prefs(locale: _s.locale ?? "en")
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Prefs {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .locale:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.locale = try _valueDecoder.decode(String?.self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return Prefs(locale: _s.locale ?? "en")
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func defaultWithArbitraryExpression() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct WithExpr {
                @CodableDefault([]) let tags: [String]
            }
            """,
            expandedSource: """
            struct WithExpr {
                let tags: [String]
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithExpr {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case tags
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .tags:
                            "tags"
                        case .unknown:
                            fatalError()
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                switch _count {
                case 4:
                    if _NewCodableMacroSupport.loadU32(_base) == 0x73676174 {
                    return .tags
                }
                default:
                    break
                }
                return .unknown
                #else
                switch _count {
                case 4:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "tags", count: 4) {
                    return .tags
                }
                default:
                    break
                }
                return .unknown
                #endif
                    }

                    struct _DecodeState: ~Copyable {
                        var tags: [String]? = nil
                var _seen: UInt64 = 0
                        init() {
                }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithExpr: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> WithExpr {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .tags:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    _s.tags = try _d.decode([String].self)
                }
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return WithExpr(tags: _s.tags ?? [])
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> WithExpr {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout JSONCodingFields._DecodeState,
                        _ _field: JSONCodingFields,
                        _ _valueDecoder: inout some JSONDecoderProtocol & ~Escapable
                    ) throws(CodingError.Decoding) {
                        switch _field {
                        case .tags:
                if (_s._seen & 0x1) != 0 {
                    return
                }
                _s._seen |= 0x1
                _s.tags = try _valueDecoder.decode([String].self)
                        case .unknown:
                            break
                        }
                    }
                    var _s = JSONCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: JSONCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return WithExpr(tags: _s.tags ?? [])
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func aliasBasic() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct User {
                @DecodableAlias("user_name") let userName: String
                let age: Int
            }
            """,
            expandedSource: #"""
            struct User {
                let userName: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case userName
                    case age
                    case unknown

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "userName"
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
                case 3:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "age", count: 3) {
                    return .age
                }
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
                var age: Int? = nil
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> User {
                            let _missingIdx: Int
                    _check: do {
                        guard let _p0 = self.userName else {
                        _missingIdx = 0
                        break _check
                }
                guard let _p1 = self.age else {
                    _missingIdx = 1
                    break _check
                }
                        return User(userName: _p0, age: _p1)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "userName\0age")
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONDecodable {
                @inline(never)
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = JSONCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\"userName\":", into: &_s.userName, cursor: &_c) else {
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
                            case .userName:
                if (_s._seen & 0x1) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s._seen |= 0x1
                    try _d._decodeField(into: &_s.userName)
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
            macros: decodableTestMacros
        )
    }

    @Test func aliasCombinedWithCodingKey() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct User {
                @CodingKey("user_name") @DecodableAlias("username") let userName: String
            }
            """,
            expandedSource: """
            struct User {
                let userName: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            """,
            macros: decodableTestMacros
        )
    }

    @Test func aliasMultiple() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            struct User {
                @DecodableAlias("a", "b", "c") let name: String
            }
            """,
            expandedSource: """
            struct User {
                let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
                case 1:
                    switch _base[0] {
                    case 0x61:
                    return .name
                    case 0x62:
                    return .name
                    case 0x63:
                    return .name
                    default:
                    break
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
                case 1:
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "a", count: 1) {
                    return .name
                }
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "b", count: 1) {
                    return .name
                }
                    if _NewCodableMacroSupport.rawBytesEqual(_base, "c", count: 1) {
                    return .name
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
                var _seen: UInt64 = 0
                        init() {
                }

                        @_optimize(size)
                        @inline(never)
                        consuming func _finish() throws(CodingError.Decoding) -> User {
                            guard let _p0 = self.name else {
                        try CodingError._throwMissingRequiredField("name")
                    }
                    return User(name: _p0)
                        }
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
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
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
            """,
            macros: decodableTestMacros
        )
    }

    @Test func publicStructEmitsPublicMembers() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            public struct Person {
                public let name: String
            }
            """,
            expandedSource: """
            public struct Person {
                public let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            extension Person: JSONDecodable {
                @inline(never)
                public static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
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
            """,
            macros: decodableTestMacros
        )
    }

    // MARK: - Enum Tests

    @Test func enumNoAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            enum Direction {
                case north
                case south
                case east
                case west
            }
            """,
            expandedSource: """
            enum Direction {
                case north
                case south
                case east
                case west
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case north
                    case south
                    case east
                    case west

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .north:
                            "north"
                        case .south:
                            "south"
                        case .east:
                            "east"
                        case .west:
                            "west"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        switch _count {
                        case 4:
                            switch _NewCodableMacroSupport.loadU32(_base) {
                            case 0x74736165:
                            return .east
                            case 0x74736577:
                            return .west
                            default:
                            break
                            }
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
                        case 4:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "east", count: 4) {
                            return .east
                        }
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "west", count: 4) {
                            return .west
                        }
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
                        case .east:
                            .east
                        case .west:
                            .west
                        }
                    }
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func enumWithLabeledAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            enum Shape {
                case circle(radius: Double)
                case rectangle(width: Int, height: Int)
            }
            """,
            expandedSource: """
            enum Shape {
                case circle(radius: Double)
                case rectangle(width: Int, height: Int)
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Shape {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case circle
                    case rectangle

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .circle:
                            "circle"
                        case .rectangle:
                            "rectangle"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x656c637263726963 {
                            return .circle
                        }
                        case 9:
                            if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6c676e6174636572) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x656c676e61746365)) == 0 {
                            return .rectangle
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "circle", count: 6) {
                            return .circle
                        }
                        case 9:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "rectangle", count: 9) {
                            return .rectangle
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }

                    enum CircleFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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

                    enum RectangleFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                        case width
                        case height

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .width:
                                "width"
                            case .height:
                                "height"
                            }
                        }

                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> RectangleFields {
                        #if _endian(little)
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x6874646974646977 {
                            return .width
                        }
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x7468676967696568 {
                            return .height
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "width", count: 5) {
                            return .width
                        }
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "height", count: 6) {
                            return .height
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var width: Int?
                            var height: Int?
                            var _field: RectangleFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(RectangleFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field! {
                                case .width:
                                    width = try valueDecoder.decode(Int.self)
                                case .height:
                                    height = try valueDecoder.decode(Int.self)
                                }
                            }
                            guard let width, let height else {
                                try CodingError._throwMissingRequiredFields()
                            }
                            return .rectangle(width: width, height: height)
                        }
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
                        case .rectangle:
                            try JSONCodingFields.RectangleFields.decode(from: &valuesDecoder)
                        }
                    }
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func enumMixedCases() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            enum Result {
                case success(value: String)
                case failure
            }
            """,
            expandedSource: """
            enum Result {
                case success(value: String)
                case failure
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Result {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case success
                    case failure

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .success:
                            "success"
                        case .failure:
                            "failure"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        switch _count {
                        case 7:
                            switch _NewCodableMacroSupport.loadPacked5to7(_base, count: 7) {
                            case 0x7373656363637573:
                            return .success
                            case 0x6572756c6c696166:
                            return .failure
                            default:
                            break
                            }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 7:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "success", count: 7) {
                            return .success
                        }
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "failure", count: 7) {
                            return .failure
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }

                    enum SuccessFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                        case value

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .value:
                                "value"
                            }
                        }

                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> SuccessFields {
                        #if _endian(little)
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x65756c61756c6176 {
                            return .value
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 5:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "value", count: 5) {
                            return .value
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Result {
                            var value: String?
                            var _field: SuccessFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(SuccessFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field! {
                                case .value:
                                    value = try valueDecoder.decode(String.self)
                                }
                            }
                            guard let value else {
                                try CodingError._throwMissingRequiredFields()
                            }
                            return .success(value: value)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Result: JSONDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Result {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField! {
                        case .success:
                            try JSONCodingFields.SuccessFields.decode(from: &valuesDecoder)
                        case .failure:
                            .failure
                        }
                    }
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func enumWithUnlabeledAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONDecodable
            enum Wrapper {
                case single(Int)
                case pair(String, Int)
            }
            """,
            expandedSource: """
            enum Wrapper {
                case single(Int)
                case pair(String, Int)
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Wrapper {
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                    case single
                    case pair

                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .single:
                            "single"
                        case .pair:
                            "pair"
                        }
                    }

                    @inline(never)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.loadU32(_base) == 0x72696170 {
                            return .pair
                        }
                        case 6:
                            if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x656c676e676e6973 {
                            return .single
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 4:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "pair", count: 4) {
                            return .pair
                        }
                        case 6:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "single", count: 6) {
                            return .single
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                    }

                    enum SingleFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                        case _0

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case ._0:
                                "_0"
                            }
                        }

                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> SingleFields {
                        #if _endian(little)
                        switch _count {
                        case 2:
                            if _NewCodableMacroSupport.loadU16(_base) == 0x305f {
                            return ._0
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 2:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "_0", count: 2) {
                            return ._0
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
                            var _0: Int?
                            var _field: SingleFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(SingleFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field! {
                                case ._0:
                                    _0 = try valueDecoder.decode(Int.self)
                                }
                            }
                            guard let _0 else {
                                try CodingError._throwMissingRequiredFields()
                            }
                            return .single(_0)
                        }
                    }

                    enum PairFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
                        case _0
                        case _1

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case ._0:
                                "_0"
                            case ._1:
                                "_1"
                            }
                        }

                        @inline(never)
                        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> PairFields {
                        #if _endian(little)
                        switch _count {
                        case 2:
                            switch _NewCodableMacroSupport.loadU16(_base) {
                            case 0x305f:
                            return ._0
                            case 0x315f:
                            return ._1
                            default:
                            break
                            }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        switch _count {
                        case 2:
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "_0", count: 2) {
                            return ._0
                        }
                            if _NewCodableMacroSupport.rawBytesEqual(_base, "_1", count: 2) {
                            return ._1
                        }
                        default:
                            break
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
                            var _0: String?
                            var _1: Int?
                            var _field: PairFields?
                            try decoder._decodeEachFieldCompact { fieldDecoder throws(CodingError.Decoding) in
                                _field = try fieldDecoder.decode(PairFields.self)
                            } andValue: { valueDecoder throws(CodingError.Decoding) in
                                switch _field! {
                                case ._0:
                                    _0 = try valueDecoder.decode(String.self)
                                case ._1:
                                    _1 = try valueDecoder.decode(Int.self)
                                }
                            }
                            guard let _0, let _1 else {
                                try CodingError._throwMissingRequiredFields()
                            }
                            return .pair(_0, _1)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Wrapper: JSONDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
                    var _codingField: JSONCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField! {
                        case .single:
                            try JSONCodingFields.SingleFields.decode(from: &valuesDecoder)
                        case .pair:
                            try JSONCodingFields.PairFields.decode(from: &valuesDecoder)
                        }
                    }
                }
            }
            """,
            macros: decodableTestMacros
        )
    }

    @Test func enumWithCustomCodingKey() {
        AssertMacroExpansion(
            """
            @JSONDecodable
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
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            macros: decodableTestMacros
        )
    }

    @Test func enumWithDecodableAlias() {
        AssertMacroExpansion(
            """
            @JSONDecodable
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
                enum JSONCodingFields: JSONOptimizedDecodingField, _JSONRawKeyDecodingField {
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
            macros: decodableTestMacros
        )
    }
}

private let decodableTestMacros: [String: Macro.Type] = [
    "JSONDecodable": JSONDecodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "CodableDefault": CodableDefaultMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
]
