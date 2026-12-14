import Foundation

// MARK: - Compile-Time Macro Strategies

public enum DirectJSONKeyStrategy: Sendable {
    case useDefaultKeys, snakeCase, kebabCase, screamingSnakeCase, pascalCase
}
public enum DirectJSONUnknownKeysStrategy: Sendable { case ignore, reject }
public enum DirectJSONDateStrategy: Sendable {
    case iso8601, secondsSince1970, millisecondsSince1970
}
public enum DirectJSONDataStrategy: Sendable { case base64 }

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
public macro DirectJSONEncodable(keys: DirectJSONKeyStrategy = .useDefaultKeys) =
    #externalMacro(module: "DirectJSONMacros", type: "DirectJSONEncodableMacro")

@attached(
    member,
    names: named(init(from:)),
    named(init(_directJSONResume:_:_:)),
    named(init(_directJSONUnordered:)),
    named(_DirectJSONPartial)
)
@attached(extension, conformances: DirectJSONViewDecodable, names: arbitrary)
public macro DirectJSONView(
    keys: DirectJSONKeyStrategy = .useDefaultKeys,
    unknownKeys: DirectJSONUnknownKeysStrategy = .ignore
) = #externalMacro(module: "DirectJSONMacros", type: "DirectJSONViewMacro")

@attached(peer)
public macro JSONKey(_ name: String, aliases: [String] = []) =
    #externalMacro(module: "DirectJSONMacros", type: "JSONKeyMacro")
@attached(peer)
public macro JSONIgnored() = #externalMacro(module: "DirectJSONMacros", type: "JSONIgnoredMacro")
@attached(peer)
public macro JSONDate(_ strategy: DirectJSONDateStrategy) =
    #externalMacro(module: "DirectJSONMacros", type: "JSONDateMacro")
@attached(peer)
public macro JSONData(_ strategy: DirectJSONDataStrategy) =
    #externalMacro(module: "DirectJSONMacros", type: "JSONDataMacro")
@attached(peer)
public macro JSONTransform<T>(_ transformer: T.Type) =
    #externalMacro(module: "DirectJSONMacros", type: "JSONTransformMacro")

// MARK: - Core Protocols (Native Swift 6.4 ~Escapable)

public protocol DirectJSONViewDecodable: ~Escapable {
    @_lifetime(copy parser)
    init(from parser: inout _DirectJSONParser) throws(DirectJSONError)
}

public protocol DirectJSONDecodable: DirectJSONViewDecodable {}

public protocol DirectJSONEncodable: ~Escapable {
    static var _directJSONStaticSize: Int { get }
    var _directJSONEstimatedSize: Int { get }
    func encode(to writer: inout JSONWriter) throws(DirectJSONError)
}

extension DirectJSONEncodable where Self: ~Escapable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 32 }
    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { Self._directJSONStaticSize }
}

public typealias DirectJSONCodable = DirectJSONDecodable & DirectJSONEncodable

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

public enum JSONPathSegment: Sendable, Equatable, ExpressibleByStringLiteral,
    ExpressibleByIntegerLiteral
{
    case key(String)
    case index(Int)
    public init(stringLiteral value: String) { self = .key(value) }
    public init(integerLiteral value: Int) { self = .index(value) }
}

public enum DirectJSONArrayAllocationStrategy: UInt8, Sendable, Equatable {
    case adaptive = 0
    case exactPrescan = 1
}

public struct DirectJSONDecoder: Sendable {
    public struct Configuration: Sendable {
        public var maxDepth: Int
        public var fastSkipUnknownValues: Bool
        public var skipRestOfObject: Bool
        public var arrayAllocationStrategy: DirectJSONArrayAllocationStrategy
        public var stringInterning: Bool

        @inlinable
        public init(
            maxDepth: Int = 512,
            fastSkipUnknownValues: Bool = false,
            skipRestOfObject: Bool = false,
            arrayAllocationStrategy: DirectJSONArrayAllocationStrategy = .adaptive,
            stringInterning: Bool = false
        ) {
            self.maxDepth = maxDepth
            self.fastSkipUnknownValues = fastSkipUnknownValues
            self.skipRestOfObject = skipRestOfObject
            self.arrayAllocationStrategy = arrayAllocationStrategy
            self.stringInterning = stringInterning
        }
    }

    public var configuration: Configuration {
        didSet {
            _maxDepth32 = Int32(clamping: Swift.max(0, configuration.maxDepth))
            _flags =
                (configuration.fastSkipUnknownValues ? 1 : 0)
                | (configuration.arrayAllocationStrategy == .exactPrescan ? 2 : 0)
                | (configuration.stringInterning ? 4 : 0)
                | (configuration.skipRestOfObject ? 8 : 0)
        }
    }
    @usableFromInline
    var _maxDepth32: Int32
    @usableFromInline
    var _flags: UInt8

