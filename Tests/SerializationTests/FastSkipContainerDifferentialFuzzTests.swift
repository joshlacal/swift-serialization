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

// Deterministic seeded differential fuzzing of the Item 5 64-byte / 16-byte branchless
// `fastSkipContainer` implementation against:
//   1. `referenceSkipOld69342d7e`: verbatim reference copy of the pre-Item-5
//      16-byte SIMD `fastSkipContainer` + `skipUnicodeHexSequence` (commit `69342d7e`).
//   2. `referenceSkip2Byte`: minimal, obviously-correct sequential byte-by-byte
//      scanner with exact 2-byte `\` escape semantics (matching Wave 1 Item 3 and
//      fixing the `\u005\"` desync in `skipUnicodeHexSequence`).

import Testing
// Full Foundation where it exists: this file uses APIs that FoundationEssentials, the module
// the other test files import on Linux, does not have.
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
@testable import SIMDSerialization

// MARK: - Deterministic RNG

private struct Item5XorShift64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
    mutating func int(_ upperBound: Int) -> Int {
        Int(next() % UInt64(upperBound))
    }
    mutating func bool() -> Bool {
        (next() & 1) == 0
    }
}

// MARK: - Normalized Result for Exact Differential Comparison

private enum SkipOutcome: Equatable, CustomStringConvertible {
    case ok(endOffset: Int)
    case unexpectedEOF
    case tooDeep(offset: Int)
    case mismatchedClose(ascii: UInt8, offset: Int)
    case invalidUnicodeHex

    var description: String {
        switch self {
        case .ok(let end): return "ok(\(end))"
        case .unexpectedEOF: return "unexpectedEOF"
        case .tooDeep(let off): return "tooDeep(\(off))"
        case .mismatchedClose(let b, let off): return "mismatchedClose(0x\(String(b, radix: 16)), \(off))"
        case .invalidUnicodeHex: return "invalidUnicodeHex"
        }
    }
}

// MARK: - Oracle 1: Minimal 2-Byte Escape Sequential Reference

private func referenceSkip2Byte(_ bytes: [UInt8], start: Int, maxDepth: Int) -> SkipOutcome {
    guard maxDepth > 0 else { return .tooDeep(offset: start) }
    let limit = min(maxDepth, 512)
    var kindBits = [UInt64](repeating: 0, count: 8)
    let openByte = bytes[start]
    var depth = 1
    if openByte == 0x7B { kindBits[0] = 1 }
    var i = start + 1
    var inString = false
    var escaped = false

    while i < bytes.count {
        let b = bytes[i]
        if inString {
            if escaped {
                escaped = false
            } else if b == 0x5C {
                escaped = true
            } else if b == 0x22 {
                inString = false
            }
            i += 1
        } else {
            switch b {
            case 0x22:
                inString = true
                i += 1
            case 0x7B:
                guard depth < limit else { return .tooDeep(offset: i) }
                kindBits[depth >> 6] |= (UInt64(1) << (depth & 63))
                depth += 1
                i += 1
            case 0x5B:
                guard depth < limit else { return .tooDeep(offset: i) }
                kindBits[depth >> 6] &= ~(UInt64(1) << (depth & 63))
                depth += 1
                i += 1
            case 0x7D:
                depth -= 1
                guard (kindBits[depth >> 6] & (UInt64(1) << (depth & 63))) != 0 else {
                    return .mismatchedClose(ascii: b, offset: i)
                }
                i += 1
                if depth == 0 { return .ok(endOffset: i) }
            case 0x5D:
                depth -= 1
                guard (kindBits[depth >> 6] & (UInt64(1) << (depth & 63))) == 0 else {
                    return .mismatchedClose(ascii: b, offset: i)
                }
                i += 1
                if depth == 0 { return .ok(endOffset: i) }
            default:
                i += 1
            }
        }
    }
    return .unexpectedEOF
}

// MARK: - Oracle 2: Verbatim Pre-Item-5 Reference (`69342d7e` with `skipUnicodeHexSequence`)

