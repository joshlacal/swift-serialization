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

@Suite("@CBORCodable / @CBOREncodable / @CBORDecodable Macros")
struct CBORMacroTests {

    @Test func basicCBORCodableStructCanonicalOrder() {
        AssertMacroExpansion(
            """
            @CBORCodable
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
                enum CBORCodingFields: CBOROptimizedCodingField, _RawKeyDecodingField {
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
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> CBORCodingFields {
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
            extension Person: CBOREncodable {
                func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
                    try encoder._withCanonicalMap(count: 2, estimatedCapacity: 25) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder._encodePreformattedCBOR("\u{63}age", value: self.age)
                        try structEncoder._encodePreformattedCBOR("\u{64}name", value: self.name)
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Person: CBORDecodable {
                @inline(never)
                static func decode(from decoder: inout CBORParserDecoder) throws(CodingError.Decoding) -> Person {
                    try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                        var _s = CBORCodingFields._DecodeState()
                        _spec: do {
                            guard try _d._trySpecField("\u{63}age", into: &_s.age, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x2
                guard try _d._trySpecField("\u{64}name", into: &_s.name, cursor: &_c) else {
                    break _spec
                }
                _s._seen |= 0x1
                        }
                        while _c.hasMore {
                            switch try _d._readFieldKey(CBORCodingFields.self, cursor: &_c) {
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
                static func decode(from decoder: inout some CBORDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> Person {
                    @_optimize(size)
                    @inline(never)
                    func _decodeValue(
                        _ _s: inout CBORCodingFields._DecodeState,
                        _ _field: CBORCodingFields,
                        _ _valueDecoder: inout some CBORDecoderProtocol & ~Escapable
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
                    var _s = CBORCodingFields._DecodeState()
                    try decoder._decodeStructCold(into: &_s, fieldType: CBORCodingFields.self) { _s, _field, _d throws(CodingError.Decoding) in
                        try _decodeValue(&_s, _field, &_d)
                    }
                    return try _s._finish()
                }
            }
            """#,
            macros: cborTestMacros
        )
    }

    @Test func cborEncodableOnlyUsesEncodingField() {
        AssertMacroExpansion(
            """
            @CBOREncodable
            struct Point {
                let y: Int
                let x: Int
            }
            """,
            expandedSource: #"""
            struct Point {
                let y: Int
                let x: Int
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Point {
                enum CBORCodingFields: CBOROptimizedEncodingField {
                    case y
                    case x

                    @inline(never)
                    @_optimize(size)
                    var staticString: StaticString {
                        switch self {
                        case .y:
                            "y"
                        case .x:
                            "x"
                        }
                    }
                }
            }

            @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
            extension Point: CBOREncodable {
                func encode(to encoder: inout CBORDirectEncoder) throws(CodingError.Encoding) {
                    try encoder._withCanonicalMap(count: 2, estimatedCapacity: 20) { structEncoder throws(CodingError.Encoding) in
                        try structEncoder._encodePreformattedCBOR("\u{61}x", value: self.x)
                        try structEncoder._encodePreformattedCBOR("\u{61}y", value: self.y)
                    }
                }
            }
            """#,
            macros: cborTestMacros
        )
    }
}

private let cborTestMacros: [String: Macro.Type] = [
    "CBORCodable": CBORCodableMacro.self,
    "CBOREncodable": CBOREncodableMacro.self,
    "CBORDecodable": CBORDecodableMacro.self,
    "JSONCodable": JSONCodableMacro.self,
    "CodingKey": CodingKeyMacro.self,
    "CodableDefault": CodableDefaultMacro.self,
    "CodableBy": CodableByMacro.self,
    "DecodableAlias": DecodableAliasMacro.self,
]
