import Foundation

public enum JSONValue: DirectJSONDecodable, DirectJSONEncodable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case uint(UInt64)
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
        if case .bool(let v) = self { return v }
        return nil
    }

    @inlinable
    public var intValue: Int64? {
        switch self {
        case .int(let v): v
        case .uint(let v): Int64(exactly: v)
        default: nil
        }
    }

    @inlinable
    public var uintValue: UInt64? {
        switch self {
        case .uint(let v): v
        case .int(let v): UInt64(exactly: v)
        default: nil
        }
    }

    @inlinable
    public var doubleValue: Double? {
        switch self {
        case .double(let v): v
        case .int(let v): Double(v)
        case .uint(let v): Double(v)
        default: nil
        }
    }

    @inlinable
    public var stringValue: String? {
        if case .string(let v) = self { return v }
        return nil
    }

    @inlinable
    public var arrayValue: [JSONValue]? {
        if case .array(let v) = self { return v }
        return nil
    }

    @inlinable
    public var objectValue: [String: JSONValue]? {
        if case .object(let v) = self { return v }
        return nil
    }

    @inlinable
    public subscript(_ key: String) -> JSONValue? {
        if case .object(let dict) = self { return dict[key] }
        return nil
    }

    @inlinable
    public subscript(_ index: Int) -> JSONValue? {
        if case .array(let arr) = self, arr.indices.contains(index) { return arr[index] }
        return nil
    }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let b = parser.peekNonWhitespaceByte()
        switch b {
        case 0x7B: self = .object(try [String: JSONValue](from: &parser))
        case 0x5B: self = .array(try [JSONValue](from: &parser))
        case 0x22: self = .string(try parser.parseString())
        case 0x74, 0x66: self = .bool(try parser.parseBool())
        case 0x6E:
            guard parser.consumeNullIfPresent() else {
                if parser.remainingBytes == 0 { throw .unexpectedEOF }
                throw .unexpectedByte(
                    b,
                    expected: .null,
                    offset: UInt32(clamping: parser.currentOffset)
                )
            }
            self = .null
        case 0x2D, 0x30...0x39:
            let dec = try parser.core.parseDecimalSlow()
            if !dec.isFloatSyntax {
                if dec.mantissa == 0 {
                    self = .int(0)
                    return
                }
                if dec.totalExp10 == 0 && !dec.needsFallback {
                    if dec.isNegative {
                        if dec.mantissa <= UInt64(Int64.max) {
                            self = .int(-Int64(dec.mantissa))
                            return
                        }
                        if dec.mantissa == 0x8000_0000_0000_0000 {
                            self = .int(Int64.min)
                            return
                        }
                    } else if dec.mantissa <= UInt64(Int64.max) {
                        self = .int(Int64(dec.mantissa))
                        return
                    } else {
                        self = .uint(dec.mantissa)
                        return
                    }
                } else if !dec.isNegative && dec.totalExp10 == 1 && dec.significantDigits == 19
                    && dec.numStart.distance(to: dec.numEnd) == 20
                {
                    let lastDigit = UInt64(dec.numEnd.advanced(by: -1).pointee &- 0x30)
                    let (mul, ov1) = dec.mantissa.multipliedReportingOverflow(by: 10)
                    let (sum, ov2) = mul.addingReportingOverflow(lastDigit)
                    if !ov1 && !ov2 {
                        self = .uint(sum)
                        return
                    }
                }
            }
            self = .double(try parser.core.resolveDouble(from: dec))
        default:
            if parser.remainingBytes == 0 { throw .unexpectedEOF }
            throw .unexpectedByte(
                b,
                expected: .value,
                offset: UInt32(clamping: parser.currentOffset)
            )
        }
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        switch self {
        case .null: writer.writeNull()
        case .bool(let v): writer.writeBool(v)
        case .int(let v): writer.writeInt64(v)
        case .uint(let v): writer.writeUInt64(v)
        case .double(let v): try writer.writeDouble(v)
        case .string(let v): writer.writeString(v)
        case .array(let arr): try arr.encode(to: &writer)
        case .object(let dict): try dict.encode(to: &writer)
        }
    }
}