    @inlinable
    public var maxDepth: Int {
        get { configuration.maxDepth }
        set { configuration.maxDepth = newValue }
    }

    @inlinable
    public init(configuration: Configuration = .init()) {
        self.configuration = configuration
        self._maxDepth32 = Int32(clamping: Swift.max(0, configuration.maxDepth))
        self._flags =
            (configuration.fastSkipUnknownValues ? 1 : 0)
            | (configuration.arrayAllocationStrategy == .exactPrescan ? 2 : 0)
            | (configuration.stringInterning ? 4 : 0)
            | (configuration.skipRestOfObject ? 8 : 0)
    }
    @inlinable
    public init(maxDepth: Int, fastSkipUnknownValues: Bool = false) {
        self.init(
            configuration: Configuration(
                maxDepth: maxDepth,
                fastSkipUnknownValues: fastSkipUnknownValues
            )
        )
    }

    @usableFromInline
    @inline(__always)
    static func typed<R>(_ body: () throws -> R) throws(DirectJSONError) -> R {
        do { return try body() } catch let error as DirectJSONError { throw error } catch {
            fatalError("Unexpected error: \(error)")
        }
    }

    @usableFromInline
    static func validateRawJSON(data: Data, maxDepth: Int) throws(DirectJSONError) {
        try typed {
            try data.withUnsafeBytes { raw in
                let utf8 = raw.bindMemory(to: UInt8.self)
                let span = Span<UInt8>(_unsafeElements: utf8)
                var parser = _DirectJSONParser(span: span, buffer: utf8, maxDepth: maxDepth)
                _ = try parser.core.readRawValueRange()
                try parser.expectEOF()
            }
        }
    }

    @inlinable
    @inline(__always)
    @_lifetime(copy span)
    func makeParser(span: Span<UInt8>, utf8: UnsafeBufferPointer<UInt8>) -> _DirectJSONParser {
        _DirectJSONParser(
            span: span,
            buffer: utf8,
            maxDepth32: _maxDepth32,
            flags: _flags
        )
    }

    // MARK: Escaping Decode

