import Foundation

// MARK: - Compile-Time Macro Strategies

public enum DirectJSONKeyStrategy: Sendable {
    case useDefaultKeys
    case snakeCase
    case kebabCase
    case screamingSnakeCase
    case pascalCase
}

public enum DirectJSONUnknownKeysStrategy: Sendable {
    case ignore
    case reject
}

public enum DirectJSONDateStrategy: Sendable {
    case iso8601
    case secondsSince1970
    case millisecondsSince1970
}

public enum DirectJSONDataStrategy: Sendable {
    case base64
}

// MARK: - Macro Declarations

@attached(extension, conformances: DirectJSONDecodable, DirectJSONEncodable, names: arbitrary)
public macro DirectJSON(
    keys: DirectJSONKeyStrategy = .useDefaultKeys,
    unknownKeys: DirectJSONUnknownKeysStrategy = .ignore
) = #externalMacro(module: "DirectJSONMacros", type: "DirectJSONMacro")

@attached(extension, conformances: DirectJSONDecodable, names: arbitrary)
public macro DirectJSONDecodable(
    keys: DirectJSONKeyStrategy = .useDefaultKeys,
    unknownKeys: DirectJSONUnknownKeysStrategy = .ignore
) = #externalMacro(module: "DirectJSONMacros", type: "DirectJSONDecodableMacro")

@attached(extension, conformances: DirectJSONEncodable, names: arbitrary)
public macro DirectJSONEncodable(
    keys: DirectJSONKeyStrategy = .useDefaultKeys
) = #externalMacro(module: "DirectJSONMacros", type: "DirectJSONEncodableMacro")

@attached(extension, conformances: DirectJSONViewDecodable, names: arbitrary)
public macro DirectJSONView(
    keys: DirectJSONKeyStrategy = .useDefaultKeys,
    unknownKeys: DirectJSONUnknownKeysStrategy = .ignore
) = #externalMacro(module: "DirectJSONMacros", type: "DirectJSONViewMacro")

@attached(peer)
public macro JSONKey(
    _ name: String,
    aliases: [String] = []
) = #externalMacro(module: "DirectJSONMacros", type: "JSONKeyMacro")

@attached(peer)
public macro JSONIgnored() = #externalMacro(module: "DirectJSONMacros", type: "JSONIgnoredMacro")

@attached(peer)
public macro JSONDate(_ strategy: DirectJSONDateStrategy) = #externalMacro(module: "DirectJSONMacros", type: "JSONDateMacro")

@attached(peer)
public macro JSONData(_ strategy: DirectJSONDataStrategy) = #externalMacro(module: "DirectJSONMacros", type: "JSONDataMacro")

@attached(peer)
public macro JSONTransform<T>(_ transformer: T.Type) = #externalMacro(module: "DirectJSONMacros", type: "JSONTransformMacro")

// MARK: - Core Protocols

public protocol DirectJSONViewDecodable {
    init(from parser: inout _DirectJSONParser) throws(DirectJSONError)
}

public protocol DirectJSONDecodable: DirectJSONViewDecodable {}

public protocol DirectJSONEncodable {
    static var _directJSONStaticSize: Int { get }
    var _directJSONEstimatedSize: Int { get }
    func encode(to writer: inout JSONWriter) throws(DirectJSONError)
}

extension DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 32 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { Self._directJSONStaticSize }
}

public typealias DirectJSONCodable = DirectJSONDecodable & DirectJSONEncodable

// MARK: - Field Transform Protocols

public protocol JSONDecodingTransform {
    associatedtype Value
    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> Value
}

public protocol JSONEncodingTransform {
    associatedtype Value
    static func encode(_ value: Value, to writer: inout JSONWriter) throws(DirectJSONError)
}

public protocol JSONValueTransform: JSONDecodingTransform, JSONEncodingTransform {}

// MARK: - Decoder Entry Point

public enum JSONPathSegment: Sendable, Equatable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral {
    case key(String)
    case index(Int)

    public init(stringLiteral value: String) {
        self = .key(value)
    }

    public init(integerLiteral value: Int) {
        self = .index(value)
    }
}

public enum DirectJSONArrayAllocationStrategy: UInt8, Sendable, Equatable {
    case adaptive = 0
    case exactPrescan = 1
}

public struct DirectJSONDecoder: Sendable {
    public struct Configuration: Sendable {
        public var maxDepth: Int
        /// Enables 64-byte NEON bitmask fast skipping when skipping unknown fields, `skipValue()`,
        /// and `advanceToPath()`. Decoded `RawJSON` / `RawJSONSlice` values always remain strictly validated.
        public var fastSkipUnknownValues: Bool
        public var arrayAllocationStrategy: DirectJSONArrayAllocationStrategy
        public var stringInterning: Bool

