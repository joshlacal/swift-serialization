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

import Benchmark
import BasicContainers
import Foundation
import SIMDSerialization

// A 32x32 matrix of 0/1 values, used to compare array-decoding strategies.
private let matrixData = Data("""
[
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,
0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,
0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,
0,0,0,0,0,0,0,0,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,1,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,1,1,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,1,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,
0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0
]
""".utf8)

private struct SequenceEachArray: JSONDecodable {
    let array: [UInt8]

    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        var res = [UInt8]()
        try decoder.decodeArray { seqDecoder throws(CodingError.Decoding) in
            try seqDecoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
                res.append(try elementDecoder.decode(UInt8.self))
            }
        }
        return .init(array: res)
    }
}

private struct SequenceEachUniqueArray: JSONDecodable & ~Copyable {
    let array: UniqueArray<UInt8>

    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        var res = UniqueArray<UInt8>()
        try decoder.decodeArray { seqDecoder throws(CodingError.Decoding) in
            try seqDecoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
                res.append(try elementDecoder.decode(UInt8.self))
            }
        }
        return .init(array: res)
    }
}

private struct SequenceInlineArray: JSONDecodable & ~Copyable {
    let array: InlineArray<1024, UInt8>

    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        let res = try decoder.decode(InlineArray<1024, UInt8>.self)
        return .init(array: res)
    }
}

private struct SequenceEachInlineArray: JSONDecodable & ~Copyable {
    let array: InlineArray<1024, UInt8>

    static func decode<D: JSONDecoderProtocol & ~Escapable>(from decoder: inout D) throws(CodingError.Decoding) -> Self {
        let res = try InlineArray<1024, UInt8> { span throws(CodingError.Decoding) in
            try decoder.decodeArray { seqDecoder throws(CodingError.Decoding) in
                try seqDecoder.decodeEachElement { elementDecoder throws(CodingError.Decoding) in
                    span.append(try elementDecoder.decode(UInt8.self))
                }
            }
        }
        return .init(array: res)
    }
}

func registerMatrixBenchmarks() {
    // Pre-timing equivalence check (outside timed loops): all 6 matrix decoders must produce identical elements.
    let oldMatrix = try! JSONDecoder().decode([UInt8].self, from: matrixData)
    let newDecoder = NewJSONDecoder()
    let newArray = try! newDecoder.decode([UInt8].self, from: matrixData)
    let seqEach = try! newDecoder.decode(SequenceEachArray.self, from: matrixData).array
    let seqUnique = try! newDecoder.decode(SequenceEachUniqueArray.self, from: matrixData)
    let seqInline = try! newDecoder.decode(SequenceInlineArray.self, from: matrixData)
    let seqEachInline = try! newDecoder.decode(SequenceEachInlineArray.self, from: matrixData)

    precondition(oldMatrix.count == 1024, "matrix fixture count mismatch: \(oldMatrix.count)")
    precondition(oldMatrix == newArray, "matrix-decode parity failure: Foundation != [UInt8]")
    precondition(oldMatrix == seqEach, "matrix-decode parity failure: Foundation != SequenceEachArray")
    precondition(seqUnique.array.count == oldMatrix.count, "matrix-decode parity failure: SequenceEachUniqueArray count")
    for i in 0..<oldMatrix.count {
        precondition(seqUnique.array[i] == oldMatrix[i], "matrix-decode parity failure: SequenceEachUniqueArray[\(i)]")
        precondition(seqInline.array[i] == oldMatrix[i], "matrix-decode parity failure: SequenceInlineArray[\(i)]")
        precondition(seqEachInline.array[i] == oldMatrix[i], "matrix-decode parity failure: SequenceEachInlineArray[\(i)]")
    }

    Benchmark("matrix-decode-old", configuration: .standard) { benchmark in
        let decoder = JSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! decoder.decode([UInt8].self, from: matrixData))
        }
    }
    Benchmark("matrix-decode-new-array", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! decoder.decode([UInt8].self, from: matrixData))
        }
    }
    Benchmark("matrix-decode-new-sequence-each", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! decoder.decode(SequenceEachArray.self, from: matrixData))
        }
    }
    Benchmark("matrix-decode-new-sequence-each-unique", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHoleNoncopyable(try! decoder.decode(SequenceEachUniqueArray.self, from: matrixData))
        }
    }
    Benchmark("matrix-decode-new-sequence-inline", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHoleNoncopyable(try! decoder.decode(SequenceInlineArray.self, from: matrixData))
        }
    }
    Benchmark("matrix-decode-new-sequence-each-inline", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHoleNoncopyable(try! decoder.decode(SequenceEachInlineArray.self, from: matrixData))
        }
    }
}