    @inlinable
    @inline(__always)
    public func decode<T: DirectJSONDecodable>(_ type: T.Type, from bytes: borrowing RawSpan)
        throws(DirectJSONError) -> T
    {
        try bytes.withUnsafeBytes { raw throws(DirectJSONError) in
            try decode(type, from: raw.bindMemory(to: UInt8.self))
        }
    }
    @inlinable
    @inline(__always)
    public func decode<T: DirectJSONDecodable>(_ type: T.Type, from data: Data)
        throws(DirectJSONError) -> T
    {
        try Self.typed {
            try data.withUnsafeBytes { try decode(type, from: $0.bindMemory(to: UInt8.self)) }
        }
    }
    @inlinable
    @inline(__always)
    public func decode<T: DirectJSONDecodable>(_ type: T.Type, from string: String)
        throws(DirectJSONError) -> T
    {
        try string.utf8Span.span.withUnsafeBytes { raw throws(DirectJSONError) in
            try decode(type, from: raw.bindMemory(to: UInt8.self))
        }
    }
    @inlinable
    @inline(__always)
    public func decode<T: DirectJSONDecodable>(_ type: T.Type, from bytes: [UInt8])
        throws(DirectJSONError) -> T
    {
        try bytes.withUnsafeBufferPointer { buf throws(DirectJSONError) in
            try decode(type, from: buf)
        }
    }
    @inlinable
    @inline(__always)
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        from utf8: UnsafeBufferPointer<UInt8>
    ) throws(DirectJSONError) -> T {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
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
        try Self.typed {
            try bytes.withUnsafeBytes {
                try decode(type, at: path, from: $0.bindMemory(to: UInt8.self))
            }
        }
    }
    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        at path: [JSONPathSegment],
        from data: Data
    ) throws(DirectJSONError) -> T? {
        try Self.typed {
            try data.withUnsafeBytes {
                try decode(type, at: path, from: $0.bindMemory(to: UInt8.self))
            }
        }
    }
    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        at path: [JSONPathSegment],
        from utf8: UnsafeBufferPointer<UInt8>
    ) throws(DirectJSONError) -> T? {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
        guard try parser.advanceToPath(path) else { return nil }
        let value = try T(from: &parser)
        if path.isEmpty { try parser.expectEOF() } else { try parser.expectValueDelimiterOrEOF() }
        return value
    }

    @inlinable
    public func withValue<R>(
        at path: [JSONPathSegment],
        from bytes: borrowing RawSpan,
        _ body: (borrowing RawJSONSlice) throws -> R
    ) throws -> R? {
        try bytes.withUnsafeBytes {
            try withValue(at: path, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func withValue<R>(
        at path: [JSONPathSegment],
        from data: Data,
        _ body: (borrowing RawJSONSlice) throws -> R
    ) throws -> R? {
        try data.withUnsafeBytes {
            try withValue(at: path, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func withValue<R>(
        at path: [JSONPathSegment],
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing RawJSONSlice) throws -> R
    ) throws -> R? {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
        guard try parser.advanceToPath(path) else { return nil }
        let slice = try RawJSONSlice(from: &parser)
        if path.isEmpty { try parser.expectEOF() } else { try parser.expectValueDelimiterOrEOF() }
        return try body(slice)
    }

    // MARK: Scoped Zero-Copy View Decode (~Escapable)

    @inlinable
    @inline(__always)
    public func withDecoded<T: DirectJSONViewDecodable & ~Escapable, R>(
        _ type: T.Type,
        from bytes: borrowing RawSpan,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try bytes.withUnsafeBytes {
            try withDecoded(type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable & ~Escapable, R>(
        _ type: T.Type,
        from data: Data,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try data.withUnsafeBytes {
            try withDecoded(type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable & ~Escapable, R>(
        _ type: T.Type,
        from string: String,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try string.utf8Span.span.withUnsafeBytes {
            try withDecoded(type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    @inline(__always)
    public func withDecoded<T: DirectJSONViewDecodable & ~Escapable, R>(
        _ type: T.Type,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
        let value = try T(from: &parser)
        try parser.expectEOF()
        return try body(value)
    }

    // MARK: Streaming Array, Nested Array & NDJSON Decode

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        from bytes: borrowing RawSpan,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try bytes.withUnsafeBytes {
            try forEachElement(of: type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        from data: Data,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try data.withUnsafeBytes {
            try forEachElement(of: type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
        try parser.expectArrayStart()
        if !parser.consumeArrayEndIfPresent() {
            while true {
                try body(try Element(from: &parser))
                if parser.core.cold != nil { parser.resetArena() }
                if !(try parser.expectCommaOrArrayEnd()) { break }
            }
        }
        try parser.expectEOF()
    }

    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        atKey targetKey: String,
        from bytes: borrowing RawSpan,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try bytes.withUnsafeBytes {
            try forEachElement(
                of: type,
                atKey: targetKey,
                from: $0.bindMemory(to: UInt8.self),
                body
            )
        }
    }
    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        atKey targetKey: String,
        from data: Data,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try data.withUnsafeBytes {
            try forEachElement(
                of: type,
                atKey: targetKey,
                from: $0.bindMemory(to: UInt8.self),
                body
            )
        }
    }
    @inlinable
    public func forEachElement<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        atKey targetKey: String,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
        try parser.expectObjectStart()
        var found = false
        if !parser.consumeObjectEndIfPresent() {
            while true {
                var keySlice = try parser.readRawKeySlice()
                try parser.expectColon()
                if !found {
                    if keySlice.hasEscape {
                        keySlice = try parser.materializeUnescapedKey(keySlice)
                    }
                    if targetKey.utf8Span.span.withUnsafeBytes({
                        keySlice.equals($0.bindMemory(to: UInt8.self))
                    }) {
                        found = true
                        try parser.expectArrayStart()
                        if !parser.consumeArrayEndIfPresent() {
                            while true {
                                try body(try Element(from: &parser))
                                if parser.core.cold != nil { parser.resetArena() }
                                if parser.consumeArrayEndIfPresent() { break }
                                try parser.expectComma()
                            }
                        }
                    } else {
                        try parser.skipValue()
                    }
                } else {
                    try parser.skipValue()
                }
                if parser.consumeObjectEndIfPresent() { break }
                try parser.expectComma()
            }
        }
        guard found else { try _DirectJSONRuntime.failInvalidValue(offset: parser.currentOffset) }
        try parser.expectEOF()
    }

    @inlinable
    public func forEachLine<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        from bytes: borrowing RawSpan,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try bytes.withUnsafeBytes {
            try forEachLine(of: type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func forEachLine<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        from data: Data,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        try data.withUnsafeBytes {
            try forEachLine(of: type, from: $0.bindMemory(to: UInt8.self), body)
        }
    }
    @inlinable
    public func forEachLine<Element: DirectJSONViewDecodable & ~Escapable>(
        of type: Element.Type,
        from utf8: UnsafeBufferPointer<UInt8>,
        _ body: (borrowing Element) throws -> Void
    ) throws {
        var parser = makeParser(span: Span<UInt8>(_unsafeElements: utf8), utf8: utf8)
        while !parser.skipWhitespaceAndCheckEOF() {
            try body(try Element(from: &parser))
            if parser.core.cold != nil { parser.resetArena() }
            try parser.expectNewlineOrEOF()
        }
    }
}