        @inlinable
        public init(
            maxDepth: Int = 512,
            fastSkipUnknownValues: Bool = false,
            arrayAllocationStrategy: DirectJSONArrayAllocationStrategy = .adaptive,
            stringInterning: Bool = false
        ) {
            self.maxDepth = maxDepth
            self.fastSkipUnknownValues = fastSkipUnknownValues
            self.arrayAllocationStrategy = arrayAllocationStrategy
            self.stringInterning = stringInterning
        }
    }

    public var configuration: Configuration

    @inlinable
    public var maxDepth: Int {
        get { configuration.maxDepth }
        set { configuration.maxDepth = newValue }
    }

    @inlinable
    public init(configuration: Configuration = .init()) {
        self.configuration = configuration
    }

    @inlinable
    public init(maxDepth: Int, fastSkipUnknownValues: Bool = false) {
        self.configuration = Configuration(
            maxDepth: maxDepth,
            fastSkipUnknownValues: fastSkipUnknownValues
        )
    }

    // MARK: Escaping Decode (DirectJSONDecodable only)

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        from bytes: borrowing RawSpan
    ) throws(DirectJSONError) -> T {
        do {
            return try bytes.withUnsafeBytes { rawBuffer in
                let utf8 = rawBuffer.bindMemory(to: UInt8.self)
                return try decode(type, from: utf8)
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        from data: Data
    ) throws(DirectJSONError) -> T {
        do {
            return try data.withUnsafeBytes { rawBuffer in
                let utf8 = rawBuffer.bindMemory(to: UInt8.self)
                return try decode(type, from: utf8)
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        from string: String
    ) throws(DirectJSONError) -> T {
        var mutable = string
        do {
            return try mutable.withUTF8 { utf8 in
                try decode(type, from: utf8)
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        from bytes: [UInt8]
    ) throws(DirectJSONError) -> T {
        do {
            return try bytes.withUnsafeBufferPointer { utf8 in
                try decode(type, from: utf8)
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        from utf8: UnsafeBufferPointer<UInt8>
    ) throws(DirectJSONError) -> T {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        let value = try T(from: &parser)
        try parser.expectEOF()
        return value
    }

    // MARK: Lazy Path Extraction

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        at path: [JSONPathSegment],
        from bytes: borrowing RawSpan
    ) throws(DirectJSONError) -> T? {
        do {
            return try bytes.withUnsafeBytes { rawBuffer in
                try decode(type, at: path, from: rawBuffer.bindMemory(to: UInt8.self))
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        at path: [JSONPathSegment],
        from data: Data
    ) throws(DirectJSONError) -> T? {
        do {
            return try data.withUnsafeBytes { rawBuffer in
                try decode(type, at: path, from: rawBuffer.bindMemory(to: UInt8.self))
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        at path: [JSONPathSegment],
        from utf8: UnsafeBufferPointer<UInt8>
    ) throws(DirectJSONError) -> T? {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        guard try parser.advanceToPath(path) else {
            return nil
        }
        return try T(from: &parser)
    }

    /// Extracts a zero-copy raw JSON slice at `path` for the duration of `body`.
    ///
    /// - Warning: The `RawJSONSlice` passed to `body` borrows the input buffer only for the
    ///   duration of `body` and must not escape the closure.
    @inlinable
    public func withValue<R>(
        at path: [JSONPathSegment],
        from bytes: borrowing RawSpan,
        _ body: (RawJSONSlice) throws -> R
    ) throws -> R? {
        try bytes.withUnsafeBytes { rawBuffer in
            try withValue(at: path, from: rawBuffer.bindMemory(to: UInt8.self), body)
        }
    }

    @inlinable
    public func withValue<R>(
        at path: [JSONPathSegment],
        from data: Data,
        _ body: (RawJSONSlice) throws -> R
    ) throws -> R? {
        try data.withUnsafeBytes { rawBuffer in
            try withValue(at: path, from: rawBuffer.bindMemory(to: UInt8.self), body)
        }
    }

    @inlinable
    public func withValue<R>(
        at path: [JSONPathSegment],
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (RawJSONSlice) throws -> R
    ) throws -> R? {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        guard try parser.advanceToPath(path) else {
            return nil
        }
        let slice = try RawJSONSlice(from: &parser)
        return try body(slice)
    }

    // MARK: Scoped Zero-Copy View Decode (DirectJSONViewDecodable)

    /// Decodes a zero-copy view `T` for the duration of `body`.
    ///
    /// - Warning: Any `JSONStringSlice` or `RawJSONSlice` fields inside `T` borrow the input buffer
    ///   only for the duration of `body` and must not escape the closure.
    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable, R>(
        _ type: T.Type,
        from bytes: borrowing RawSpan,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try bytes.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            return try withDecoded(type, from: utf8, body)
        }
    }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable, R>(
        _ type: T.Type,
        from data: Data,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try data.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            return try withDecoded(type, from: utf8, body)
        }
    }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable, R>(
        _ type: T.Type,
        from string: String,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        var mutable = string
        return try mutable.withUTF8 { utf8 in
            try withDecoded(type, from: utf8, body)
        }
    }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable, R>(
        _ type: T.Type,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        let value = try T(from: &parser)
        try parser.expectEOF()
        return try body(value)
    }

    // MARK: Streaming Array Decode

    /// Streams elements of a top-level JSON array, yielding each zero-copy view to `body`.
    ///
    /// - Warning: Any `JSONStringSlice` or `RawJSONSlice` fields inside `Element` borrow the input
    ///   buffer only for the duration of `body` and must not escape the closure.
    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        from bytes: borrowing RawSpan,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try bytes.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            try forEachElement(of: type, from: utf8, body)
        }
    }

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        from data: Data,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try data.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            try forEachElement(of: type, from: utf8, body)
        }
    }

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        try parser.expectArrayStart()
        if !parser.consumeArrayEndIfPresent() {
            while true {
                let element = try Element(from: &parser)
                try body(element)
                if parser.consumeArrayEndIfPresent() {
                    break
                }
                try parser.expectComma()
            }
        }
        try parser.expectEOF()
    }

    // MARK: Streaming Nested Array Field Decode

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        atKey targetKey: String,
        from bytes: borrowing RawSpan,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try bytes.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            try forEachElement(of: type, atKey: targetKey, from: utf8, body)
        }
    }

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        atKey targetKey: String,
        from data: Data,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try data.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            try forEachElement(of: type, atKey: targetKey, from: utf8, body)
        }
    }

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        atKey targetKey: String,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        try parser.expectObjectStart()
        var found = false
        var keyCopy = targetKey
        if !parser.consumeObjectEndIfPresent() {
            while true {
                var keySlice = try parser.readRawKeySlice()
                try parser.expectColon()
                if !found {
                    if keySlice.hasEscape {
                        keySlice = try parser.materializeUnescapedKey(keySlice)
                    }
                    let matched = keyCopy.withUTF8 { targetUTF8 in
                        keySlice.equals(targetUTF8)
                    }
                    if matched {
                        found = true
                        try parser.expectArrayStart()
                        if !parser.consumeArrayEndIfPresent() {
                            while true {
                                let element = try Element(from: &parser)
                                try body(element)
                                if parser.consumeArrayEndIfPresent() {
                                    break
                                }
                                try parser.expectComma()
                            }
                        }
                    } else {
                        try parser.skipValue()
                    }
                } else {
                    try parser.skipValue()
                }
                if parser.consumeObjectEndIfPresent() {
                    break
                }
                try parser.expectComma()
            }
        }
        guard found else {
            try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset)
        }
        try parser.expectEOF()
    }

    // MARK: Streaming NDJSON (Newline-Delimited JSON)

    /// Streams lines of an NDJSON payload, yielding each decoded element or view to `body`.
    ///
    /// - Warning: Any `JSONStringSlice` or `RawJSONSlice` fields inside `Element` borrow the input
    ///   buffer only for the duration of `body` and must not escape the closure.
    @inlinable
    public func forEachLine<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        from bytes: borrowing RawSpan,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try bytes.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            try forEachLine(of: type, from: utf8, body)
        }
    }

    @inlinable
    public func forEachLine<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        from data: Data,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try data.withUnsafeBytes { rawBuffer in
            let utf8 = rawBuffer.bindMemory(to: UInt8.self)
            try forEachLine(of: type, from: utf8, body)
        }
    }

    @inlinable
    public func forEachLine<Element: DirectJSONViewDecodable>(
        of type: Element.Type,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        var parser = _DirectJSONParser(
            buffer: utf8,
            maxDepth: configuration.maxDepth,
            fastSkip: configuration.fastSkipUnknownValues,
            arrayAllocationStrategy: configuration.arrayAllocationStrategy,
            stringInterning: configuration.stringInterning
        )
        while !parser.skipWhitespaceAndCheckEOF() {
            let element = try Element(from: &parser)
            try body(element)
            try parser.expectNewlineOrEOF()
        }
    }
}
