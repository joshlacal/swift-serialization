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
import Foundation
import SIMDSerialization

// Each benchmark has a variant per implementation:
//   old    - Foundation's JSONEncoder/JSONDecoder with Codable (the baseline)
//   new    - NewJSONEncoder/NewJSONDecoder via JSONEncodable/JSONDecodable
//   common - NewJSONEncoder/NewJSONDecoder via CommonEncodable/CommonDecodable
//
// To compare against the old numbers, use `swift package benchmark baseline compare`.

private let jsonBoolType: Any.Type = type(of: NSNumber(value: true))

private func firstJSONDifference(_ lhs: Any, _ rhs: Any, path: String = "$") -> String? {
    if lhs is NSNull || rhs is NSNull {
        return (lhs is NSNull && rhs is NSNull) ? nil : "\(path): null mismatch (\(type(of: lhs)) vs \(type(of: rhs)))"
    }
    if let lNum = lhs as? NSNumber, let rNum = rhs as? NSNumber {
        let lIsBool = type(of: lNum) == jsonBoolType
        let rIsBool = type(of: rNum) == jsonBoolType
        if lIsBool != rIsBool {
            return "\(path): bool/number type mismatch (\(lNum) vs \(rNum))"
        }
        if lIsBool {
            return lNum.boolValue == rNum.boolValue ? nil : "\(path): bool mismatch (\(lNum.boolValue) vs \(rNum.boolValue))"
        }
        return lNum.isEqual(rNum) ? nil : "\(path): number mismatch (\(lNum) vs \(rNum))"
    }
    if let lStr = lhs as? String, let rStr = rhs as? String {
        return lStr == rStr ? nil : "\(path): string mismatch"
    }
    if let lArr = lhs as? [Any], let rArr = rhs as? [Any] {
        guard lArr.count == rArr.count else {
            return "\(path): array count mismatch (\(lArr.count) vs \(rArr.count))"
        }
        for i in 0..<lArr.count {
            if let diff = firstJSONDifference(lArr[i], rArr[i], path: "\(path)[\(i)]") {
                return diff
            }
        }
        return nil
    }
    if let lDict = lhs as? [String: Any], let rDict = rhs as? [String: Any] {
        if lDict.count != rDict.count {
            let lKeys = Set(lDict.keys)
            let rKeys = Set(rDict.keys)
            let onlyL = lKeys.subtracting(rKeys).sorted()
            let onlyR = rKeys.subtracting(lKeys).sorted()
            return "\(path): object key-count mismatch (\(lDict.count) vs \(rDict.count); onlyLHS=\(onlyL), onlyRHS=\(onlyR))"
        }
        for (key, lVal) in lDict {
            guard let rVal = rDict[key] else {
                return "\(path): missing key \"\(key)\" in RHS"
            }
            if let diff = firstJSONDifference(lVal, rVal, path: "\(path).\(key)") {
                return diff
            }
        }
        return nil
    }
    return "\(path): JSON value type mismatch (\(type(of: lhs)) vs \(type(of: rhs)))"
}

private func assertJSONSemanticallyEqual(_ lhs: Data, _ rhs: Data, context: String) {
    let lObj = try! JSONSerialization.jsonObject(with: lhs, options: [.fragmentsAllowed])
    let rObj = try! JSONSerialization.jsonObject(with: rhs, options: [.fragmentsAllowed])
    if let diff = firstJSONDifference(lObj, rObj) {
        preconditionFailure("\(context): JSON mismatch at \(diff)")
    }
}

private func verifyIntStringCase<T: FixedWidthInteger>(_ type: T.Type, jsonStringLiteral: String, expectedString: String) {
    let data = Data(jsonStringLiteral.utf8)
    let expected = T(expectedString)

    let foundationResult = (try? JSONDecoder().decode(IntString<T>.self, from: data))?.integer
    let jsonResult = (try? (NewJSONDecoder() as any JSONTopLevelDecoder).decode(IntString<T>.self, from: data))?.integer
    let commonResult = (try? (NewJSONDecoder() as any CommonTopLevelDecoder).decode(IntString<T>.self, from: data))?.integer

    precondition(
        foundationResult == expected,
        "IntString<\(T.self)> Foundation mismatch for \(jsonStringLiteral): got \(String(describing: foundationResult)), expected \(String(describing: expected))"
    )
    precondition(
        jsonResult == expected,
        "IntString<\(T.self)> JSONDecodable mismatch for \(jsonStringLiteral): got \(String(describing: jsonResult)), expected \(String(describing: expected))"
    )
    precondition(
        commonResult == expected,
        "IntString<\(T.self)> CommonDecodable mismatch for \(jsonStringLiteral): got \(String(describing: commonResult)), expected \(String(describing: expected))"
    )
}