public struct RawJSON: DirectJSONDecodable, DirectJSONEncodable, Equatable, Sendable {
    public let data: Data

    /// Strictly validates that `data` contains a single complete RFC 8259 JSON value.
    @inlinable
    public init(data: Data, maxDepth: Int = 512) throws(DirectJSONError) {
        try DirectJSONDecoder.validateRawJSON(data: data, maxDepth: maxDepth)
        self.data = data
    }

    /// Wraps pre-validated JSON bytes without re-validating.
    @inlinable
    public init(uncheckedValidJSON data: Data) { self.data = data }

    @inlinable
    public var utf8String: String { String(decoding: data, as: UTF8.self) }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let (ptr, count) = try parser.core.readRawValueRange()
        self.data = Data(bytes: ptr, count: count)
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init()
    ) throws(DirectJSONError) -> T { try decoder.decode(type, from: data) }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable & ~Escapable, R>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init(),
        _ body: (borrowing T) throws -> R
    ) throws -> R { try decoder.withDecoded(type, from: data, body) }

    @inlinable
    public func encode(to writer: inout JSONWriter) { writer.writeRawJSON(self) }
}

/// 16-byte compile-time lifetime-bound zero-copy slice referencing a validated raw JSON value
/// inside the decoder's input buffer (`~Escapable`, `BitwiseCopyable`).
public struct RawJSONSlice: ~Escapable, BitwiseCopyable, DirectJSONViewDecodable,
    DirectJSONEncodable
{
    @usableFromInline
    let start: UnsafePointer<UInt8>

    public let count: Int

    @usableFromInline
    let _witness: _DirectJSONLifetimeWitness

    @inlinable
    @inline(__always)
    @_lifetime(copy witness)
    init(start: UnsafePointer<UInt8>, count: Int, witness: _DirectJSONLifetimeWitness) {
        self.start = start
        self.count = count
        self._witness = witness
    }

    @inlinable
    @inline(__always)
    public var isEmpty: Bool { count == 0 }

    @inlinable
    @inline(__always)
    public var span: Span<UInt8> {
        @_lifetime(copy self)
        get {
            let buf =
                count > 0
                ? UnsafeBufferPointer(start: start, count: count)
                : UnsafeBufferPointer<UInt8>(start: nil, count: 0)
            return _overrideLifetime(Span<UInt8>(_unsafeElements: buf), copying: self)
        }
    }

    @inlinable
    @inline(__always)
    @_lifetime(copy parser)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.readRawJSONSlice()
    }

    @inlinable
    @inline(__always)
    public func withUTF8<R>(_ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R {
        let buf =
            count > 0
            ? UnsafeBufferPointer(start: start, count: count)
            : UnsafeBufferPointer<UInt8>(start: nil, count: 0)
        return try body(buf)
    }

    @inlinable
    public func toRawJSON() -> RawJSON {
        RawJSON(uncheckedValidJSON: count > 0 ? Data(bytes: start, count: count) : Data())
    }

    @inlinable
    public func decode<T: DirectJSONDecodable>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init()
    ) throws(DirectJSONError) -> T {
        try decoder.decode(type, from: UnsafeBufferPointer(start: start, count: count))
    }

    @inlinable
    public func withDecoded<T: DirectJSONViewDecodable & ~Escapable, R>(
        _ type: T.Type,
        using decoder: DirectJSONDecoder = .init(),
        _ body: (borrowing T) throws -> R
    ) throws -> R {
        try decoder.withDecoded(type, from: UnsafeBufferPointer(start: start, count: count), body)
    }

    @inlinable
    public static func == (lhs: borrowing RawJSONSlice, rhs: borrowing RawJSONSlice) -> Bool {
        let lBuf = UnsafeBufferPointer(start: lhs.start, count: lhs.count)
        let rBuf = UnsafeBufferPointer(start: rhs.start, count: rhs.count)
        return lhs.count == rhs.count && lBuf.elementsEqual(rBuf)
    }

    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 64 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { count }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeRawJSONSlice(self) }
}

public struct JSONCodable<Wrapped> {
    public let wrappedValue: Wrapped

    @inlinable
    public init(wrappedValue: Wrapped) { self.wrappedValue = wrappedValue }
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
