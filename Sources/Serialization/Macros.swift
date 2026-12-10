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

/// Experimental SIMDSerialization macro API.
///
/// The macro spellings in this file are provisional and may evolve with the
/// macro-based Codable design. The per-property marker macros below are
/// especially likely to change as the feature set is refined.
@attached(extension, conformances: JSONEncodable, names: named(CodingFields), named(JSONCodingFields), named(encode))
public macro JSONEncodable() = #externalMacro(module: "SIMDSerializationMacros", type: "JSONEncodableMacro")

/// Experimental macro that synthesizes `JSONDecodable` conformance.
@attached(extension, conformances: JSONDecodable, names: named(CodingFields), named(JSONCodingFields), named(decode))
public macro JSONDecodable() = #externalMacro(module: "SIMDSerializationMacros", type: "JSONDecodableMacro")

/// Experimental macro that synthesizes both `JSONEncodable` and `JSONDecodable`.
@attached(extension, conformances: JSONEncodable, JSONDecodable, names: named(CodingFields), named(JSONCodingFields), named(encode), named(decode))
public macro JSONCodable() = #externalMacro(module: "SIMDSerializationMacros", type: "JSONCodableMacro")

/// Experimental macro that synthesizes `CBOREncodable` conformance.
@attached(extension, conformances: CBOREncodable, names: named(CodingFields), named(CBORCodingFields), named(encode))
public macro CBOREncodable() = #externalMacro(module: "SIMDSerializationMacros", type: "CBOREncodableMacro")

/// Experimental macro that synthesizes `CBORDecodable` conformance.
@attached(extension, conformances: CBORDecodable, names: named(CodingFields), named(CBORCodingFields), named(decode))
public macro CBORDecodable() = #externalMacro(module: "SIMDSerializationMacros", type: "CBORDecodableMacro")

/// Experimental macro that synthesizes both `CBOREncodable` and `CBORDecodable`.
@attached(extension, conformances: CBOREncodable, CBORDecodable, names: named(CodingFields), named(CBORCodingFields), named(encode), named(decode))
public macro CBORCodable() = #externalMacro(module: "SIMDSerializationMacros", type: "CBORCodableMacro")

/// Experimental macro that synthesizes `CommonEncodable` conformance.
@attached(extension, conformances: CommonEncodable, names: named(CodingFields), named(CommonCodingFields), named(encode))
public macro CommonEncodable() = #externalMacro(module: "SIMDSerializationMacros", type: "CommonEncodableMacro")

/// Experimental macro that synthesizes `CommonDecodable` conformance.
@attached(extension, conformances: CommonDecodable, names: named(CodingFields), named(CommonCodingFields), named(decode))
public macro CommonDecodable() = #externalMacro(module: "SIMDSerializationMacros", type: "CommonDecodableMacro")

/// Experimental macro that synthesizes both `CommonEncodable` and `CommonDecodable`.
@attached(extension, conformances: CommonEncodable, CommonDecodable, names: named(CodingFields), named(CommonCodingFields), named(encode), named(decode))
public macro CommonCodable() = #externalMacro(module: "SIMDSerializationMacros", type: "CommonCodableMacro")

/// Experimental per-property marker macro for overriding the serialized key.
@attached(peer)
public macro CodingKey(_ name: String) = #externalMacro(module: "SIMDSerializationMacros", type: "CodingKeyMacro")

/// Experimental per-property marker macro for supplying a default decoding value.
@attached(peer)
public macro CodableDefault<T>(_ value: T) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableDefaultMacro")

/// Experimental per-property marker macro for accepting alternate decoding keys.
@attached(peer)
public macro DecodableAlias(_ names: String...) = #externalMacro(module: "SIMDSerializationMacros", type: "DecodableAliasMacro")

/// Experimental per-property marker macro for enabling the property to have a non-default codable representation.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro CodableBy<S: CommonCodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableByMacro")

/// Experimental per-property marker macro for enabling the property to have a non-default codable representation.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro DecodableBy<S: CommonDecodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "DecodableByMacro")

/// Experimental per-property marker macro for enabling the property to have a non-default codable representation.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro EncodableBy<S: CommonEncodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "EncodableByMacro")

/// JSON-specific variants of the above.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro CodableBy<S: JSONCodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableByMacro")
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro DecodableBy<S: JSONDecodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "DecodableByMacro")
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro EncodableBy<S: JSONEncodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "EncodableByMacro")

/// CBOR-specific variants of the above.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro CodableBy<S: CBORCodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableByMacro")
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro DecodableBy<S: CBORDecodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "DecodableByMacro")
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro EncodableBy<S: CBOREncodingStrategy>(_ strategy: S) = #externalMacro(module: "SIMDSerializationMacros", type: "EncodableByMacro")

/// Experimental per-property marker macros accepting a `CodingStrategySyntax`
/// for combinators whose generic parameters cannot be inferred at the attribute site.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro CodableBy(_ strategy: CodingStrategySyntax) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableByMacro")
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro DecodableBy(_ strategy: CodingStrategySyntax) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableByMacro")
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@attached(peer)
public macro EncodableBy(_ strategy: CodingStrategySyntax) = #externalMacro(module: "SIMDSerializationMacros", type: "CodableByMacro")
