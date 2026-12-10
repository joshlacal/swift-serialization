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
import SwiftDiagnostics

public struct CBOREncodableMacro {}

extension CBOREncodableMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let typeDecl = CodableTypeDeclaration(
            attachedTo: declaration,
            for: node,
            providingExtensionsOf: type,
            in: context
        ) else {
            return []
        }

        let expansion = CBORCodableExpansion(type: .encodingOnly, accessLevel: accessLevel(of: declaration))
        let peers = detectPeerMacros(node: node, declaration: declaration, expansion: expansion)
        let codingFields = typeDecl.makeCodingFieldsExtension(expansion: expansion, peers: peers)
        let impl = typeDecl.makeEncodableExtension(expansion: expansion, peers: peers)
        return codingFields + impl
    }
}

public struct CBORDecodableMacro {}

extension CBORDecodableMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let typeDecl = CodableTypeDeclaration(
            attachedTo: declaration,
            for: node,
            providingExtensionsOf: type,
            in: context
        ) else {
            return []
        }

        let expansion = CBORCodableExpansion(type: .decodingOnly, accessLevel: accessLevel(of: declaration))
        let peers = detectPeerMacros(node: node, declaration: declaration, expansion: expansion)
        let codingFields = typeDecl.makeCodingFieldsExtension(expansion: expansion, peers: peers)
        let impl = typeDecl.makeDecodableExtension(expansion: expansion, peers: peers)
        return codingFields + impl
    }
}

public struct CBORCodableMacro {}

extension CBORCodableMacro: ExtensionMacro {
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        guard let typeDecl = CodableTypeDeclaration(
            attachedTo: declaration,
            for: node,
            providingExtensionsOf: type,
            in: context
        ) else {
            return []
        }

        let expansion = CBORCodableExpansion(type: .both, accessLevel: accessLevel(of: declaration))
        let peers = detectPeerMacros(node: node, declaration: declaration, expansion: expansion)
        let codingFields = typeDecl.makeCodingFieldsExtension(expansion: expansion, peers: peers)
        let encodingImpl = typeDecl.makeEncodableExtension(expansion: expansion, peers: peers)
        let decodingImpl = typeDecl.makeDecodableExtension(expansion: expansion, peers: peers)
        return codingFields + encodingImpl + decodingImpl
    }
}

struct CBORCodableExpansion: CodableExpansion {
    let type: CodableExpansionType
    let accessLevel: CodableDeclarationAccessLevel

    let isJSONFormat = false
    let isCBORFormat = true
    let encodableProtocolName = "CBOREncodable"
    let decodableProtocolName = "CBORDecodable"
    let combinedProtocolName = "CBORCodable"

    let fieldTypeName = "CBORCodingFields"
    let encodableFieldProtocolName = "CBOROptimizedEncodingField"
    let decodableFieldProtocolName = "CBOROptimizedDecodingField"
    let combinedFieldProtocolName = "CBOROptimizedCodingField"

    let decoderType = "some CBORDecoderProtocol & ~Escapable"
    let structDecoderType = "some CBORDictionaryDecoder & ~Escapable"

    let encoderType = "CBORDirectEncoder"
}
