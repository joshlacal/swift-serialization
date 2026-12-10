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

/// Wire-format profile enforced by `NewCBOREncoder` and `NewCBORDecoder`.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public enum CBORProfile: Sendable, Hashable {
    /// General RFC 8949 CBOR (allows floating-point values, arbitrary tags, indefinite-length
    /// containers, and non-minimal integers when decoding).
    case rfc8949

    /// Strict IPLD DAG-CBOR / DRISL canonical CBOR:
    /// - Canonical minimal big-endian integers and lengths
    /// - No indefinite-length items or `0xff` break codes
    /// - Valid UTF-8 major-3 map keys sorted strictly by `(utf8ByteLength, utf8Bytes)`
    /// - No two keys of one map that are canonically equivalent under Unicode, such as a
    ///   precomposed and a decomposed "é". DAG-CBOR itself compares key bytes, so this is stricter:
    ///   it keeps every accepted map loadable into a Swift dictionary keyed by `String`.
    /// - No floating-point values (unless `allowFiniteFloat64InSkippedFields` is enabled on decode).
    ///   A decoder that turns `disallowFloats` off accepts finite 64-bit floats only.
    /// - Tag 42 only, containing a major-2 byte string starting with `0x00` and length > 1.
    ///   The CID inside that byte string is not parsed here; the type that decodes the link does that.
    case dagCBOR
}

/// Tag validation policy for CBOR encoding and decoding.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public enum CBORTagPolicy: Sendable, Hashable {
    /// Allow any CBOR tag number and payload.
    case any

    /// Reject all CBOR tags.
    case none

    /// Allow only the specified CBOR tag number.
    case only(UInt64)

    /// Enforce IPLD DAG-CBOR link semantics: allow only Tag 42 whose payload is a major-2 byte
    /// string starting with `0x00` and length > 1.
    case dagCBORLinkOnly
}

