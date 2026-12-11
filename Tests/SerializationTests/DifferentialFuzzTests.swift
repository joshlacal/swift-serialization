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

// Deterministic, seeded differential fuzzing of the JSON decoder and encoder.
//
// Oracles:
// - Integers: `T(String)`.
// - Floating point: `Double(String)` / `Float(String)`, bit-exact; inputs that overflow to infinity or
//   underflow to zero (when the literal is not a true zero) must throw.
// - Strings and structure: `StrictJSONReference`, a small hand-written RFC 8259 validator/decoder below.
//   `JSONSerialization` is deliberately NOT used as an accept/reject oracle: it tolerates invalid UTF-8
//   and trailing commas.
// - Raw-slice capture, skip-path, and `JSONPrimitive` must accept exactly when the reference accepts, and
//   captured bytes must equal the whitespace-trimmed input.

import Testing
// Full Foundation where it exists: String(format:) are not in FoundationEssentials,
// which is the module the other test files import on Linux.
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
import SIMDSerialization

// MARK: - Deterministic RNG

/// xorshift64 (same generator as the original out-of-tree fuzz harness).
private struct XorShift64: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}

private struct Fuzzer {
    var rng: XorShift64
    init(seed: UInt64) { rng = XorShift64(state: seed) }

    mutating func int(_ n: Int) -> Int { Int.random(in: 0..<n, using: &rng) }
    mutating func bool() -> Bool { int(2) == 0 }
    mutating func digits(_ n: Int, firstNonZero: Bool) -> String {
        var s = ""
        for i in 0..<n {
            let d = (i == 0 && firstNonZero) ? 1 + int(9) : int(10)
            s.append(Character(Unicode.Scalar(UInt8(48 + d))))
        }
        return s
    }
}

// MARK: - Strict reference validator

/// Minimal, obviously-correct RFC 8259 validator. Accepts exactly one value surrounded by optional
/// whitespace; rejects invalid UTF-8 (overlongs, encoded surrogates, > U+10FFFF), unescaped control
/// characters, lone surrogate escapes, trailing commas, and leading zeros. Like NewJSONDecoder's
/// default, it also rejects an object that repeats a key, comparing decoded keys as Swift strings.
private struct StrictJSONReference {
    let b: [UInt8]
    var i = 0
    var depth = 0
    /// When true, one trailing comma before a closing bracket or brace is accepted. This mirrors the
    /// documented grammar of NewJSONDecoder's typed decoding and skip paths (upstream swift-foundation
    /// compatibility, see ParserState.skipValue); raw-slice capture and the strict default reject it.
    var allowTrailingComma = false
    /// When true (the decoder's default), an object that repeats a key is rejected.
    var rejectDuplicateKeys = true

    init(_ bytes: [UInt8], allowTrailingComma: Bool = false, rejectDuplicateKeys: Bool = true) {
        b = bytes
        self.allowTrailingComma = allowTrailingComma
        self.rejectDuplicateKeys = rejectDuplicateKeys
    }

    static func accepts(_ bytes: [UInt8], allowTrailingComma: Bool = false, rejectDuplicateKeys: Bool = true) -> Bool {
        var v = StrictJSONReference(bytes, allowTrailingComma: allowTrailingComma, rejectDuplicateKeys: rejectDuplicateKeys)
        return v.document()
    }

    /// Decodes a top-level JSON string document to its UTF-8 content, or nil if rejected.
    static func decodeString(_ bytes: [UInt8]) -> [UInt8]? {
        var v = StrictJSONReference(bytes)
        v.ws()
        guard v.peek == 0x22, let s = v.string() else { return nil }
        v.ws()
        return v.i == bytes.count ? s : nil
    }

    var peek: UInt8? { i < b.count ? b[i] : nil }

    mutating func ws() {
        while let c = peek, c == 0x20 || c == 0x09 || c == 0x0A || c == 0x0D { i += 1 }
    }

    mutating func document() -> Bool {
        ws()
        guard value() else { return false }
        ws()
        return i == b.count
    }

    mutating func literal(_ s: String) -> Bool {
        let u = Array(s.utf8)
        guard i + u.count <= b.count, Array(b[i..<(i + u.count)]) == u else { return false }
        i += u.count
        return true
    }

