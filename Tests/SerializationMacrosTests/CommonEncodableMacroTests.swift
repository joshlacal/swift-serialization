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

let commonTestMacros: [String: Macro.Type] = [
    "CommonEncodable": CommonEncodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
]

@Suite("@CommonEncodable Macro")
struct CommonEncodableMacroTests {

    @Test func basicStruct() {
        AssertMacroExpansion(
            """
            @CommonEncodable
            struct Person {
                let name: String
                let age: Int
            }
            """,
            expandedSource: """
            struct Person {
                let name: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum CommonCodingFields: StaticStringEncodingField {
                    case name
                    case age

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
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
            """,
            macros: commonTestMacros
        )
    }

    @Test func customCodingKey() {
        AssertMacroExpansion(
            """
            @CommonEncodable
            struct Post {
                @CodingKey("date_published") let publishDate: String
                let title: String
            }
            """,
            expandedSource: """
            struct Post {
                let publishDate: String
                let title: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Post {
                enum CommonCodingFields: StaticStringEncodingField {
                    case publishDate
                    case title

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .publishDate:
                            "date_published"
                        case .title:
                            "title"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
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
            """,
            macros: commonTestMacros
        )
    }

    @Test func optionalProperty() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
                    case name
                    case rating

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .rating:
                            "rating"
                        }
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
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.rating, value: self.rating)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func computedPropertySkipped() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
                    case name

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Thing: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func staticPropertySkipped() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
                    case name

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func errorOnNonStruct() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                DiagnosticSpec(message: "@CommonEncodable can only be applied to structs or enums", line: 1, column: 1)
            ],
            macros: commonTestMacros
        )
    }

    @Test func emptyStruct() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
            """,
            macros: commonTestMacros
        )
    }

    @Test func lazyVarSkipped() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
                    case name

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Cached: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func propertyWithDefaultValue() {
        AssertMacroExpansion(
            """
            @CommonEncodable
            struct WithDefault {
                let name: String = "default"
                let age: Int
            }
            """,
            expandedSource: """
            struct WithDefault {
                let name: String = "default"
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithDefault {
                enum CommonCodingFields: StaticStringEncodingField {
                    case name
                    case age

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithDefault: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                        try structEncoder.encode(field: CommonCodingFields.age, value: self.age)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func decodableAliasIgnoredForEncodingOnly() {
        AssertMacroExpansion(
            """
            @CommonEncodable
            struct User {
                @DecodableAlias("user_name", "username") let userName: String
                let age: Int
            }
            """,
            expandedSource: """
            struct User {
                let userName: String
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User {
                enum CommonCodingFields: StaticStringEncodingField {
                    case userName
                    case age

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "userName"
                        case .age:
                            "age"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.userName, value: self.userName)
                        try structEncoder.encode(field: CommonCodingFields.age, value: self.age)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func propertyWithObservers() {
        AssertMacroExpansion(
            """
            @CommonEncodable
            struct Observed {
                var count: Int {
                    didSet { print(count) }
                }
                let name: String
            }
            """,
            expandedSource: """
            struct Observed {
                var count: Int {
                    didSet { print(count) }
                }
                let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Observed {
                enum CommonCodingFields: StaticStringEncodingField {
                    case count
                    case name

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .count:
                            "count"
                        case .name:
                            "name"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Observed: CommonEncodable {
                func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.count, value: self.count)
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    @Test func publicStructEmitsPublicMembers() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
                    case name

                    @inline(__always)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }

                    @_optimize(size)
                    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
                        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CommonEncodable {
                public func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder.encode(field: CommonCodingFields.name, value: self.name)
                    }
                }
            }
            """,
            macros: commonTestMacros
        )
    }

    // MARK: - Enum Tests

    @Test func enumNoAssociatedValues() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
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
            """,
            macros: commonTestMacros
        )
    }

    @Test func enumWithAssociatedValues() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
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

                    enum CircleFields: StaticStringEncodingField {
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
            """,
            macros: commonTestMacros
        )
    }

    @Test func enumWithUnlabeledAssociatedValues() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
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

                    enum SingleFields: StaticStringEncodingField {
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
                    }

                    enum PairFields: StaticStringEncodingField {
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
            """,
            macros: commonTestMacros
        )
    }

    @Test func enumWithCustomCodingKey() {
        AssertMacroExpansion(
            """
            @CommonEncodable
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
                enum CommonCodingFields: StaticStringEncodingField {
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
            """,
            macros: commonTestMacros
        )
    }
}
