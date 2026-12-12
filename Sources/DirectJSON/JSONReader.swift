import Foundation

public enum JSONValueKind: UInt8, Sendable, Equatable {
    case object
    case array
    case string
    case number
    case bool
    case null
    case eof
    case invalid
}

public protocol DirectJSONCustomDecodable: DirectJSONDecodable {
    init(from reader: inout JSONReader) throws(DirectJSONError)
}

public typealias DirectJSONCustomCodable = DirectJSONCustomDecodable & DirectJSONEncodable

extension DirectJSONCustomDecodable {
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        var result: Self?
        do {
            try withUnsafeMutablePointer(to: &parser) { ptr in
                var reader = JSONReader(parser: ptr)
                result = try Self(from: &reader)
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
        self = result!
    }
}

public struct JSONReader: ~Copyable {
    @usableFromInline
    let parser: UnsafeMutablePointer<_DirectJSONParser>

    @inlinable
    @inline(__always)
    init(parser: UnsafeMutablePointer<_DirectJSONParser>) {
        self.parser = parser
    }

    @inlinable
    public var currentOffset: Int {
        parser.pointee.currentOffset
    }

    @inlinable
    @inline(__always)
    public mutating func peekValueKind() -> JSONValueKind {
        let b = parser.pointee.peekNonWhitespaceByte()
        if parser.pointee.remainingBytes == 0 {
            return .eof
        }
        switch b {
        case 0x7B: return .object
        case 0x5B: return .array
        case 0x22: return .string
        case 0x2D, 0x30...0x39: return .number
        case 0x74, 0x66: return .bool
        case 0x6E: return .null
        default: return .invalid
        }
    }

    @inlinable
    @inline(__always)
    public mutating func readBool() throws(DirectJSONError) -> Bool {
        try parser.pointee.parseBool()
    }

    @inlinable
    @inline(__always)
    public mutating func readInt() throws(DirectJSONError) -> Int {
        let offset = parser.pointee.currentOffset
        let raw = try parser.pointee.parseInt64()
        guard let converted = Int(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        return converted
    }

    @inlinable
    @inline(__always)
    public mutating func readInt64() throws(DirectJSONError) -> Int64 {
        try parser.pointee.parseInt64()
    }

    @inlinable
    @inline(__always)
    public mutating func readUInt64() throws(DirectJSONError) -> UInt64 {
        try parser.pointee.parseUInt64()
    }

    @inlinable
    @inline(__always)
    public mutating func readDouble() throws(DirectJSONError) -> Double {
        try parser.pointee.parseDouble()
    }

    @inlinable
    @inline(__always)
    public mutating func readFloat() throws(DirectJSONError) -> Float {
        Float(try parser.pointee.parseDouble())
    }

    @inlinable
    @inline(__always)
    public mutating func readString() throws(DirectJSONError) -> String {
        try parser.pointee.parseString()
    }

    @inlinable
    @inline(__always)
    public mutating func readNull() -> Bool {
        parser.pointee.consumeNullIfPresent()
    }

    @inlinable
    @inline(__always)
    public mutating func readValue<T: DirectJSONDecodable>(
        _ type: T.Type = T.self
    ) throws(DirectJSONError) -> T {
        try T(from: &parser.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func readView<T: DirectJSONViewDecodable>(
        _ type: T.Type = T.self
    ) throws(DirectJSONError) -> T {
        try T(from: &parser.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func readRawJSON() throws(DirectJSONError) -> RawJSON {
        try RawJSON(from: &parser.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func readJSONValue() throws(DirectJSONError) -> JSONValue {
        try JSONValue(from: &parser.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func skipValue() throws(DirectJSONError) {
        try parser.pointee.skipValue()
    }

    @inlinable
    public mutating func readArray(
        _ body: (inout JSONReader) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        try parser.pointee.expectArrayStart()
        if !parser.pointee.consumeArrayEndIfPresent() {
            while true {
                try body(&self)
                if parser.pointee.consumeArrayEndIfPresent() {
                    break
                }
                try parser.pointee.expectComma()
            }
        }
    }

    @inlinable
    public mutating func readObject(
        _ body: (_ key: String, _ value: inout JSONReader) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        try parser.pointee.expectObjectStart()
        if !parser.pointee.consumeObjectEndIfPresent() {
            while true {
                let key = try parser.pointee.parseString()
                try parser.pointee.expectColon()
                try body(key, &self)
                if parser.pointee.consumeObjectEndIfPresent() {
                    break
                }
                try parser.pointee.expectComma()
            }
        }
    }

    @inlinable
    public func invalidValueError(offset: Int? = nil) -> DirectJSONError {
        .invalidValue(offset: offset ?? currentOffset)
    }

    @inlinable
    public func missingFieldError(_ field: StaticString) -> DirectJSONError {
        .missingRequiredField(DirectJSONFieldName(field))
    }
}