    mutating func value() -> Bool {
        guard let c = peek else { return false }
        switch c {
        case 0x7B: return object()
        case 0x5B: return array()
        case 0x22: return string() != nil
        case 0x74: return literal("true")
        case 0x66: return literal("false")
        case 0x6E: return literal("null")
        case 0x2D, 0x30...0x39: return number()
        default: return false
        }
    }

    mutating func object() -> Bool {
        depth += 1
        defer { depth -= 1 }
        guard depth <= 512 else { return false }
        i += 1
        ws()
        if peek == 0x7D { i += 1; return true }
        var seenKeys = Set<String>()
        while true {
            ws()
            if allowTrailingComma && peek == 0x7D { i += 1; return true }
            guard peek == 0x22, let key = string() else { return false }
            if rejectDuplicateKeys {
                guard seenKeys.insert(String(decoding: key, as: UTF8.self)).inserted else { return false }
            }
            ws()
            guard peek == 0x3A else { return false }
            i += 1
            ws()
            guard value() else { return false }
            ws()
            if peek == 0x2C { i += 1; continue }
            if peek == 0x7D { i += 1; return true }
            return false
        }
    }

    mutating func array() -> Bool {
        depth += 1
        defer { depth -= 1 }
        guard depth <= 512 else { return false }
        i += 1
        ws()
        if peek == 0x5D { i += 1; return true }
        var first = true
        while true {
            ws()
            if !first && allowTrailingComma && peek == 0x5D { i += 1; return true }
            first = false
            guard value() else { return false }
            ws()
            if peek == 0x2C { i += 1; continue }
            if peek == 0x5D { i += 1; return true }
            return false
        }
    }

    mutating func number() -> Bool {
        if peek == 0x2D { i += 1 }
        guard let c = peek, c >= 0x30 && c <= 0x39 else { return false }
        if c == 0x30 {
            i += 1
        } else {
            while let d = peek, d >= 0x30 && d <= 0x39 { i += 1 }
        }
        if peek == 0x2E {
            i += 1
            guard let d = peek, d >= 0x30 && d <= 0x39 else { return false }
            while let d = peek, d >= 0x30 && d <= 0x39 { i += 1 }
        }
        if peek == 0x65 || peek == 0x45 {
            i += 1
            if peek == 0x2B || peek == 0x2D { i += 1 }
            guard let d = peek, d >= 0x30 && d <= 0x39 else { return false }
            while let d = peek, d >= 0x30 && d <= 0x39 { i += 1 }
        }
        return true
    }

    mutating func hex4() -> UInt32? {
        guard i + 4 <= b.count else { return nil }
        var v: UInt32 = 0
        for _ in 0..<4 {
            let c = b[i]
            let d: UInt32
            switch c {
            case 0x30...0x39: d = UInt32(c - 0x30)
            case 0x41...0x46: d = UInt32(c - 0x41 + 10)
            case 0x61...0x66: d = UInt32(c - 0x61 + 10)
            default: return nil
            }
            v = v << 4 | d
            i += 1
        }
        return v
    }

    /// Parses a string starting at the opening quote; returns decoded UTF-8 content.
    mutating func string() -> [UInt8]? {
        i += 1
        var out: [UInt8] = []
        while true {
            guard let c = peek else { return nil }
            switch c {
            case 0x22:
                i += 1
                return out
            case 0x5C:
                i += 1
                guard let e = peek else { return nil }
                i += 1
                switch e {
                case 0x22, 0x5C, 0x2F: out.append(e)
                case 0x62: out.append(0x08)
                case 0x66: out.append(0x0C)
                case 0x6E: out.append(0x0A)
                case 0x72: out.append(0x0D)
                case 0x74: out.append(0x09)
                case 0x75:
                    guard let u = hex4() else { return nil }
                    var scalar = u
                    if (0xD800...0xDBFF).contains(u) {
                        guard peek == 0x5C, i + 1 < b.count, b[i + 1] == 0x75 else { return nil }
                        i += 2
                        guard let lo = hex4(), (0xDC00...0xDFFF).contains(lo) else { return nil }
                        scalar = 0x10000 + ((u - 0xD800) << 10) + (lo - 0xDC00)
                    } else if (0xDC00...0xDFFF).contains(u) {
                        return nil
                    }
                    out.append(contentsOf: Array(String(Unicode.Scalar(scalar)!).utf8))
                default:
                    return nil
                }
            case 0x00..<0x20:
                return nil
            case 0x00..<0x80:
                out.append(c)
                i += 1
            default:
                guard let n = utf8Sequence() else { return nil }
                out.append(contentsOf: b[(i - n)..<i])
            }
        }
    }

