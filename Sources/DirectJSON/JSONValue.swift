import Foundation

public enum JSONValue: DirectJSONDecodable, DirectJSONEncodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    @inlinable
    public var isNull: Bool {
        if case .null = self { return true }
        return false
    }

    @inlinable
    public var boolValue: Bool? {
        if case let .bool(v) = self { return v }
        return nil
    }

    @inlinable
    public var intValue: Int64? {
        if case let .int(v) = self { return v }
        return nil
    }

    @inlinable
    public var doubleValue: Double? {
        switch self {
        case let .double(v): v
        case let .int(v): Double(v)
        default: nil
        }
    }

    @inlinable
    public var stringValue: String? {
        if case let .string(v) = self { return v }
        return nil
    }

    @inlinable
    public var arrayValue: [JSONValue]? {
        if case let .array(v) = self { return v }
        return nil
    }

    @inlinable
    public var objectValue: [String: JSONValue]? {
        if case let .object(v) = self { return v }
        return nil
    }

    @inlinable
    public subscript(_ key: String) -> JSONValue? {
        if case let .object(dict) = self {
            return dict[key]
        }
        return nil
    }

    @inlinable
    public subscript(_ index: Int) -> JSONValue? {
        if case let .array(arr) = self, arr.indices.contains(index) {
            return arr[index]
        }
        return nil
    }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let b = parser.peekNonWhitespaceByte()
        switch b {
        case 0x7B: // '{'
            self = .object(try [String: JSONValue](from: &parser))
        case 0x5B: // '['
            self = .array(try [JSONValue](from: &parser))
        case 0x22: // '"'
            self = .string(try parser.parseString())
        case 0x74, 0x66: // 't', 'f'
            self = .bool(try parser.parseBool())
        case 0x6E: // 'n'
            if parser.consumeNullIfPresent() {
                self = .null
            } else {
                throw .unexpectedByte(b, expected: .null, offset: UInt32(clamping: parser.currentOffset))
            }
        case 0x2D, 0x30...0x39:
            let savedCur = parser.saveCur()
            let savedDepth = parser.saveDepth()
            let (ptr, count) = try parser.readRawValueSlice()
            var isFloat = false
            for i in 0..<count {
                let c = ptr.advanced(by: i).pointee
                if c == 0x2E || c == 0x65 || c == 0x45 {
                    isFloat = true
                    break
                }
            }
            parser.restore(cur: savedCur, depth: savedDepth)
            if !isFloat {
                do {
                    self = .int(try parser.parseInt64())
                    return
                } catch {
                    parser.restore(cur: savedCur, depth: savedDepth)
                }
            }
            self = .double(try parser.parseDouble())
        default:
            if parser.remainingBytes == 0 {
                throw .unexpectedEOF
            }
            throw .unexpectedByte(b, expected: .value, offset: UInt32(clamping: parser.currentOffset))
        }
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        switch self {
        case .null:
            writer.writeNull()
        case let .bool(v):
            writer.writeBool(v)
        case let .int(v):
            writer.writeInt64(v)
        case let .double(v):
            try writer.writeDouble(v)
        case let .string(v):
            writer.writeString(v)
        case let .array(arr):
            try arr.encode(to: &writer)
        case let .object(dict):
            try dict.encode(to: &writer)
        }
    }
}

public struct RawJSON: DirectJSONDecodable, DirectJSONEncodable, Equatable, Sendable {
    public let data: Data

    @inlinable
    public init(data: Data) {
        self.data = data
    }

    @inlinable
    public var utf8String: String {
        String(decoding: data, as: UTF8.self)
    }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let (ptr, count) = try parser.readRawValueSlice()
        self.data = Data(bytes: ptr, count: count)
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init()
    ) throws(DirectJSONError) -> T {
        try decoder.decode(type, from: data)
    }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable, R>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init(),
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try decoder.withDecoded(type, from: data, body)
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) {
        writer.writeRawJSON(self)
    }
}

/// Zero-copy slice referencing a raw JSON value directly inside the decoder's input buffer.
///
/// - Warning: `RawJSONSlice` borrows the underlying input buffer only for the duration of the
///   scoped callback (`withValue`, `withDecoded`, `forEachElement`, or `forEachLine`). It does not
///   enforce non-escapability at compile time; storing or returning a `RawJSONSlice` beyond that
///   scope results in undefined behavior.
public struct RawJSONSlice: DirectJSONViewDecodable, DirectJSONEncodable, Equatable {
    @usableFromInline
    let start: UnsafePointer<UInt8>

    public let count: Int

    @inlinable
    @inline(__always)
    public var utf8: UnsafeBufferPointer<UInt8> {
        UnsafeBufferPointer(start: start, count: count)
    }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let (ptr, len) = try parser.readRawValueSlice()
        self.start = ptr
        self.count = len
    }

    @inlinable
    public func toRawJSON() -> RawJSON {
        RawJSON(data: Data(bytes: start, count: count))
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init()
    ) throws(DirectJSONError) -> T {
        try decoder.decode(type, from: utf8)
    }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable, R>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init(),
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try decoder.withDecoded(type, from: utf8, body)
    }

    @inlinable
    public static func == (lhs: RawJSONSlice, rhs: RawJSONSlice) -> Bool {
        lhs.count == rhs.count && lhs.utf8.elementsEqual(rhs.utf8)
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) {
        writer.writeRawJSONSlice(self)
    }
}

public struct JSONCodable<Wrapped> {
    public let wrappedValue: Wrapped

    @inlinable
    public init(wrappedValue: Wrapped) {
        self.wrappedValue = wrappedValue
    }
}

extension JSONCodable: DirectJSONViewDecodable, DirectJSONDecodable where Wrapped: Decodable {
    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self.wrappedValue = try _DirectJSONRuntime.decodeCodableBridge(Wrapped.self, from: &parser)
    }
}

extension JSONCodable: DirectJSONEncodable where Wrapped: Encodable {
    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try _DirectJSONRuntime.encodeCodableBridge(wrappedValue, to: &writer)
    }
}

extension JSONCodable: Equatable where Wrapped: Equatable {}
extension JSONCodable: Sendable where Wrapped: Sendable {}
