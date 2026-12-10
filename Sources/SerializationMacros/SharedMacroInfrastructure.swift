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

import SwiftSyntax
import SwiftSyntaxMacros
import SwiftSyntaxBuilder
import SwiftDiagnostics

// MARK: - Shared Data Types

/// Represents a detailed stored property with type information and default values
struct DetailedStoredProperty {
    let name: String
    let key: String
    let aliases: [String]
    let typeName: String
    let isOptional: Bool
    let defaultExpr: String?

    let encodingStrategy: PropertyCodingStrategy?
    let decodingStrategy: PropertyCodingStrategy?

    var isRequired: Bool {
        !isOptional && defaultExpr == nil
    }
}

struct PropertyCodingStrategy {
    let strategy: String
}

/// Represents an associated value of an enum case
struct EnumCaseAssociatedValue {
    /// The original label from the enum case declaration, or `nil` for unlabeled parameters.
    let label: String?
    /// The label if present, or the positional name (_0, _1, etc.)
    let encodedName: String
    let typeName: String
}

/// Represents a parsed enum case with its associated values
struct EnumCaseInfo {
    let name: String
    let key: String
    let aliases: [String]
    let associatedValues: [EnumCaseAssociatedValue]
    
    var hasAssociatedValues: Bool { !associatedValues.isEmpty }
}

enum CodableExpansionType {
    case encodingOnly
    case decodingOnly
    case both
    
    /// Whether the generated field enum should include key lookup functionality
    var requiresCodingFieldLookup: Bool {
        switch self {
        case .encodingOnly: false
        default: true
        }
    }

    /// Whether the generated field enum should include an "unknown" case by default
    var defaultCodingFieldIncludesUnknownCase: Bool {
        switch self {
        case .encodingOnly: false
        default: true
        }
    }
}

/// Represents the kind of coding fields to generate
protocol CodableExpansion: Equatable {

    /// Describes which set of protocol(s) we're expanding.
    var type: CodableExpansionType { get }

    /// The access level that the macro should use for codable protocol conformances
    var accessLevel: CodableDeclarationAccessLevel { get }

    /// Whether this expansion targets JSON-specific protocols and encoders/decoders.
    var isJSONFormat: Bool { get }

    /// Whether this expansion targets CBOR/DAG-CBOR-specific protocols and encoders/decoders.
    var isCBORFormat: Bool { get }

    /// The encodable/decodable/combined protocol names.
    var encodableProtocolName: String { get }
    var decodableProtocolName: String { get }
    var combinedProtocolName: String { get }
    
    /// The protocol names to use for CodingFields
    var encodableFieldProtocolName: String { get }
    var decodableFieldProtocolName: String { get }
    var combinedFieldProtocolName: String { get }

    /// The name of the generated CodingFields type used in encode/decode references.
    var fieldTypeName: String { get }

    /// Whether the generated field enum should include an "unknown" case
    func fieldTypeIncludesUnknownCase(withExpansionTypeOverride: CodableExpansionType?) -> Bool

    /// The decoder parameter type in the decode function signature (without `inout`)
    var decoderType: String { get }

    /// The struct decoder type for per-case decode methods (e.g. "some JSONDictionaryDecoder & ~Escapable")
    var structDecoderType: String { get }

    /// The encoder parameter type in the encode function signature (without `inout`)
    var encoderType: String { get }
}

extension CodableExpansion {
    var isCBORFormat: Bool { false }
    var usesOptimizedFormat: Bool { isJSONFormat || isCBORFormat }

    var ownMacroNames: Set<String> {
        [combinedProtocolName, encodableProtocolName, decodableProtocolName]
    }
    
    func protocolName(for type: CodableExpansionType) -> String {
        switch type {
        case .both: combinedProtocolName
        case .encodingOnly: encodableProtocolName
        case .decodingOnly: decodableProtocolName
        }
    }
    
    var currentProtocolName: String {
        protocolName(for: self.type)
    }
    
    func combinesIntoBidirectionalCodable(with otherProtocolName: String) -> Bool {
        if type == .both || otherProtocolName == combinedProtocolName {
            return true
        }
        return switch (currentProtocolName, otherProtocolName) {
        case (encodableProtocolName, decodableProtocolName), (decodableProtocolName, encodableProtocolName): true
        default: false
        }
    }
    
    func fieldTypeProtocolName(forExpansionType expansionType: CodableExpansionType) -> String {
        switch expansionType {
        case .encodingOnly: encodableFieldProtocolName
        case .decodingOnly: decodableFieldProtocolName
        case .both: combinedFieldProtocolName
        }
    }

    func effectiveFieldTypeProtocolName(
        forExpansionType expansionType: CodableExpansionType,
        allKeysJSONSafe: Bool
    ) -> String {
        if isJSONFormat {
            if !allKeysJSONSafe {
                switch expansionType {
                case .encodingOnly: return "StaticStringEncodingField"
                case .decodingOnly: return "StaticStringDecodingField, RawByteEquivalenceDecodingField, _JSONRawKeyDecodingField"
                case .both: return "StaticStringCodingField, RawByteEquivalenceDecodingField, _JSONRawKeyDecodingField"
                }
            }
            let base = fieldTypeProtocolName(forExpansionType: expansionType)
            return expansionType.requiresCodingFieldLookup ? "\(base), _JSONRawKeyDecodingField" : base
        }
        if isCBORFormat {
            let base = fieldTypeProtocolName(forExpansionType: expansionType)
            return expansionType.requiresCodingFieldLookup ? "\(base), _RawKeyDecodingField" : base
        }
        return fieldTypeProtocolName(forExpansionType: expansionType)
    }
    func fieldTypeIncludesUnknownCase() -> Bool {
        self.fieldTypeIncludesUnknownCase(withExpansionTypeOverride: nil)
    }
    
    func fieldTypeIncludesUnknownCase(withExpansionTypeOverride override: CodableExpansionType?) -> Bool {
        (override ?? self.type).defaultCodingFieldIncludesUnknownCase
    }
}

// MARK: - Peer Macro Detection

/// Returns true if the given attribute name looks like a codable macro
/// (ends in "Codable", "Encodable", or "Decodable").
private func isCodableMacroName(_ name: String) -> Bool {
    name.hasSuffix("Codable") || name.hasSuffix("Encodable") || name.hasSuffix("Decodable")
}

/// Encapsulates the results of peer macro detection for a codable macro expansion.
struct PeerMacroInfo {
    /// Whether a codable macro from a DIFFERENT format is present (e.g. @CommonCodable on a @JSONCodable type).
    let multiFormat: Bool
    /// Whether this macro is the first codable macro attribute lexically on the declaration.
    let isFirst: Bool
    /// When there are matched peer macros (e.g. @JSONDecodable alongside @JSONEncodable), this overrides the default expansion for the field types to .both
    let codingFieldsExpansionOverride: CodableExpansionType?
}

/// Computes all peer macro detection info for the given node, declaration, and expansion.
func detectPeerMacros(
    node: AttributeSyntax,
    declaration: some DeclGroupSyntax,
    expansion: some CodableExpansion
) -> PeerMacroInfo {
    let nodeId = node.attributeName.as(IdentifierTypeSyntax.self)
    let nodeName = nodeId?.name.text

    var multiFormat = false
    var isFirst = true
    var hasSameFormatPeer = false
    var foundFirstCodable = false

    for element in declaration.attributes {
        guard let attr = element.as(AttributeSyntax.self),
              let id = attr.attributeName.as(IdentifierTypeSyntax.self) else { continue }
        let name = id.name.text

        guard isCodableMacroName(name) else { continue }

        // Different-format peer detection
        if !expansion.ownMacroNames.contains(name) {
            multiFormat = true
        }

        // isFirst: is our node the first codable macro?
        if !foundFirstCodable {
            foundFirstCodable = true
            if name != nodeName {
                isFirst = false
            }
        }

        // Same-format peer detection (only relevant for non-.both expansions)
        if expansion.type != .both && expansion.combinesIntoBidirectionalCodable(with: name) {
            hasSameFormatPeer = true
        }
    }

    return PeerMacroInfo(
        multiFormat: multiFormat,
        isFirst: isFirst,
        codingFieldsExpansionOverride: hasSameFormatPeer ? .both : nil
    )
}

// MARK: - Codable Type Declaration

/// Abstracts over struct and enum declarations for codable macro expansion.
/// Validates the declaration, extracts the relevant data, and provides methods
/// to generate the coding field, encodable, and decodable extensions.
enum CodableTypeDeclaration {
    case structDecl(typeName: TokenSyntax, properties: [DetailedStoredProperty])
    case enumDecl(typeName: TokenSyntax, cases: [EnumCaseInfo])

    init?(
        attachedTo declaration: some DeclGroupSyntax,
        for node: AttributeSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        in context: some MacroExpansionContext
    ) {
        let typeName: TokenSyntax
        if let identifierType = type.as(IdentifierTypeSyntax.self) {
            typeName = identifierType.name
        } else {
            typeName = TokenSyntax(.identifier(type.trimmedDescription), presence: .present)
        }
        
        if declaration.is(EnumDeclSyntax.self) {
            guard let cases = extractEnumCases(from: declaration.memberBlock, for: node, in: context) else {
                return nil
            }
            self = .enumDecl(typeName: typeName, cases: cases)
        } else if declaration.is(StructDeclSyntax.self) {
            guard let properties = extractDetailedStoredProperties(from: declaration.memberBlock, for: node, in: context) else {
                return nil
            }
            self = .structDecl(typeName: typeName, properties: properties)
        } else {
            context.diagnose(.init(
                node: node,
                message: SharedMacroDiagnostic.notAStructOrEnum(macroName: node.attributeName.trimmedDescription)
            ))
            return nil
        }
    }

    private static func applyingAvailability(_ extensions: [ExtensionDeclSyntax]) -> [ExtensionDeclSyntax] {
        extensions.map { ext in
            var updated = ext
            let avail = AttributeSyntax("@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)")
                .with(\.trailingTrivia, .newline)
            updated.attributes = AttributeListSyntax([.attribute(avail)] + Array(updated.attributes))
            return updated
        }
    }

    func makeCodingFieldsExtension(expansion: some CodableExpansion, peers: PeerMacroInfo) -> [ExtensionDeclSyntax] {
        switch self {
        case .structDecl(let typeName, let properties):
            return Self.applyingAvailability(SIMDSerializationMacros.makeCodingFieldsExtension(for: typeName, from: properties, expansion: expansion, peers: peers))
        case .enumDecl(let typeName, let cases):
            return Self.applyingAvailability(makeEnumCodingFieldsExtension(for: typeName, from: cases, expansion: expansion, peers: peers))
        }
    }

    func makeEncodableExtension(expansion: some CodableExpansion, peers: PeerMacroInfo) -> [ExtensionDeclSyntax] {
        let ext: ExtensionDeclSyntax?
        switch self {
        case .structDecl(let typeName, let properties):
            ext = SIMDSerializationMacros.makeEncodableExtension(for: typeName, with: properties, expansion: expansion, peerInfo: peers)
        case .enumDecl(let typeName, let cases):
            ext = makeEnumEncodableExtension(for: typeName, with: cases, expansion: expansion, peerInfo: peers)
        }
        return Self.applyingAvailability([ext].compactMap { $0 })
    }

    func makeDecodableExtension(expansion: some CodableExpansion, peers: PeerMacroInfo) -> [ExtensionDeclSyntax] {
        switch self {
        case .structDecl(let typeName, let properties):
            if let ext = SIMDSerializationMacros.makeDecodableExtension(for: typeName, with: properties, expansion: expansion, peerInfo: peers) {
                return Self.applyingAvailability([ext])
            }
            return []
        case .enumDecl(let typeName, let cases):
            return Self.applyingAvailability(makeEnumDecodableExtension(for: typeName, with: cases, expansion: expansion, peerInfo: peers))
        }
    }
}

// MARK: - Shared Property Extraction

func extractDetailedStoredProperties(
    from members: MemberBlockSyntax,
    for node: AttributeSyntax,
    in context: some MacroExpansionContext
) -> [DetailedStoredProperty]? {
    var properties: [DetailedStoredProperty] = []

    for member in members.members {
        guard let varDecl = member.decl.as(VariableDeclSyntax.self) else {
            continue
        }

        if varDecl.modifiers.contains(where: {
            $0.name.tokenKind == .keyword(.static) || $0.name.tokenKind == .keyword(.lazy)
        }) {
            continue
        }

        let customKey = customCodingKey(from: varDecl.attributes)
        let defaultExpr = defaultValueExpression(from: varDecl.attributes)
        let aliases = decodableAliases(from: varDecl.attributes)
        if (customKey != nil || defaultExpr != nil || !aliases.isEmpty) && varDecl.bindings.count > 1 {
            context.diagnose(.init(
                node: Syntax(varDecl),
                message: SharedMacroDiagnostic.codingKeyOnMultipleBindings
            ))
            continue
        }
        let (encodingStrat, decodingStrat) = codingStrategies(from: varDecl.attributes, in: context)

        for binding in varDecl.bindings {
            if let accessorBlock = binding.accessorBlock {
                switch accessorBlock.accessors {
                case .getter:
                    continue
                case .accessors(let accessors):
                    let hasGetOrSet = accessors.contains {
                        $0.accessorSpecifier.tokenKind == .keyword(.get) ||
                        $0.accessorSpecifier.tokenKind == .keyword(.set)
                    }
                    if hasGetOrSet {
                        continue
                    }
                }
            }

            guard let pattern = binding.pattern.as(IdentifierPatternSyntax.self) else {
                continue
            }

            guard let typeAnnotation = binding.typeAnnotation else {
                context.diagnose(.init(
                    node: Syntax(binding),
                    message: SharedMacroDiagnostic.missingTypeAnnotation(macroName: node.attributeName.trimmedDescription)
                ))
                return nil
            }

            let propertyName = pattern.identifier.trimmedDescription
            let key = customKey ?? propertyName

            let type = typeAnnotation.type
            let isOptional: Bool
            let typeName: String

            if let optionalType = type.as(OptionalTypeSyntax.self) {
                isOptional = true
                typeName = optionalType.wrappedType.trimmedDescription
            } else if let iuoType = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
                isOptional = true
                typeName = iuoType.wrappedType.trimmedDescription
            } else {
                isOptional = false
                typeName = type.trimmedDescription
            }
          
            let resolvedDefaultExpr = defaultExpr ?? binding.initializer?.value.trimmedDescription
          
            properties.append(DetailedStoredProperty(
                name: propertyName,
                key: key,
                aliases: aliases,
                typeName: typeName,
                isOptional: isOptional,
                defaultExpr: resolvedDefaultExpr,
                encodingStrategy: encodingStrat,
                decodingStrategy: decodingStrat
            ))
        }
    }

    return properties
}

