# Swift Serialization (SIMD fork)

`swift-serialization-simd` is a fork of [`swiftlang/swift-serialization`](https://github.com/swiftlang/swift-serialization), based on upstream commit `d8815e97`. Its module is named `SIMDSerialization` (upstream names it `NewCodable`). It follows the upstream public API, with a few additions, and adds JSON decoding and encoding performance work, a CBOR and DAG-CBOR encoder and decoder, input-safety fixes, and a few behavior changes that are listed under [Fork Notes](#fork-notes). It is not an official Swift project release; for the upstream package, its documentation and its issue tracker, use the link above.

Swift Serialization is a cross-platform Swift package for decoding and encoding directly to and from Swift values. It's designed as an alternative to `Codable` with an emphasis on Embedded Swift support, enhanced performance, and adoption of modern Swift features like noncopyable types, spans, and typed throws.


## Getting Started

Add this fork as a dependency of your package. It is pre-1.0, so a minor release can change the API; require one minor series: Use `0.2.1` or later: `0.2.0` does not compile on Linux.

```swift
dependencies: [
    .package(
        url: "https://github.com/joshlacal/swift-serialization-simd.git",
        .upToNextMinor(from: "0.2.1")
    )
]
```

Then add the library to the target that needs it:

```swift
.target(
    name: "MyTarget",
    dependencies: [
        .product(name: "SIMDSerialization", package: "swift-serialization-simd")
    ]
)
```

Releases up to `0.1.x` named the module and the product `NewCodable`, as upstream does. From `0.2.0` both are `SIMDSerialization`: when you move to `0.2.0`, change the product name, every `import NewCodable`, and any name qualified with `NewCodable.`.

### Swift Versions

| Swift Serialization | Minimum Swift |
| ------------------- | ------------- |
| `0.0.x`             | 6.4           |
| `0.1.x`             | 6.4           |
| `0.2.x`             | 6.4           |

## Compared to Codable

- **Performance.** Encoding and decoding allocate far less and run substantially faster than Foundation's `JSONEncoder` and `JSONDecoder` on the benchmarks in [`Benchmarks/`](Benchmarks).
- **Incremental adoption.** A type can conform to `Codable` and to Swift Serialization's protocols at the same time, so existing code keeps working while you migrate.
- **Embedded Swift.** Coders are generic, not existential containers, which is part of what makes Embedded Swift support possible.
- **Typed throws.** Decoding and encoding throw `CodingError.Decoding` and `CodingError.Encoding`, not an untyped `Error`.
- **Spans instead of `Data`.** Input and output use `RawSpan` and `UTF8Span`, so the library doesn't depend on a byte container type from Foundation.
-  **Macros derive conformances.** Conformances come from macros, not from compiler synthesis.

Swift Serialization is pre-1.0 and requires Swift 6.4, and a deployment target of 27 on Apple platforms. It doesn't provide conformances for Foundation types such as `Date`, `Data` and `URL`; those will come from Foundation.

## Feature Overview

### Encode and Decode with Macros
(*Note: The exact macro design is provisional and likely to evolve over time.)*

Annotate a type with `@CommonCodable` to derive both serialization and deserialization implementations. `@CommonEncodable` and `@CommonDecodable` derive each direction on its own.

```swift
import SIMDSerialization

@CommonCodable
struct Person {
    let name: String
    let age: Int
}

let encoder = NewJSONEncoder()
let bytes: [UInt8] = try encoder.encode(Person(name: "Alice", age: 30)) { span in
    span.withUnsafeBytes { Array($0) }
}
// {"name":"Alice","age":30}

let person = try NewJSONDecoder().decode(Person.self, from: bytes.span.bytes)
```

Encoding hands you the output as a `RawSpan` inside a closure, and decoding reads from a `RawSpan`, so no particular byte container is required.

### Customize Keys and Defaults

```swift
@CommonCodable
struct Post {
    let title: String
    @CodingKey("date_published") let publishDate: String
    @CodableDefault(0) let likes: Int
    let rating: Double?
}
```

### Custom Conformances

For full control, conform a type to `CommonEncodable` and `CommonDecodable` yourself. This color is written as a `#RRGGBB` string, and decoding rejects anything else:

```swift
struct RGBColor {
    var red: UInt8
    var green: UInt8
    var blue: UInt8
}

extension RGBColor: CommonEncodable {
    func encode(to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        func hex(_ value: UInt8) -> String {
            let digits = String(value, radix: 16, uppercase: true)
            return digits.count == 1 ? "0" + digits : digits
        }
        try encoder.encodeString("#" + hex(red) + hex(green) + hex(blue))
    }
}

extension RGBColor: CommonDecodable {
    static func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> RGBColor {
        let string = try decoder.decode(String.self)
        guard string.utf8.count == 7, string.first == "#", let value = UInt32(string.dropFirst(), radix: 16) else {
            throw CodingError.dataCorrupted(debugDescription: "Expected a color in #RRGGBB format, found \(string)")
        }
        return RGBColor(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }
}
```

### Coding Strategies

A coding strategy changes how one property is represented, without changing its type's own conformance. That makes strategies the way to customize types you don't own, or to represent the same type differently in different places. Apply one with `@CodableBy`, or with `@EncodableBy` or `@DecodableBy` for a single direction.

Swift Serialization includes strategies such as `.losslessStringConversion`, which represents a value as a string, and combinators like `.array(_:)` and `.dictionary(key:value:)` that apply a strategy to each element. You can also write your own by conforming to `CommonCodingStrategy`. `Duration` has no conformance of its own, so this strategy encodes it as fractional seconds:

```swift
struct SecondsStrategy: CommonCodingStrategy {
    func encode(_ value: borrowing Duration, to encoder: inout some CommonEncoder & ~Copyable & ~Escapable) throws(CodingError.Encoding) {
        let parts = value.components
        try encoder.encode(Double(parts.seconds) + Double(parts.attoseconds) / 1e18)
    }

    func decode(from decoder: inout some (CommonDecoder & ~Escapable)) throws(CodingError.Decoding) -> Duration {
        .seconds(try decoder.decode(Double.self))
    }
}

@CommonCodable
struct Request {
    let theme: RGBColor
    @CodableBy(.losslessStringConversion) let id: UInt64
    @CodableBy(SecondsStrategy()) let timeout: Duration
}
// {"theme":"#FF8000","id":"12345678901234567890","timeout":2.5}
```

### Format-Specific Conformances

`@CommonCodable` conformances work with any supported format. If a type is intended for a specific format and needs improved performance and/or features that only one format has, macros like `@JSONCodable`, `@JSONEncodable` and `@JSONDecodable` derive conformances that are specific to JSON, such as access to a number's exact JSON representation.
Support for other formats is planned, but other packages are welcome to independently iimplement their own protocols and macros in the same manner as this package's JSON support.

### Cross-Platform Support

Swift Serialization targets the following platforms:

- Darwin (macOS, iOS, tvOS, watchOS, visionOS)
- Linux
- Windows
- Android
- WebAssembly (WASI)
- [Embedded Swift](https://github.com/swiftlang/swift-evolution/blob/main/visions/embedded-swift.md)

## Fork Notes

### What This Fork Changes

- **Faster container skipping.** `fastSkipValue` and `fastSkipContainer` scan 64 bytes (16 on the fallback path) at a time without branching on each byte, which speeds up skipping unknown or unwanted fields.
- **A concrete decoder entry point.** `JSONDecodable` has a requirement that takes `JSONParserDecoder` directly, with a default implementation, so a model defined in another module can be decoded without going through the unspecialized generic `decode(from:)`.
- **Decoder and encoder hot paths.** Integer and floating-point parsing in the decoder and number formatting in the encoder have shorter fast paths.
- **Input safety.** Input-reachable traps in the parser, the primitive decoder and the encoder are replaced with thrown errors; recursion depth is bounded on every container path; floating-point fallback parsing no longer depends on the process locale.
- **Raw JSON.** Raw JSON encoding is split into unchecked and validated APIs.
- **Duplicate object keys.** Dictionary decoding keeps the first occurrence of a duplicate key; see below.
- **CBOR and DAG-CBOR (from `0.2.0`).** `NewCBOREncoder`, `NewCBORDecoder` and the `@CBORCodable`, `@CBOREncodable` and `@CBORDecodable` macros read and write CBOR under one of two profiles: general RFC 8949, or strict DAG-CBOR (shortest-form integers and lengths, no indefinite lengths, map keys in canonical order, tag 42 links only, no floats unless enabled, and then finite 64-bit floats only). `NewCBORDecoder.validateDAGCBOR` checks one item without decoding it. Under the DAG-CBOR profile a map with two keys that are canonically equivalent Unicode strings is rejected, which is stricter than the DAG-CBOR specification, and the CID inside a tag 42 link is left for the decoding type to check. These APIs need macOS 26, iOS 26, tvOS 26, watchOS 26 or visionOS 26.

### Duplicate Object Keys

This fork (based on upstream `swiftlang/swift-serialization` commit `d8815e97`) standardizes `[Key: Value]` dictionary decoding on **first-occurrence-wins**:

- **Dictionary decoding (`[Key: Value]`):** `NewJSONDecoder` / `JSONParserDecoder` fast paths, `JSONPrimitiveDecoder`, `CommonDecoder`'s default dictionary implementation, `DictionaryCodingStrategy`, and `AdaptorDecoder` bridging (`JSONPrimitive.makeDictionary` and `CommonCodablePrimitive.makeDictionary`) all keep the **first occurrence** of a duplicate key (including a leading `null` for optional values) while still validating subsequent duplicate entries (`JSONDecodable`, `CommonDecodable`, and `DictionaryCodingStrategy` decode and validate every duplicate value; `AdaptorDecoder` syntactically validates every entry before `makeDictionary` keeps the first occurrence). This matches Swift Foundation's `JSONDecoder` and preserves Petrel's iOS 18↔26 backend parity contract.
- **Intentional deviation from upstream (`d8815e97`):** Pristine upstream `swiftlang/swift-serialization` (`d8815e97`) used last-occurrence-wins (`result[key] = value`) on `JSONParserDecoder` fast paths, `CommonDecoder`'s default dictionary decode, `DictionaryCodingStrategy`, and `CommonCodablePrimitive.makeDictionary`, whereas `JSONPrimitiveDecoder` and `JSONPrimitive.makeDictionary` kept the first occurrence.
- **Struct / field-iteration loops (`decodeEachField`, `decodeEachKeyAndValue`, `decodeEachKey`):** `NewJSONDecoder` (`JSONParserDecoder`) yields every key-value pair in wire order without deduplicating, so struct and custom decoders decide their own duplicate policy (first-wins, last-wins, or rejection). (`peekField` matches the first occurrence; `JSONPrimitiveDecoder.StructDecoder` collapses duplicate keys to the first occurrence when building its internal `OrderedDictionary`, while `JSONPrimitive` itself preserves all wire pairs.)

## Benchmarks

Benchmarks live in the separate `Benchmarks` package, which uses [package-benchmark](https://github.com/ordo-one/benchmark):

```sh
cd Benchmarks
swift package benchmark
```

## Documentation

The API documentation is built with DocC and published for the upstream package on the [Swift Package Index](https://swiftpackageindex.com/swiftlang/swift-serialization). To preview this fork's documentation locally:

```sh
swift package --disable-sandbox preview-documentation --target SIMDSerialization
```

## Contributing to Swift Serialization

Swift Serialization is part of the Swift project. Please read [CONTRIBUTING.md](CONTRIBUTING.md) before opening a pull request, and use the [Swift Forums](https://forums.swift.org) to discuss design changes.

## Code of Conduct

Like all Swift.org projects, Swift Serialization follows the [Swift.org Code of Conduct](https://www.swift.org/code-of-conduct/).

## Contact Information

Questions and feedback are welcome on the [Swift Forums](https://forums.swift.org). Report bugs and request features through GitHub issues.

## License

Licensed under Apache License v2.0 with Runtime Library Exception. See [LICENSE.txt](LICENSE.txt).