private func verifyIntStringStrictParity() {
    let cases: [(json: String, raw: String)] = [
        ("\"0\"", "0"),
        ("\"42\"", "42"),
        ("\"+42\"", "+42"),
        ("\"-0\"", "-0"),
        ("\"007\"", "007"),
        ("\"\\u0034\\u0032\"", "42"),
        ("\"4294967295\"", "4294967295"),
        ("\"4294967296\"", "4294967296"),
        ("\"9223372036854775807\"", "9223372036854775807"),
        ("\"9223372036854775808\"", "9223372036854775808"),
        ("\"-9223372036854775808\"", "-9223372036854775808"),
        ("\"-9223372036854775809\"", "-9223372036854775809"),
        ("\"18446744073709551615\"", "18446744073709551615"),
        ("\"18446744073709551616\"", "18446744073709551616"),
        ("\"\"", ""),
        ("\" \"", " "),
        ("\" 123\"", " 123"),
        ("\"123 \"", "123 "),
        ("\"123abc\"", "123abc"),
        ("\"12.3\"", "12.3"),
        ("\"1_000\"", "1_000"),
        ("\"+\"", "+"),
        ("\"-\"", "-"),
        ("\"++1\"", "++1"),
        ("\"--1\"", "--1"),
        ("\"-1\"", "-1"),
    ]
    for c in cases {
        verifyIntStringCase(UInt32.self, jsonStringLiteral: c.json, expectedString: c.raw)
        verifyIntStringCase(UInt64.self, jsonStringLiteral: c.json, expectedString: c.raw)
        verifyIntStringCase(Int64.self, jsonStringLiteral: c.json, expectedString: c.raw)
    }
}

private func registerDecode<T: Codable & Equatable & JSONDecodable & CommonDecodable>(
    _ name: String, _ type: T.Type, data: Data
) {
    // Pre-timing equivalence check (outside timed loops): all 3 decoders must produce identical models.
    let oldDecoded = try! JSONDecoder().decode(T.self, from: data)
    let newDecoded = try! (NewJSONDecoder() as any JSONTopLevelDecoder).decode(T.self, from: data)
    let commonDecoded = try! (NewJSONDecoder() as any CommonTopLevelDecoder).decode(T.self, from: data)
    precondition(oldDecoded == newDecoded, "\(name)-decode parity failure: Foundation != NewJSONDecoder(JSONDecodable)")
    precondition(oldDecoded == commonDecoded, "\(name)-decode parity failure: Foundation != NewJSONDecoder(CommonDecodable)")

    Benchmark("\(name)-decode-old", configuration: .standard) { benchmark in
        let decoder = JSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! decoder.decode(T.self, from: data))
        }
    }
    Benchmark("\(name)-decode-new", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! (decoder as any JSONTopLevelDecoder).decode(T.self, from: data))
        }
    }
    Benchmark("\(name)-decode-common-new", configuration: .standard) { benchmark in
        let decoder = NewJSONDecoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! (decoder as any CommonTopLevelDecoder).decode(T.self, from: data))
        }
    }
}

private func registerEncode<T: Codable & Equatable & JSONDecodable & JSONEncodable & CommonEncodable>(
    _ name: String, _ type: T.Type, data: Data
) {
    let value = try! JSONDecoder().decode(T.self, from: data)

    // Pre-timing equivalence check (outside timed loops): all 3 encoders must emit semantically
    // identical JSON trees (same key sets, no extraneous nulls) and round-trip identically.
    let oldEncoded = try! JSONEncoder().encode(value)
    let newEncoded = try! (NewJSONEncoder() as any JSONTopLevelEncoder).encode(value)
    let commonEncoded = try! (NewJSONEncoder() as any CommonTopLevelEncoder).encode(value)
    assertJSONSemanticallyEqual(oldEncoded, newEncoded, context: "\(name)-encode old vs new")
    assertJSONSemanticallyEqual(oldEncoded, commonEncoded, context: "\(name)-encode old vs common")
    assertJSONSemanticallyEqual(newEncoded, commonEncoded, context: "\(name)-encode new vs common")
    precondition(
        newEncoded.count == commonEncoded.count,
        "\(name)-encode byte-count mismatch: JSONEncodable (\(newEncoded.count) B) != CommonEncodable (\(commonEncoded.count) B)"
    )
    precondition(
        try! JSONDecoder().decode(T.self, from: newEncoded) == value,
        "\(name)-encode round-trip failure: JSONEncodable output did not decode back to original value"
    )
    precondition(
        try! JSONDecoder().decode(T.self, from: commonEncoded) == value,
        "\(name)-encode round-trip failure: CommonEncodable output did not decode back to original value"
    )

    Benchmark("\(name)-encode-old", configuration: .standard) { benchmark in
        let encoder = JSONEncoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! encoder.encode(value))
        }
    }
    Benchmark("\(name)-encode-new", configuration: .standard) { benchmark in
        let encoder = NewJSONEncoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! (encoder as any JSONTopLevelEncoder).encode(value))
        }
    }
    Benchmark("\(name)-encode-common-new", configuration: .standard) { benchmark in
        let encoder = NewJSONEncoder()
        for _ in benchmark.scaledIterations {
            blackHole(try! (encoder as any CommonTopLevelEncoder).encode(value))
        }
    }
}

let benchmarks = {
    verifyIntStringStrictParity()

    let catalogCheck = try! JSONDecoder().decode(Catalog.self, from: catalogData)
    let nonNilTopicIDs = catalogCheck.events.values.filter { $0.topicIDs != nil }.count
    precondition(
        catalogCheck.events.count == 184 && nonNilTopicIDs == 184,
        "Catalog CodingKeys regression: expected 184/184 events with topicIDs, got \(nonNilTopicIDs)/\(catalogCheck.events.count)"
    )

    registerDecode("twitter", Twitter.self, data: twitterData)
    registerEncode("twitter", Twitter.self, data: twitterData)
    registerDecode("canada", CoordinateFormat.self, data: canadaData)
    registerEncode("canada", CoordinateFormat.self, data: canadaData)
    registerDecode("catalog", Catalog.self, data: catalogData)
    registerEncode("catalog", Catalog.self, data: catalogData)

    registerMatrixBenchmarks()
}