// MARK: - Access Level

enum CodableDeclarationAccessLevel {
    case `public`
    case `package`
    case unspecified
    
    var inlineDeclPrefix: String {
        switch self {
        case .public: "public "
        case .package: "package "
        case .unspecified: ""
        }
    }
}

/// Returns the access-level modifier (with trailing space) that should be applied to
/// members generated inside an extension of `declaration`, or `""` when no modifier is needed.
func accessLevel(of declaration: some DeclGroupSyntax) -> CodableDeclarationAccessLevel {
    for modifier in declaration.modifiers {
        switch modifier.name.tokenKind {
        case .keyword(.public), .keyword(.open):
            return .public
        case .keyword(.package):
            return .package
        default:
            continue
        }
    }
    return .unspecified
}

// MARK: - Enum Case Extraction

func extractEnumCases(
    from members: MemberBlockSyntax,
    for node: AttributeSyntax,
    in context: some MacroExpansionContext
) -> [EnumCaseInfo]? {
    var cases: [EnumCaseInfo] = []

    for member in members.members {
        guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else {
            continue
        }

        let customKey = customCodingKey(from: caseDecl.attributes)
        let aliases = decodableAliases(from: caseDecl.attributes)

        for element in caseDecl.elements {
            let caseName = element.name.trimmedDescription
            let key = customKey ?? caseName
            var parameters: [EnumCaseAssociatedValue] = []

            if let paramClause = element.parameterClause {
                for (index, param) in paramClause.parameters.enumerated() {
                    var label = param.firstName?.trimmedDescription
                    if label == "_" { label = nil }
                    let encodedName = label ?? "_\(index)"
                    let typeName = param.type.trimmedDescription
                    parameters.append(EnumCaseAssociatedValue(label: label, encodedName: encodedName, typeName: typeName))
                }
            }

            cases.append(EnumCaseInfo(name: caseName, key: key, aliases: aliases, associatedValues: parameters))
        }
    }

    return cases
}

// MARK: - String Escaping, Key Safety & Packed Dispatch Utilities

/// Returns true iff every UTF-8 byte of `key` can be emitted verbatim inside a JSON string
/// without escaping under both `withoutEscapingSlashes == false` and `true`.
private func isJSONSafeKey(_ key: String) -> Bool {
    key.utf8.allSatisfy { $0 >= 0x20 && $0 != 0x22 && $0 != 0x5C && $0 != 0x2F }
}

/// Escapes `raw` into a valid Swift double-quoted string literal (`"..."`).
private func appendSwiftEscapedStringContents(_ raw: String, to out: inout String) {
    for scalar in raw.unicodeScalars {
        switch scalar.value {
        case 0x00: out += "\\0"
        case 0x09: out += "\\t"
        case 0x0A: out += "\\n"
        case 0x0D: out += "\\r"
        case 0x22: out += "\\\""
        case 0x5C: out += "\\\\"
        case 0x01..<0x20, 0x7F:
            let hex = String(scalar.value, radix: 16, uppercase: true)
            out += "\\u{\(hex)}"
        default:
            out.unicodeScalars.append(scalar)
        }
    }
}

private func swiftStringLiteral(_ raw: String) -> String {
    var out = "\""
    out.reserveCapacity(raw.utf8.count + 2)
    appendSwiftEscapedStringContents(raw, to: &out)
    out += "\""
    return out
}

private func cborCanonicalKeyPrecedes(_ lhs: String, _ rhs: String) -> Bool {
    let lCount = lhs.utf8.count
    let rCount = rhs.utf8.count
    if lCount != rCount { return lCount < rCount }
    return lhs.utf8.lexicographicallyPrecedes(rhs.utf8)
}

private func cborPreframedKeyLiteral(_ key: String) -> String {
    let count = key.utf8.count
    precondition(count < 128, "cborPreframedKeyLiteral supports keys with UTF-8 length < 128")
    var out = "\""
    out.reserveCapacity(count + 16)
    if count < 24 {
        let hdr = String(UInt8(0x60 + count), radix: 16, uppercase: true)
        out += "\\u{\(hdr)}"
    } else {
        let lenHex = String(UInt8(count), radix: 16, uppercase: true)
        out += "\\u{78}\\u{\(lenHex)}"
    }
    appendSwiftEscapedStringContents(key, to: &out)
    out += "\""
    return out
}

private func hexUInt8(_ value: UInt8) -> String {
    "0x" + String(value, radix: 16, uppercase: false)
}

private func hexUInt16(_ value: UInt16) -> String {
    "0x" + String(value, radix: 16, uppercase: false)
}

private func hexUInt32(_ value: UInt32) -> String {
    "0x" + String(value, radix: 16, uppercase: false)
}

private func hexUInt64(_ value: UInt64) -> String {
    "0x" + String(value, radix: 16, uppercase: false)
}

private func packLE16(_ bytes: ArraySlice<UInt8>) -> UInt16 {
    let i = bytes.startIndex
    return UInt16(bytes[i]) | (UInt16(bytes[i + 1]) << 8)
}

private func packLE24(_ bytes: ArraySlice<UInt8>) -> UInt32 {
    let i = bytes.startIndex
    return UInt32(bytes[i]) | (UInt32(bytes[i + 1]) << 8) | (UInt32(bytes[i + 2]) << 16)
}

private func packLE32(_ bytes: ArraySlice<UInt8>) -> UInt32 {
    let i = bytes.startIndex
    return UInt32(bytes[i])
        | (UInt32(bytes[i + 1]) << 8)
        | (UInt32(bytes[i + 2]) << 16)
        | (UInt32(bytes[i + 3]) << 24)
}

private func packLE64(_ bytes: ArraySlice<UInt8>) -> UInt64 {
    let i = bytes.startIndex
    var result: UInt64 = 0
    for k in 0..<8 {
        result |= UInt64(bytes[i + k]) << (k * 8)
    }
    return result
}

private func packLE5to7(_ bytes: [UInt8]) -> UInt64 {
    let lo = UInt64(packLE32(bytes[0..<4]))
    let hi = UInt64(packLE32(bytes[(bytes.count - 4)..<bytes.count]))
    return lo | (hi << 32)
}

private struct KeyDispatchEntry {
    let key: String
    let caseName: String
}

private func deduplicatedKeyEntries(_ entries: [KeyDispatchEntry]) -> [KeyDispatchEntry] {
    var seen = Set<String>()
    var result: [KeyDispatchEntry] = []
    result.reserveCapacity(entries.count)
    for entry in entries where seen.insert(entry.key).inserted {
        result.append(entry)
    }
    return result
}