/// Strategy used when encoding or decoding `[UInt8]` / byte buffers.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public enum CBORBytesCodingStrategy: Sendable, Hashable {
    /// Encode/decode byte buffers as CBOR major-2 byte strings (`bstr`). This is the default.
    case byteString

    /// Encode/decode `[UInt8]` as CBOR major-4 arrays of unsigned integers.
    case array
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct NewCBOREncoder {
    @frozen
    public struct Options: Sendable, Hashable {
        public var profile: CBORProfile
        public var disallowFloats: Bool
        public var tagPolicy: CBORTagPolicy
        public var requireSigned64BitIntegers: Bool
        public var safe53BitIntegersOnly: Bool
        public var maximumRecursionDepth: Int
        public var initialCapacity: Int
        public var bytesCodingStrategy: CBORBytesCodingStrategy
        /// When `true` and floats are allowed, encodes floating-point values using the shortest
        /// lossless IEEE-754 representation (binary16, binary32, or binary64) per RFC 8949 §4.2.1.
        public var usePreferredFloatEncoding: Bool

        @inlinable
        public var allowedTags: UInt64? {
            get {
                switch tagPolicy {
                case .only(let tag): return tag
                case .dagCBORLinkOnly: return 42
                case .any, .none: return nil
                }
            }
            set {
                if let tag = newValue {
                    tagPolicy = (profile == .dagCBOR && tag == 42) ? .dagCBORLinkOnly : .only(tag)
                } else {
                    tagPolicy = .none
                }
            }
        }

        @inlinable
        public init(
            profile: CBORProfile = .rfc8949,
            disallowFloats: Bool = false,
            tagPolicy: CBORTagPolicy = .any,
            requireSigned64BitIntegers: Bool = false,
            safe53BitIntegersOnly: Bool = false,
            maximumRecursionDepth: Int = 64,
            initialCapacity: Int = 0,
            bytesCodingStrategy: CBORBytesCodingStrategy = .byteString,
            usePreferredFloatEncoding: Bool = true
        ) {
            self.profile = profile
            self.disallowFloats = disallowFloats
            self.tagPolicy = tagPolicy
            self.requireSigned64BitIntegers = requireSigned64BitIntegers
            self.safe53BitIntegersOnly = safe53BitIntegersOnly
            self.maximumRecursionDepth = maximumRecursionDepth
            self.initialCapacity = initialCapacity
            self.bytesCodingStrategy = bytesCodingStrategy
            self.usePreferredFloatEncoding = usePreferredFloatEncoding
        }

        public static let rfc8949 = Options(
            profile: .rfc8949,
            disallowFloats: false,
            tagPolicy: .any,
            requireSigned64BitIntegers: false,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            initialCapacity: 0,
            bytesCodingStrategy: .byteString,
            usePreferredFloatEncoding: true
        )

        public static let dagCBOR = Options(
            profile: .dagCBOR,
            disallowFloats: true,
            tagPolicy: .dagCBORLinkOnly,
            requireSigned64BitIntegers: false,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            initialCapacity: 0,
            bytesCodingStrategy: .byteString,
            usePreferredFloatEncoding: true
        )

        public static let dagCBORRepositoryBlock = Options(
            profile: .dagCBOR,
            disallowFloats: true,
            tagPolicy: .dagCBORLinkOnly,
            requireSigned64BitIntegers: true,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            initialCapacity: 0,
            bytesCodingStrategy: .byteString,
            usePreferredFloatEncoding: true
        )

        public static let dagCBORStreamFrame = Options(
            profile: .dagCBOR,
            disallowFloats: true,
            tagPolicy: .dagCBORLinkOnly,
            requireSigned64BitIntegers: false,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            initialCapacity: 0,
            bytesCodingStrategy: .byteString,
            usePreferredFloatEncoding: true
        )
    }

    @usableFromInline
    internal let options: Options

    @inlinable
    public init(options: Options = .init()) {
        self.options = options
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct NewCBORDecoder {
    @frozen
    public struct Options: Sendable, Hashable {
        public var profile: CBORProfile
        public var disallowFloats: Bool
        public var allowFiniteFloat64InSkippedFields: Bool
        public var tagPolicy: CBORTagPolicy
        public var requireSigned64BitIntegers: Bool
        public var safe53BitIntegersOnly: Bool
        public var maximumRecursionDepth: Int
        public var maximumNodeCount: Int
        public var maximumContainerElements: Int
        public var allowTrailingBytes: Bool
        public var bytesCodingStrategy: CBORBytesCodingStrategy

        @inlinable
        public var allowedTags: UInt64? {
            get {
                switch tagPolicy {
                case .only(let tag): return tag
                case .dagCBORLinkOnly: return 42
                case .any, .none: return nil
                }
            }
            set {
                if let tag = newValue {
                    tagPolicy = (profile == .dagCBOR && tag == 42) ? .dagCBORLinkOnly : .only(tag)
                } else {
                    tagPolicy = .none
                }
            }
        }

        @inlinable
        public init(
            profile: CBORProfile = .rfc8949,
            disallowFloats: Bool = false,
            allowFiniteFloat64InSkippedFields: Bool = false,
            tagPolicy: CBORTagPolicy = .any,
            requireSigned64BitIntegers: Bool = false,
            safe53BitIntegersOnly: Bool = false,
            maximumRecursionDepth: Int = 64,
            maximumNodeCount: Int = 1_000_000,
            maximumContainerElements: Int = 1_000_000,
            allowTrailingBytes: Bool = false,
            bytesCodingStrategy: CBORBytesCodingStrategy = .byteString
        ) {
            self.profile = profile
            self.disallowFloats = disallowFloats
            self.allowFiniteFloat64InSkippedFields = allowFiniteFloat64InSkippedFields
            self.tagPolicy = tagPolicy
            self.requireSigned64BitIntegers = requireSigned64BitIntegers
            self.safe53BitIntegersOnly = safe53BitIntegersOnly
            self.maximumRecursionDepth = maximumRecursionDepth
            self.maximumNodeCount = maximumNodeCount
            self.maximumContainerElements = maximumContainerElements
            self.allowTrailingBytes = allowTrailingBytes
            self.bytesCodingStrategy = bytesCodingStrategy
        }

        public static let rfc8949 = Options(
            profile: .rfc8949,
            disallowFloats: false,
            allowFiniteFloat64InSkippedFields: false,
            tagPolicy: .any,
            requireSigned64BitIntegers: false,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            maximumNodeCount: 1_000_000,
            maximumContainerElements: 1_000_000,
            allowTrailingBytes: false,
            bytesCodingStrategy: .byteString
        )

        public static let dagCBOR = Options(
            profile: .dagCBOR,
            disallowFloats: true,
            allowFiniteFloat64InSkippedFields: false,
            tagPolicy: .dagCBORLinkOnly,
            requireSigned64BitIntegers: false,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            maximumNodeCount: 1_000_000,
            maximumContainerElements: 1_000_000,
            allowTrailingBytes: false,
            bytesCodingStrategy: .byteString
        )

        public static let dagCBORRepositoryBlock = Options(
            profile: .dagCBOR,
            disallowFloats: true,
            allowFiniteFloat64InSkippedFields: false,
            tagPolicy: .dagCBORLinkOnly,
            requireSigned64BitIntegers: true,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            maximumNodeCount: 1_000_000,
            maximumContainerElements: 1_000_000,
            allowTrailingBytes: false,
            bytesCodingStrategy: .byteString
        )

        public static let dagCBORStreamFrame = Options(
            profile: .dagCBOR,
            disallowFloats: true,
            allowFiniteFloat64InSkippedFields: true,
            tagPolicy: .dagCBORLinkOnly,
            requireSigned64BitIntegers: false,
            safe53BitIntegersOnly: false,
            maximumRecursionDepth: 64,
            maximumNodeCount: 1_000_000,
            maximumContainerElements: 1_000_000,
            allowTrailingBytes: true,
            bytesCodingStrategy: .byteString
        )
    }

    @usableFromInline
    internal var options: Options

    @inlinable
    public init(options: Options = .init()) {
        self.options = options
    }
}
