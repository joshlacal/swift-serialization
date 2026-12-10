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

@Suite("@CommonCodable Macro")
struct CommonCodableMacroTests {

    @Test func basicStruct() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
            macros: codableTestMacros
        )
    }

    @Test func optionalProperty() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct Item {
                let name: String
                let rating: Double?
            }
            """,
            expandedSource: """
            struct Item {
                let name: String
                let rating: Double?
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item {
                enum CommonCodingFields: StaticStringCodingField {
                    case name
                    case rating
                    case unknown

                    @inline(__always)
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
                case "rating":
                    .rating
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.rating, value: self.rating)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Item: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Item {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var rating: Double?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            """,
            macros: codableTestMacros
        )
    }

    @Test func customCodingKey() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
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
                case "date_published":
                    .publishDate
                case "title":
                    .title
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.publishDate, value: self.publishDate)
                        try structEncoder.encode(field: CommonCodingFields.title, value: self.title)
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
            @CommonCodable
            struct Empty {
            }
            """,
            expandedSource: """
            struct Empty {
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
            macros: codableTestMacros
        )
    }

    @Test func defaultValue() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct Config {
                let name: String
                @CodableDefault("en") let locale: String
            }
            """,
            expandedSource: """
            struct Config {
                let name: String
                let locale: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config {
                enum CommonCodingFields: StaticStringCodingField {
                    case name
                    case locale
                    case unknown

                    @inline(__always)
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
                case "locale":
                    .locale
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.locale, value: self.locale)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Config {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var locale: String?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            """,
            macros: codableTestMacros
        )
    }
    
    @Test func varDefaultValue() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct Config {
                let name: String
                var locale: String = "en"
            }
            """,
            expandedSource: """
            struct Config {
                let name: String
                var locale: String = "en"
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config {
                enum CommonCodingFields: StaticStringCodingField {
                    case name
                    case locale
                    case unknown

                    @inline(__always)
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
                case "locale":
                    .locale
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.locale, value: self.locale)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Config {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var name: String?
                        var locale: String?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            """,
            macros: codableTestMacros
        )
    }
    
    @Test func varWithoutTypeAnnotationProducesDiagnostic() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct Config {
                let name: String
                var locale = "en"
            }
            """,
            expandedSource: """
            struct Config {
                let name: String
                var locale = "en"
            }
            """,
            diagnostics: [
                DiagnosticSpec(
                    message: "@CommonCodable requires all stored properties to have explicit type annotations",
                    line: 4,
                    column: 9
                )
            ],
            macros: codableTestMacros
        )
    }
    
    @Test func aliasFullRoundtrip() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct User {
                @DecodableAlias("user_name") let userName: String
            }
            """,
            expandedSource: """
            struct User {
                let userName: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum CommonCodingFields: StaticStringCodingField {
                    case userName
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "userName"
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
                case "userName":
                    .userName
                case "user_name":
                    .userName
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.userName, value: self.userName)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> User {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var userName: String?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            """,
            macros: codableTestMacros
        )
    }

    @Test func aliasCombinedWithCodingKey() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
                    case userName
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "user_name"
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
                case "user_name":
                    .userName
                case "username":
                    .userName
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.userName, value: self.userName)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> User {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var userName: String?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            macros: codableTestMacros
        )
    }

    @Test func publicStructEmitsPublicMembers() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
                public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.age, value: self.age)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonDecodable {
                public static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Person {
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
            macros: codableTestMacros
        )
    }

    @Test func errorOnNonStruct() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
                DiagnosticSpec(message: "@CommonCodable can only be applied to structs or enums", line: 1, column: 1),
            ],
            macros: codableTestMacros
        )
    }

    // MARK: - Enum Tests

    @Test func enumNoAssociatedValues() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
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

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(never)
                    @_optimize(size)
                    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        return switch UTF8SpanComparator(key) {
                        case "north":
                            .north
                        case "south":
                            .south
                        default:
                            try CodingError._throwUnknownKey(key)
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Direction: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .north:
                        try encoder.encodeEnumCase(CommonCodingFields.north)
                    case .south:
                        try encoder.encodeEnumCase(CommonCodingFields.south)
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
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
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

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(never)
                    @_optimize(size)
                    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        return switch UTF8SpanComparator(key) {
                        case "circle":
                            .circle
                        case "point":
                            .point
                        default:
                            try CodingError._throwUnknownKey(key)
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }

                    enum CircleFields: StaticStringCodingField {
                        case radius

                        @inline(__always)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }

                        @_optimize(size)
                        func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                            try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                        }

                        @inline(never)
                        @_optimize(size)
                        private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CircleFields {
                        return switch UTF8SpanComparator(key) {
                        case "radius":
                            .radius
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CircleFields {
                            #if _endian(little)
                            if _fastPath(key.isKnownASCII) {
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
                            }
                            #endif
                            return try _fieldCanonicalFallback(for: key)
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some CommonStructDecoder & ~Escapable) throws(CodingError.Decoding) -> Shape {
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
            extension Shape: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .circle(let radius):
                        try encoder.encodeEnumCase(CommonCodingFields.circle, associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: CommonCodingFields.CircleFields.radius, value: radius)
                        }
                    case .point:
                        try encoder.encodeEnumCase(CommonCodingFields.point)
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
                        return switch _codingField! {
                        case .circle:
                            try CommonCodingFields.CircleFields.decode(from: &valuesDecoder)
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

    @Test func enumWithUnlabeledAssociatedValues() {
        AssertMacroExpansion(
            """
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
                    case single
                    case pair

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .single:
                            "single"
                        case .pair:
                            "pair"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(never)
                    @_optimize(size)
                    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        return switch UTF8SpanComparator(key) {
                        case "single":
                            .single
                        case "pair":
                            .pair
                        default:
                            try CodingError._throwUnknownKey(key)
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }

                    enum SingleFields: StaticStringCodingField {
                        case _0

                        @inline(__always)
                        var staticString: StaticString {
                            switch self {
                            case ._0:
                                "_0"
                            }
                        }

                        @_optimize(size)
                        func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                            try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                        }

                        @inline(never)
                        @_optimize(size)
                        private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> SingleFields {
                        return switch UTF8SpanComparator(key) {
                        case "_0":
                            ._0
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> SingleFields {
                            #if _endian(little)
                            if _fastPath(key.isKnownASCII) {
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
                            }
                            #endif
                            return try _fieldCanonicalFallback(for: key)
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some CommonStructDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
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

                    enum PairFields: StaticStringCodingField {
                        case _0
                        case _1

                        @inline(__always)
                        var staticString: StaticString {
                            switch self {
                            case ._0:
                                "_0"
                            case ._1:
                                "_1"
                            }
                        }

                        @_optimize(size)
                        func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                            try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                        }

                        @inline(never)
                        @_optimize(size)
                        private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> PairFields {
                        return switch UTF8SpanComparator(key) {
                        case "_0":
                            ._0
                        case "_1":
                            ._1
                        default:
                            try CodingError._throwUnknownKey(key)
                        }
                        }

                        @inline(never)
                        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> PairFields {
                            #if _endian(little)
                            if _fastPath(key.isKnownASCII) {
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
                            }
                            #endif
                            return try _fieldCanonicalFallback(for: key)
                        }

                        @_optimize(size)
                        static func decode(from decoder: inout some CommonStructDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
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
            extension Wrapper: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .single(let _0):
                        try encoder.encodeEnumCase(CommonCodingFields.single, associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: CommonCodingFields.SingleFields._0, value: _0)
                        }
                    case .pair(let _0, let _1):
                        try encoder.encodeEnumCase(CommonCodingFields.pair, associatedValueCount: 2) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: CommonCodingFields.PairFields._0, value: _0)
                            try valueEncoder.encode(field: CommonCodingFields.PairFields._1, value: _1)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Wrapper: CommonDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Wrapper {
                    var _codingField: CommonCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(CommonCodingFields.self)
                    } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                        return switch _codingField! {
                        case .single:
                            try CommonCodingFields.SingleFields.decode(from: &valuesDecoder)
                        case .pair:
                            try CommonCodingFields.PairFields.decode(from: &valuesDecoder)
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
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
                    case inProgress
                    case done

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .inProgress:
                            "in_progress"
                        case .done:
                            "done"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(never)
                    @_optimize(size)
                    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        return switch UTF8SpanComparator(key) {
                        case "in_progress":
                            .inProgress
                        case "done":
                            .done
                        default:
                            try CodingError._throwUnknownKey(key)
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .inProgress:
                        try encoder.encodeEnumCase(CommonCodingFields.inProgress)
                    case .done:
                        try encoder.encodeEnumCase(CommonCodingFields.done)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: CommonDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Status {
                    var _codingField: CommonCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            @CommonCodable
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
                enum CommonCodingFields: StaticStringCodingField {
                    case inProgress
                    case done

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .inProgress:
                            "in_progress"
                        case .done:
                            "done"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }

                    @inline(never)
                    @_optimize(size)
                    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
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
                    }

                    @inline(never)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> CommonCodingFields {
                        #if _endian(little)
                        if _fastPath(key.isKnownASCII) {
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    switch self {
                    case .inProgress:
                        try encoder.encodeEnumCase(CommonCodingFields.inProgress)
                    case .done:
                        try encoder.encodeEnumCase(CommonCodingFields.done)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Status: CommonDecodable {
                @_optimize(size)
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> Status {
                    var _codingField: CommonCodingFields?
                    return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            @CommonCodable
            struct MyType {
                @CodableBy(.dateFormat(.iso8601))
                let foo: Date
            }
            """,
            expandedSource: """
            struct MyType {
                let foo: Date
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType {
                enum CommonCodingFields: StaticStringCodingField {
                    case foo
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .foo:
                            "foo"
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
                case "foo":
                    .foo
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
                                if _NewCodableMacroSupport.loadU24(_base) == 0x6f6f66 {
                            return .foo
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
            extension MyType: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.foo) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.foo, using: .dateFormat(.iso8601))
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> MyType {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var foo: Date?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            """,
            macros: codableTestMacros
        )
    }

    @Test func codableByBase64() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct MyType {
                @CodableBy(.base64)
                let payload: Data
            }
            """,
            expandedSource: """
            struct MyType {
                let payload: Data
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType {
                enum CommonCodingFields: StaticStringCodingField {
                    case payload
                    case unknown

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .payload:
                            "payload"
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
                case "payload":
                    .payload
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
                            case 7:
                                if _NewCodableMacroSupport.loadPacked5to7(_base, count: 7) == 0x64616f6c6c796170 {
                            return .payload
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
            extension MyType: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.payload) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.payload, using: .base64)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> MyType {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var payload: Data?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            """,
            macros: codableTestMacros
        )
    }

    @Test func codableByMultipleFields() {
        AssertMacroExpansion(
            """
            @CommonCodable
            struct MyType {
                @CodableBy(.dateFormat(.iso8601))
                let createdAt: Date
                let name: String
                @CodableBy(.base64)
                let data: Data
            }
            """,
            expandedSource: #"""
            struct MyType {
                let createdAt: Date
                let name: String
                let data: Data
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType {
                enum CommonCodingFields: StaticStringCodingField {
                    case createdAt
                    case name
                    case data
                    case unknown

                    @inline(__always)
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
                case "createdAt":
                    .createdAt
                case "name":
                    .name
                case "data":
                    .data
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
                        }
                        #endif
                        return try _fieldCanonicalFallback(for: key)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 3) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.createdAt) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.createdAt, using: .dateFormat(.iso8601))
                        }
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.data) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(self.data, using: .base64)
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension MyType: CommonDecodable {
                static func decode(from decoder: inout some CommonDecoder & ~Escapable) throws(CodingError.Decoding) -> MyType {
                    try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                        var createdAt: Date?
                        var name: String?
                        var data: Data?
                        var _codingField: CommonCodingFields?
                        try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                            _codingField = try fieldDecoder.decode(CommonCodingFields.self)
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
            macros: codableTestMacros
        )
    }
}

private let codableTestMacros: [String: Macro.Type] = [
    "CommonCodable": CommonCodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "CodableDefault": CodableDefaultMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
    "CodableBy": CodableByMacro.self,
]
