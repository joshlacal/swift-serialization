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


import Builtin

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
@frozen
public struct Exclusive<T: ~Copyable>: ~Copyable {
    @usableFromInline
    let value: T

  @_alwaysEmitIntoClient
  @_transparent
  public init(_ value: consuming T) {
      self.value = consume value
  }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Exclusive where T: ~Copyable {
    // NOTE: `@_transparent` would be preferable, but crashed the compiler when tried. Open question:
    // retry on a newer toolchain.
@_alwaysEmitIntoClient
    public consuming func take() -> T {
        value
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Exclusive where T: Copyable {
    @_alwaysEmitIntoClient
    @_transparent
    public borrowing func copy() -> T {
        value
    }
}

@available(macOS 26, iOS 26, tvOS 26, watchOS 26, visionOS 26, *)
extension Optional where Wrapped: ~Copyable {
    @_alwaysEmitIntoClient
    public consuming func exclusive() -> Exclusive<Wrapped>? {
        _consumingMap { Exclusive($0) }
    }
}