private func referenceSkipOld69342d7e(_ bytes: [UInt8], start: Int, maxDepth: Int) -> SkipOutcome {
    guard maxDepth > 0 else { return .tooDeep(offset: start) }
    let limit = min(maxDepth, 512)
    var kindBits = [UInt64](repeating: 0, count: 8)
    let openByte = bytes[start]
    var depth = 1
    if openByte == 0x7B { kindBits[0] = 1 }
    var i = start + 1
    let end = bytes.count

    while depth > 0 {
        guard i < end else { return .unexpectedEOF }
        let b = bytes[i]
        switch b {
        case 0x22:
            i += 1
            // Exact old `skipUTF8StringTillNextUnescapedQuote` + `skipEscapeSequence` + `skipUnicodeHexSequence`
            while true {
                while i < end && bytes[i] != 0x22 && bytes[i] != 0x5C {
                    i += 1
                }
                guard i < end else { return .unexpectedEOF }
                if bytes[i] == 0x22 {
                    i += 1
                    break
                }
                // backslash
                i += 1
                guard i < end else { return .unexpectedEOF }
                let esc = bytes[i]
                i += 1
                if esc == UInt8(ascii: "u") {
                    guard (end - i) >= 4 else { return .unexpectedEOF }
                    if bytes[i] == 0x22 || bytes[i + 1] == 0x22 || bytes[i + 2] == 0x22 || bytes[i + 3] == 0x22 {
                        return .invalidUnicodeHex
                    }
                    i += 4
                }
            }
        case 0x7B:
            guard depth < limit else { return .tooDeep(offset: i) }
            kindBits[depth >> 6] |= (UInt64(1) << (depth & 63))
            depth += 1
            i += 1
        case 0x5B:
            guard depth < limit else { return .tooDeep(offset: i) }
            kindBits[depth >> 6] &= ~(UInt64(1) << (depth & 63))
            depth += 1
            i += 1
        case 0x7D:
            depth -= 1
            guard (kindBits[depth >> 6] & (UInt64(1) << (depth & 63))) != 0 else {
                return .mismatchedClose(ascii: b, offset: i)
            }
            i += 1
        case 0x5D:
            depth -= 1
            guard (kindBits[depth >> 6] & (UInt64(1) << (depth & 63))) == 0 else {
                return .mismatchedClose(ascii: b, offset: i)
            }
            i += 1
        default:
            i += 1
        }
    }
    return .ok(endOffset: i)
}

// MARK: - Live Subject Invocation

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func runNewFastSkipContainer(_ bytes: [UInt8], start: Int, maxDepth: Int) -> SkipOutcome {
    bytes.withUnsafeBytes { rawBuf in
        let span = RawSpan(_unsafeBytes: rawBuf)
        var reader = JSONParserDecoder.ParserState.DocumentReader(bytes: span)
        reader.readOffset = start
        let openByte = bytes[start]
        do throws(JSONError) {
            try reader.fastSkipContainer(openByte: openByte, maxDepth: maxDepth)
            return .ok(endOffset: reader.readOffset)
        } catch {
            switch error {
            case .unexpectedEndOfFile:
                return .unexpectedEOF
            case .tooManyNestedArraysOrDictionaries:
                return .tooDeep(offset: reader.readOffset)
            case .unexpectedCharacter(_, let ascii, _):
                return .mismatchedClose(ascii: ascii, offset: reader.readOffset)
            case .invalidHexDigitSequence:
                return .invalidUnicodeHex
            default:
                Issue.record("Unexpected JSONError from fastSkipContainer: \(error)")
                return .unexpectedEOF
            }
        }
    }
}

/// Checks whether a byte slice contains `\u` anywhere (used to know when OLD `skipUnicodeHexSequence`
/// may intentionally differ from 2-byte `\` escape rules on malformed `\u` sequences).
private func containsBackslashU(_ bytes: [UInt8]) -> Bool {
    guard bytes.count >= 2 else { return false }
    for i in 0..<(bytes.count - 1) {
        if bytes[i] == 0x5C && bytes[i + 1] == UInt8(ascii: "u") {
            return true
        }
    }
    return false
}

// MARK: - Random JSON Generator

