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

import Testing
import Dispatch
// Full Foundation where it exists: this file uses APIs that FoundationEssentials, the module
// the other test files import on Linux, does not have.
#if canImport(Foundation)
import Foundation
#elseif canImport(FoundationEssentials)
import FoundationEssentials
#endif
import SIMDSerialization

// Regression coverage for JSONParserDecoder.JSONParserStringByteIterator.finish():
// when a bytes visitor stops early on a base64 string, finish() skips to the closing
// quote. For an unterminated string it used to spin forever at EOF; it now throws.
//
// NOTE: only early stops on a 4-character base64 boundary are exercised here. Stops
// mid-quantum, or an unterminated string hit inside next(), still reach fatalError in
// JSONBase64ByteIterator (Sources/Serialization/SharedTypes.swift), which this lane
// does not own.

/// Reads at most `limit` decoded bytes, then returns, leaving the decoder to drain the rest.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct PrefixBytesVisitor: DecodingBytesVisitor {
    typealias DecodedValue = [UInt8]
    let limit: Int
    func visitBytes(_ span: RawSpan) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        var i = 0
        while i < min(limit, span.byteCount) {
            out.append(span.unsafeLoad(fromByteOffset: i, as: UInt8.self))
            i += 1
        }
        return out
    }
    @_lifetime(iterator: copy iterator)
    func visitBytes(_ iterator: inout some (DecodingBytesIterator & ~Copyable & ~Escapable)) throws(CodingError.Decoding) -> [UInt8] {
        var out: [UInt8] = []
        while out.count < limit, let byte = try iterator.next() {
            out.append(byte)
        }
        return out
    }
    func visitBytes(_ array: [UInt8]) throws(CodingError.Decoding) -> [UInt8] { Array(array.prefix(limit)) }
}

/// Decodes only the first three bytes (exactly one base64 quantum) of a byte string.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
private struct FirstThreeBytes: JSONDecodable {
    let bytes: [UInt8]
    static func decode(from decoder: inout some JSONDecoderProtocol & ~Escapable) throws(CodingError.Decoding) -> FirstThreeBytes {
        FirstThreeBytes(bytes: try decoder.decodeBytes(visitor: PrefixBytesVisitor(limit: 3)))
    }
}

private final class OutcomeBox: @unchecked Sendable {
    // Written on the worker before `signal()`, read on the test thread after a successful `wait`.
    var outcome: String?
}

@Suite("String byte iterator: early-stop finish()")
struct StringBytesFinishTests {
    /// Runs the decode on a worker thread so that a regression to the old infinite loop
    /// fails the test after `seconds` instead of hanging the whole run.
    /// Returns "ok:<bytes>", "decodingError", "otherError", or nil on timeout.
    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    private func decodeWithDeadline<T: JSONDecodable & SendableMetatype>(
        _: T.Type, _ json: String, seconds: Int = 10, describe: @escaping @Sendable (T) -> String
    ) -> String? {
        let box = OutcomeBox()
        let done = DispatchSemaphore(value: 0)
        DispatchQueue.global().async {
            do {
                let value = try NewJSONDecoder().decode(T.self, from: Data(json.utf8).bytes)
                box.outcome = "ok:" + describe(value)
            } catch {
                box.outcome = "decodingError"
            }
            done.signal()
        }
        guard done.wait(timeout: .now() + .seconds(seconds)) == .success else { return nil }
        return box.outcome
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Unterminated base64 string after an early stop throws instead of hanging")
    func unterminatedStringAfterEarlyStop() {
        // "QUJDREVG" is base64 for "ABCDEF". The visitor stops after "QUJD" (one quantum),
        // so finish() must scan the rest of the string, and runs into EOF.
        for json in [#""QUJDREVG"#, #""QUJDRE"#, #""QUJD"#, #"  "QUJDREVGR0hJ"#] {
            let outcome = decodeWithDeadline(FirstThreeBytes.self, json) { "\($0.bytes)" }
            #expect(outcome != nil, "decode of \(json) hung (finish() looping at EOF)")
            #expect(outcome == "decodingError", "\(json)")
        }
    }

    @available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
    @Test("Terminated base64 string: early stop skips to the close quote (positive control)")
    func terminatedStringAfterEarlyStop() throws {
        let decode = { (json: String) in
            self.decodeWithDeadline(FirstThreeBytes.self, json) { "\($0.bytes)" }
        }
        // Early stop: only "ABC" read, "REVG" skipped by finish().
        #expect(decode(#""QUJDREVG""#) == "ok:[65, 66, 67]")
        // Exactly one quantum: the visitor's 4th char read is the last; finish() sees the quote.
        #expect(decode(#""QUJD""#) == "ok:[65, 66, 67]")
        // Padding-only remainder is skipped as well.
        #expect(decode(#""QUJDRA==""#) == "ok:[65, 66, 67]")

        // The reader must end up just past the close quote, so following members decode.
        let array = try NewJSONDecoder().decode([FirstThreeBytes].self, from: Data(#"["QUJDREVG", "WFla"]"#.utf8).bytes)
        #expect(array.map(\.bytes) == [[65, 66, 67], [88, 89, 90]])
        let dict = try NewJSONDecoder().decode([String: FirstThreeBytes].self, from: Data(#"{"a":"QUJDREVG","b":"WFla"}"#.utf8).bytes)
        #expect(dict["a"]?.bytes == [65, 66, 67])
        #expect(dict["b"]?.bytes == [88, 89, 90])
    }
}
