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

let testMacros: [String: Macro.Type] = [
    "JSONEncodable": JSONEncodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
]

@Suite("@JSONEncodable Macro")
struct JSONEncodableMacroTests {

    @Test func basicStruct() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name
                    case age

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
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
            """#,
            macros: testMacros
        )
    }

    @Test func customCodingKey() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case publishDate
                    case title

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .publishDate:
                            "date_published"
                        case .title:
                            "title"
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
            """#,
            macros: testMacros
        )
    }

    @Test func optionalProperty() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name
                    case rating

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .rating:
                            "rating"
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
            """#,
            macros: testMacros
        )
    }

    @Test func computedPropertySkipped() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            struct Thing {
                let name: String
                var displayName: String {
                    get { name.uppercased() }
                }
            }
            """,
            expandedSource: #"""
            struct Thing {
                let name: String
                var displayName: String {
                    get { name.uppercased() }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Thing {
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Thing: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(17)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                    }
                }
            }
            """#,
            macros: testMacros
        )
    }

    @Test func staticPropertySkipped() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            struct Config {
                static let defaultName = "test"
                let name: String
            }
            """,
            expandedSource: #"""
            struct Config {
                static let defaultName = "test"
                let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config {
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Config: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(17)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                    }
                }
            }
            """#,
            macros: testMacros
        )
    }

    @Test func errorOnNonStruct() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                DiagnosticSpec(message: "@JSONEncodable can only be applied to structs or enums", line: 1, column: 1)
            ],
            macros: testMacros
        )
    }

    @Test func emptyStruct() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
            """,
            macros: testMacros
        )
    }

    @Test func lazyVarSkipped() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            struct Cached {
                let name: String
                lazy var uppercasedName: String = name.uppercased()
            }
            """,
            expandedSource: #"""
            struct Cached {
                let name: String
                lazy var uppercasedName: String = name.uppercased()
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Cached {
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Cached: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(17)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                    }
                }
            }
            """#,
            macros: testMacros
        )
    }

    @Test func propertyWithDefaultValue() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            struct WithDefault {
                let name: String = "default"
                let age: Int
            }
            """,
            expandedSource: #"""
            struct WithDefault {
                let name: String = "default"
                let age: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithDefault {
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name
                    case age

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        case .age:
                            "age"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension WithDefault: JSONEncodable {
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
            """#,
            macros: testMacros
        )
    }

    @Test func decodableAliasIgnoredForEncodingOnly() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            struct User {
                @DecodableAlias("user_name", "username") let userName: String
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case userName
                    case age

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .userName:
                            "userName"
                        case .age:
                            "age"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension User: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(36)
                            try structEncoder._encodePreformatted("\"age\":", value: self.age)
                            try structEncoder._encodePreformatted(",\"userName\":", value: self.userName)
                        }
                    } else {
                        try encoder.encodeStructFields(count: 2) { structEncoder throws(CodingError.Encoding) in
                            structEncoder._reserveCompactCapacity(36)
                            try structEncoder._encodePreformatted("\"userName\":", value: self.userName)
                            try structEncoder._encodePreformatted(",\"age\":", value: self.age)
                        }
                    }
                }
            }
            """#,
            macros: testMacros
        )
    }

    @Test func propertyWithObservers() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            struct Observed {
                var count: Int {
                    didSet { print(count) }
                }
                let name: String
            }
            """,
            expandedSource: #"""
            struct Observed {
                var count: Int {
                    didSet { print(count) }
                }
                let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Observed {
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case count
                    case name

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .count:
                            "count"
                        case .name:
                            "name"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Observed: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder._encodeStructFieldsSorted(count: 2) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(34)
                        try structEncoder._encodePreformatted("\"count\":", value: self.count)
                        try structEncoder._encodePreformatted(",\"name\":", value: self.name)
                    }
                }
            }
            """#,
            macros: testMacros
        )
    }

    @Test func publicStructEmitsPublicMembers() {
        AssertMacroExpansion(
            """
            @JSONEncodable
            public struct Person {
                public let name: String
            }
            """,
            expandedSource: #"""
            public struct Person {
                public let name: String
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person {
                enum JSONCodingFields: JSONOptimizedEncodingField {
                    case name

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .name:
                            "name"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: JSONEncodable {
                public func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: 1) { structEncoder throws(CodingError.Encoding) in
                        structEncoder._reserveCompactCapacity(17)
                        try structEncoder._encodePreformatted("\"name\":", value: self.name)
                    }
                }
            }
            """#,
            macros: testMacros
        )
    }

    // MARK: - Enum Tests

    @Test func enumNoAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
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
                    case .east:
                        try encoder._encodeEnumCaseSafe("east")
                    case .west:
                        try encoder._encodeEnumCaseSafe("west")
                    }
                }
            }
            """,
            macros: testMacros
        )
    }

    @Test func enumWithLabeledAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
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

                    enum CircleFields: JSONOptimizedEncodingField {
                        case radius

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .radius:
                                "radius"
                            }
                        }
                    }

                    enum RectangleFields: JSONOptimizedEncodingField {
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
                    case .rectangle(let width, let height):
                        try encoder._encodeEnumCaseSafe("rectangle", associatedValueCount: 2) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.RectangleFields.width, value: width)
                            try valueEncoder.encode(field: JSONCodingFields.RectangleFields.height, value: height)
                        }
                    }
                }
            }
            """,
            macros: testMacros
        )
    }

    @Test func enumMixedCases() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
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

                    enum SuccessFields: JSONOptimizedEncodingField {
                        case value

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case .value:
                                "value"
                            }
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Result: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .success(let value):
                        try encoder._encodeEnumCaseSafe("success", associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.SuccessFields.value, value: value)
                        }
                    case .failure:
                        try encoder._encodeEnumCaseSafe("failure")
                    }
                }
            }
            """,
            macros: testMacros
        )
    }

    @Test func enumWithUnlabeledAssociatedValues() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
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

                    enum SingleFields: JSONOptimizedEncodingField {
                        case _0

                        @_optimize(size)
                        var staticString: StaticString {
                            switch self {
                            case ._0:
                                "_0"
                            }
                        }
                    }

                    enum PairFields: JSONOptimizedEncodingField {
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
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Wrapper: JSONEncodable {
                func encode(to encoder: inout JSONDirectEncoder) throws(CodingError.Encoding) {
                    switch self {
                    case .single(let _0):
                        try encoder._encodeEnumCaseSafe("single", associatedValueCount: 1) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.SingleFields._0, value: _0)
                        }
                    case .pair(let _0, let _1):
                        try encoder._encodeEnumCaseSafe("pair", associatedValueCount: 2) { valueEncoder throws(CodingError.Encoding) in
                            try valueEncoder.encode(field: JSONCodingFields.PairFields._0, value: _0)
                            try valueEncoder.encode(field: JSONCodingFields.PairFields._1, value: _1)
                        }
                    }
                }
            }
            """,
            macros: testMacros
        )
    }

    @Test func enumWithCustomCodingKey() {
        AssertMacroExpansion(
            """
            @JSONEncodable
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
                enum JSONCodingFields: JSONOptimizedEncodingField {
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
            """,
            macros: testMacros
        )
    }
}