private func generateRandomContainer(rng: inout Item5XorShift64, maxNesting: Int, allowUnicodeU: Bool = true) -> [UInt8] {
    var out: [UInt8] = []
    out.reserveCapacity(192)

    func emitString() {
        out.append(0x22)
        let len = rng.int(40)
        for _ in 0..<len {
            let pick = rng.int(20)
            switch pick {
            case 0: // escaped quote
                out.append(0x5C); out.append(0x22)
            case 1: // escaped backslash
                out.append(0x5C); out.append(0x5C)
            case 2: // multiple backslashes (2, 3, or 4) + maybe quote or brace
                let bsCount = 1 + rng.int(5)
                for _ in 0..<bsCount { out.append(0x5C) }
                if bsCount % 2 == 1 {
                    out.append(rng.bool() ? 0x22 : UInt8(ascii: "n"))
                } else {
                    out.append(UInt8(ascii: "x"))
                }
            case 3: // fake structural char inside string
                let s: [UInt8] = [0x7B, 0x7D, 0x5B, 0x5D]
                out.append(s[rng.int(4)])
            case 4: // valid \uXXXX
                if allowUnicodeU {
                    out.append(contentsOf: #"\u0041"#.utf8)
                } else {
                    out.append(contentsOf: #"\n"#.utf8)
                }
            case 5: // multi-byte UTF-8 (emoji / Japanese / Arabic)
                let utf8Samples: [[UInt8]] = [
                    Array("🚀".utf8),
                    Array("日本語".utf8),
                    Array("مرحبا".utf8),
                    Array("é".utf8),
                ]
                out.append(contentsOf: utf8Samples[rng.int(utf8Samples.count)])
            default:
                let c = UInt8(0x23 + rng.int(90))
                if c != 0x5C && c != 0x22 { out.append(c) } else { out.append(UInt8(ascii: "a")) }
            }
        }
        out.append(0x22)
    }

    func emitValue(depth: Int) {
        let choice = depth >= maxNesting ? (2 + rng.int(4)) : rng.int(6)
        switch choice {
        case 0: // object
            out.append(0x7B)
            let count = rng.int(5)
            for idx in 0..<count {
                if idx > 0 { out.append(0x2C) }
                emitString()
                out.append(0x3A)
                emitValue(depth: depth + 1)
            }
            out.append(0x7D)
        case 1: // array
            out.append(0x5B)
            let count = rng.int(5)
            for idx in 0..<count {
                if idx > 0 { out.append(0x2C) }
                emitValue(depth: depth + 1)
            }
            out.append(0x5D)
        case 2:
            emitString()
        case 3:
            out.append(contentsOf: "\(rng.int(100000))".utf8)
        case 4:
            out.append(contentsOf: (rng.bool() ? "true" : "false").utf8)
        default:
            out.append(contentsOf: "null".utf8)
        }
    }

    if rng.bool() {
        out.append(0x7B)
        let count = rng.int(6)
        for idx in 0..<count {
            if idx > 0 { out.append(0x2C) }
            emitString()
            out.append(0x3A)
            emitValue(depth: 1)
        }
        out.append(0x7D)
    } else {
        out.append(0x5B)
        let count = rng.int(6)
        for idx in 0..<count {
            if idx > 0 { out.append(0x2C) }
            emitValue(depth: 1)
        }
        out.append(0x5D)
    }
    return out
}

// MARK: - Embedded Real Bluesky Corpus Snippets (Self-Contained)

private let embeddedBlueskySnippets: [[UInt8]] = [
    Array(#"{"uri":"at://did:plc:obi62epmxo5ky3cx5sstl5qz/app.bsky.feed.post/3n3zttqulxc2g","cid":"bafyreiga7jh6qo6uqbprqez733mdqmka7ys5bxtyzvt6nws6m22uu7bq4e","author":{"did":"did:plc:obi62epmxo5ky3cx5sstl5qz","handle":"jesuswep.bsky.social","displayName":"jesus WEP \"quotes\" & \\slashes\\","avatar":"https://cdn.bsky.app/img/avatar/plain/did:plc:obi62epmxo5ky3cx5sstl5qz/bafkreiegwrsgb63rf7ciaormsv36y24mx3kggsdeltuvstxnyfhdil7xdi","associated":{"chat":{"allowIncoming":"none"}},"labels":[],"createdAt":"2023-08-14T19:30:01.101Z"},"record":{"$type":"app.bsky.feed.post","createdAt":"2026-12-06T22:15:46.389Z","embed":{"$type":"app.bsky.embed.images","images":[{"alt":"{fake}[braces]\\\"inside\\\" alt text 🚀","aspectRatio":{"height":4000,"width":3000},"image":{"$type":"blob","ref":{"$link":"bafkreicvpcgfboijcclzgkcnfsob5n3iyjjf2u7zgq6tdf76inmrovpi7y"},"mimeType":"image/jpeg","size":1973944}}]},"langs":["en"],"text":"Line1\nLine2 with \"quoted {braces}\" and C:\\\\path\\\\end"},"embed":{"images":[{"thumb":"https://cdn.bsky.app/img/feed_thumbnail/plain/x","fullsize":"https://cdn.bsky.app/img/feed_fullsize/plain/x","alt":"","aspectRatio":{"height":4000,"width":3000}}],"$type":"app.bsky.embed.images#view"},"likeCount":11619}"#.utf8),
    Array(##"[{"post":{"uri":"at://did:plc:zqpnvzj3bofc7roxay7i6s3x/app.bsky.feed.post/3n44dz3tbkk25","record":{"text":"#adorable 日本語 🦋 \"hello\\world\"","facets":[{"features":[{"$type":"app.bsky.richtext.facet#tag","tag":"adorable"}],"index":{"byteEnd":9,"byteStart":0}}]}},"replies":[{"post":{"uri":"at://did:plc:abc/app.bsky.feed.post/1","record":{"text":"deep reply {{{[[[]]]}}}"}},"replies":[],"threadContext":{},"$type":"app.bsky.feed.defs#threadViewPost"}],"threadContext":{},"$type":"app.bsky.feed.defs#threadViewPost"}]"##.utf8),
    Array(#"{"items":[{"alt":"alt with \\\" and \\\\\" and {not a brace}","thumb":"https://cdn.bsky.app/a","fullsize":"https://cdn.bsky.app/b","$type":"app.bsky.embed.gallery#viewImage"}],"$type":"app.bsky.embed.gallery#view"}"#.utf8),
]

// MARK: - Differential Fuzz Test Suite

@Suite("Item 5 fastSkipContainer Differential Fuzz (100k+)")
struct FastSkipContainerDifferentialFuzzTests {

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Exhaustive verification of 16-byte bitmask, prefix-XOR, and escape-mask helpers (2^16 patterns)")
    func exhaustive16BitBitmaskAndEscapeHelpers() {
        typealias Reader = JSONParserDecoder.ParserState.DocumentReader

        // 1. All 65,536 16-lane SIMD masks for simd16MaskToBitmask
        for pattern in UInt64(0)..<65_536 {
            var laneBytes = SIMD16<Int8>(repeating: 0)
            for i in 0..<16 {
                if ((pattern >> i) & 1) != 0 {
                    laneBytes[i] = -1
                }
            }
            let mask = unsafeBitCast(laneBytes, to: SIMDMask<SIMD16<Int8>>.self)
            let got = Reader.simd16MaskToBitmask(mask)
            #expect(got == pattern, "simd16MaskToBitmask mismatch for pattern 0x\(String(pattern, radix: 16))")
        }

        // 2. All 65,536 x 2 = 131,072 inputs for computeEscapedMask16
        for prevEsc in [UInt64(0), UInt64(1)] {
            for bsMask in UInt64(0)..<65_536 {
                var refEsc: UInt64 = 0
                var esc = (prevEsc != 0)
                for bit in 0..<16 {
                    if esc {
                        refEsc |= (UInt64(1) << bit)
                        esc = false
                    } else if ((bsMask >> bit) & 1) != 0 {
                        esc = true
                    }
                }
                let refNext: UInt64 = esc ? 1 : 0
                let (gotEsc, gotNext) = Reader.computeEscapedMask16(backslashes: bsMask, prevEscaped: prevEsc)
                #expect(gotEsc == refEsc && gotNext == refNext,
                        "computeEscapedMask16 mismatch for bs=0x\(String(bsMask, radix: 16)) prev=\(prevEsc)")
            }
        }

        // 3. All 65,536 x 2 = 131,072 inputs for prefixXorInString16
        for prevIn in [UInt64(0), ~UInt64(0)] {
            for quotes in UInt64(0)..<65_536 {
                var refMask: UInt64 = 0
                var inStr = (prevIn != 0)
                for bit in 0..<16 {
                    if ((quotes >> bit) & 1) != 0 {
                        inStr.toggle()
                    }
                    if inStr {
                        refMask |= (UInt64(1) << bit)
                    }
                }
                let got = Reader.prefixXorInString16(quotes, prevInString: prevIn)
                #expect(got == refMask, "prefixXorInString16 mismatch for q=0x\(String(quotes, radix: 16)) prev=\(prevIn)")
            }
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Small containers (<64B) and 64B->16B->scalar tail boundaries across lengths 0...140")
    func smallContainerAnd16ByteTailBoundaries() {
        var cases = 0

        // A. Exact buffer lengths 1...140 (payload lengths 0...140 inside `{...}` / `[...]`) with
        //    zero extra trailing padding so every length lands directly on 64B/16B/scalar boundaries!
        let tokens: [[UInt8]] = [
            Array(#""}""#.utf8),
            Array(#""\"]""#.utf8),
            Array(#""\\"}""#.utf8),
            Array(#""\\\"{""#.utf8),
            Array(#"{\"a\":1}"#.utf8),      // bare backslash outside string
            Array(#"[{"k":"\"}"}]"#.utf8),
        ]

        for totalLen in 2...140 {
            for openIsBrace in [true, false] {
                let openB: UInt8 = openIsBrace ? 0x7B : 0x5B
                let closeB: UInt8 = openIsBrace ? 0x7D : 0x5D

                // Plain container of exact length `totalLen` (no trailing slack)
                var plain = [UInt8](repeating: UInt8(ascii: "a"), count: totalLen)
                plain[0] = openB
                plain[totalLen - 1] = closeB
                #expect(runNewFastSkipContainer(plain, start: 0, maxDepth: 512) == referenceSkip2Byte(plain, start: 0, maxDepth: 512))
                cases += 1

                // Unterminated container of exact length `totalLen`
                plain[totalLen - 1] = UInt8(ascii: "x")
                #expect(runNewFastSkipContainer(plain, start: 0, maxDepth: 512) == .unexpectedEOF)
                cases += 1
            }

            // Place every tricky token across every feasible interior offset (0...(totalLen - token.count - 2))
            // for boundary-critical total lengths and stride offsets for all others.
            let isBoundaryLen = (totalLen <= 36) || (totalLen % 16 <= 2) || (totalLen % 16 >= 14)
            for token in tokens {
                let maxInterior = totalLen - token.count - 2
                guard maxInterior >= 0 else { continue }
                let step = isBoundaryLen ? 1 : 7
                var pos = 0
                while pos <= maxInterior {
                    var buf = [UInt8](repeating: UInt8(ascii: "p"), count: totalLen)
                    buf[0] = 0x7B
                    buf[totalLen - 1] = 0x7D
                    for k in 0..<token.count {
                        buf[1 + pos + k] = token[k]
                    }
                    let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
                    let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
                    let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)
                    #expect(got == ref2, "totalLen=\(totalLen) pos=\(pos): got=\(got) ref2=\(ref2)")
                    #expect(got == refOld, "totalLen=\(totalLen) pos=\(pos): got=\(got) old=\(refOld)")
                    cases += 1
                    pos += step
                }
            }
        }

        // B. Cross-transition carry stress: specifically force `prevInString` and `prevEscaped`
        //    to cross 64->16, 16->16, and 16->scalar boundaries with exact buffer end (no slack!).
        let transitionOffsets = [15, 16, 17, 31, 32, 33, 47, 48, 49, 63, 64, 65, 79, 80, 81, 95, 96, 97, 111, 112, 113, 127, 128, 129]
        for boundary in transitionOffsets {
            for bsLen in 0...5 {
                for tailLen in [0, 1, 2, 15, 16, 17, 31, 32, 33] {
                    // Place `bsLen` backslashes ending at `boundary`, immediately followed by `"}` + `"}`
                    let padLen = max(0, boundary - bsLen)
                    var buf: [UInt8] = [0x7B, 0x22]
                    buf.reserveCapacity(padLen + bsLen + tailLen + 8)
                    for _ in 0..<padLen { buf.append(UInt8(ascii: "s")) }
                    for _ in 0..<bsLen { buf.append(0x5C) }
                    buf.append(0x22)
                    buf.append(0x7D)
                    buf.append(0x22)
                    buf.append(0x7D)
                    for _ in 0..<tailLen { buf.append(UInt8(ascii: "t")) }

                    let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
                    let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
                    let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)
                    #expect(got == ref2, "transition boundary=\(boundary) bs=\(bsLen) tail=\(tailLen): got=\(got) ref2=\(ref2)")
                    #expect(got == refOld, "transition boundary=\(boundary) bs=\(bsLen) tail=\(tailLen): got=\(got) old=\(refOld)")
                    cases += 1
                }
            }
        }

        #expect(cases >= 15_000)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Backslash runs 0...10 before quote across 16/32/64-byte chunk boundaries")
    func backslashRunsAcrossChunkBoundaries() {
        var cases = 0
        let tailPaddings = [0, 1, 15, 16, 31, 32, 63, 64, 65]

        for openIsBrace in [true, false] {
            let openB: UInt8 = openIsBrace ? 0x7B : 0x5B
            let closeB: UInt8 = openIsBrace ? 0x7D : 0x5D

            for padLen in 0...132 {
                // Only run full tailPaddings on boundary-critical alignments to keep runtime crisp,
                // and [0, 64] on every single alignment 0...132.
                let isBoundary = (padLen % 16 >= 13 || padLen % 16 <= 2)
                let tails = isBoundary ? tailPaddings : [0, 64]

                for bsLen in 0...10 {
                    for tailLen in tails {
                        var buf: [UInt8] = []
                        buf.reserveCapacity(padLen + bsLen + tailLen + 16)
                        buf.append(openB)
                        buf.append(0x22) // open quote
                        for _ in 0..<padLen { buf.append(UInt8(ascii: "a")) }
                        for _ in 0..<bsLen { buf.append(0x5C) }
                        buf.append(0x22) // target quote
                        buf.append(closeB) // closes container iff bsLen is even!
                        buf.append(0x22) // closes string iff bsLen is odd!
                        buf.append(closeB) // closes container iff bsLen is odd!
                        for _ in 0..<tailLen { buf.append(UInt8(ascii: "z")) }

                        let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
                        let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
                        let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)

                        #expect(got == ref2, "Mismatch vs 2-byte ref (pad=\(padLen), bs=\(bsLen), tail=\(tailLen), open=\(openB)): got=\(got) ref=\(ref2)")
                        #expect(got == refOld, "Mismatch vs old ref (pad=\(padLen), bs=\(bsLen), tail=\(tailLen), open=\(openB)): got=\(got) old=\(refOld)")
                        cases += 1
                    }
                }
            }
        }
        #expect(cases >= 12_000)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Braces and brackets inside strings at chunk boundaries and after \\\" / \\\\\"")
    func bracesInsideStringsAtBoundaries() {
        var cases = 0
        let structuralBytes: [UInt8] = [0x7B, 0x7D, 0x5B, 0x5D]
        let prefixes: [[UInt8]] = [
            [],
            [0x5C, 0x22],             // \"
            [0x5C, 0x5C, 0x22],       // \\"  (closes string!)
            [0x5C, 0x5C, 0x5C, 0x22], // \\\" (stays in string!)
            [0x5C, 0x5C],             // \\
        ]

        for padLen in 0...132 {
            for pfx in prefixes {
                for sb in structuralBytes {
                    var buf: [UInt8] = [0x7B, 0x22]
                    for _ in 0..<padLen { buf.append(UInt8(ascii: "x")) }
                    buf.append(contentsOf: pfx)
                    buf.append(sb)
                    buf.append(contentsOf: Array(#"","ok":1}"#.utf8))
                    // Add 64B trailing slack so chunk loop always runs
                    for _ in 0..<64 { buf.append(UInt8(ascii: " ")) }

                    let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
                    let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
                    let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)

                    #expect(got == ref2, "pad=\(padLen) pfx=\(pfx) sb=\(sb): got=\(got) ref=\(ref2)")
                    #expect(got == refOld, "pad=\(padLen) pfx=\(pfx) sb=\(sb): got=\(got) old=\(refOld)")
                    cases += 1
                }
            }
        }
        #expect(cases >= 2_500)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Malformed \\u005\\\" cannot desync string boundary (intentional fix vs old skipUnicodeHexSequence)")
    func malformedUnicodeEscapeCannotDesync() {
        var cases = 0
        for padLen in 0...132 {
            var buf: [UInt8] = Array(#"{"a":""#.utf8)
            for _ in 0..<padLen { buf.append(UInt8(ascii: "p")) }
            buf.append(contentsOf: Array(#"\u005\"}still_inside","real":1}"#.utf8))
            for _ in 0..<64 { buf.append(UInt8(ascii: " ")) }

            let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
            let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
            let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)

            #expect(got == ref2, "pad=\(padLen): NEW must match 2-byte reference")
            if case .ok(let newEnd) = got, case .ok(let oldEnd) = refOld {
                #expect(oldEnd < newEnd, "Expected OLD skipUnicodeHexSequence to desync early on pad=\(padLen)")
            } else {
                Issue.record("Unexpected outcomes on malformed \\u005\\\": got=\(got) old=\(refOld)")
            }

            var buf2: [UInt8] = Array(#"{"a":""#.utf8)
            for _ in 0..<padLen { buf2.append(UInt8(ascii: "q")) }
            buf2.append(contentsOf: Array(#"\u00","b":1}"#.utf8))
            for _ in 0..<64 { buf2.append(UInt8(ascii: " ")) }

            let ref2b = referenceSkip2Byte(buf2, start: 0, maxDepth: 512)
            let refOldb = referenceSkipOld69342d7e(buf2, start: 0, maxDepth: 512)
            let gotb = runNewFastSkipContainer(buf2, start: 0, maxDepth: 512)
            #expect(gotb == ref2b, "pad=\(padLen): NEW must match 2-byte ref on \\u00\"")
            #expect(refOldb == .invalidUnicodeHex)

            cases += 2
        }
        #expect(cases >= 260)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Unterminated strings, bare backslashes outside strings, and every-byte truncations")
    func unterminatedBareBackslashesAndEveryByteTruncations() {
        var cases = 0

        // 1. Unterminated strings ending with 0..6 backslashes at alignments 0...132
        for padLen in 0...132 {
            for trailingBS in 0...6 {
                var buf: [UInt8] = [0x7B, 0x22]
                for _ in 0..<padLen { buf.append(UInt8(ascii: "a")) }
                for _ in 0..<trailingBS { buf.append(0x5C) }

                let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
                let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
                let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)
                #expect(got == .unexpectedEOF)
                #expect(got == ref2)
                #expect(got == refOld)
                cases += 1
            }
        }

        // 2. Bare backslashes OUTSIDE strings (adversarial guard test for `(bsMask & ~stringMask) != 0` in both 64B and 16B loops)
        let bareBSPatterns: [[UInt8]] = [
            Array(#"{\"a\":1}"#.utf8),
            Array(#"{\\"a":1}"#.utf8),
            Array(#"{a\"b":1}"#.utf8),
            Array(##"{"a":1}\""##.utf8),
            Array(#"{"a":1}\"}"#.utf8),
            Array(#"["x"\"y"]"#.utf8),
            Array(#"{"a":"ok"}\\"b":"c"}"#.utf8),
        ]
        for padLen in [0, 1, 14, 15, 16, 30, 31, 32, 60, 61, 62, 63, 64, 65, 127, 128] {
            for pat in bareBSPatterns {
                for tailSlack in [0, 16, 70] {
                    var buf: [UInt8] = [0x7B]
                    for _ in 0..<padLen { buf.append(0x20) }
                    buf.append(contentsOf: Array(#""k":"#.utf8))
                    buf.append(contentsOf: pat)
                    buf.append(0x7D)
                    for _ in 0..<tailSlack { buf.append(UInt8(ascii: " ")) }

                    let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: 512)
                    let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: 512)
                    let got = runNewFastSkipContainer(buf, start: 0, maxDepth: 512)
                    #expect(got == ref2, "bare BS pad=\(padLen) slack=\(tailSlack): got=\(got) ref2=\(ref2)")
                    #expect(got == refOld, "bare BS pad=\(padLen) slack=\(tailSlack): got=\(got) old=\(refOld)")
                    cases += 1
                }
            }
        }

        // 3. Truncate real Bluesky snippets at EVERY single byte offset 1...len
        for snippet in embeddedBlueskySnippets {
            for truncLen in 1...snippet.count {
                let slice = Array(snippet[0..<truncLen])
                let ref2 = referenceSkip2Byte(slice, start: 0, maxDepth: 512)
                let got = runNewFastSkipContainer(slice, start: 0, maxDepth: 512)
                #expect(got == ref2, "truncLen=\(truncLen)/\(snippet.count): got=\(got) ref2=\(ref2)")
                if !containsBackslashU(slice) {
                    let refOld = referenceSkipOld69342d7e(slice, start: 0, maxDepth: 512)
                    #expect(got == refOld, "truncLen=\(truncLen)/\(snippet.count): got=\(got) old=\(refOld)")
                }
                cases += 1
            }
        }
        #expect(cases >= 2_500)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Exact nesting depth boundaries 511, 512, 513, 1000 and 512-bit kindBits fidelity")
    func exactNestingDepthBoundaries() {
        var cases = 0
        let limits = [0, 1, 2, 63, 64, 65, 511, 512, 513, 1000]
        let depths = [1, 2, 63, 64, 65, 511, 512, 513, 520]

        var rng = Item5XorShift64(state: 0xDEADBEEF_512_513)

        for d in depths {
            for kindMode in 0..<3 { // 0 = all [, 1 = all {, 2 = random mix
                var opens: [UInt8] = []
                opens.reserveCapacity(d)
                for _ in 0..<d {
                    let isBrace: Bool
                    switch kindMode {
                    case 0: isBrace = false
                    case 1: isBrace = true
                    default: isBrace = rng.bool()
                    }
                    opens.append(isBrace ? 0x7B : 0x5B)
                }

                var validBuf: [UInt8] = []
                validBuf.reserveCapacity(d * 2 + 128)
                for ob in opens { validBuf.append(ob) }
                validBuf.append(contentsOf: Array(#""{{[[fake_inside_deep_string]]}}\"\\""#.utf8))
                for ob in opens.reversed() { validBuf.append(ob == 0x7B ? 0x7D : 0x5D) }
                for _ in 0..<64 { validBuf.append(UInt8(ascii: " ")) }

                for maxD in limits {
                    let ref2 = referenceSkip2Byte(validBuf, start: 0, maxDepth: maxD)
                    let refOld = referenceSkipOld69342d7e(validBuf, start: 0, maxDepth: maxD)
                    let got = runNewFastSkipContainer(validBuf, start: 0, maxDepth: maxD)
                    #expect(got == ref2, "depth=\(d) maxD=\(maxD) mode=\(kindMode): got=\(got) ref2=\(ref2)")
                    #expect(got == refOld, "depth=\(d) maxD=\(maxD) mode=\(kindMode): got=\(got) old=\(refOld)")

                    let effectiveLimit = min(maxD, 512)
                    if maxD <= 0 || d > effectiveLimit {
                        if case .tooDeep = got {} else {
                            Issue.record("Expected tooDeep for d=\(d), maxD=\(maxD), got \(got)")
                        }
                    } else {
                        if case .ok = got {} else {
                            Issue.record("Expected ok for d=\(d), maxD=\(maxD), got \(got)")
                        }
                    }
                    cases += 1
                }

                // Mismatched closer at innermost level (validates every bit word of kindBits!)
                if d <= 512 {
                    var badBuf = validBuf
                    let innerClosePos = d + #""{{[[fake_inside_deep_string]]}}\"\\""#.utf8.count
                    badBuf[innerClosePos] = (badBuf[innerClosePos] == 0x7D) ? 0x5D : 0x7D
                    let ref2 = referenceSkip2Byte(badBuf, start: 0, maxDepth: 512)
                    let refOld = referenceSkipOld69342d7e(badBuf, start: 0, maxDepth: 512)
                    let got = runNewFastSkipContainer(badBuf, start: 0, maxDepth: 512)
                    #expect(got == ref2, "mismatch at depth=\(d): got=\(got) ref2=\(ref2)")
                    #expect(got == refOld, "mismatch at depth=\(d): got=\(got) old=\(refOld)")
                    if case .mismatchedClose = got {} else {
                        Issue.record("Expected mismatchedClose at depth=\(d), got \(got)")
                    }
                    cases += 1
                }
            }
        }
        #expect(cases >= 250)
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("100,000+ seeded differential fuzz cases (random valid, adversarial mutated, and Bluesky slices)")
    func differentialFuzz100k() {
        var rng = Item5XorShift64(state: 0x17E5_FA57_5C19_2026)
        var totalCases = 0
        var comparedAgainstOld = 0

        // 1. 40,000 random valid nested JSON containers with random leading/trailing slack and offsets
        for _ in 0..<40_000 {
            let leadLen = rng.int(70)
            let trailLen = rng.int(80)
            let maxNest = 1 + rng.int(5)
            let container = generateRandomContainer(rng: &rng, maxNesting: maxNest)
            var buf: [UInt8] = []
            buf.reserveCapacity(leadLen + container.count + trailLen)
            for _ in 0..<leadLen { buf.append(UInt8(ascii: " ")) }
            buf.append(contentsOf: container)
            for _ in 0..<trailLen {
                let trailAlphabet: [UInt8] = [0x2C, 0x22, 0x7D, 0x5D, 0x7B, 0x5B, 0x3A, 0x20, UInt8(ascii: "a")]
                buf.append(trailAlphabet[rng.int(trailAlphabet.count)])
            }

            let maxD = rng.bool() ? 512 : (1 + rng.int(8))
            let ref2 = referenceSkip2Byte(buf, start: leadLen, maxDepth: maxD)
            let refOld = referenceSkipOld69342d7e(buf, start: leadLen, maxDepth: maxD)
            let got = runNewFastSkipContainer(buf, start: leadLen, maxDepth: maxD)
            #expect(got == ref2, "valid fuzz #\(totalCases): got=\(got) ref2=\(ref2)")
            #expect(got == refOld, "valid fuzz #\(totalCases): got=\(got) old=\(refOld)")
            totalCases += 1
            comparedAgainstOld += 1
        }

        // 2. 40,000 adversarial mutated containers (random edits, flips, insertions of \, ", {, }, [, ], u, truncations)
        let adversarialAlphabet: [UInt8] = [
            0x22, 0x5C, 0x7B, 0x7D, 0x5B, 0x5D, UInt8(ascii: "u"),
            0x2C, 0x3A, 0x20, 0x0A, 0x00, 0xFF, UInt8(ascii: "a"),
        ]
        for _ in 0..<40_000 {
            var buf: [UInt8]
            if rng.bool() {
                buf = generateRandomContainer(rng: &rng, maxNesting: 4, allowUnicodeU: true)
            } else {
                let len = 1 + rng.int(160)
                buf = [rng.bool() ? 0x7B : 0x5B]
                buf.reserveCapacity(len)
                for _ in 1..<len {
                    buf.append(adversarialAlphabet[rng.int(adversarialAlphabet.count)])
                }
            }
            let muts = 1 + rng.int(5)
            for _ in 0..<muts where buf.count > 1 {
                let kind = rng.int(4)
                let idx = 1 + rng.int(buf.count - 1)
                switch kind {
                case 0: // overwrite byte
                    buf[idx] = adversarialAlphabet[rng.int(adversarialAlphabet.count)]
                case 1: // insert byte
                    buf.insert(adversarialAlphabet[rng.int(adversarialAlphabet.count)], at: idx)
                case 2: // truncate
                    buf.removeSubrange(idx..<buf.count)
                default: // insert backslash run
                    let runLen = 1 + rng.int(6)
                    for _ in 0..<runLen { buf.insert(0x5C, at: idx) }
                }
            }

            let maxD = rng.int(10) == 0 ? rng.int(6) : 512
            let ref2 = referenceSkip2Byte(buf, start: 0, maxDepth: maxD)
            let got = runNewFastSkipContainer(buf, start: 0, maxDepth: maxD)
            #expect(got == ref2, "mutated fuzz #\(totalCases): got=\(got) ref2=\(ref2) len=\(buf.count)")
            if !containsBackslashU(buf) {
                let refOld = referenceSkipOld69342d7e(buf, start: 0, maxDepth: maxD)
                #expect(got == refOld, "mutated fuzz #\(totalCases) vs old: got=\(got) old=\(refOld)")
                comparedAgainstOld += 1
            }
            totalCases += 1
        }

        // 3. 25,000 real-world JSON slices & mutations (self-contained embedded Bluesky snippets,
        //    plus any optional JSON fixtures from SWIFT_SERIALIZATION_FUZZ_CORPUS_DIR).
        var corpus: [[UInt8]] = embeddedBlueskySnippets
        #if FOUNDATION_FRAMEWORK
        if let dirPath = ProcessInfo.processInfo.environment["SWIFT_SERIALIZATION_FUZZ_CORPUS_DIR"],
           let entries = try? FileManager.default.contentsOfDirectory(atPath: dirPath) {
            for name in entries.sorted() where name.hasSuffix(".json") {
                let url = URL(fileURLWithPath: dirPath).appendingPathComponent(name)
                if let data = try? Data(contentsOf: url), !data.isEmpty {
                    corpus.append(Array(data))
                }
            }
        }
        #endif
        var corpusWithStarts: [([UInt8], [Int])] = []
        for doc in corpus {
            var starts: [Int] = []
            for idx in 0..<doc.count where doc[idx] == 0x7B || doc[idx] == 0x5B {
                starts.append(idx)
            }
            if !starts.isEmpty {
                corpusWithStarts.append((doc, starts))
            }
        }

        for _ in 0..<25_000 {
            let docIdx = rng.int(corpusWithStarts.count)
            let (doc, starts) = corpusWithStarts[docIdx]
            let s = starts[rng.int(starts.count)]
            let winLen = min(doc.count - s, 16 + rng.int(600))
            var slice = Array(doc[s..<(s + winLen)])
            if rng.int(10) < 3 && slice.count > 2 {
                let pos = 1 + rng.int(slice.count - 1)
                slice[pos] = adversarialAlphabet[rng.int(adversarialAlphabet.count)]
            }

            let ref2 = referenceSkip2Byte(slice, start: 0, maxDepth: 512)
            let got = runNewFastSkipContainer(slice, start: 0, maxDepth: 512)
            #expect(got == ref2, "bsky fuzz #\(totalCases): got=\(got) ref2=\(ref2)")
            if !containsBackslashU(slice) {
                let refOld = referenceSkipOld69342d7e(slice, start: 0, maxDepth: 512)
                #expect(got == refOld, "bsky fuzz #\(totalCases) vs old: got=\(got) old=\(refOld)")
                comparedAgainstOld += 1
            }
            totalCases += 1
        }

        #expect(totalCases == 105_000)
        #expect(comparedAgainstOld >= 85_000)
    }
}
