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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case theme
                    case fontSize
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "theme":
                    .theme
                case "fontSize":
                    .fontSize
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Preferences: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Preferences {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var theme: String?
                        var fontSize: Int?
                        _spec: do {
                            _ = try _d._trySpecOptionalField("\"theme\":", into: &theme, cursor: &_c)
                if _d._tryMatchSpecKey("\"fontSize\":", cursor: _c) {
                    fontSize = try _d.decode(Int?.self)
                    _c.hasMore = try _d._advanceObjectField(&_c)
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .theme:
                                try _d._decodeOptionalField(into: &theme)
                            case .fontSize:
                                fontSize = try _d.decode(Int?.self)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Preferences(theme: theme, fontSize: fontSize)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Preferences {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var theme: String?
                        var fontSize: Int?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .theme:
                                theme = try valueDecoder.decode(String?.self)
                            case .fontSize:
                                fontSize = try valueDecoder.decode(Int?.self)
                            case .unknown:
                                break
                            }
                        }
                        return Preferences(theme: theme, fontSize: fontSize)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
            extension Thing: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Thing {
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
                        return Thing(name: name)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Thing {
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
                        return Thing(name: name)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
            extension Config: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Config {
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
                        return Config(name: name)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Config {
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
                        return Config(name: name)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
            extension Cached: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Cached {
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
                        return Cached(name: name)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Cached {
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
                        return Cached(name: name)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case name
                    case locale
                    case retryCount
                    case unknown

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
                    case 10:
                        if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x756f437972746572) | (_NewCodableMacroSupport.loadU64(_base, offset: 2) ^ 0x746e756f43797274)) == 0 {
                        return .retryCount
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
                case "retryCount":
                    .retryCount
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Config {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var name: String?
                        var locale: String?
                        var retryCount: Int?
                        _spec: do {
                            guard try _d._trySpecField("\"name\":", into: &name, cursor: &_c) else {
                    break _spec
                }
                _ = try _d._trySpecField("\"locale\":", into: &locale, cursor: &_c)
                _ = try _d._trySpecField("\"retryCount\":", into: &retryCount, cursor: &_c)
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .name:
                                try _d._decodeField(into: &name)
                            case .locale:
                                try _d._decodeField(into: &locale)
                            case .retryCount:
                                try _d._decodeField(into: &retryCount)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Config(name: name, locale: locale ?? "en", retryCount: retryCount ?? 0)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Config {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var locale: String?
                        var retryCount: Int?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .name:
                                name = try valueDecoder.decode(String.self)
                            case .locale:
                                locale = try valueDecoder.decode(String.self)
                            case .retryCount:
                                retryCount = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        guard let name else {
                try CodingError._throwMissingRequiredField("name")
                        }
                        return Config(name: name, locale: locale ?? "en", retryCount: retryCount ?? 0)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case greeting
                    case verbose
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "greeting":
                    .greeting
                case "verbose":
                    .verbose
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Defaults: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Defaults {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var greeting: String?
                        var verbose: Bool?
                        _spec: do {
                            _ = try _d._trySpecField("\"greeting\":", into: &greeting, cursor: &_c)
                _ = try _d._trySpecField("\"verbose\":", into: &verbose, cursor: &_c)
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .greeting:
                                try _d._decodeField(into: &greeting)
                            case .verbose:
                                try _d._decodeField(into: &verbose)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Defaults(greeting: greeting ?? "hello", verbose: verbose ?? false)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Defaults {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var greeting: String?
                        var verbose: Bool?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .greeting:
                                greeting = try valueDecoder.decode(String.self)
                            case .verbose:
                                verbose = try valueDecoder.decode(Bool.self)
                            case .unknown:
                                break
                            }
                        }
                        return Defaults(greeting: greeting ?? "hello", verbose: verbose ?? false)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case maxRetries
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
                    case 11:
                        if ((_NewCodableMacroSupport.loadU64(_base) ^ 0x727465725f78616d) | (_NewCodableMacroSupport.loadU64(_base, offset: 3) ^ 0x736569727465725f)) == 0 {
                        return .maxRetries
                    }
                    default:
                    break
                    }
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "max_retries":
                    .maxRetries
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Setting: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Setting {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var maxRetries: Int?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .maxRetries:
                                try _d._decodeField(into: &maxRetries)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Setting(maxRetries: maxRetries ?? 3)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Setting {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var maxRetries: Int?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .maxRetries:
                                maxRetries = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        return Setting(maxRetries: maxRetries ?? 3)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case locale
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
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
            extension Prefs: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Prefs {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var locale: String?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .locale:
                                try _d._decodeOptionalField(into: &locale)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return Prefs(locale: locale ?? "en")
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Prefs {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var locale: String?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .locale:
                                locale = try valueDecoder.decode(String?.self)
                            case .unknown:
                                break
                            }
                        }
                        return Prefs(locale: locale ?? "en")
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case tags
                    case unknown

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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                #if _endian(little)
                let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                let _buf = _cmp.buffer
                if let _base = _buf.baseAddress {
                    switch _buf.count {
                    case 4:
                        if _NewCodableMacroSupport.loadU32(_base) == 0x73676174 {
                        return .tags
                    }
                    default:
                    break
                    }
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "tags":
                    .tags
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithExpr: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> WithExpr {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var tags: [String]?
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .tags:
                                tags = try _d.decode([String].self)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        return WithExpr(tags: tags ?? [])
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> WithExpr {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var tags: [String]?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .tags:
                                tags = try valueDecoder.decode([String].self)
                            case .unknown:
                                break
                            }
                        }
                        return WithExpr(tags: tags ?? [])
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
                    case userName
                    case age
                    case unknown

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
            extension User: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var userName: String?
                        var age: Int?
                        _spec: do {
                            guard try _d._trySpecField("\"userName\":", into: &userName, cursor: &_c) else {
                    break _spec
                }
                guard try _d._trySpecField("\"age\":", into: &age, cursor: &_c) else {
                    break _spec
                }
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(JSONCodingFields.self) {
                            case .userName:
                                try _d._decodeField(into: &userName)
                            case .age:
                                try _d._decodeField(into: &age)
                            case .unknown:
                                try _d._skipUnknownValue(&_c)
                            }
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let userName else {
                            _missingIdx = 0
                            break _check
                }
                guard let age else {
                    _missingIdx = 1
                    break _check
                }
                            return User(userName: userName, age: age)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "userName\0age")
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var userName: String?
                        var age: Int?
                        var _codingField: JSONCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(JSONCodingFields.self)
                        } andValue: { valueDecoder throws(CodingError.Decoding) in
                            switch _codingField! {
                            case .userName:
                                userName = try valueDecoder.decode(String.self)
                            case .age:
                                age = try valueDecoder.decode(Int.self)
                            case .unknown:
                                break
                            }
                        }
                        let _missingIdx: Int
                        _check: do {
                            guard let userName else {
                            _missingIdx = 0
                            break _check
                }
                guard let age else {
                    _missingIdx = 1
                    break _check
                }
                            return User(userName: userName, age: age)
                        }
                        try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: "userName\0age")
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                }
                return .unknown
                #else
                return switch UTF8SpanComparator(key) {
                case "name":
                    .name
                case "a":
                    .name
                case "b":
                    .name
                case "c":
                    .name
                default:
                    .unknown
                }
                #endif
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONDecodable {
                static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> User {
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
                        return User(name: name)
                    }
                }

                @_optimize(size)
                static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> User {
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
                        return User(name: name)
                    }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
            extension Person: JSONDecodable {
                public static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> Person {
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
                public static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "north":
                            .north
                        case "south":
                            .south
                        case "east":
                            .east
                        case "west":
                            .west
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "circle":
                            .circle
                        case "rectangle":
                            .rectangle
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }

                    enum CircleFields: JSONOptimizedDecodingField {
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

                    enum RectangleFields: JSONOptimizedDecodingField {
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
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> RectangleFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "width":
                            .width
                        case "height":
                            .height
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
                            var width: Int?
                            var height: Int?
                            var _field: RectangleFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "success":
                            .success
                        case "failure":
                            .failure
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }

                    enum SuccessFields: JSONOptimizedDecodingField {
                        case value

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .value:
                                "value"
                            }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> SuccessFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
                            case 5:
                                if _NewCodableMacroSupport.loadPacked5to7(_base, count: 5) == 0x65756c61756c6176 {
                                return .value
                            }
                            default:
                            break
                            }
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "value":
                            .value
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Result {
                            var value: String?
                            var _field: SuccessFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> JSONCodingFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "single":
                            .single
                        case "pair":
                            .pair
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                    }

                    enum SingleFields: JSONOptimizedDecodingField {
                        case _0

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case ._0:
                                "_0"
                            }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> SingleFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
                            case 2:
                                if _NewCodableMacroSupport.loadU16(_base) == 0x305f {
                                return ._0
                            }
                            default:
                            break
                            }
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "_0":
                            ._0
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
                            var _0: Int?
                            var _field: SingleFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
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

                    enum PairFields: JSONOptimizedDecodingField {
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
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> PairFields {
                        #if _endian(little)
                        let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                        let _buf = _cmp.buffer
                        if let _base = _buf.baseAddress {
                            switch _buf.count {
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
                        }
                        try CodingError._throwUnknownKey(key)
                        #else
                        return switch UTF8SpanComparator(key) {
                        case "_0":
                            ._0
                        case "_1":
                            ._1
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        #endif
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some JSONDictionaryDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
                            var _0: String?
                            var _1: Int?
                            var _field: PairFields?
                            try decoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
                enum JSONCodingFields: JSONOptimizedDecodingField {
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
