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
import NewCodableMacros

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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case name
                    case age
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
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
                #else
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                case "age":
                    .age
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(32)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"age\":", value: self.age)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &name, cursor: &_c) else {
                    break _spec
                }
                guard try _d._trySpecField("\"age\":", into: &age, cursor: &_c) else {
                    break _spec
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                                try _d._decodeField(into: &name)
                            case .age:
                                try _d._decodeField(into: &age)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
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

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case name
                    case rating
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                case "rating":
                    .rating
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(35)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"rating\":", value: self.rating)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Item {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var name: String?
                        var rating: Double?
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &name, cursor: &_c) else {
                    break _spec
                }
                if _d._tryMatchSpecKey("\"rating\":", cursor: _c) {
                    rating = try _d.decode(Double?.self)
                    _c.hasMore = try _d._advanceObjectField(&_c)
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                                try _d._decodeField(into: &name)
                            case .rating:
                                rating = try _d.decode(Double?.self)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Item(name: name, rating: rating)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Item {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var rating: Double?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .rating:
                                rating = try valueDecoder.decode(Double?.self)
                            case .unknown:
                                break
                            }
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Item(name: name, rating: rating)
                    }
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case publishDate
                    case title
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "date_published":
                    .publishDate
                case "title":
                    .title
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(44)
                        try structEncoder._encodePreformatted("\"date_published\":", value: self.publishDate)
                        try structEncoder._encodePreformatted(",\"title\":", value: self.title)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Post {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var publishDate: String?
                        var title: String?
                        _spec: do {
                            guard try _d._trySpecField("\"date_published\":", into: &publishDate, cursor: &_c) else {
                    break _spec
                }
                guard try _d._trySpecField("\"title\":", into: &title, cursor: &_c) else {
                    break _spec
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .publishDate:
                                try _d._decodeField(into: &publishDate)
                            case .title:
                                try _d._decodeField(into: &title)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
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

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Post {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var publishDate: String?
                        var title: String?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case name
                    case locale
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                case "locale":
                    .locale
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(35)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"locale\":", value: self.locale)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Config {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var name: String?
                        var locale: String?
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &name, cursor: &_c) else {
                    break _spec
                }
                _ = try _d._trySpecField("\"locale\":", into: &locale, cursor: &_c)
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                                try _d._decodeField(into: &name)
                            case .locale:
                                try _d._decodeField(into: &locale)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Config(name: name, locale: locale ?? "en")
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Config {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var locale: String?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .locale:
                                locale = try valueDecoder.decode(String.self)
                            case .unknown:
                                break
                            }
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Config(name: name, locale: locale ?? "en")
                    }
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case userName
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "userName":
                    .userName
                case "user_name":
                    .userName
                default:
                    .unknown
                }
                #endif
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
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var userName: String?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .userName:
                                try _d._decodeField(into: &userName)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let userName else {
                try CodingError._throwMissingRequiredField("userName")
                        }
                        return User(userName: userName)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var userName: String?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .userName:
                                userName = try valueDecoder.decode(String.self)
                            case .unknown:
                                break
                            }
                        }
                        guard let userName else {
                try CodingError._throwMissingRequiredField("userName")
                        }
                        return User(userName: userName)
                    }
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case userName
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "user_name":
                    .userName
                case "username":
                    .userName
                default:
                    .unknown
                }
                #endif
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
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var userName: String?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .userName:
                                try _d._decodeField(into: &userName)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let userName else {
                try CodingError._throwMissingRequiredField("user_name")
                        }
                        return User(userName: userName)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var userName: String?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .userName:
                                userName = try valueDecoder.decode(String.self)
                            case .unknown:
                                break
                            }
                        }
                        guard let userName else {
                try CodingError._throwMissingRequiredField("user_name")
                        }
                        return User(userName: userName)
                    }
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case name
                    case age
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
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
                #else
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                case "age":
                    .age
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(32)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                        try structEncoder._encodePreformatted(",\"age\":", value: self.age)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONDecodable {
                public static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &name, cursor: &_c) else {
                    break _spec
                }
                guard try _d._trySpecField("\"age\":", into: &age, cursor: &_c) else {
                    break _spec
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                                try _d._decodeField(into: &name)
                            case .age:
                                try _d._decodeField(into: &age)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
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

                @_optimize(size)
                public static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var age: Int?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case name
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
                    case 4:
                        if _NewCodableMacroSupport.loadU32(_base) == 0x656d616e {
                        return .name
                    }
                    default:
                    break
                    }
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                default:
                    .unknown
                }
                #endif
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
                package static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var name: String?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                                try _d._decodeField(into: &name)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Person(name: name)
                    }
                }

                @_optimize(size)
                package static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .unknown:
                                break
                            }
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Person(name: name)
                    }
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
                enum JSONCodingFields: JSONOptimizedCodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "north":
                            .north
                        case "south":
                            .south
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .north:
                        try encoder.encodeEnumCase(JSONCodingFields.north)
                    case .south:
                        try encoder.encodeEnumCase(JSONCodingFields.south)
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
                enum JSONCodingFields: JSONOptimizedCodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "circle":
                            .circle
                        case "point":
                            .point
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }

                    enum CircleFields: JSONOptimizedCodingField {
                        case radius

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CircleFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
                            case 6:
                                if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x7375696469646172 {
                                return .radius
                            }
                            default:
                            break
                            }
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "radius":
                            .radius
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var radius: Double?
                            var _field: CircleFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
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
                        try encoder.encodeEnumCase(JSONCodingFields.circle, associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.CircleFields.radius, value: radius)
                        }
                    case .point:
                        try encoder.encodeEnumCase(JSONCodingFields.point)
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
                enum JSONCodingFields: JSONOptimizedCodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "circle":
                            .circle
                        case "point":
                            .point
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }

                    enum CircleFields: JSONOptimizedCodingField {
                        case radius

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CircleFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
                            case 6:
                                if _NewCodableMacroSupport.loadPacked5to7(_base, count: 6) == 0x7375696469646172 {
                                return .radius
                            }
                            default:
                            break
                            }
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "radius":
                            .radius
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var radius: Double?
                            var _field: CircleFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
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
                        try encoder.encodeEnumCase(JSONCodingFields.circle, associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.CircleFields.radius, value: radius)
                        }
                    case .point:
                        try encoder.encodeEnumCase(JSONCodingFields.point)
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
                enum JSONCodingFields: JSONOptimizedCodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "in_progress":
                            .inProgress
                        case "done":
                            .done
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .inProgress:
                        try encoder.encodeEnumCase(JSONCodingFields.inProgress)
                    case .done:
                        try encoder.encodeEnumCase(JSONCodingFields.done)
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
                enum JSONCodingFields: JSONOptimizedCodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "in_progress":
                            .inProgress
                        case "in-progress":
                            .inProgress
                        case "done":
                            .done
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .inProgress:
                        try encoder.encodeEnumCase(JSONCodingFields.inProgress)
                    case .done:
                        try encoder.encodeEnumCase(JSONCodingFields.done)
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
            enum JSONCodingFields: JSONOptimizedCodingField {
                case foo
                case unknown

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
                static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
            let _buf = _cmp.buffer
            if let _base = _buf.baseAddress {
                switch _buf.count {
                case 3:
                    if _NewCodableMacroSupport.loadU24(_base) == 0x6f6f66 {
                    return .foo
                }
                default:
                break
                }
            }
            return .unknown
            #else
            return switch UTF8SpanComparator(key) {
            case "foo":
                .foo
            default:
                .unknown
            }
            #endif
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
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var foo: Date?
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .foo:
                            foo = try _d.decode(using: .dateFormat(.iso8601))
                        case .unknown:
                            try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    guard let foo else {
            try CodingError._throwMissingRequiredField("foo")
                    }
                    return MyType(foo: foo)
                }
            }

            @_optimize(size)
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                    var foo: Date?
                    var _codingField: JSONCodingFields?
                    try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _codingField! {
                        case .foo:
                            foo = try valueDecoder.decode(using: .dateFormat(.iso8601))
                        case .unknown:
                            break
                        }
                    }
                    guard let foo else {
            try CodingError._throwMissingRequiredField("foo")
                    }
                    return MyType(foo: foo)
                }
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
            enum JSONCodingFields: JSONOptimizedCodingField {
                case timestamp
                case unknown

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
                static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
            let _buf = _cmp.buffer
            if let _base = _buf.baseAddress {
                switch _buf.count {
                case 9:
                    if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x6d617473656d6974) | (_NewCodableMacroSupport.loadU64(_base, offset: 1) ^ 0x706d617473656d69)) == 0 {
                    return .timestamp
                }
                default:
                break
                }
            }
            return .unknown
            #else
            return switch UTF8SpanComparator(key) {
            case "timestamp":
                .timestamp
            default:
                .unknown
            }
            #endif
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
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var timestamp: Date?
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .timestamp:
                            timestamp = try _d.decode(using: .dateFormat(.iso8601(.init(includingFractionalSeconds: true))))
                        case .unknown:
                            try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    guard let timestamp else {
            try CodingError._throwMissingRequiredField("timestamp")
                    }
                    return MyType(timestamp: timestamp)
                }
            }

            @_optimize(size)
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                    var timestamp: Date?
                    var _codingField: JSONCodingFields?
                    try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _codingField! {
                        case .timestamp:
                            timestamp = try valueDecoder.decode(using: .dateFormat(.iso8601(.init(includingFractionalSeconds: true))))
                        case .unknown:
                            break
                        }
                    }
                    guard let timestamp else {
            try CodingError._throwMissingRequiredField("timestamp")
                    }
                    return MyType(timestamp: timestamp)
                }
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
            enum JSONCodingFields: JSONOptimizedCodingField {
                case payload
                case unknown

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
                static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
            let _buf = _cmp.buffer
            if let _base = _buf.baseAddress {
                switch _buf.count {
                case 7:
                    if _NewCodableMacroSupport.loadPacked5to7(_base, count: 7) == 0x64616f6c6c796170 {
                    return .payload
                }
                default:
                break
                }
            }
            return .unknown
            #else
            return switch UTF8SpanComparator(key) {
            case "payload":
                .payload
            default:
                .unknown
            }
            #endif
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
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var payload: Data?
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .payload:
                            payload = try _d.decode(using: .base64)
                        case .unknown:
                            try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    guard let payload else {
            try CodingError._throwMissingRequiredField("payload")
                    }
                    return MyType(payload: payload)
                }
            }

            @_optimize(size)
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                    var payload: Data?
                    var _codingField: JSONCodingFields?
                    try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _codingField! {
                        case .payload:
                            payload = try valueDecoder.decode(using: .base64)
                        case .unknown:
                            break
                        }
                    }
                    guard let payload else {
            try CodingError._throwMissingRequiredField("payload")
                    }
                    return MyType(payload: payload)
                }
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
            enum JSONCodingFields: JSONOptimizedCodingField {
                case createdAt
                case name
                case data
                case unknown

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
                static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
            let _buf = _cmp.buffer
            if let _base = _buf.baseAddress {
                switch _buf.count {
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
            }
            return .unknown
            #else
            return switch UTF8SpanComparator(key) {
            case "createdAt":
                .createdAt
            case "name":
                .name
            case "data":
                .data
            default:
                .unknown
            }
            #endif
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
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

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension MyType: JSONDecodable {
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> MyType {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var createdAt: Date?
                    var name: String?
                    var data: Data?
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .createdAt:
                            createdAt = try _d.decode(using: .dateFormat(.iso8601))
                        case .name:
                            try _d._decodeField(into: &name)
                        case .data:
                            data = try _d.decode(using: .base64)
                        case .unknown:
                            try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    let _missingIdx: Int
                    _check: do {
                        guard let createdAt else {
                        _missingIdx = 0
                        break _check
            }
            guard let name else {
                _missingIdx = 1
                break _check
            }
            guard let data else {
                _missingIdx = 2
                break _check
            }
                        return MyType(createdAt: createdAt, name: name, data: data)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "createdAt\0name\0data")
                }
            }

            @_optimize(size)
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> MyType {
                try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                    var createdAt: Date?
                    var name: String?
                    var data: Data?
                    var _codingField: JSONCodingFields?
                    try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _codingField! {
                        case .createdAt:
                            createdAt = try valueDecoder.decode(using: .dateFormat(.iso8601))
                        case .name:
                            name = try valueDecoder.decode(String.self)
                        case .data:
                            data = try valueDecoder.decode(using: .base64)
                        case .unknown:
                            break
                        }
                    }
                    let _missingIdx: Int
                    _check: do {
                        guard let createdAt else {
                        _missingIdx = 0
                        break _check
            }
            guard let name else {
                _missingIdx = 1
                break _check
            }
            guard let data else {
                _missingIdx = 2
                break _check
            }
                        return MyType(createdAt: createdAt, name: name, data: data)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "createdAt\0name\0data")
                }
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
                enum JSONCodingFields: JSONOptimizedCodingField {
                    case schedule
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
                    case 8:
                        if _NewCodableMacroSupport.loadU64(_base) == 0x656c756465686373 {
                        return .schedule
                    }
                    default:
                    break
                    }
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "schedule":
                    .schedule
                default:
                    .unknown
                }
                #endif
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
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> CodableByDictionaryWithLosslessKeyAndArrayValue {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var schedule: [UInt8: [Date]]?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .schedule:
                                schedule = try _d.decode(using: .dictionary(key: .passthrough(), value: .array(.dateFormat(.iso8601))))
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let schedule else {
                try CodingError._throwMissingRequiredField("schedule")
                        }
                        return CodableByDictionaryWithLosslessKeyAndArrayValue(schedule: schedule)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> CodableByDictionaryWithLosslessKeyAndArrayValue {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var schedule: [UInt8: [Date]]?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .schedule:
                                schedule = try valueDecoder.decode(using: .dictionary(key: .passthrough(), value: .array(.dateFormat(.iso8601))))
                            case .unknown:
                                break
                            }
                        }
                        guard let schedule else {
                try CodingError._throwMissingRequiredField("schedule")
                        }
                        return CodableByDictionaryWithLosslessKeyAndArrayValue(schedule: schedule)
                    }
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
            enum JSONCodingFields: JSONOptimizedCodingField {
                case tooManyArray
                case emptyArray
                case emptyDict
                case tooManyDict
                case unknown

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
                static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
            #if _endian(little)
            let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
            let _buf = _cmp.buffer
            if let _base = _buf.baseAddress {
                switch _buf.count {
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
            }
            return .unknown
            #else
            return switch UTF8SpanComparator(key) {
            case "tooManyArray":
                .tooManyArray
            case "emptyArray":
                .emptyArray
            case "emptyDict":
                .emptyDict
            case "tooManyDict":
                .tooManyDict
            default:
                .unknown
            }
            #endif
                }
            }
        }

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension BadStrategies: JSONEncodable {
            func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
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

        @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
        extension BadStrategies: JSONDecodable {
            static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> BadStrategies {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    var tooManyArray: [Int]?
                    var emptyArray: [Int]?
                    var emptyDict: [Int: String]?
                    var tooManyDict: [Int: String]?
                    while _c.hasMore {
                        switch try _d._readFieldKey(JSONCodingFields.self) {
                        case .tooManyArray:
                            tooManyArray = try _d.decode(using: [.losslessStringConversion, .pass])
                        case .emptyArray:
                            emptyArray = try _d.decode(using: [])
                        case .emptyDict:
                            emptyDict = try _d.decode(using: [:])
                        case .tooManyDict:
                            tooManyDict = try _d.decode(using: [.losslessStringConversion : .pass, .pass : .losslessStringConversion])
                        case .unknown:
                            try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    let _missingIdx: Int
                    _check: do {
                        guard let tooManyArray else {
                        _missingIdx = 0
                        break _check
            }
            guard let emptyArray else {
                _missingIdx = 1
                break _check
            }
            guard let emptyDict else {
                _missingIdx = 2
                break _check
            }
            guard let tooManyDict else {
                _missingIdx = 3
                break _check
            }
                        return BadStrategies(tooManyArray: tooManyArray, emptyArray: emptyArray, emptyDict: emptyDict, tooManyDict: tooManyDict)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "tooManyArray\0emptyArray\0emptyDict\0tooManyDict")
                }
            }

            @_optimize(size)
            static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> BadStrategies {
                try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                    var tooManyArray: [Int]?
                    var emptyArray: [Int]?
                    var emptyDict: [Int: String]?
                    var tooManyDict: [Int: String]?
                    var _codingField: JSONCodingFields?
                    try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _codingField! {
                        case .tooManyArray:
                            tooManyArray = try valueDecoder.decode(using: [.losslessStringConversion, .pass])
                        case .emptyArray:
                            emptyArray = try valueDecoder.decode(using: [])
                        case .emptyDict:
                            emptyDict = try valueDecoder.decode(using: [:])
                        case .tooManyDict:
                            tooManyDict = try valueDecoder.decode(using: [.losslessStringConversion : .pass, .pass : .losslessStringConversion])
                        case .unknown:
                            break
                        }
                    }
                    let _missingIdx: Int
                    _check: do {
                        guard let tooManyArray else {
                        _missingIdx = 0
                        break _check
            }
            guard let emptyArray else {
                _missingIdx = 1
                break _check
            }
            guard let emptyDict else {
                _missingIdx = 2
                break _check
            }
            guard let tooManyDict else {
                _missingIdx = 3
                break _check
            }
                        return BadStrategies(tooManyArray: tooManyArray, emptyArray: emptyArray, emptyDict: emptyDict, tooManyDict: tooManyDict)
                    }
                    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "tooManyArray\0emptyArray\0emptyDict\0tooManyDict")
                }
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
