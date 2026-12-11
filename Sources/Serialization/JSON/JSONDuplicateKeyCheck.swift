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

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension NewJSONDecoder {
    /// Throws `dataCorrupted` when any object in `bytes` repeats a key
    /// (``Options/rejectsDuplicateKeys``).
    ///
    /// This runs as its own pass before the parser, so every object is checked whichever decode
    /// path later reads it, including objects that a struct decoder skips. The pass only looks
    /// for repeated keys: malformed input that it cannot follow ends the pass without an error,
    /// and the parser that runs next reports it. Containers deeper than `maximumDepth` also end
    /// the pass, because the parser refuses them.
    ///
    /// - Parameter byteOffsetBias: Added to the reported byte offset, so that a check on the
    ///   `assumesTopLevelDictionary` wrapper (which starts with an added `{`) reports offsets in
    ///   the caller's input.
    @usableFromInline
    @inline(never)
    @_optimize(size)
    internal static func _checkNoDuplicateKeys(
        _ bytes: RawSpan,
        maximumDepth: Int,
        byteOffsetBias: Int = 0
    ) throws(CodingError.Decoding) {
        var scanner = _JSONDuplicateKeyScanner(maximumDepth: maximumDepth)
        guard let duplicate = scanner.scan(bytes) else {
            return
        }
        throw CodingError.dataCorrupted(
            at: duplicate.path,
            debugDescription: "Duplicate key \"\(duplicate.key)\" in JSON object",
            sourceLocation: CodingError._Decoding.SourceLocation(byteOffset: max(0, duplicate.byteOffset &+ byteOffsetBias))
        )
    }
}

/// Finds the first repeated key in any JSON object of a document without recursion.
@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
internal struct _JSONDuplicateKeyScanner {
    /// A key's bytes between its quotes.
    struct Key {
        /// Offset of the first byte after the opening quote.
        var start: Int
        /// Offset of the closing quote.
        var end: Int
        /// `true` when the key has no escape and no byte above 0x7F, so two such keys are equal
        /// exactly when their bytes are.
        var isPlainASCII: Bool
    }

    /// One open array or object.
    struct Frame {
        var isObject: Bool
        /// Index in `keys` of this object's first key; for an array, the count of `keys` when
        /// it opened.
        var firstKey: Int
        /// For an object: whether the next string at this level is a key.
        var expectsKey: Bool
        /// For an array: index of the current element.
        var index: Int
        /// Decoded keys, built once an object holds more than `pairwiseLimit` keys so that the
        /// check stays linear for large objects.
        var keySet: Set<String>?
    }

    struct Duplicate {
        var key: String
        var byteOffset: Int
        var path: CodingPath
    }

    /// Objects with at most this many keys are checked pair by pair.
    static var pairwiseLimit: Int { 16 }

    let maximumDepth: Int
    /// The keys of every open object, outermost first.
    var keys: [Key] = []
    var frames: [Frame] = []

    init(maximumDepth: Int) {
        self.maximumDepth = maximumDepth
    }

    mutating func scan(_ bytes: RawSpan) -> Duplicate? {
        let count = bytes.byteCount
        var i = 0
        while i < count {
            let byte = bytes._loadByteUnchecked(i)
            switch byte {
            case UInt8(ascii: "\""):
                let start = i &+ 1
                var j = start
                var isPlainASCII = true
                var closed = false
                while j < count {
                    let c = bytes._loadByteUnchecked(j)
                    if c == UInt8(ascii: "\"") {
                        closed = true
                        break
                    }
                    if c == UInt8(ascii: "\\") {
                        isPlainASCII = false
                        j &+= 2
                        continue
                    }
                    if c >= 0x80 {
                        isPlainASCII = false
                    }
                    j &+= 1
                }
                guard closed else {
                    return nil
                }
                let top = frames.count &- 1
                if top >= 0 && frames[top].isObject && frames[top].expectsKey {
                    frames[top].expectsKey = false
                    let key = Key(start: start, end: j, isPlainASCII: isPlainASCII)
                    if let duplicate = record(key, inFrame: top, bytes) {
                        return duplicate
                    }
                }
                i = j &+ 1
            case UInt8(ascii: "{"), UInt8(ascii: "["):
                guard frames.count < maximumDepth else {
                    return nil
                }
                frames.append(Frame(
                    isObject: byte == UInt8(ascii: "{"),
                    firstKey: keys.count,
                    expectsKey: true,
                    index: 0,
                    keySet: nil
                ))
                i &+= 1
            case UInt8(ascii: "}"), UInt8(ascii: "]"):
                guard let closing = frames.popLast() else {
                    return nil
                }
                if keys.count > closing.firstKey {
                    keys.removeLast(keys.count &- closing.firstKey)
                }
                i &+= 1
            case UInt8(ascii: ","):
                let top = frames.count &- 1
                if top >= 0 {
                    if frames[top].isObject {
                        frames[top].expectsKey = true
                    } else {
                        frames[top].index &+= 1
                    }
                }
                i &+= 1
            default:
                i &+= 1
            }
        }
        return nil
    }