    /// Validates one multi-byte UTF-8 sequence at `i` and advances past it; returns its length.
    mutating func utf8Sequence() -> Int? {
        let c0 = b[i]
        let n: Int
        var lo: UInt8 = 0x80, hi: UInt8 = 0xBF
        switch c0 {
        case 0xC2...0xDF: n = 2
        case 0xE0: n = 3; lo = 0xA0
        case 0xE1...0xEC, 0xEE...0xEF: n = 3
        case 0xED: n = 3; hi = 0x9F
        case 0xF0: n = 4; lo = 0x90
        case 0xF1...0xF3: n = 4
        case 0xF4: n = 4; hi = 0x8F
        default: return nil
        }
        guard i + n <= b.count else { return nil }
        guard b[i + 1] >= lo && b[i + 1] <= hi else { return nil }
        for k in 2..<max(2, n) where !(b[i + k] >= 0x80 && b[i + k] <= 0xBF) { return nil }
        i += n
        return n
    }
}

// MARK: - Probe types

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct RawCapture: JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> RawCapture {
        RawCapture(bytes: try decoder.decodeRawJSONBytes())
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct SkipAllFields: JSONDecodable {
    enum Field: JSONOptimizedCodingField {
        case unknown
        @_transparent var staticString: StaticString { "" }
        static func field(for key: UTF8Span) throws(CodingError.Decoding) -> Field { .unknown }
    }
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> SkipAllFields {
        try decoder.decodeStruct { s throws(CodingError.Decoding) in
            try s.decodeEachField { f throws(CodingError.Decoding) in
                _ = try f.decode(Field.self)
            } andValue: { _ throws(CodingError.Decoding) in }
            return SkipAllFields()
        }
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private func decodes<T: JSONDecodable>(
    _ type: T.Type, _ bytes: [UInt8], options: NewJSONDecoder.Options = .init()
) -> T? {
    try? NewJSONDecoder(options: options).decode(type, from: bytes.span.bytes)
}

private func show(_ b: [UInt8]) -> String {
    String(decoding: b, as: UTF8.self).debugDescription + " hex=" + b.prefix(80).map { String($0, radix: 16) }.joined(separator: " ")
}

private func trimmedJSONWhitespace(_ b: [UInt8]) -> [UInt8] {
    let isWS: (UInt8) -> Bool = { $0 == 0x20 || $0 == 0x09 || $0 == 0x0A || $0 == 0x0D }
    guard let first = b.firstIndex(where: { !isWS($0) }), let last = b.lastIndex(where: { !isWS($0) }) else { return [] }
    return Array(b[first...last])
}

/// Collects mismatches and reports at most a few samples per category, so a regression yields a readable failure.
private struct MismatchLog {
    var counts: [String: Int] = [:]
    var samples: [String: [String]] = [:]
    mutating func fail(_ category: String, _ sample: @autoclosure () -> String) {
        counts[category, default: 0] += 1
        if samples[category, default: []].count < 4 { samples[category, default: []].append(sample()) }
    }
    func check(sourceLocation: SourceLocation = #_sourceLocation) {
        for (k, v) in counts.sorted(by: { $0.key < $1.key }) {
            Issue.record("\(k): \(v) mismatches, e.g. \(samples[k]!.joined(separator: " | "))", sourceLocation: sourceLocation)
        }
    }
}

// MARK: - Tests

@Suite("Differential fuzz (seeded)")
struct DifferentialFuzzTests {
    static let iterations = 20_000

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func checkInt<T: FixedWidthInteger & JSONDecodable>(_ type: T.Type, _ s: String, padding: Int, log: inout MismatchLog) {
        if s.hasPrefix("-0") && !T.isSigned { return }
        let bytes = Array((s + String(repeating: " ", count: padding)).utf8)
        let expected = T(s)
        let actual = decodes(type, bytes)
        if actual != expected {
            log.fail("int-\(T.self)", "\(s) expected \(String(describing: expected)) got \(String(describing: actual))")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Integers across 8 widths match T(String)")
    func integers() {
        var f = Fuzzer(seed: 0x9E37_79B9_7F4A_7C15)
        var log = MismatchLog()
        let edges = [
            "9223372036854775807", "9223372036854775808", "-9223372036854775808", "-9223372036854775809",
            "18446744073709551615", "18446744073709551616", "99999999999999999999", "100000000000000000000",
            "12345678", "1234567812345678", "12345678123456789", "123456781234567812", "1234567812345678123",
            "12345678123456781234", "-12345678123456781234", "0", "-0", "127", "128", "-128", "-129", "255", "256",
            "2147483647", "2147483648", "-2147483648", "-2147483649",
            "170141183460469231731687303715884105727", "170141183460469231731687303715884105728",
            "-170141183460469231731687303715884105728", "-170141183460469231731687303715884105729",
            "340282366920938463463374607431768211455", "340282366920938463463374607431768211456",
        ]
        for i in 0..<Self.iterations {
            let s = i < edges.count ? edges[i]
                : (f.int(3) == 0 ? "-" : "") + (f.int(20) == 0 ? "0" : f.digits(1 + f.int(41), firstNonZero: true))
            let pad = f.int(2) * f.int(12)
            checkInt(Int64.self, s, padding: pad, log: &log)
            checkInt(UInt64.self, s, padding: pad, log: &log)
            checkInt(Int.self, s, padding: pad, log: &log)
            checkInt(Int32.self, s, padding: pad, log: &log)
            checkInt(UInt8.self, s, padding: pad, log: &log)
            checkInt(Int128.self, s, padding: pad, log: &log)
            checkInt(UInt128.self, s, padding: pad, log: &log)
            checkInt(Int8.self, s, padding: pad, log: &log)
        }
        log.check()
    }

    private static func genNumber(_ f: inout Fuzzer) -> String {
        switch f.int(7) {
        case 0: return "\(Double(bitPattern: f.rng.next()))"
        case 1: return String(format: "%.17g", Double(bitPattern: f.rng.next()))
        case 2: return String(format: "%.\(f.int(60))e", Double(bitPattern: f.rng.next()))
        case 3:
            // Perturb a long expansion near the value (hits truncated / near-halfway paths).
            let d = Double(bitPattern: f.rng.next())
            var s = Array(String(format: "%.\(17 + f.int(30))e", d))
            if let e = s.firstIndex(of: "e"), e > 3 {
                let i = e - 1 - f.int(min(3, e - 2))
                if s[i].isNumber { s[i] = Character(Unicode.Scalar(UInt8(48 + f.int(10)))) }
            }
            return String(s)
        case 4:
            let d = Double.random(in: -1e6...1e6, using: &f.rng)
            return String(format: "%.\(f.int(25))f", d)
        case 5: return "\(Float(bitPattern: UInt32(truncatingIfNeeded: f.rng.next())))"
        default:
            var s = f.bool() ? "-" : ""
            s += f.int(4) == 0 ? "0" : f.digits(1 + f.int(25), firstNonZero: true)
            if f.int(3) != 0 { s += "." + f.digits(1 + f.int(30), firstNonZero: false) }
            if f.bool() { s += (f.bool() ? "e" : "E") + ["", "+", "-"][f.int(3)] + String(f.int(360)) }
            return s
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Double/Float are bit-exact with Double(String)/Float(String); overflow and underflow throw")
    func floatingPoint() {
        var f = Fuzzer(seed: 0xD1B5_4A32_D192_ED03)
        var log = MismatchLog()
        var checked = 0
        for _ in 0..<Self.iterations {
            let s = Self.genNumber(&f)
            // Skip nan/inf spellings and anything else outside the JSON number grammar.
            guard StrictJSONReference.accepts(Array(s.utf8)), s.first != " " else { continue }
            checked += 1
            let bytes = Array((s + String(repeating: " ", count: f.int(3))).utf8)
            let mantissa = s.split(whereSeparator: { $0 == "e" || $0 == "E" })[0]
            let trueZero = !mantissa.contains(where: { $0 >= "1" && $0 <= "9" })

            let ed = Double(s)!
            let ad = decodes(Double.self, bytes)
            if ed.isFinite && (ed != 0 || trueZero) {
                if ad?.bitPattern != ed.bitPattern { log.fail("double", "\(s) expected \(ed) got \(String(describing: ad))") }
            } else if let ad {
                log.fail("double-should-throw", "\(s) got \(ad)")
            }
            let ef = Float(s)!
            let af = decodes(Float.self, bytes)
            if ef.isFinite && (ef != 0 || trueZero) {
                if af?.bitPattern != ef.bitPattern { log.fail("float", "\(s) expected \(ef) got \(String(describing: af))") }
            } else if let af {
                log.fail("float-should-throw", "\(s) got \(af)")
            }
        }
        #expect(checked > Self.iterations / 2)
        log.check()
    }

    static let fragments: [[UInt8]] = [
        Array("a".utf8), Array("b".utf8), Array(" ".utf8), Array("abcdefgh".utf8), Array("/".utf8), Array("{".utf8),
        Array("}".utf8), Array("[".utf8), Array("]".utf8), Array(":".utf8), Array(",".utf8),
        Array(#"\""#.utf8), Array(#"\\"#.utf8), Array(#"\/"#.utf8), Array(#"\n"#.utf8), Array(#"\t"#.utf8),
        Array(#"\b"#.utf8), Array(#"\f"#.utf8), Array(#"\r"#.utf8),
        Array(#"é"#.utf8), Array(#"\u0000"#.utf8), Array(#"🚀"#.utf8), Array(#"\ud83d"#.utf8),
        Array(#"\udc00"#.utf8), Array(#"\uD83Dx"#.utf8), Array(#"\uD83D\n"#.utf8), Array(#"\uD83DA"#.utf8),
        Array(#"\x"#.utf8), Array(#"\u12G4"#.utf8), Array(#"\u12"#.utf8), Array(#"\"#.utf8),
        [0x01], [0x1F], [0x0A], [0x09], [0x7F], [0x00],
        Array("é".utf8), Array("🚀".utf8), Array("日本".utf8), [0xFF], [0xC3], [0xE2, 0x82], [0xF0, 0x9F, 0x9A], [0x80],
        [0xC0, 0x80], [0xED, 0xA0, 0x80], [0xF4, 0x90, 0x80, 0x80], [0xE0, 0x80, 0x80], [0xEF, 0xBF, 0xBF],
        Array("\"".utf8),
    ]

    /// Bodies straddle SIMD block boundaries (16/32/64) and mix escapes, controls, and (in)valid UTF-8.
    private static func genStringBody(_ f: inout Fuzzer) -> [UInt8] {
        var out: [UInt8] = []
        let target = [0, 1, 7, 14, 15, 16, 17, 30, 31, 32, 33, 47, 48, 49, 63, 64, 65, 100][f.int(18)] + f.int(3)
        let exotic = f.int(4) // 0: pure ASCII letters
        while out.count < target {
            if exotic == 0 || f.int(6) != 0 {
                out.append(UInt8(97 + f.int(26)))
            } else {
                out += fragments[f.int(fragments.count)]
            }
        }
        return out
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Strings: decode, raw-slice, skip, and key paths agree with the strict reference")
    func strings() {
        var f = Fuzzer(seed: 0x2545_F491_4F6C_DD1D)
        var log = MismatchLog()
        for _ in 0..<Self.iterations {
            let body = Self.genStringBody(&f)
            let quoted = [0x22] + body + [0x22]
            let doc = [UInt8](repeating: 0x20, count: f.int(20)) + quoted + [UInt8](repeating: 0x0A, count: f.int(3))
            let expected = StrictJSONReference.decodeString(doc)

            let actual = decodes(String.self, doc)
            if (actual != nil) != (expected != nil) {
                log.fail("string-accept(new=\(actual != nil))", show(doc))
            } else if let actual, let expected, Array(actual.utf8) != expected {
                log.fail("string-value", "\(show(doc)) got \(actual.debugDescription)")
            }

            let raw = decodes(RawCapture.self, doc)
            if (raw != nil) != (expected != nil) { log.fail("rawslice-accept(raw=\(raw != nil))", show(doc)) }
            if let raw, raw.bytes != quoted { log.fail("rawslice-bytes", show(doc)) }

            let wrapped = Array(#"{"k":"#.utf8) + doc + Array("}".utf8)
            let skipped = decodes(SkipAllFields.self, wrapped)
            if (skipped != nil) != (raw != nil) { log.fail("skip-vs-raw(skip=\(skipped != nil))", show(wrapped)) }

            let primitive = decodes(JSONPrimitive.self, doc)
            if (primitive != nil) != (raw != nil) { log.fail("primitive-vs-raw(prim=\(primitive != nil))", show(doc)) }

            let keyed = Array("{".utf8) + quoted + Array(":1}".utf8)
            let keyedExpected = StrictJSONReference.accepts(keyed)
            let keyedPrimitive = decodes(JSONPrimitive.self, keyed)
            if (keyedPrimitive != nil) != keyedExpected { log.fail("key-accept(prim=\(keyedPrimitive != nil))", show(keyed)) }
        }
        log.check()
    }

    private static func genValue(_ f: inout Fuzzer, depth: Int) -> String {
        func ws(_ f: inout Fuzzer) -> String { ["", "", "", " ", "\n", "  \t", "\n                    ", "\r\n"][f.int(8)] }
        switch f.int(depth > 4 ? 6 : 9) {
        case 0: return "null"
        case 1: return f.bool() ? "true" : "false"
        case 2: return String(Int.random(in: -100_000...100_000, using: &f.rng))
        case 3: return String(format: "%.3f", Double.random(in: -1000...1000, using: &f.rng))
        case 4, 5:
            let body = genStringBody(&f).filter { $0 >= 0x20 && $0 < 0x7F && $0 != 0x22 && $0 != 0x5C }
            return "\"" + String(decoding: body, as: UTF8.self) + (f.int(5) == 0 ? #"\"éé🚀"# : "") + "\""
        case 6, 7:
            let n = f.int(5)
            var members: [String] = []
            for i in 0..<n {
                let key = ["k", "$type", "key\(i)", #"a\"b"#, "longer_key_name_over_16_bytes"][f.int(5)]
                let w1 = ws(&f), w2 = ws(&f)
                members.append("\"\(key)\"" + w1 + ":" + w2 + genValue(&f, depth: depth + 1))
            }
            let sep = ws(&f) + "," + ws(&f)
            return "{" + ws(&f) + members.joined(separator: sep) + ws(&f) + "}"
        default:
            let n = f.int(5)
            var elements: [String] = []
            for _ in 0..<n { elements.append(genValue(&f, depth: depth + 1)) }
            let sep = ws(&f) + "," + ws(&f)
            return "[" + ws(&f) + elements.joined(separator: sep) + ws(&f) + "]"
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Mutated documents: primitive, raw-slice, and skip paths agree with the strict reference")
    func structure() {
        var f = Fuzzer(seed: 0x5851_F42D_4C95_7F2D)
        var log = MismatchLog()
        let mutationBytes: [UInt8] = Array("{}[],:\"\\ 0-.e1tfn\n".utf8) + [0x01, 0xFF, 0xC3]
        var tolerantOnly = 0
        var duplicateOnly = 0
        for _ in 0..<Self.iterations {
            var doc = Array(Self.genValue(&f, depth: 0).utf8)
            let mutations = [0, 0, 1, 1, 2, 3][f.int(6)]
            for _ in 0..<mutations where !doc.isEmpty {
                let i = f.int(doc.count)
                switch f.int(4) {
                case 0: doc.remove(at: i)
                case 1: doc.insert(mutationBytes[f.int(mutationBytes.count)], at: i)
                case 2: doc[i] = mutationBytes[f.int(mutationBytes.count)]
                default: doc.removeSubrange(i..<min(doc.count, i + 1 + f.int(6)))
                }
            }
            let expected = StrictJSONReference.accepts(doc)

            let raw = decodes(RawCapture.self, doc)
            if (raw != nil) != expected { log.fail("rawslice-accept(raw=\(raw != nil))", show(doc)) }
            if let raw, raw.bytes != trimmedJSONWhitespace(doc) { log.fail("rawslice-bytes", show(doc)) }

            // Typed and skip paths accept one trailing comma by design (see ParserState.skipValue); apart from
            // that they must agree with raw-slice capture exactly.
            let tolerant = StrictJSONReference.accepts(doc, allowTrailingComma: true)
            // Counted without duplicate rejection: the generator reuses a few keys, so most documents that
            // differ only by a trailing comma also repeat a key and are refused for that.
            if StrictJSONReference.accepts(doc, allowTrailingComma: true, rejectDuplicateKeys: false)
                != StrictJSONReference.accepts(doc, rejectDuplicateKeys: false) { tolerantOnly += 1 }
            let primitive = decodes(JSONPrimitive.self, doc)
            if (primitive != nil) != tolerant { log.fail("primitive-accept(prim=\(primitive != nil),raw=\(raw != nil))", show(doc)) }

            let wrapped = Array(#"{"k":"#.utf8) + doc + Array(#","z":1}"#.utf8)
            let skipped = decodes(SkipAllFields.self, wrapped)
            if (skipped != nil) != StrictJSONReference.accepts(wrapped, allowTrailingComma: true) { log.fail("skip-accept(skip=\(skipped != nil))", show(wrapped)) }

            // With duplicate rejection turned off, the decoder agrees with a reference that allows repeated keys.
            let permissive = StrictJSONReference.accepts(doc, allowTrailingComma: true, rejectDuplicateKeys: false)
            if permissive != tolerant { duplicateOnly += 1 }
            let firstWins = decodes(JSONPrimitive.self, doc, options: .init(rejectsDuplicateKeys: false))
            if (firstWins != nil) != permissive { log.fail("first-wins-accept(prim=\(firstWins != nil))", show(doc)) }
        }
        // Positive control: the corpus does exercise the trailing-comma divergence.
        #expect(tolerantOnly > 0)
        // Positive control: the corpus does repeat keys, so the duplicate check is exercised.
        #expect(duplicateOnly > 0)
        log.check()
    }

    // MARK: Encoder round trip

    static let roundTripPool: [Unicode.Scalar] = {
        var pool: [Unicode.Scalar] = (0x00...0x1F).map { Unicode.Scalar(UInt8($0)) }
        pool += ["\"", "\\", "/", "\u{7F}", " ", "a", "Z", "0", "é", "ß", "日", "本", "🚀", "😀", "\u{2028}", "\u{2029}",
                 "\u{FEFF}", "\u{FFFD}", "\u{FFFF}", "\u{10FFFF}", "\u{0800}", "\u{07FF}", "\u{E000}"]
        return pool
    }()

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Encoder round trip: random strings encode -> decode to identity for both slash settings")
    func encoderRoundTrip() throws {
        var f = Fuzzer(seed: 0xA076_1D64_78BD_642F)
        var log = MismatchLog()
        let decoder = NewJSONDecoder()
        let encoders = [
            (NewJSONEncoder(options: .init(withoutEscapingSlashes: false)), false),
            (NewJSONEncoder(options: .init(withoutEscapingSlashes: true)), true),
        ]
        for _ in 0..<Self.iterations {
            let length = f.int(131)
            var scalars = String.UnicodeScalarView()
            let asciiHeavy = f.bool()
            for _ in 0..<length {
                if asciiHeavy && f.int(4) != 0 {
                    scalars.append(Unicode.Scalar(UInt8(0x20 + f.int(0x5F))))
                } else {
                    scalars.append(Self.roundTripPool[f.int(Self.roundTripPool.count)])
                }
            }
            let string = String(scalars)
            for (encoder, withoutEscapingSlashes) in encoders {
                let bytes: [UInt8] = try encoder.encode(string) { raw in raw.withUnsafeBytes { Array($0) } }
                if !StrictJSONReference.accepts(bytes) {
                    log.fail("encoded-not-strict-json(noSlash=\(withoutEscapingSlashes))", show(bytes))
                    continue
                }
                if !withoutEscapingSlashes, zip(bytes, bytes.dropFirst()).contains(where: { $0.1 == 0x2F && $0.0 != 0x5C }) {
                    log.fail("unescaped-slash", show(bytes))
                }
                let decoded = try? decoder.decode(String.self, from: bytes.span.bytes)
                if decoded != string || decoded.map({ Array($0.utf8) }) != Array(string.utf8) {
                    log.fail("round-trip(noSlash=\(withoutEscapingSlashes))", "\(string.debugDescription) -> \(show(bytes))")
                }
            }
        }
        log.check()
    }
}