/// Generates direct, closure-free little-endian length-bucketed packed-integer dispatch
/// statements. When `rawBaseAndCount` is `true`, operates directly on `(_base: UnsafePointer<UInt8>, _count: Int)`
/// with zero `UTF8Span` or `DecodingFieldUTF8SpanRawByteEquivalanceComparator` overhead; otherwise
/// extracts `_buf` from `key: UTF8Span`. Returns directly on match, or falls through to `onMissStatement`.
private func generatePackedKeyLookupBody(
    entries: [KeyDispatchEntry],
    onMissStatement: String,
    rawBaseAndCount: Bool = false
) -> String {
    let unique = deduplicatedKeyEntries(entries)
    var byLength: [Int: [KeyDispatchEntry]] = [:]
    for entry in unique {
        byLength[entry.key.utf8.count, default: []].append(entry)
    }
    let lengths = byLength.keys.sorted()
    let emptyEntry = byLength[0]?.first
    let nonEmptyLengths = lengths.filter { $0 > 0 }

    let returnsOptional = onMissStatement == "return nil"
    func returnCase(_ name: String) -> String {
        (returnsOptional && name == "none") ? "return Self.none" : "return .\(name)"
    }

    var lines: [String] = []
    if !rawBaseAndCount {
        lines.append("let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)")
        lines.append("let _buf = _cmp.buffer")
    }
    let countExpr = rawBaseAndCount ? "_count" : "_buf.count"
    if let emptyEntry {
        lines.append("if \(countExpr) == 0 { \(returnCase(emptyEntry.caseName)) }")
    }
    if nonEmptyLengths.isEmpty {
        lines.append(onMissStatement)
        return lines.joined(separator: "\n")
    }

    let pad = rawBaseAndCount ? "" : "    "
    if !rawBaseAndCount {
        lines.append("if let _base = _buf.baseAddress {")
    }
    lines.append("\(pad)switch \(countExpr) {")

    for length in nonEmptyLengths {
        let bucket = byLength[length]!
        lines.append("\(pad)case \(length):")
        switch length {
        case 1:
            if bucket.count == 1 {
                let b0 = Array(bucket[0].key.utf8)[0]
                lines.append("\(pad)    if _base[0] == \(hexUInt8(b0)) { \(returnCase(bucket[0].caseName)) }")
            } else {
                lines.append("\(pad)    switch _base[0] {")
                for e in bucket {
                    let b0 = Array(e.key.utf8)[0]
                    lines.append("\(pad)    case \(hexUInt8(b0)): \(returnCase(e.caseName))")
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        case 2:
            if bucket.count == 1 {
                let k = packLE16(Array(bucket[0].key.utf8)[0..<2])
                lines.append("\(pad)    if _NewCodableMacroSupport.loadU16(_base) == \(hexUInt16(k)) { \(returnCase(bucket[0].caseName)) }")
            } else {
                lines.append("\(pad)    switch _NewCodableMacroSupport.loadU16(_base) {")
                for e in bucket {
                    let k = packLE16(Array(e.key.utf8)[0..<2])
                    lines.append("\(pad)    case \(hexUInt16(k)): \(returnCase(e.caseName))")
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        case 3:
            if bucket.count == 1 {
                let k = packLE24(Array(bucket[0].key.utf8)[0..<3])
                lines.append("\(pad)    if _NewCodableMacroSupport.loadU24(_base) == \(hexUInt32(k)) { \(returnCase(bucket[0].caseName)) }")
            } else {
                lines.append("\(pad)    switch _NewCodableMacroSupport.loadU24(_base) {")
                for e in bucket {
                    let k = packLE24(Array(e.key.utf8)[0..<3])
                    lines.append("\(pad)    case \(hexUInt32(k)): \(returnCase(e.caseName))")
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        case 4:
            if bucket.count == 1 {
                let k = packLE32(Array(bucket[0].key.utf8)[0..<4])
                lines.append("\(pad)    if _NewCodableMacroSupport.loadU32(_base) == \(hexUInt32(k)) { \(returnCase(bucket[0].caseName)) }")
            } else {
                lines.append("\(pad)    switch _NewCodableMacroSupport.loadU32(_base) {")
                for e in bucket {
                    let k = packLE32(Array(e.key.utf8)[0..<4])
                    lines.append("\(pad)    case \(hexUInt32(k)): \(returnCase(e.caseName))")
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        case 5...7:
            if bucket.count == 1 {
                let k = packLE5to7(Array(bucket[0].key.utf8))
                lines.append("\(pad)    if _NewCodableMacroSupport.loadPacked5to7(_base, count: \(length)) == \(hexUInt64(k)) { \(returnCase(bucket[0].caseName)) }")
            } else {
                lines.append("\(pad)    switch _NewCodableMacroSupport.loadPacked5to7(_base, count: \(length)) {")
                for e in bucket {
                    let k = packLE5to7(Array(e.key.utf8))
                    lines.append("\(pad)    case \(hexUInt64(k)): \(returnCase(e.caseName))")
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        case 8:
            if bucket.count == 1 {
                let k = packLE64(Array(bucket[0].key.utf8)[0..<8])
                lines.append("\(pad)    if _NewCodableMacroSupport.loadU64(_base) == \(hexUInt64(k)) { \(returnCase(bucket[0].caseName)) }")
            } else {
                lines.append("\(pad)    switch _NewCodableMacroSupport.loadU64(_base) {")
                for e in bucket {
                    let k = packLE64(Array(e.key.utf8)[0..<8])
                    lines.append("\(pad)    case \(hexUInt64(k)): \(returnCase(e.caseName))")
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        case 9...16:
            let tailOffset = length - 8
            if bucket.count == 1 {
                let bytes = Array(bucket[0].key.utf8)
                let k0 = packLE64(bytes[0..<8])
                let k1 = packLE64(bytes[tailOffset..<length])
                lines.append("\(pad)    if ((_NewCodableMacroSupport.loadU64(_base) ^ \(hexUInt64(k0))) | (_NewCodableMacroSupport.loadU64(_base, offset: \(tailOffset)) ^ \(hexUInt64(k1)))) == 0 { \(returnCase(bucket[0].caseName)) }")
            } else {
                var w0Order: [UInt64] = []
                var byW0: [UInt64: [(k1: UInt64, caseName: String)]] = [:]
                for e in bucket {
                    let bytes = Array(e.key.utf8)
                    let k0 = packLE64(bytes[0..<8])
                    let k1 = packLE64(bytes[tailOffset..<length])
                    if byW0[k0] == nil { w0Order.append(k0) }
                    byW0[k0, default: []].append((k1, e.caseName))
                }
                lines.append("\(pad)    switch _NewCodableMacroSupport.loadU64(_base) {")
                for k0 in w0Order {
                    let group = byW0[k0]!
                    lines.append("\(pad)    case \(hexUInt64(k0)):")
                    if group.count == 1 {
                        lines.append("\(pad)        if _NewCodableMacroSupport.loadU64(_base, offset: \(tailOffset)) == \(hexUInt64(group[0].k1)) { \(returnCase(group[0].caseName)) }")
                    } else {
                        lines.append("\(pad)        switch _NewCodableMacroSupport.loadU64(_base, offset: \(tailOffset)) {")
                        for item in group {
                            lines.append("\(pad)        case \(hexUInt64(item.k1)): \(returnCase(item.caseName))")
                        }
                        lines.append("\(pad)        default: break")
                        lines.append("\(pad)        }")
                    }
                }
                lines.append("\(pad)    default: break")
                lines.append("\(pad)    }")
            }
        default:
            for e in bucket {
                lines.append("\(pad)    if _NewCodableMacroSupport.rawBytesEqual(_base, \(swiftStringLiteral(e.key)), count: \(length)) { \(returnCase(e.caseName)) }")
            }
        }
    }

    lines.append("\(pad)default: break")
    lines.append("\(pad)}")
    if !rawBaseAndCount {
        lines.append("}")
    }
    lines.append(onMissStatement)
    return lines.joined(separator: "\n")
}

/// Generates big-endian raw-byte fallback lookup statements on `(_base, _count)`.
private func generateRawBytesFallbackBody(
    entries: [KeyDispatchEntry],
    onMissStatement: String
) -> String {
    let unique = deduplicatedKeyEntries(entries)
    var byLength: [Int: [KeyDispatchEntry]] = [:]
    for entry in unique {
        byLength[entry.key.utf8.count, default: []].append(entry)
    }
    let lengths = byLength.keys.sorted()
    let emptyEntry = byLength[0]?.first
    let nonEmptyLengths = lengths.filter { $0 > 0 }

    var lines: [String] = []
    if let emptyEntry {
        lines.append("if _count == 0 { return .\(emptyEntry.caseName) }")
    }
    if !nonEmptyLengths.isEmpty {
        lines.append("switch _count {")
        for length in nonEmptyLengths {
            lines.append("case \(length):")
            for e in byLength[length]! {
                lines.append("    if _NewCodableMacroSupport.rawBytesEqual(_base, \(swiftStringLiteral(e.key)), count: \(length)) { return .\(e.caseName) }")
            }
        }
        lines.append("default: break")
        lines.append("}")
    }
    lines.append(onMissStatement)
    return lines.joined(separator: "\n")
}

private func indentLines(_ text: String, by spaces: Int) -> String {
    let prefix = String(repeating: " ", count: spaces)
    return text.split(separator: "\n", omittingEmptySubsequences: false)
        .map { $0.isEmpty ? "" : prefix + $0 }
        .joined(separator: "\n")
}

/// Generates `_fieldRawBytes(_:count:)` for JSON formats (which inherit `field(for: UTF8Span)` from
/// `_JSONRawKeyDecodingField`) or `field(for: UTF8Span)` (+ outlined canonical fallback) for Common formats.
private func generateSingleFormatFieldForKeyMethods(
    entries: [KeyDispatchEntry],
    fieldTypeName: String,
    isJSONFormat: Bool,
    includesUnknown: Bool
) -> String {
    let unique = deduplicatedKeyEntries(entries)

    if isJSONFormat {
        let onMiss = includesUnknown ? "return .unknown" : "try CodingError._throwUnknownKey(rawBytes: _base, count: _count)"
        let packedBody = generatePackedKeyLookupBody(entries: unique, onMissStatement: onMiss, rawBaseAndCount: true)
        let fallbackBody = generateRawBytesFallbackBody(entries: unique, onMissStatement: onMiss)
        return """
        @inline(never)
        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> \(fieldTypeName) {
            #if _endian(little)
            \(packedBody)
            #else
            \(fallbackBody)
            #endif
        }
        """
    }

    let fallbackCases = unique.map { "case \(swiftStringLiteral($0.key)): .\($0.caseName)" }.joined(separator: "\n")
    let fallbackDefault = includesUnknown ? ".unknown" : "try CodingError._throwUnknownKey(key)"
    let comparatorSwitch = """
    switch UTF8SpanComparator(key) {
    \(fallbackCases)
    default:
        \(fallbackDefault)
    }
    """

    let allKeysASCII = unique.allSatisfy { $0.key.utf8.allSatisfy { $0 < 0x80 } }
    if !allKeysASCII {
        return """
        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> \(fieldTypeName) {
            return \(comparatorSwitch)
        }
        """
    }

    let onMiss = includesUnknown ? "return .unknown" : "try CodingError._throwUnknownKey(key)"
    let packedBody = generatePackedKeyLookupBody(entries: unique, onMissStatement: onMiss)
    let indentedPacked = indentLines(packedBody, by: 4)
    return """
    @inline(never)
    @_optimize(size)
    private static func _fieldCanonicalFallback(for key: UTF8Span) throws(CodingError.Decoding) -> \(fieldTypeName) {
        return \(comparatorSwitch)
    }

    @inline(never)
    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> \(fieldTypeName) {
        #if _endian(little)
        if _fastPath(key.isKnownASCII) {
        \(indentedPacked)
        }
        #endif
        return try _fieldCanonicalFallback(for: key)
    }
    """
}

// MARK: - Attribute Parsing Utilities

/// Decodes a static Swift string literal (`"..."` or `#"..."#`) into its runtime `String` value
/// without requiring a `SwiftParser` import. Returns `nil` if the literal contains interpolation.
private func decodeSwiftStringLiteral(_ literal: StringLiteralExprSyntax) -> String? {
    let poundCount = literal.openingPounds?.trimmedDescription.count ?? 0
    var raw = ""
    for segment in literal.segments {
        guard let strSeg = segment.as(StringSegmentSyntax.self) else {
            return nil
        }
        raw += strSeg.content.text
    }
    var result = ""
    result.reserveCapacity(raw.utf8.count)
    var idx = raw.startIndex
    while idx < raw.endIndex {
        let ch = raw[idx]
        guard ch == "\\" else {
            result.append(ch)
            idx = raw.index(after: idx)
            continue
        }
        var afterBackslash = raw.index(after: idx)
        var matchedPounds = 0
        while matchedPounds < poundCount, afterBackslash < raw.endIndex, raw[afterBackslash] == "#" {
            matchedPounds += 1
            afterBackslash = raw.index(after: afterBackslash)
        }
        guard matchedPounds == poundCount, afterBackslash < raw.endIndex else {
            // Raw string backslash without matching pounds is literal.
            result.append(ch)
            idx = raw.index(after: idx)
            continue
        }
        let esc = raw[afterBackslash]
        idx = raw.index(after: afterBackslash)
        switch esc {
        case "0": result.append("\0")
        case "\\": result.append("\\")
        case "t": result.append("\t")
        case "n": result.append("\n")
        case "r": result.append("\r")
        case "\"": result.append("\"")
        case "'": result.append("'")
        case "u":
            guard idx < raw.endIndex, raw[idx] == "{" else {
                result.append(esc)
                continue
            }
            let hexStart = raw.index(after: idx)
            guard let closeBrace = raw[hexStart...].firstIndex(of: "}"),
                  let codePoint = UInt32(raw[hexStart..<closeBrace], radix: 16),
                  let scalar = UnicodeScalar(codePoint) else {
                return nil
            }
            result.unicodeScalars.append(scalar)
            idx = raw.index(after: closeBrace)
        default:
            result.append(esc)
        }
    }
    return result
}

func customCodingKey(from attributes: AttributeListSyntax) -> String? {
    for attribute in attributes {
        guard let attr = attribute.as(AttributeSyntax.self),
              let identifierType = attr.attributeName.as(IdentifierTypeSyntax.self),
              identifierType.name.trimmedDescription == "CodingKey",
              let arguments = attr.arguments?.as(LabeledExprListSyntax.self),
              let firstArg = arguments.first,
              let stringLiteral = firstArg.expression.as(StringLiteralExprSyntax.self) else {
            continue
        }
        if let value = decodeSwiftStringLiteral(stringLiteral) {
            return value
        }
    }
    return nil
}

func decodableAliases(from attributes: AttributeListSyntax) -> [String] {
    var aliases: [String] = []
    for attribute in attributes {
        guard let attr = attribute.as(AttributeSyntax.self),
              let identifierType = attr.attributeName.as(IdentifierTypeSyntax.self),
              identifierType.name.trimmedDescription == "DecodableAlias",
              let arguments = attr.arguments?.as(LabeledExprListSyntax.self) else {
            continue
        }
        for arg in arguments {
            if let stringLiteral = arg.expression.as(StringLiteralExprSyntax.self),
               let value = decodeSwiftStringLiteral(stringLiteral) {
                aliases.append(value)
            }
        }
    }
    return aliases
}

func defaultValueExpression(from attributes: AttributeListSyntax) -> String? {
    for attribute in attributes {
        guard let attr = attribute.as(AttributeSyntax.self),
              let identifierType = attr.attributeName.as(IdentifierTypeSyntax.self),
              identifierType.name.trimmedDescription == "CodableDefault",
              let arguments = attr.arguments?.as(LabeledExprListSyntax.self),
              let firstArg = arguments.first else {
            continue
        }
        return firstArg.expression.trimmedDescription
    }
    return nil
}

func codingStrategies(from attributes: AttributeListSyntax, in context: some MacroExpansionContext) -> (encoding: PropertyCodingStrategy?, decoding: PropertyCodingStrategy?) {
    var encoding: PropertyCodingStrategy?
    var decoding: PropertyCodingStrategy?
    for attribute in attributes {
        guard let attrSyntax = attribute.as(AttributeSyntax.self),
              let identifierType = attrSyntax.attributeName.as(IdentifierTypeSyntax.self) else {
            continue
        }

        switch identifierType.name.trimmedDescription {
        case "CodableBy":
            let strat = codingStrategy(from: attrSyntax, in: context)
            decoding = strat
            encoding = strat
        case "EncodableBy":
            let strat = codingStrategy(from: attrSyntax, in: context)
            encoding = strat
        case "DecodableBy":
            let strat = codingStrategy(from: attrSyntax, in: context)
            decoding = strat
        default: continue
        }
    }
    return (encoding, decoding)
}

func codingStrategy(from attribute: AttributeSyntax, in context: some MacroExpansionContext) -> PropertyCodingStrategy? {
    guard let arguments = attribute.arguments?.as(LabeledExprListSyntax.self) else {
        return nil
    }
    var argumentIterator = arguments.makeIterator()
    guard let first = argumentIterator.next() else {
        return nil
    }
    return .init(strategy: translateStrategyExpression(first.expression, in: context))
}

/// Recursively translates a strategy expression AST into the real strategy
/// protocol function-call forms expected in generated code.
///
/// - Array literals: `[.dateFormat(.iso8601)]` → `.array(.dateFormat(.iso8601))`
/// - Dictionary literals: `[.losslessStringConversion : .pass]` → `.dictionary(key: .losslessStringConversion(), value: .passthrough())`
/// - Bare member access: `.pass` → `.passthrough()`, `.losslessStringConversion` → `.losslessStringConversion()`
/// - Function calls: arguments are recursed into for nested translation.
/// - Nested literals are handled recursively.
private func translateStrategyExpression(_ expr: ExprSyntax, in context: some MacroExpansionContext) -> String {
    if let arrayExpr = expr.as(ArrayExprSyntax.self) {
        let elements = Array(arrayExpr.elements)
        guard elements.count == 1, let element = elements.first else {
            context.diagnose(.init(
                node: Syntax(arrayExpr),
                message: SharedMacroDiagnostic.strategyArrayMustHaveOneElement
            ))
            return expr.trimmedDescription
        }
        return ".array(\(translateStrategyExpression(element.expression, in: context)))"
    }
    if let dictExpr = expr.as(DictionaryExprSyntax.self) {
        guard case .elements(let elements) = dictExpr.content else {
            // [:]  — empty dictionary literal
            context.diagnose(.init(
                node: Syntax(dictExpr),
                message: SharedMacroDiagnostic.strategyDictionaryMustHaveOnePair
            ))
            return expr.trimmedDescription
        }
        let elementArray = Array(elements)
        guard elementArray.count == 1, let element = elementArray.first else {
            context.diagnose(.init(
                node: Syntax(dictExpr),
                message: SharedMacroDiagnostic.strategyDictionaryMustHaveOnePair
            ))
            return expr.trimmedDescription
        }
        let key = translateStrategyExpression(element.key, in: context)
        let value = translateStrategyExpression(element.value, in: context)
        return ".dictionary(key: \(key), value: \(value))"
    }
    // Bare member access: `.pass`, `.losslessStringConversion`
    if let memberAccess = expr.as(MemberAccessExprSyntax.self),
       memberAccess.base == nil {
        let name = memberAccess.declName.baseName.text
        switch name {
        case "pass": return ".passthrough()"
        case "losslessStringConversion": return ".losslessStringConversion()"
        default: break
        }
    }
    return expr.trimmedDescription
}

// MARK: - Coding Fields Generation

/// Unified function for generating coding fields with any expansion kind.
/// When `peers.multiFormat` is true and `peers.isFirst` is true, generates a base CodingFields enum + wrapper struct.
/// When `peers.multiFormat` is true and `peers.isFirst` is false, generates only the wrapper struct.
/// When `peers.multiFormat` is false, generates the current format-specific enum directly.
func makeCodingFieldsExtension(
    for typeName: TokenSyntax,
    from properties: [DetailedStoredProperty],
    expansion: some CodableExpansion,
    peers: PeerMacroInfo
) -> [ExtensionDeclSyntax] {
    if properties.isEmpty {
        return []
    }

    if !peers.multiFormat {
        // Single macro (or same-format pair): only the first generates fields.
        if !peers.isFirst {
            return []
        }
        // Generate format-specific enum directly.
        if let ext = makeSingleFormatCodingFieldsEnum(for: typeName, from: properties, expansion: expansion, codingFieldsExpansionOverride: peers.codingFieldsExpansionOverride) {
            return [ext]
        }
        return []
    }

    // Dual macro (different format): generate base + wrapper
    var results: [ExtensionDeclSyntax] = []

    if peers.isFirst {
        if let base = makeBaseCodingFieldsEnum(for: typeName, from: properties, expansion: expansion) {
            results.append(base)
        }
    }

    if let wrapper = makeWrapperFieldsStruct(for: typeName, from: properties, expansion: expansion) {
        results.append(wrapper)
    }

    return results
}

/// Replaces standalone `Self` type references with `typeName` so stored properties in nested
/// `JSONCodingFields._DecodeState` still refer to the enclosing struct when a property uses `Self`.
private func replacingSelfType(in typeString: String, with typeName: String) -> String {
    guard typeString.count >= 4 else { return typeString }
    var out = ""
    out.reserveCapacity(typeString.count)
    let chars = Array(typeString)
    var i = 0
    func isIdent(_ c: Character) -> Bool {
        c.isLetter || c.isNumber || c == "_"
    }
    while i < chars.count {
        if i + 4 <= chars.count,
           chars[i] == "S", chars[i + 1] == "e", chars[i + 2] == "l", chars[i + 3] == "f",
           (i == 0 || (!isIdent(chars[i - 1]) && chars[i - 1] != "." && chars[i - 1] != "`")),
           (i + 4 == chars.count || (!isIdent(chars[i + 4]) && chars[i + 4] != "`")) {
            out += typeName
            i += 4
        } else {
            out.append(chars[i])
            i += 1
        }
    }
    return out
}

/// Returns `true` when `_DecodeState` can safely host a shared `consuming func _finish()` method
/// (no user default expressions that may reference `Self` or unqualified static members of the
/// enclosing type).
private func canShareDecodeStateFinish(_ properties: [DetailedStoredProperty]) -> Bool {
    properties.allSatisfy { $0.defaultExpr == nil }
}

private func seenWordCount(for propertyCount: Int) -> Int {
    propertyCount <= 64 ? 1 : (propertyCount + 63) / 64
}

private func seenBitInfo(index: Int, propertyCount: Int) -> (field: String, mask: String) {
    let field = propertyCount <= 64 ? "_seen" : "_seen\(index / 64)"
    let shift = index % 64
    let mask = "0x\(String(UInt64(1) << shift, radix: 16))"
    return (field, mask)
}

/// Generates a plain `~Copyable` state bag nested inside `JSONCodingFields` (zero protocol
/// conformances, zero associated types) so no nested type (`Field`, `Output`, `V`, etc.) or
/// property name (`field`, `valueDecoder`, etc.) is ever shadowed. When no property has a default
/// expression, also hosts the shared `@_optimize(size) @inline(never) consuming func _finish()`
/// helper so the concrete and cold generic `decode` methods don't duplicate missing-field checks.
private func makeJSONDecodeStateDecl(
    for typeName: TokenSyntax,
    properties: [DetailedStoredProperty]
) -> String {
    let stateVarDeclarations = properties.map {
        let resolvedType = replacingSelfType(in: $0.typeName, with: typeName.trimmedDescription)
        return "var \($0.name): \(resolvedType)? = nil"
    }
    let seenWordDecls: [String]
    if properties.count <= 64 {
        seenWordDecls = ["var _seen: UInt64 = 0"]
    } else {
        let words = seenWordCount(for: properties.count)
        seenWordDecls = (0..<words).map { "var _seen\($0): UInt64 = 0" }
    }
    let allVarDeclarations = (stateVarDeclarations + seenWordDecls).joined(separator: "\n")
    if canShareDecodeStateFinish(properties) {
        let finishBody = generateStructGuardAndReturn(for: typeName, properties: properties, stateVar: "self")
        return """
        struct _DecodeState: ~Copyable {
            \(allVarDeclarations)
            init() {}

            @_optimize(size)
            @inline(never)
            consuming func _finish() throws(CodingError.Decoding) -> \(typeName) {
                \(finishBody)
            }
        }
        """
    }
    return """
    struct _DecodeState: ~Copyable {
        \(allVarDeclarations)
        init() {}
    }
    """
}

/// Generates the original format-specific enum (used when no peer macro is present).
/// When `codingFieldsExpansionOverride` is `.both`, generates as if this were a bidirectional expansion
/// (includes unknown case, key lookup, and combined protocol conformance).
/// This handles the case where @JSONEncodable + @JSONDecodable are used together.
private func makeSingleFormatCodingFieldsEnum(
    for typeName: TokenSyntax,
    from properties: [DetailedStoredProperty],
    expansion: some CodableExpansion,
    codingFieldsExpansionOverride: CodableExpansionType? = nil
) -> ExtensionDeclSyntax? {
    let includesUnknown = expansion.fieldTypeIncludesUnknownCase(withExpansionTypeOverride: codingFieldsExpansionOverride)
    let effectiveFieldExpansionType = codingFieldsExpansionOverride ?? expansion.type
    let includesKeyLookup = effectiveFieldExpansionType.requiresCodingFieldLookup
    let allKeysJSONSafe = properties.allSatisfy { isJSONSafeKey($0.key) }
    let protocolName = expansion.effectiveFieldTypeProtocolName(
        forExpansionType: effectiveFieldExpansionType,
        allKeysJSONSafe: allKeysJSONSafe
    )

    let casesList = properties.map { "case \($0.name)" } + (includesUnknown ? ["case unknown"] : [])
    let cases = casesList.joined(separator: "\n")

    // Invariant: `.unknown` is only produced by decode-side key lookup and is never encoded by generated code,
    // so its `staticString` is unreachable through the macro-generated encoders.
    let switchCasesList = properties.map {
        "case .\($0.name): \(swiftStringLiteral($0.key))"
    } + (includesUnknown ? ["case .unknown: fatalError()"] : [])
    let joinedSwitchCases = switchCasesList.joined(separator: "\n")
    let staticStringAttr = expansion.usesOptimizedFormat ? "@inline(never)\n@_optimize(size)\n" : "@inline(__always)\n"
    let commonWithUTF8Span = expansion.usesOptimizedFormat ? "" : """


    @_optimize(size)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
    }
    """
    let commonMatches = (!expansion.usesOptimizedFormat && includesKeyLookup) ? """


    @_optimize(size)
    func matches(_ key: UTF8Span) -> Bool {
        _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
    }
    """ : ""

    let decl: DeclSyntax
    if includesKeyLookup {
        let entries = properties.flatMap { prop -> [KeyDispatchEntry] in
            var list = [KeyDispatchEntry(key: prop.key, caseName: prop.name)]
            for alias in prop.aliases {
                list.append(KeyDispatchEntry(key: alias, caseName: prop.name))
            }
            return list
        }
        let fieldForKeyMethods = generateSingleFormatFieldForKeyMethods(
            entries: entries,
            fieldTypeName: expansion.fieldTypeName,
            isJSONFormat: expansion.usesOptimizedFormat,
            includesUnknown: includesUnknown
        )
        let decodeStateSection: String
        if expansion.usesOptimizedFormat {
            decodeStateSection = "\n\n" + makeJSONDecodeStateDecl(
                for: typeName,
                properties: properties
            )
        } else {
            decodeStateSection = ""
        }

        decl = """
        extension \(typeName) {
            enum \(raw: expansion.fieldTypeName): \(raw: protocolName) {
                \(raw: cases)

                \(raw: staticStringAttr)var staticString: StaticString {
                    switch self {
                    \(raw: joinedSwitchCases)
                    }
                }\(raw: commonWithUTF8Span)\(raw: commonMatches)

                \(raw: fieldForKeyMethods)\(raw: decodeStateSection)
            }
        }
        """
    } else {
        decl = """
        extension \(typeName) {
            enum \(raw: expansion.fieldTypeName): \(raw: protocolName) {
                \(raw: cases)

                \(raw: staticStringAttr)var staticString: StaticString {
                    switch self {
                    \(raw: joinedSwitchCases)
                    }
                }\(raw: commonWithUTF8Span)
            }
        }
        """
    }
    return decl.as(ExtensionDeclSyntax.self)
}

/// Generates the shared base CodingFields enum (cases + staticString + _fieldRawBytes + field(for:comparator:)).
/// The base always includes the `unknown` case and key lookup since the peer macro may need decoding.
private func makeBaseCodingFieldsEnum(
    for typeName: TokenSyntax,
    from properties: [DetailedStoredProperty],
    expansion: some CodableExpansion
) -> ExtensionDeclSyntax? {
    // Base always includes unknown and key lookup since the peer macro may need them.
    let casesList = properties.map { "case \($0.name)" } + ["case unknown"]
    let cases = casesList.joined(separator: "\n")

    // Invariant: `.unknown` is only produced by decode-side key lookup and is never encoded by generated code.
    let switchCasesList = properties.map {
        "case .\($0.name): \(swiftStringLiteral($0.key))"
    } + ["case .unknown: fatalError()"]
    let joinedSwitchCases = switchCasesList.joined(separator: "\n")

    let entries = deduplicatedKeyEntries(properties.flatMap { prop -> [KeyDispatchEntry] in
        var list = [KeyDispatchEntry(key: prop.key, caseName: prop.name)]
        for alias in prop.aliases {
            list.append(KeyDispatchEntry(key: alias, caseName: prop.name))
        }
        return list
    })
    let fieldForKeyCases = entries.map {
        "case \(swiftStringLiteral($0.key)): .\($0.caseName)"
    }.joined(separator: "\n")
    let packedLookup = generatePackedKeyLookupBody(entries: entries, onMissStatement: "return .unknown", rawBaseAndCount: true)

    let decl: DeclSyntax = """
    extension \(typeName) {
        enum CodingFields {
            \(raw: cases)

            @inline(__always)
            var staticString: StaticString {
                switch self {
                \(raw: joinedSwitchCases)
                }
            }

            #if _endian(little)
            @inline(never)
            static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields {
                \(raw: packedLookup)
            }
            #endif

            @_optimize(size)
            static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
                switch comparator {
                \(raw: fieldForKeyCases)
                default:
                    .unknown
                }
            }
        }
    }
    """
    return decl.as(ExtensionDeclSyntax.self)
}

/// Generates a format-specific wrapper struct that delegates to the base CodingFields enum.
private func makeWrapperFieldsStruct(
    for typeName: TokenSyntax,
    from properties: [DetailedStoredProperty],
    expansion: some CodableExpansion
) -> ExtensionDeclSyntax? {
    let allKeysJSONSafe = properties.allSatisfy { isJSONSafeKey($0.key) }
    let fieldTypeProtocolName = expansion.effectiveFieldTypeProtocolName(
        forExpansionType: expansion.type,
        allKeysJSONSafe: allKeysJSONSafe
    )
    let allKeysASCII = properties.allSatisfy { prop in
        prop.key.utf8.allSatisfy { $0 < 0x80 }
            && prop.aliases.allSatisfy { $0.utf8.allSatisfy { $0 < 0x80 } }
    }
    let wrapperStaticStringAttr = expansion.usesOptimizedFormat ? "@inline(never)\n@_optimize(size)\n" : "@inline(__always)\n"
    let commonWithUTF8Span = expansion.usesOptimizedFormat ? "" : """


    @_optimize(size)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
    }
    """
    let decl: DeclSyntax
    if expansion.type.requiresCodingFieldLookup {
        if expansion.usesOptimizedFormat {
            let decodeStateSection = "\n\n" + makeJSONDecodeStateDecl(
                for: typeName,
                properties: properties
            )
            decl = """
            extension \(typeName) {
                struct \(raw: expansion.fieldTypeName): \(raw: fieldTypeProtocolName) {
                    var base: CodingFields
                    init(_ base: CodingFields) { self.base = base }

                    \(raw: wrapperStaticStringAttr)var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> \(raw: expansion.fieldTypeName) {
                        #if _endian(little)
                        return .init(CodingFields._fieldRawBytes(_base, count: _count))
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }\(raw: decodeStateSection)
                }
            }
            """
        } else {
            let fieldLookupBody: String
            if allKeysASCII {
                fieldLookupBody = """
                #if _endian(little)
                if _fastPath(key.isKnownASCII) {
                    let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                    let _buf = _cmp.buffer
                    return .init(CodingFields._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count))
                }
                #endif
                return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))
                """
            } else {
                fieldLookupBody = "return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))"
            }
            let commonMatches = """


            @_optimize(size)
            func matches(_ key: UTF8Span) -> Bool {
                _NewCodableMacroSupport.matchesCanonical(self.staticString, key)
            }
            """

            decl = """
            extension \(typeName) {
                struct \(raw: expansion.fieldTypeName): \(raw: fieldTypeProtocolName) {
                    var base: CodingFields
                    init(_ base: CodingFields) { self.base = base }

                    \(raw: wrapperStaticStringAttr)var staticString: StaticString {
                        base.staticString
                    }\(raw: commonWithUTF8Span)\(raw: commonMatches)

                    @inline(__always)
                    static func field(for key: UTF8Span) throws(CodingError.Decoding) -> \(raw: expansion.fieldTypeName) {
                        \(raw: fieldLookupBody)
                    }
                }
            }
            """
        }
    } else {
        decl = """
        extension \(typeName) {
            struct \(raw: expansion.fieldTypeName): \(raw: fieldTypeProtocolName) {
                var base: CodingFields
                init(_ base: CodingFields) { self.base = base }

                \(raw: wrapperStaticStringAttr)var staticString: StaticString {
                    base.staticString
                }\(raw: commonWithUTF8Span)
            }
        }
        """
    }
    return decl.as(ExtensionDeclSyntax.self)
}

// MARK: - Shared Diagnostics

enum SharedMacroDiagnostic: DiagnosticMessage {
    case notAStructOrEnum(macroName: String)
    case codingKeyOnMultipleBindings
    case missingTypeAnnotation(macroName: String)
    case strategyArrayMustHaveOneElement
    case strategyDictionaryMustHaveOnePair

    var message: String {
        switch self {
        case .notAStructOrEnum(let macroName):
            return "@\(macroName) can only be applied to structs or enums"
        case .codingKeyOnMultipleBindings:
            return "@CodingKey cannot be applied to a declaration with multiple bindings"
        case .missingTypeAnnotation(let macroName):
            return "@\(macroName) requires all stored properties to have explicit type annotations"
        case .strategyArrayMustHaveOneElement:
            return "@CodableBy array literal must contain exactly one element (the element strategy)"
        case .strategyDictionaryMustHaveOnePair:
            return "@CodableBy dictionary literal must contain exactly one key-value pair (the key and value strategies)"
        }
    }

    var id: String {
        switch self {
        case .notAStructOrEnum: "notAStructOrEnum"
        case .codingKeyOnMultipleBindings: "codingKeyOnMultipleBindings"
        case .missingTypeAnnotation: "missingTypeAnnotation"
        case .strategyArrayMustHaveOneElement: "strategyArrayMustHaveOneElement"
        case .strategyDictionaryMustHaveOnePair: "strategyDictionaryMustHaveOnePair"
        }
    }

    var diagnosticID: MessageID {
        MessageID(domain: "SIMDSerializationMacros", id: self.id)
    }

    var severity: DiagnosticSeverity { .error }
}

// MARK: - Encodable Extension Generation

func makeEncodableExtension(
    for typeName: TokenSyntax,
    with properties: [DetailedStoredProperty],
    expansion: some CodableExpansion,
    peerInfo: PeerMacroInfo
) -> ExtensionDeclSyntax? {
    let accessLevelPrefix = expansion.accessLevel.inlineDeclPrefix
    let extensionDecl: DeclSyntax
    if properties.isEmpty {
        extensionDecl = """
        extension \(typeName): \(raw: expansion.encodableProtocolName) {
            \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
                try encoder.encodeStructFields(count: 0) { _ throws(CodingError.Encoding) in
                }
            }
        }
        """
    } else if expansion.isJSONFormat {
        func buildJSONStructEncodeBody(_ orderedProps: [DetailedStoredProperty]) -> String {
            var reserveBytes = 2
            var lines: [String] = []
            lines.reserveCapacity(orderedProps.count + 1)
            for (index, prop) in orderedProps.enumerated() {
                let prefixOverhead = index == 0 ? 3 : 4
                reserveBytes += prop.key.utf8.count + prefixOverhead + 8
                if isJSONSafeKey(prop.key) {
                    let rawPrefix = index == 0 ? "\"\(prop.key)\":" : ",\"\(prop.key)\":"
                    let prefixLiteral = swiftStringLiteral(rawPrefix)
                    if let encodingStrat = prop.encodingStrategy {
                        lines.append("try structEncoder._encodePreformatted(\(prefixLiteral)) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }")
                    } else {
                        lines.append("try structEncoder._encodePreformatted(\(prefixLiteral), value: self.\(prop.name))")
                    }
                } else {
                    let keyLiteral = swiftStringLiteral(prop.key)
                    if let encodingStrat = prop.encodingStrategy {
                        lines.append("try structEncoder.encode(key: \(keyLiteral)) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }")
                    } else {
                        lines.append("try structEncoder.encode(key: \(keyLiteral), value: self.\(prop.name))")
                    }
                }
            }
            return (["structEncoder._reserveCompactCapacity(\(reserveBytes))"] + lines).joined(separator: "\n")
        }

        let fieldCount = properties.count
        let sortedProperties = properties.sorted { $0.key.utf8.lexicographicallyPrecedes($1.key.utf8) }
        let alreadySorted = properties.count <= 1 || zip(properties, sortedProperties).allSatisfy { $0.0.name == $0.1.name }

        if alreadySorted {
            let bodyLines = buildJSONStructEncodeBody(properties)
            let encodeCall = properties.count <= 1 ? "encodeStructFields" : "_encodeStructFieldsSorted"
            extensionDecl = """
            extension \(typeName): \(raw: expansion.encodableProtocolName) {
                \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
                    try encoder.\(raw: encodeCall)(count: \(raw: fieldCount)) { structEncoder throws(CodingError.Encoding) in
                        \(raw: bodyLines)
                    }
                }
            }
            """
        } else {
            let bodyLines = buildJSONStructEncodeBody(properties)
            let sortedBodyLines = buildJSONStructEncodeBody(sortedProperties)
            extensionDecl = """
            extension \(typeName): \(raw: expansion.encodableProtocolName) {
                \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
                    if _slowPath(encoder._sortedKeys) {
                        try encoder._encodeStructFieldsSorted(count: \(raw: fieldCount)) { structEncoder throws(CodingError.Encoding) in
                            \(raw: sortedBodyLines)
                        }
                    } else {
                        try encoder.encodeStructFields(count: \(raw: fieldCount)) { structEncoder throws(CodingError.Encoding) in
                            \(raw: bodyLines)
                        }
                    }
                }
            }
            """
        }
    } else if expansion.isCBORFormat {
        let sortedProperties = properties.sorted { cborCanonicalKeyPrecedes($0.key, $1.key) }
        let fieldCount = sortedProperties.count
        if sortedProperties.allSatisfy({ $0.key.utf8.count < 128 }) {
            var estimatedCapacity = 0
            var bodyLines: [String] = []
            bodyLines.reserveCapacity(fieldCount)
            for prop in sortedProperties {
                let hdrLen = prop.key.utf8.count < 24 ? 1 : 2
                estimatedCapacity += hdrLen + prop.key.utf8.count + 8
                let keyLit = cborPreframedKeyLiteral(prop.key)
                if let encodingStrat = prop.encodingStrategy {
                    bodyLines.append("try structEncoder._encodePreformattedCBOR(\(keyLit)) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }")
                } else {
                    bodyLines.append("try structEncoder._encodePreformattedCBOR(\(keyLit), value: self.\(prop.name))")
                }
            }
            let joinedBody = bodyLines.joined(separator: "\n")
            extensionDecl = """
            extension \(typeName): \(raw: expansion.encodableProtocolName) {
                \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
                    try encoder._withCanonicalMap(count: \(raw: fieldCount), estimatedCapacity: \(raw: estimatedCapacity)) { structEncoder throws(CodingError.Encoding) in
                        \(raw: joinedBody)
                    }
                }
            }
            """
        } else {
            let fieldType = expansion.fieldTypeName
            let encodeStatements = sortedProperties.map { prop in
                if peerInfo.multiFormat {
                    if let encodingStrat = prop.encodingStrategy {
                        return """
                        try structEncoder.encode(field: \(fieldType)(.\(prop.name))) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }
                        """
                    } else {
                        return "try structEncoder.encode(field: \(fieldType)(.\(prop.name)), value: self.\(prop.name))"
                    }
                } else {
                    if let encodingStrat = prop.encodingStrategy {
                        return """
                        try structEncoder.encode(field: \(fieldType).\(prop.name)) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }
                        """
                    } else {
                        return "try structEncoder.encode(field: \(fieldType).\(prop.name), value: self.\(prop.name))"
                    }
                }
            }.joined(separator: "\n")
            extensionDecl = """
            extension \(typeName): \(raw: expansion.encodableProtocolName) {
                \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
                    try encoder.encodeStructFields(count: \(raw: fieldCount)) { structEncoder throws(CodingError.Encoding) in
                        \(raw: encodeStatements)
                    }
                }
            }
            """
        }
    } else {
        let fieldType = expansion.fieldTypeName
        let encodeStatements: String
        if peerInfo.multiFormat {
            encodeStatements = properties.map { prop in
                if let encodingStrat = prop.encodingStrategy {
                    return """
                    try structEncoder.encode(field: \(fieldType)(.\(prop.name))) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }
                    """
                } else {
                    return "try structEncoder.encode(field: \(fieldType)(.\(prop.name)), value: self.\(prop.name))"
                }
            }.joined(separator: "\n")
        } else {
            encodeStatements = properties.map { prop in
                if let encodingStrat = prop.encodingStrategy {
                    return """
                    try structEncoder.encode(field: \(fieldType).\(prop.name)) { valueEncoder throws(CodingError.Encoding) in try valueEncoder.encode(self.\(prop.name), using: \(encodingStrat.strategy)) }
                    """
                } else {
                    return "try structEncoder.encode(field: \(fieldType).\(prop.name), value: self.\(prop.name))"
                }
            }.joined(separator: "\n")
        }

        let fieldCount = properties.count

        extensionDecl = """
        extension \(typeName): \(raw: expansion.encodableProtocolName) {
            \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
                try encoder.encodeStructFields(count: \(raw: fieldCount)) { structEncoder throws(CodingError.Encoding) in
                    \(raw: encodeStatements)
                }
            }
        }
        """
    }

    return extensionDecl.as(ExtensionDeclSyntax.self)
}

// MARK: - Decodable Extension Generation

private func generateStructGuardAndReturn(
    for typeName: TokenSyntax,
    properties: [DetailedStoredProperty],
    stateVar: String? = nil
) -> String {
    let requiredProperties = properties.filter { $0.isRequired }
    var reqIndexByName: [String: Int] = [:]
    for (idx, prop) in requiredProperties.enumerated() {
        reqIndexByName[prop.name] = idx
    }

    let args = properties.map { prop -> String in
        let ref: String
        if let stateVar {
            if let rIdx = reqIndexByName[prop.name] {
                ref = "_p\(rIdx)"
            } else {
                ref = "\(stateVar).\(prop.name)"
            }
        } else {
            ref = prop.name
        }
        if let defaultExpr = prop.defaultExpr {
            return "\(prop.name): \(ref) ?? \(defaultExpr)"
        }
        return "\(prop.name): \(ref)"
    }.joined(separator: ", ")

    if requiredProperties.isEmpty {
        return "return \(typeName)(\(args))"
    }

    func guardBinding(_ prop: DetailedStoredProperty, _ idx: Int) -> String {
        if let stateVar {
            return "guard let _p\(idx) = \(stateVar).\(prop.name)"
        }
        return "guard let \(prop.name)"
    }

    if requiredProperties.count == 1 {
        let prop = requiredProperties[0]
        return """
        \(guardBinding(prop, 0)) else {
            try CodingError._throwMissingRequiredField(\(swiftStringLiteral(prop.key)))
        }
        return \(typeName)(\(args))
        """
    }

    // If any required key contains a literal NUL byte, emit per-field outlined throws so the
    // NUL-delimited name table stays unambiguous.
    if requiredProperties.contains(where: { $0.key.utf8.contains(0) }) {
        let guards = requiredProperties.enumerated().map { idx, prop in
            "\(guardBinding(prop, idx)) else { try CodingError._throwMissingRequiredField(\(swiftStringLiteral(prop.key))) }"
        }.joined(separator: "\n")
        return "\(guards)\nreturn \(typeName)(\(args))"
    }

    // Zero-capture single-throw check:
    // - Zero extra state captured by `decodeEachField`'s value closure.
    // - Single cold `try CodingError._throwMissingRequiredField` site for all N required fields.
    // - Works for any field count (including >64 / >128) and supports `~Copyable` types cleanly.
    let nulTable = swiftStringLiteral(requiredProperties.map { $0.key }.joined(separator: "\0"))
    let guardLines = requiredProperties.enumerated().map { idx, prop in
        """
        \(guardBinding(prop, idx)) else {
            _missingIdx = \(idx)
            break _check
        }
        """
    }.joined(separator: "\n")

    return """
    let _missingIdx: Int
    _check: do {
        \(guardLines)
        return \(typeName)(\(args))
    }
    try CodingError._throwMissingRequiredField(missingBit: _missingIdx, nulSeparatedNames: \(nulTable))
    """
}

private let fusedSpecPrimitiveTypes: Set<String> = [
    "String", "Int", "Int64", "Int32", "UInt64", "UInt32", "Bool", "Double",
]

private let cborFusedSpecPrimitiveTypes: Set<String> = [
    "String", "Int", "Int64", "Int32", "UInt64", "UInt32", "Bool", "Double", "[UInt8]",
]

func makeDecodableExtension(
    for typeName: TokenSyntax,
    with properties: [DetailedStoredProperty],
    expansion: some CodableExpansion,
    peerInfo: PeerMacroInfo
) -> ExtensionDeclSyntax? {
    let accessLevelPrefix = expansion.accessLevel.inlineDeclPrefix
    let decl: DeclSyntax
    if properties.isEmpty {
        decl = """
        extension \(typeName): \(raw: expansion.decodableProtocolName) {
            \(raw: accessLevelPrefix)static func decode(from decoder: inout \(raw: expansion.decoderType)) throws(CodingError.Decoding) -> \(typeName) {
                try decoder.decodeStruct { _ throws(CodingError.Decoding) in
                    \(typeName)()
                }
            }
        }
        """
    } else if expansion.isJSONFormat {
        let propertyCount = properties.count
        let pullSwitchCases = properties.enumerated().map { idx, prop -> String in
            let (seenField, mask) = seenBitInfo(index: idx, propertyCount: propertyCount)
            let decodeBody: String
            if prop.decodingStrategy == nil && !prop.isOptional && fusedSpecPrimitiveTypes.contains(prop.typeName) {
                decodeBody = "try _d._decodeField(into: &_s.\(prop.name))"
            } else if prop.decodingStrategy == nil && prop.isOptional && prop.typeName == "String" {
                decodeBody = "try _d._decodeOptionalField(into: &_s.\(prop.name))"
            } else {
                let valueProducer: String
                if let strat = prop.decodingStrategy {
                    valueProducer = "_d.decode(using: \(strat.strategy))"
                } else if prop.isOptional {
                    valueProducer = "_d.decode(\(prop.typeName)?.self)"
                } else {
                    valueProducer = "_d.decode(\(prop.typeName).self)"
                }
                decodeBody = "_s.\(prop.name) = try \(valueProducer)"
            }
            return """
            case .\(prop.name):
                if (_s.\(seenField) & \(mask)) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s.\(seenField) |= \(mask)
                    \(decodeBody)
                }
            """
        }.joined(separator: "\n")

        let pullSwitchExpr = peerInfo.multiFormat
            ? "try _d._readFieldKey(\(expansion.fieldTypeName).self).base"
            : "try _d._readFieldKey(\(expansion.fieldTypeName).self)"

        let canSpeculate = properties.count >= 2
            && properties.count <= 32
            && properties.allSatisfy { isJSONSafeKey($0.key) && $0.decodingStrategy == nil }
            && properties.contains { fusedSpecPrimitiveTypes.contains($0.typeName) }

        let specBlock: String
        if canSpeculate {
            let specLines = properties.enumerated().map { idx, prop -> String in
                let (seenField, mask) = seenBitInfo(index: idx, propertyCount: propertyCount)
                let keyLit = swiftStringLiteral("\"\(prop.key)\":")
                if !prop.isOptional && fusedSpecPrimitiveTypes.contains(prop.typeName) {
                    if prop.isRequired {
                        return """
                        guard try _d._trySpecField(\(keyLit), into: &_s.\(prop.name), cursor: &_c) else { break _spec }
                        _s.\(seenField) |= \(mask)
                        """
                    } else {
                        return """
                        if try _d._trySpecField(\(keyLit), into: &_s.\(prop.name), cursor: &_c) {
                            _s.\(seenField) |= \(mask)
                        }
                        """
                    }
                } else if prop.isOptional && prop.typeName == "String" {
                    return """
                    if try _d._trySpecOptionalField(\(keyLit), into: &_s.\(prop.name), cursor: &_c) {
                        _s.\(seenField) |= \(mask)
                    }
                    """
                } else {
                    let decodeCall = prop.isOptional
                        ? "_d.decode(\(prop.typeName)?.self)"
                        : "_d.decode(\(prop.typeName).self)"
                    if prop.isRequired {
                        return """
                        guard _d._tryMatchSpecKey(\(keyLit), cursor: _c) else { break _spec }
                        _s.\(prop.name) = try \(decodeCall)
                        _s.\(seenField) |= \(mask)
                        _c.hasMore = try _d._advanceObjectField(&_c)
                        """
                    } else {
                        return """
                        if _d._tryMatchSpecKey(\(keyLit), cursor: _c) {
                            _s.\(prop.name) = try \(decodeCall)
                            _s.\(seenField) |= \(mask)
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        """
                    }
                }
            }.joined(separator: "\n")
            specBlock = """
            _spec: do {
                \(specLines)
            }
            """
        } else {
            specBlock = ""
        }

        let stateInit = "var _s = \(expansion.fieldTypeName)._DecodeState()"
        let concreteBodyPrefix = specBlock.isEmpty ? stateInit : "\(stateInit)\n\(specBlock)"
        let finishReturn = canShareDecodeStateFinish(properties)
            ? "return try _s._finish()"
            : generateStructGuardAndReturn(for: typeName, properties: properties, stateVar: "_s")

        let coldSwitchCases = properties.enumerated().map { idx, prop -> String in
            let (seenField, mask) = seenBitInfo(index: idx, propertyCount: propertyCount)
            let valueProducer: String
            if let strat = prop.decodingStrategy {
                valueProducer = "_valueDecoder.decode(using: \(strat.strategy))"
            } else if prop.isOptional {
                valueProducer = "_valueDecoder.decode(\(prop.typeName)?.self)"
            } else {
                valueProducer = "_valueDecoder.decode(\(prop.typeName).self)"
            }
            return """
            case .\(prop.name):
                if (_s.\(seenField) & \(mask)) != 0 { return }
                _s.\(seenField) |= \(mask)
                _s.\(prop.name) = try \(valueProducer)
            """
        }.joined(separator: "\n")
        let coldSwitchExpr = peerInfo.multiFormat ? "_field.base" : "_field"

        decl = """
        extension \(typeName): \(raw: expansion.decodableProtocolName) {
            @inline(never)
            \(raw: accessLevelPrefix)static func decode(from decoder: inout JSONParserDecoder) throws(CodingError.Decoding) -> \(typeName) {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    \(raw: concreteBodyPrefix)
                    while _c.hasMore {
                        switch \(raw: pullSwitchExpr) {
                        \(raw: pullSwitchCases)
                        case .unknown: try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    \(raw: finishReturn)
                }
            }

            @_optimize(size)
            \(raw: accessLevelPrefix)static func decode(from decoder: inout \(raw: expansion.decoderType)) throws(CodingError.Decoding) -> \(typeName) {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout \(raw: expansion.fieldTypeName)._DecodeState,
                    _ _field: \(raw: expansion.fieldTypeName),
                    _ _valueDecoder: inout \(raw: expansion.decoderType)
                ) throws(CodingError.Decoding) {
                    switch \(raw: coldSwitchExpr) {
                    \(raw: coldSwitchCases)
                    case .unknown: break
                    }
                }
                var _s = \(raw: expansion.fieldTypeName)._DecodeState()
                try decoder._decodeStructCold(into: &_s, fieldType: \(raw: expansion.fieldTypeName).self) { _s, _field, _d throws(CodingError.Decoding) in
                    try _decodeValue(&_s, _field, &_d)
                }
                \(raw: finishReturn)
            }
        }
        """
    } else if expansion.isCBORFormat {
        let propertyCount = properties.count
        var indexByPropName: [String: Int] = [:]
        indexByPropName.reserveCapacity(propertyCount)
        for (idx, prop) in properties.enumerated() {
            indexByPropName[prop.name] = idx
        }

        let pullSwitchCases = properties.enumerated().map { idx, prop -> String in
            let (seenField, mask) = seenBitInfo(index: idx, propertyCount: propertyCount)
            let decodeBody: String
            if prop.decodingStrategy == nil && !prop.isOptional && cborFusedSpecPrimitiveTypes.contains(prop.typeName) {
                decodeBody = "try _d._decodeField(into: &_s.\(prop.name))"
            } else if prop.decodingStrategy == nil && prop.isOptional && prop.typeName == "String" {
                decodeBody = "try _d._decodeOptionalField(into: &_s.\(prop.name))"
            } else {
                let valueProducer: String
                if let strat = prop.decodingStrategy {
                    valueProducer = "_d.decode(using: \(strat.strategy))"
                } else if prop.isOptional {
                    valueProducer = "_d.decode(\(prop.typeName)?.self)"
                } else {
                    valueProducer = "_d.decode(\(prop.typeName).self)"
                }
                decodeBody = "_s.\(prop.name) = try \(valueProducer)"
            }
            return """
            case .\(prop.name):
                if (_s.\(seenField) & \(mask)) != 0 {
                    try _d._skipUnknownValue(&_c)
                } else {
                    _s.\(seenField) |= \(mask)
                    \(decodeBody)
                }
            """
        }.joined(separator: "\n")

        let pullSwitchExpr = peerInfo.multiFormat
            ? "try _d._readFieldKey(\(expansion.fieldTypeName).self, cursor: &_c).base"
            : "try _d._readFieldKey(\(expansion.fieldTypeName).self, cursor: &_c)"

        let canonicalProperties = properties.sorted { cborCanonicalKeyPrecedes($0.key, $1.key) }
        let canSpeculate = properties.count >= 2
            && properties.count <= 32
            && properties.allSatisfy { $0.key.utf8.count < 128 && $0.decodingStrategy == nil }
            && properties.contains { cborFusedSpecPrimitiveTypes.contains($0.typeName) }

        let specBlock: String
        if canSpeculate {
            let specLines = canonicalProperties.map { prop -> String in
                let idx = indexByPropName[prop.name]!
                let (seenField, mask) = seenBitInfo(index: idx, propertyCount: propertyCount)
                let keyLit = cborPreframedKeyLiteral(prop.key)
                if !prop.isOptional && cborFusedSpecPrimitiveTypes.contains(prop.typeName) {
                    if prop.isRequired {
                        return """
                        guard try _d._trySpecField(\(keyLit), into: &_s.\(prop.name), cursor: &_c) else { break _spec }
                        _s.\(seenField) |= \(mask)
                        """
                    } else {
                        return """
                        if try _d._trySpecField(\(keyLit), into: &_s.\(prop.name), cursor: &_c) {
                            _s.\(seenField) |= \(mask)
                        }
                        """
                    }
                } else if prop.isOptional && prop.typeName == "String" {
                    return """
                    if try _d._trySpecOptionalField(\(keyLit), into: &_s.\(prop.name), cursor: &_c) {
                        _s.\(seenField) |= \(mask)
                    }
                    """
                } else {
                    let decodeCall = prop.isOptional
                        ? "_d.decode(\(prop.typeName)?.self)"
                        : "_d.decode(\(prop.typeName).self)"
                    if prop.isRequired {
                        return """
                        guard _d._tryMatchCanonicalCBORKey(\(keyLit), cursor: &_c) else { break _spec }
                        _s.\(prop.name) = try \(decodeCall)
                        _s.\(seenField) |= \(mask)
                        _c.hasMore = try _d._advanceObjectField(&_c)
                        """
                    } else {
                        return """
                        if _d._tryMatchCanonicalCBORKey(\(keyLit), cursor: &_c) {
                            _s.\(prop.name) = try \(decodeCall)
                            _s.\(seenField) |= \(mask)
                            _c.hasMore = try _d._advanceObjectField(&_c)
                        }
                        """
                    }
                }
            }.joined(separator: "\n")
            specBlock = """
            _spec: do {
                \(specLines)
            }
            """
        } else {
            specBlock = ""
        }

        let stateInit = "var _s = \(expansion.fieldTypeName)._DecodeState()"
        let concreteBodyPrefix = specBlock.isEmpty ? stateInit : "\(stateInit)\n\(specBlock)"
        let finishReturn = canShareDecodeStateFinish(properties)
            ? "return try _s._finish()"
            : generateStructGuardAndReturn(for: typeName, properties: properties, stateVar: "_s")

        let coldSwitchCases = properties.enumerated().map { idx, prop -> String in
            let (seenField, mask) = seenBitInfo(index: idx, propertyCount: propertyCount)
            let valueProducer: String
            if let strat = prop.decodingStrategy {
                valueProducer = "_valueDecoder.decode(using: \(strat.strategy))"
            } else if prop.isOptional {
                valueProducer = "_valueDecoder.decode(\(prop.typeName)?.self)"
            } else {
                valueProducer = "_valueDecoder.decode(\(prop.typeName).self)"
            }
            return """
            case .\(prop.name):
                if (_s.\(seenField) & \(mask)) != 0 { return }
                _s.\(seenField) |= \(mask)
                _s.\(prop.name) = try \(valueProducer)
            """
        }.joined(separator: "\n")
        let coldSwitchExpr = peerInfo.multiFormat ? "_field.base" : "_field"

        decl = """
        extension \(typeName): \(raw: expansion.decodableProtocolName) {
            @inline(never)
            \(raw: accessLevelPrefix)static func decode(from decoder: inout CBORParserDecoder) throws(CodingError.Decoding) -> \(typeName) {
                try decoder._decodeStructFast { _d, _c throws(CodingError.Decoding) in
                    \(raw: concreteBodyPrefix)
                    while _c.hasMore {
                        switch \(raw: pullSwitchExpr) {
                        \(raw: pullSwitchCases)
                        case .unknown: try _d._skipUnknownValue(&_c)
                        }
                        _c.hasMore = try _d._advanceObjectField(&_c)
                    }
                    \(raw: finishReturn)
                }
            }

            @_optimize(size)
            \(raw: accessLevelPrefix)static func decode(from decoder: inout \(raw: expansion.decoderType)) throws(CodingError.Decoding) -> \(typeName) {
                @_optimize(size)
                @inline(never)
                func _decodeValue(
                    _ _s: inout \(raw: expansion.fieldTypeName)._DecodeState,
                    _ _field: \(raw: expansion.fieldTypeName),
                    _ _valueDecoder: inout \(raw: expansion.decoderType)
                ) throws(CodingError.Decoding) {
                    switch \(raw: coldSwitchExpr) {
                    \(raw: coldSwitchCases)
                    case .unknown: break
                    }
                }
                var _s = \(raw: expansion.fieldTypeName)._DecodeState()
                try decoder._decodeStructCold(into: &_s, fieldType: \(raw: expansion.fieldTypeName).self) { _s, _field, _d throws(CodingError.Decoding) in
                    try _decodeValue(&_s, _field, &_d)
                }
                \(raw: finishReturn)
            }
        }
        """
    } else {
        let varDeclarations = properties.map {
            "var \($0.name): \($0.typeName)?"
        }.joined(separator: "\n")

        let switchCases = properties.map { prop -> String in
            let valueProducer: String
            if let strat = prop.decodingStrategy {
                valueProducer = "valueDecoder.decode(using: \(strat.strategy))"
            } else if prop.isOptional {
                valueProducer = "valueDecoder.decode(\(prop.typeName)?.self)"
            } else {
                valueProducer = "valueDecoder.decode(\(prop.typeName).self)"
            }
            return "case .\(prop.name): \(prop.name) = try \(valueProducer)"
        }.joined(separator: "\n")

        let guardAndReturn = generateStructGuardAndReturn(for: typeName, properties: properties)
        let switchExpr = peerInfo.multiFormat ? "_codingField!.base" : "_codingField!"

        decl = """
        extension \(typeName): \(raw: expansion.decodableProtocolName) {
            \(raw: accessLevelPrefix)static func decode(from decoder: inout \(raw: expansion.decoderType)) throws(CodingError.Decoding) -> \(typeName) {
                try decoder.decodeStruct { structDecoder throws(CodingError.Decoding) in
                    \(raw: varDeclarations)
                    var _codingField: \(raw: expansion.fieldTypeName)?
                    try structDecoder.decodeEachField { fieldDecoder throws(CodingError.Decoding) in
                        _codingField = try fieldDecoder.decode(\(raw: expansion.fieldTypeName).self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch \(raw: switchExpr) {
                        \(raw: switchCases)
                        case .unknown: break
                        }
                    }
                    \(raw: guardAndReturn)
                }
            }
        }
        """
    }

    return decl.as(ExtensionDeclSyntax.self)
}

// MARK: - Enum Coding Fields Generation

/// Generates the CodingFields extension(s) for an enum type's case names,
/// along with per-case field enums for cases with associated values.
func makeEnumCodingFieldsExtension(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo],
    expansion: some CodableExpansion,
    peers: PeerMacroInfo
) -> [ExtensionDeclSyntax] {
    if cases.isEmpty {
        return []
    }

    if !peers.multiFormat {
        // Single macro (or same-format pair): only the first generates fields.
        if !peers.isFirst {
            return []
        }
        // Generate format-specific enum directly.
        if let ext = makeSingleFormatEnumCodingFields(for: typeName, from: cases, expansion: expansion, codingFieldsExpansionOverride: peers.codingFieldsExpansionOverride) {
            return [ext]
        }
        return []
    }

    // Dual macro (different format): generate base + wrapper
    var results: [ExtensionDeclSyntax] = []

    if peers.isFirst {
        if let base = makeBaseEnumCodingFields(for: typeName, from: cases, expansion: expansion) {
            results.append(base)
        }
    }

    if let wrapper = makeEnumWrapperFieldsStruct(for: typeName, from: cases, expansion: expansion) {
        results.append(wrapper)
    }

    return results
}

/// Generates the original format-specific enum CodingFields for an enum type (single macro case).
/// When `codingFieldsExpansionOverride` is `.both`, generates as if this were a bidirectional expansion.
private func makeSingleFormatEnumCodingFields(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo],
    expansion: some CodableExpansion,
    codingFieldsExpansionOverride: CodableExpansionType? = nil
) -> ExtensionDeclSyntax? {
    let effectiveFieldExpansionType = codingFieldsExpansionOverride ?? expansion.type
    let includesKeyLookup = (codingFieldsExpansionOverride ?? expansion.type).requiresCodingFieldLookup
    let allKeysJSONSafe = cases.allSatisfy { isJSONSafeKey($0.key) }
    let protocolName = expansion.effectiveFieldTypeProtocolName(
        forExpansionType: effectiveFieldExpansionType,
        allKeysJSONSafe: allKeysJSONSafe
    )

    let casesList = cases.map { "case \($0.name)" }
    let joinedCases = casesList.joined(separator: "\n")

    let switchCasesList = cases.map {
        "case .\($0.name): \(swiftStringLiteral($0.key))"
    }
    let joinedSwitchCases = switchCasesList.joined(separator: "\n")
    let staticStringAttr = expansion.usesOptimizedFormat ? "@_optimize(size)\n" : "@inline(__always)\n"
    let commonWithUTF8Span = expansion.usesOptimizedFormat ? "" : """


    @_optimize(size)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
    }
    """

    // Generate per-case field enums for cases with associated values
    let perCaseFieldEnums = generatePerCaseFieldEnums(for: typeName, from: cases, expansion: expansion, codingFieldsExpansionOverride: codingFieldsExpansionOverride)
    let perCaseSection = perCaseFieldEnums.isEmpty ? "" : "\n\n\(perCaseFieldEnums)"

    let decl: DeclSyntax
    if includesKeyLookup {
        let entries = cases.flatMap { c -> [KeyDispatchEntry] in
            var list = [KeyDispatchEntry(key: c.key, caseName: c.name)]
            for alias in c.aliases {
                list.append(KeyDispatchEntry(key: alias, caseName: c.name))
            }
            return list
        }
        let fieldForKeyMethods = generateSingleFormatFieldForKeyMethods(
            entries: entries,
            fieldTypeName: expansion.fieldTypeName,
            isJSONFormat: expansion.usesOptimizedFormat,
            includesUnknown: false
        )

        decl = """
        extension \(typeName) {
        enum \(raw: expansion.fieldTypeName): \(raw: protocolName) {
        \(raw: joinedCases)

        \(raw: staticStringAttr)var staticString: StaticString {
            switch self {
            \(raw: joinedSwitchCases)
            }
        }\(raw: commonWithUTF8Span)

        \(raw: fieldForKeyMethods)\(raw: perCaseSection)
        }
        }
        """
    } else {
        decl = """
        extension \(typeName) {
        enum \(raw: expansion.fieldTypeName): \(raw: protocolName) {
        \(raw: joinedCases)

        \(raw: staticStringAttr)var staticString: StaticString {
            switch self {
            \(raw: joinedSwitchCases)
            }
        }\(raw: commonWithUTF8Span)\(raw: perCaseSection)
        }
        }
        """
    }
    return decl.as(ExtensionDeclSyntax.self)
}

/// Generates the shared base CodingFields enum for an enum type (with per-case field enums).
/// The base always includes `_fieldRawBytes` and `field(for:comparator:)` since the peer macro may need decoding.
private func makeBaseEnumCodingFields(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo],
    expansion: some CodableExpansion
) -> ExtensionDeclSyntax? {
    let casesList = cases.map { "case \($0.name)" }
    let joinedCases = casesList.joined(separator: "\n")

    let switchCasesList = cases.map {
        "case .\($0.name): \(swiftStringLiteral($0.key))"
    }
    let joinedSwitchCases = switchCasesList.joined(separator: "\n")

    let entries = deduplicatedKeyEntries(cases.flatMap { c -> [KeyDispatchEntry] in
        var list = [KeyDispatchEntry(key: c.key, caseName: c.name)]
        for alias in c.aliases {
            list.append(KeyDispatchEntry(key: alias, caseName: c.name))
        }
        return list
    })
    let fieldForKeyCases = entries.map {
        "case \(swiftStringLiteral($0.key)): .\($0.caseName)"
    }.joined(separator: "\n")
    let packedLookup = generatePackedKeyLookupBody(entries: entries, onMissStatement: "return nil", rawBaseAndCount: true)

    // Generate base per-case field enums for cases with associated values
    let basePerCaseFieldEnums = generateBasePerCaseFieldEnums(for: typeName, from: cases)
    let perCaseSection = basePerCaseFieldEnums.isEmpty ? "" : "\n\n\(basePerCaseFieldEnums)"

    let decl: DeclSyntax = """
    extension \(typeName) {
    enum CodingFields {
    \(raw: joinedCases)

    @inline(__always)
    var staticString: StaticString {
        switch self {
        \(raw: joinedSwitchCases)
        }
    }

    #if _endian(little)
    @inline(never)
    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> CodingFields? {
        \(raw: packedLookup)
    }
    #endif

    @_optimize(size)
    static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> CodingFields {
        switch comparator {
        \(raw: fieldForKeyCases)
        default:
            try CodingError._throwUnknownKey(key)
        }
    }\(raw: perCaseSection)
    }
    }
    """
    return decl.as(ExtensionDeclSyntax.self)
}

/// Generates base per-case field enums for enum cases with associated values.
/// These live inside the shared `CodingFields` enum and contain cases, `staticString`,
/// `_fieldRawBytes`, and a generic `field(for:comparator:)` method.
private func generateBasePerCaseFieldEnums(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo]
) -> String {
    let casesWithAssociatedValues = cases.filter { $0.hasAssociatedValues }
    if casesWithAssociatedValues.isEmpty { return "" }

    let perCaseFieldEnums = casesWithAssociatedValues.map { enumCase -> String in
        let fieldsEnumName = "\(capitalizedCaseName(enumCase.name))Fields"
        let fieldCases = enumCase.associatedValues.map { "case \($0.encodedName)" }.joined(separator: "\n")
        let fieldSwitchCases = enumCase.associatedValues.map {
            "case .\($0.encodedName): \(swiftStringLiteral($0.encodedName))"
        }.joined(separator: "\n")

        let entries = enumCase.associatedValues.map { KeyDispatchEntry(key: $0.encodedName, caseName: $0.encodedName) }
        let fieldForKeyCases = entries.map {
            "case \(swiftStringLiteral($0.key)): .\($0.caseName)"
        }.joined(separator: "\n")
        let packedLookup = generatePackedKeyLookupBody(entries: entries, onMissStatement: "return nil", rawBaseAndCount: true)

        return """
        enum \(fieldsEnumName) {
        \(fieldCases)

        @inline(__always)
        var staticString: StaticString {
            switch self {
            \(fieldSwitchCases)
            }
        }

        #if _endian(little)
        @inline(never)
        static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) -> \(fieldsEnumName)? {
            \(packedLookup)
        }
        #endif

        @_optimize(size)
        static func field(for key: UTF8Span, comparator: some DecodingFieldUTF8SpanComparator & ~Escapable) throws(CodingError.Decoding) -> \(fieldsEnumName) {
            switch comparator {
            \(fieldForKeyCases)
            default:
                try CodingError._throwUnknownKey(key)
            }
        }
        }
        """
    }.joined(separator: "\n\n")
    return perCaseFieldEnums
}

/// Generates a format-specific wrapper struct for an enum type (with per-case wrapper structs).
private func makeEnumWrapperFieldsStruct(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo],
    expansion: some CodableExpansion
) -> ExtensionDeclSyntax? {
    // Generate per-case field wrapper structs that live inside the wrapper struct
    let allKeysJSONSafe = cases.allSatisfy { isJSONSafeKey($0.key) }
    let fieldProtocolName = expansion.effectiveFieldTypeProtocolName(
        forExpansionType: expansion.type,
        allKeysJSONSafe: allKeysJSONSafe
    )
    let allKeysASCII = cases.allSatisfy { c in
        c.key.utf8.allSatisfy { $0 < 0x80 }
            && c.aliases.allSatisfy { $0.utf8.allSatisfy { $0 < 0x80 } }
    }
    let wrapperStaticStringAttr = expansion.usesOptimizedFormat ? "@_optimize(size)\n" : "@inline(__always)\n"
    let commonWithUTF8Span = expansion.usesOptimizedFormat ? "" : """


    @_optimize(size)
    func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
        try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
    }
    """
    let perCaseFieldWrappers = generatePerCaseFieldWrapperStructs(for: typeName, from: cases, expansion: expansion)
    let perCaseSection = perCaseFieldWrappers.isEmpty ? "" : "\n\n\(perCaseFieldWrappers)"

    let decl: DeclSyntax
    if expansion.type.requiresCodingFieldLookup {
        if expansion.usesOptimizedFormat {
            decl = """
            extension \(typeName) {
            struct \(raw: expansion.fieldTypeName): \(raw: fieldProtocolName) {
            var base: CodingFields
            init(_ base: CodingFields) { self.base = base }

            \(raw: wrapperStaticStringAttr)var staticString: StaticString {
                base.staticString
            }

            @inline(__always)
            static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> \(raw: expansion.fieldTypeName) {
                #if _endian(little)
                if let _matched = CodingFields._fieldRawBytes(_base, count: _count) {
                    return .init(_matched)
                }
                try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                #else
                let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                return .init(try CodingFields.field(for: _key, comparator: UTF8SpanComparator(_key)))
                #endif
            }\(raw: perCaseSection)
            }
            }
            """
        } else {
            let fieldLookupBody: String
            if allKeysASCII {
                fieldLookupBody = """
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
                """
            } else {
                fieldLookupBody = "return .init(try CodingFields.field(for: key, comparator: UTF8SpanComparator(key)))"
            }

            decl = """
            extension \(typeName) {
            struct \(raw: expansion.fieldTypeName): \(raw: fieldProtocolName) {
            var base: CodingFields
            init(_ base: CodingFields) { self.base = base }

            \(raw: wrapperStaticStringAttr)var staticString: StaticString {
                base.staticString
            }\(raw: commonWithUTF8Span)

            @inline(__always)
            static func field(for key: UTF8Span) throws(CodingError.Decoding) -> \(raw: expansion.fieldTypeName) {
                \(raw: fieldLookupBody)
            }\(raw: perCaseSection)
            }
            }
            """
        }
    } else {
        decl = """
        extension \(typeName) {
        struct \(raw: expansion.fieldTypeName): \(raw: fieldProtocolName) {
        var base: CodingFields
        init(_ base: CodingFields) { self.base = base }

        \(raw: wrapperStaticStringAttr)var staticString: StaticString {
            base.staticString
        }\(raw: commonWithUTF8Span)\(raw: perCaseSection)
        }
        }
        """
    }
    return decl.as(ExtensionDeclSyntax.self)
}

/// Generates per-case nested field enums for enum cases with associated values.
/// Returns content with minimal indentation (suitable for insertion into a DeclSyntax literal
/// where the enum is at 0-relative indentation). The caller can add extra indentation if needed.
private func generatePerCaseFieldEnums(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo],
    expansion: some CodableExpansion,
    codingFieldsExpansionOverride: CodableExpansionType? = nil
) -> String {
    let casesWithAssociatedValues = cases.filter { $0.hasAssociatedValues }
    let effectiveFieldExpansionType = codingFieldsExpansionOverride ?? expansion.type
    let includesKeyLookup = effectiveFieldExpansionType.requiresCodingFieldLookup
    let includesDecode = effectiveFieldExpansionType != .encodingOnly
    let staticStringAttr = expansion.usesOptimizedFormat ? "@_optimize(size)\n" : "@inline(__always)\n"
    let perCaseFieldEnums = casesWithAssociatedValues.map { enumCase -> String in
        let fieldsEnumName = "\(capitalizedCaseName(enumCase.name))Fields"
        let allAssocSafe = enumCase.associatedValues.allSatisfy { isJSONSafeKey($0.encodedName) }
        let protocolName = expansion.effectiveFieldTypeProtocolName(
            forExpansionType: effectiveFieldExpansionType,
            allKeysJSONSafe: allAssocSafe
        )
        let fieldCases = enumCase.associatedValues.map { "case \($0.encodedName)" }.joined(separator: "\n")
        let fieldSwitchCases = enumCase.associatedValues.map {
            "case .\($0.encodedName): \(swiftStringLiteral($0.encodedName))"
        }.joined(separator: "\n")

        let decodeSection: String
        if includesDecode {
            let varDeclarations = enumCase.associatedValues.map {
                "var \($0.encodedName): \($0.typeName)?"
            }.joined(separator: "\n        ")

            let decodeSwitchCases = enumCase.associatedValues.map {
                "case .\($0.encodedName): \($0.encodedName) = try valueDecoder.decode(\($0.typeName).self)"
            }.joined(separator: "\n            ")

            let guardLetNames = enumCase.associatedValues.map { "let \($0.encodedName)" }.joined(separator: ", ")

            let args = enumCase.associatedValues.map { param -> String in
                if param.label != nil {
                    return "\(param.encodedName): \(param.encodedName)"
                } else {
                    return "\(param.encodedName)"
                }
            }.joined(separator: ", ")

            let decodeEachCall = expansion.usesOptimizedFormat ? "decoder._decodeEachFieldCompact" : "decoder.decodeEachField"
            decodeSection = """


                @_optimize(size)
                static func decode(from decoder: inout \(expansion.structDecoderType)) throws(CodingError.Decoding) -> \(typeName) {
                    \(varDeclarations)
                    var _field: \(fieldsEnumName)?
                    try \(decodeEachCall) { fieldDecoder throws(CodingError.Decoding) in
                        _field = try fieldDecoder.decode(\(fieldsEnumName).self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _field! {
                        \(decodeSwitchCases)
                        }
                    }
                    guard \(guardLetNames) else {
                        try CodingError._throwMissingRequiredFields()
                    }
                    return .\(enumCase.name)(\(args))
                }
            """
        } else {
            decodeSection = ""
        }

        let commonWithUTF8Span = expansion.usesOptimizedFormat ? "" : """


        @_optimize(size)
        func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
            try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
        }
        """

        if includesKeyLookup {
            let entries = enumCase.associatedValues.map { KeyDispatchEntry(key: $0.encodedName, caseName: $0.encodedName) }
            let fieldForKeyMethods = generateSingleFormatFieldForKeyMethods(
                entries: entries,
                fieldTypeName: fieldsEnumName,
                isJSONFormat: expansion.usesOptimizedFormat,
                includesUnknown: false
            )

            return """
            enum \(fieldsEnumName): \(protocolName) {
                \(fieldCases)

                \(staticStringAttr)var staticString: StaticString {
                    switch self {
                    \(fieldSwitchCases)
                    }
                }\(commonWithUTF8Span)

                \(fieldForKeyMethods)\(decodeSection)
            }
            """
        } else {
            return """
            enum \(fieldsEnumName): \(protocolName) {
                \(fieldCases)

                \(staticStringAttr)var staticString: StaticString {
                    switch self {
                    \(fieldSwitchCases)
                    }
                }\(commonWithUTF8Span)\(decodeSection)
            }
            """
        }
    }.joined(separator: "\n\n")
    return perCaseFieldEnums
}

/// Generates per-case wrapper structs for enum cases with associated values (multi-format case).
/// These wrap the base `CodingFields.XxxFields` enum and add format-specific `decode(from:)`.
private func generatePerCaseFieldWrapperStructs(
    for typeName: TokenSyntax,
    from cases: [EnumCaseInfo],
    expansion: some CodableExpansion
) -> String {
    let casesWithAssociatedValues = cases.filter { $0.hasAssociatedValues }
    if casesWithAssociatedValues.isEmpty { return "" }

    let includesDecode = expansion.type != .encodingOnly
    let wrapperStaticStringAttr = expansion.usesOptimizedFormat ? "@_optimize(size)\n" : "@inline(__always)\n"

    let perCaseFieldWrappers = casesWithAssociatedValues.map { enumCase -> String in
        let fieldsEnumName = "\(capitalizedCaseName(enumCase.name))Fields"
        let allAssocSafe = enumCase.associatedValues.allSatisfy { isJSONSafeKey($0.encodedName) }
        let protocolName = expansion.effectiveFieldTypeProtocolName(
            forExpansionType: expansion.type,
            allKeysJSONSafe: allAssocSafe
        )
        let allAssocASCII = enumCase.associatedValues.allSatisfy { $0.encodedName.utf8.allSatisfy { $0 < 0x80 } }

        let decodeSection: String
        if includesDecode {
            let varDeclarations = enumCase.associatedValues.map {
                "var \($0.encodedName): \($0.typeName)?"
            }.joined(separator: "\n        ")

            let decodeSwitchCases = enumCase.associatedValues.map {
                "case .\($0.encodedName): \($0.encodedName) = try valueDecoder.decode(\($0.typeName).self)"
            }.joined(separator: "\n            ")

            let guardLetNames = enumCase.associatedValues.map { "let \($0.encodedName)" }.joined(separator: ", ")

            let args = enumCase.associatedValues.map { param -> String in
                if param.label != nil {
                    return "\(param.encodedName): \(param.encodedName)"
                } else {
                    return "\(param.encodedName)"
                }
            }.joined(separator: ", ")

            let decodeEachCall = expansion.usesOptimizedFormat ? "decoder._decodeEachFieldCompact" : "decoder.decodeEachField"
            decodeSection = """


                @_optimize(size)
                static func decode(from decoder: inout \(expansion.structDecoderType)) throws(CodingError.Decoding) -> \(typeName) {
                    \(varDeclarations)
                    var _field: \(fieldsEnumName)?
                    try \(decodeEachCall) { fieldDecoder throws(CodingError.Decoding) in
                        _field = try fieldDecoder.decode(\(fieldsEnumName).self)
                    } andValue: { valueDecoder throws(CodingError.Decoding) in
                        switch _field!.base {
                        \(decodeSwitchCases)
                        }
                    }
                    guard \(guardLetNames) else {
                        try CodingError._throwMissingRequiredFields()
                    }
                    return .\(enumCase.name)(\(args))
                }
            """
        } else {
            decodeSection = ""
        }

        let commonWithUTF8Span = expansion.usesOptimizedFormat ? "" : """


        @_optimize(size)
        func withUTF8Span<T: ~Copyable, E>(_ closure: (UTF8Span) throws(E) -> T) throws(E) -> T {
            try _NewCodableMacroSupport.withUTF8Span(self.staticString, closure)
        }
        """

        if expansion.type.requiresCodingFieldLookup {
            if expansion.usesOptimizedFormat {
                return """
                struct \(fieldsEnumName): \(protocolName) {
                    var base: CodingFields.\(fieldsEnumName)
                    init(_ base: CodingFields.\(fieldsEnumName)) { self.base = base }

                    \(wrapperStaticStringAttr)var staticString: StaticString {
                        base.staticString
                    }

                    @inline(__always)
                    static func _fieldRawBytes(_ _base: UnsafePointer<UInt8>, count _count: Int) throws(CodingError.Decoding) -> \(fieldsEnumName) {
                        #if _endian(little)
                        if let _matched = CodingFields.\(fieldsEnumName)._fieldRawBytes(_base, count: _count) {
                            return .init(_matched)
                        }
                        try CodingError._throwUnknownKey(rawBytes: _base, count: _count)
                        #else
                        let _key = UTF8Span(unchecked: Span<UInt8>(_unsafeStart: _base, count: _count), isKnownASCII: false)
                        return .init(try CodingFields.\(fieldsEnumName).field(for: _key, comparator: UTF8SpanComparator(_key)))
                        #endif
                    }\(decodeSection)
                }
                """
            }

            let fieldLookupBody: String
            if allAssocASCII {
                fieldLookupBody = """
                #if _endian(little)
                if _fastPath(key.isKnownASCII) {
                    let _cmp = DecodingFieldUTF8SpanRawByteEquivalanceComparator(key)
                    let _buf = _cmp.buffer
                    if let _matched = CodingFields.\(fieldsEnumName)._fieldRawBytes(_buf.baseAddress ?? _NewCodableMacroSupport._emptyPtr, count: _buf.count) {
                        return .init(_matched)
                    }
                    try CodingError._throwUnknownKey(key)
                }
                #endif
                return .init(try CodingFields.\(fieldsEnumName).field(for: key, comparator: UTF8SpanComparator(key)))
                """
            } else {
                fieldLookupBody = "return .init(try CodingFields.\(fieldsEnumName).field(for: key, comparator: UTF8SpanComparator(key)))"
            }

            return """
            struct \(fieldsEnumName): \(protocolName) {
                var base: CodingFields.\(fieldsEnumName)
                init(_ base: CodingFields.\(fieldsEnumName)) { self.base = base }

                \(wrapperStaticStringAttr)var staticString: StaticString {
                    base.staticString
                }\(commonWithUTF8Span)

                @inline(__always)
                static func field(for key: UTF8Span) throws(CodingError.Decoding) -> \(fieldsEnumName) {
                    \(fieldLookupBody)
                }\(decodeSection)
            }
            """
        } else {
            return """
            struct \(fieldsEnumName): \(protocolName) {
                var base: CodingFields.\(fieldsEnumName)
                init(_ base: CodingFields.\(fieldsEnumName)) { self.base = base }

                \(wrapperStaticStringAttr)var staticString: StaticString {
                    base.staticString
                }\(commonWithUTF8Span)\(decodeSection)
            }
            """
        }
    }.joined(separator: "\n\n")
    return perCaseFieldWrappers
}

// MARK: - Enum Encodable Extension Generation

/// Capitalizes the first character of a string for use as an enum name
private func capitalizedCaseName(_ name: String) -> String {
    guard let first = name.first else { return name }
    return String(first).uppercased() + name.dropFirst()
}

func makeEnumEncodableExtension(
    for typeName: TokenSyntax,
    with cases: [EnumCaseInfo],
    expansion: some CodableExpansion,
    peerInfo: PeerMacroInfo
) -> ExtensionDeclSyntax? {
    let switchCases: String
    if cases.isEmpty {
        // Empty enum - no cases to encode
        switchCases = ""
    } else {
        switchCases = cases.map { enumCase -> String in
            let isSafeJSONCase = expansion.isJSONFormat && isJSONSafeKey(enumCase.key)
            if enumCase.associatedValues.isEmpty {
                if isSafeJSONCase {
                    return "case .\(enumCase.name): try encoder._encodeEnumCaseSafe(\(swiftStringLiteral(enumCase.key)))"
                }
                let fieldRef = peerInfo.multiFormat
                    ? "\(expansion.fieldTypeName)(.\(enumCase.name))"
                    : "\(expansion.fieldTypeName).\(enumCase.name)"
                return "case .\(enumCase.name): try encoder.encodeEnumCase(\(fieldRef))"
            } else {
                let bindings = enumCase.associatedValues.map { "let \($0.encodedName)" }.joined(separator: ", ")
                let fieldsEnumName = "\(expansion.fieldTypeName).\(capitalizedCaseName(enumCase.name))Fields"
                let fieldRef = peerInfo.multiFormat
                    ? "\(expansion.fieldTypeName)(.\(enumCase.name))"
                    : "\(expansion.fieldTypeName).\(enumCase.name)"

                let encodeStatements = enumCase.associatedValues.map {
                    if peerInfo.multiFormat {
                        return "try valueEncoder.encode(field: \(fieldsEnumName)(.\($0.encodedName)), value: \($0.encodedName))"
                    } else {
                        return "try valueEncoder.encode(field: \(fieldsEnumName).\($0.encodedName), value: \($0.encodedName))"
                    }
                }.joined(separator: "\n        ")

                if isSafeJSONCase {
                    return """
                    case .\(enumCase.name)(\(bindings)):
                        try encoder._encodeEnumCaseSafe(\(swiftStringLiteral(enumCase.key)), associatedValueCount: \(enumCase.associatedValues.count)) { valueEncoder throws(CodingError.Encoding) in
                            \(encodeStatements)
                        }
                    """
                }
                return """
                case .\(enumCase.name)(\(bindings)):
                    try encoder.encodeEnumCase(\(fieldRef), associatedValueCount: \(enumCase.associatedValues.count)) { valueEncoder throws(CodingError.Encoding) in
                        \(encodeStatements)
                    }
                """
            }
        }.joined(separator: "\n")
    }

    let body: String
    if cases.isEmpty {
        body = ""
    } else {
        body = """
        switch self {
        \(switchCases)
        }
        """
    }

    let accessLevelPrefix = expansion.accessLevel.inlineDeclPrefix
    let extensionDecl: DeclSyntax = """
    extension \(typeName): \(raw: expansion.encodableProtocolName) {
        \(raw: accessLevelPrefix)func encode(to encoder: inout \(raw: expansion.encoderType)) throws(CodingError.Encoding) {
            \(raw: body)
        }
    }
    """

    return extensionDecl.as(ExtensionDeclSyntax.self)
}

// MARK: - Enum Decodable Extension Generation

func makeEnumDecodableExtension(
    for typeName: TokenSyntax,
    with cases: [EnumCaseInfo],
    expansion: some CodableExpansion,
    peerInfo: PeerMacroInfo
) -> [ExtensionDeclSyntax] {
    // Generate the main decode method
    let accessLevelPrefix = expansion.accessLevel.inlineDeclPrefix
    let mainDecl: DeclSyntax
    if cases.isEmpty {
        mainDecl = """
        extension \(typeName): \(raw: expansion.decodableProtocolName) {
            \(raw: accessLevelPrefix)static func decode(from decoder: inout \(raw: expansion.decoderType)) throws(CodingError.Decoding) -> \(typeName) {
                throw CodingError.dataCorrupted(debugDescription: "Cannot decode empty enum")
            }
        }
        """
    } else {
        let switchExpr = peerInfo.multiFormat ? "_codingField!.base" : "_codingField!"

        // Cases with associated values delegate to per-case decode methods on nested field enums.
        // Cases without associated values just return the case directly.
        let caseDecodeStatements = cases.map { enumCase -> String in
            if enumCase.hasAssociatedValues {
                let fieldsEnumName = "\(expansion.fieldTypeName).\(capitalizedCaseName(enumCase.name))Fields"
                return "case .\(enumCase.name): try \(fieldsEnumName).decode(from: &valuesDecoder)"
            } else {
                return "case .\(enumCase.name): .\(enumCase.name)"
            }
        }.joined(separator: "\n")

        mainDecl = """
        extension \(typeName): \(raw: expansion.decodableProtocolName) {
            @_optimize(size)
            \(raw: accessLevelPrefix)static func decode(from decoder: inout \(raw: expansion.decoderType)) throws(CodingError.Decoding) -> \(typeName) {
                var _codingField: \(raw: expansion.fieldTypeName)?
                return try decoder.decodeEnumCase { fieldDecoder throws(CodingError.Decoding) in
                    _codingField = try fieldDecoder.decode(\(raw: expansion.fieldTypeName).self)
                } associatedValues: { valuesDecoder throws(CodingError.Decoding) in
                    return switch \(raw: switchExpr) {
                    \(raw: caseDecodeStatements)
                    }
                }
            }
        }
        """
    }

    if let mainExtDecl = mainDecl.as(ExtensionDeclSyntax.self) {
        return [mainExtDecl]
    }
    return []
}