    /// Adds `key` to the object at `frames[frame]`, or returns the duplicate it repeats.
    mutating func record(_ key: Key, inFrame frame: Int, _ bytes: RawSpan) -> Duplicate? {
        let first = frames[frame].firstKey
        if frames[frame].keySet == nil {
            let existing = keys.count &- first
            if existing < Self.pairwiseLimit {
                var k = first
                while k < keys.count {
                    if Self.sameKey(keys[k], key, bytes) {
                        return duplicate(key, bytes)
                    }
                    k &+= 1
                }
                keys.append(key)
                return nil
            }
            var set = Set<String>(minimumCapacity: existing &* 2)
            var k = first
            while k < keys.count {
                set.insert(Self.decodedKey(keys[k], bytes))
                k &+= 1
            }
            frames[frame].keySet = set
        }
        let decoded = Self.decodedKey(key, bytes)
        if !frames[frame].keySet!.insert(decoded).inserted {
            return duplicate(key, bytes)
        }
        keys.append(key)
        return nil
    }

    /// Builds the report for a repeated `key` in the innermost open object.
    func duplicate(_ key: Key, _ bytes: RawSpan) -> Duplicate {
        var components: [CodingPath.Component] = []
        var f = 0
        while f < frames.count {
            let frame = frames[f]
            if frame.isObject {
                if f == frames.count &- 1 {
                    components.append(.stringKey(Self.decodedKey(key, bytes)))
                } else {
                    // The key whose value holds the next open container is the last key this
                    // object recorded before that container opened.
                    let lastKey = frames[f &+ 1].firstKey &- 1
                    if lastKey >= frame.firstKey {
                        components.append(.stringKey(Self.decodedKey(keys[lastKey], bytes)))
                    }
                }
            } else {
                components.append(.index(frame.index))
            }
            f &+= 1
        }
        return Duplicate(
            key: Self.decodedKey(key, bytes),
            byteOffset: key.start &- 1,
            path: CodingPath(components)
        )
    }

    static func sameKey(_ a: Key, _ b: Key, _ bytes: RawSpan) -> Bool {
        if a.isPlainASCII && b.isPlainASCII {
            let length = a.end &- a.start
            guard length == b.end &- b.start else {
                return false
            }
            var k = 0
            while k < length {
                if bytes._loadByteUnchecked(a.start &+ k) != bytes._loadByteUnchecked(b.start &+ k) {
                    return false
                }
                k &+= 1
            }
            return true
        }
        return decodedKey(a, bytes) == decodedKey(b, bytes)
    }

    /// The key's text with JSON escapes decoded. Escapes the parser would refuse are kept as
    /// written, and an unpaired surrogate becomes U+FFFD; the parser refuses such documents
    /// anyway, so the value only has to be deterministic.
    static func decodedKey(_ key: Key, _ bytes: RawSpan) -> String {
        var out: [UInt8] = []
        out.reserveCapacity(key.end &- key.start)
        var i = key.start
        while i < key.end {
            let byte = bytes._loadByteUnchecked(i)
            guard byte == UInt8(ascii: "\\") && i &+ 1 < key.end else {
                out.append(byte)
                i &+= 1
                continue
            }
            let escape = bytes._loadByteUnchecked(i &+ 1)
            i &+= 2
            switch escape {
            case UInt8(ascii: "b"): out.append(0x08)
            case UInt8(ascii: "f"): out.append(0x0C)
            case UInt8(ascii: "n"): out.append(0x0A)
            case UInt8(ascii: "r"): out.append(0x0D)
            case UInt8(ascii: "t"): out.append(0x09)
            case UInt8(ascii: "u"):
                guard let unit = hex4(bytes, at: i, end: key.end) else {
                    out.append(byte)
                    out.append(escape)
                    continue
                }
                i &+= 4
                var value = UInt32(unit)
                if UTF16.isLeadSurrogate(unit),
                   i &+ 6 <= key.end,
                   bytes._loadByteUnchecked(i) == UInt8(ascii: "\\"),
                   bytes._loadByteUnchecked(i &+ 1) == UInt8(ascii: "u"),
                   let trail = hex4(bytes, at: i &+ 2, end: key.end),
                   UTF16.isTrailSurrogate(trail) {
                    value = 0x10000 &+ ((UInt32(unit) &- 0xD800) &<< 10) &+ (UInt32(trail) &- 0xDC00)
                    i &+= 6
                }
                let scalar = Unicode.Scalar(value) ?? "\u{FFFD}"
                UTF8.encode(scalar) { out.append($0) }
            default:
                // `\"`, `\\`, `\/`, and escapes the parser refuses.
                out.append(escape)
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    static func hex4(_ bytes: RawSpan, at offset: Int, end: Int) -> UInt16? {
        guard offset &+ 4 <= end else {
            return nil
        }
        var value: UInt16 = 0
        var k = 0
        while k < 4 {
            let c = bytes._loadByteUnchecked(offset &+ k)
            let digit: UInt8
            switch c {
            case UInt8(ascii: "0")...UInt8(ascii: "9"): digit = c &- UInt8(ascii: "0")
            case UInt8(ascii: "a")...UInt8(ascii: "f"): digit = c &- UInt8(ascii: "a") &+ 10
            case UInt8(ascii: "A")...UInt8(ascii: "F"): digit = c &- UInt8(ascii: "A") &+ 10
            default: return nil
            }
            value = (value &<< 4) | UInt16(digit)
            k &+= 1
        }
        return value
    }
}
