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
        let witness = parser._witness
        var result: Self?
        var caught: DirectJSONError?
        withUnsafeMutablePointer(to: &parser.core) { ptr in
            var reader = JSONReader(core: ptr, witness: witness)
            do throws(DirectJSONError) { result = try Self(from: &reader) } catch { caught = error }
        }
        if let caught { throw caught }
        self = result!
    }
}

public struct JSONReader: ~Copyable, ~Escapable {
    @usableFromInline
    let core: UnsafeMutablePointer<_DirectJSONParserCore>

    @usableFromInline
    let _witness: _DirectJSONLifetimeWitness

    @inlinable
    @inline(__always)
    @_lifetime(copy witness)
    init(core: UnsafeMutablePointer<_DirectJSONParserCore>, witness: _DirectJSONLifetimeWitness) {
        self.core = core
        self._witness = witness
    }

    @inlinable
    public var currentOffset: Int { core.pointee.currentOffset }

    @inlinable
    @inline(__always)
    public mutating func peekValueKind() -> JSONValueKind {
        let b = core.pointee.peekNonWhitespaceByte()
        if core.pointee.remainingBytes == 0 { return .eof }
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
    public mutating func readBool() throws(DirectJSONError) -> Bool { try core.pointee.parseBool() }

    @inlinable
    @inline(__always)
    public mutating func readInt() throws(DirectJSONError) -> Int {
        _ = core.pointee.peekNonWhitespaceByte()
        let offset = core.pointee.currentOffset
        let raw = try core.pointee.parseInt64()
        guard let converted = Int(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        return converted
    }

    @inlinable
    @inline(__always)
    public mutating func readInt64() throws(DirectJSONError) -> Int64 {
        try core.pointee.parseInt64()
    }

    @inlinable
    @inline(__always)
    public mutating func readUInt64() throws(DirectJSONError) -> UInt64 {
        try core.pointee.parseUInt64()
    }

    @inlinable
    @inline(__always)
    public mutating func readDouble() throws(DirectJSONError) -> Double {
        try core.pointee.parseDouble()
    }

    @inlinable
    @inline(__always)
    public mutating func readFloat() throws(DirectJSONError) -> Float {
        try core.pointee.parseFloat()
    }

    @inlinable
    @inline(__always)
    public mutating func readString() throws(DirectJSONError) -> String {
        try core.pointee.parseString()
    }

    @inlinable
    @inline(__always)
    public mutating func readNull() -> Bool { core.pointee.consumeNullIfPresent() }

    @inlinable
    @inline(__always)
    public mutating func skipValue() throws(DirectJSONError) { try core.pointee.skipValue() }

    @inlinable
    @inline(__always)
    @_lifetime(copy self)
    public mutating func readStringSlice() throws(DirectJSONError) -> JSONStringSlice {
        let (start, count, hasEscape) = try core.pointee.scanFastASCIIStringRange()
        return JSONStringSlice(start: start, count: count, hasEscape: hasEscape, witness: _witness)
    }

    @inlinable
    @inline(__always)
    @_lifetime(copy self)
    public mutating func readRawJSONSlice() throws(DirectJSONError) -> RawJSONSlice {
        let (start, count) = try core.pointee.readRawValueRange()
        return RawJSONSlice(start: start, count: count, witness: _witness)
    }

    @inlinable
    @inline(__always)
    public mutating func readValue<T: DirectJSONDecodable>(_ type: T.Type = T.self)
        throws(DirectJSONError) -> T
    {
        var parser = _DirectJSONParser(witness: _witness, core: core.move())
        do throws(DirectJSONError) {
            let value = try T(from: &parser)
            core.initialize(to: parser.takeCore())
            return value
        } catch {
            core.initialize(to: parser.takeCore())
            throw error
        }
    }

    @inlinable
    @inline(__always)
    @_lifetime(copy self)
    public mutating func readView<T: DirectJSONViewDecodable & ~Escapable>(_ type: T.Type = T.self)
        throws(DirectJSONError) -> T
    {
        var parser = _DirectJSONParser(witness: _witness, core: core.move())
        do throws(DirectJSONError) {
            let value = try T(from: &parser)
            core.initialize(to: parser.takeCore())
            return value
        } catch {
            core.initialize(to: parser.takeCore())
            throw error
        }
    }

    @inlinable
    @inline(__always)
    public mutating func readRawJSON() throws(DirectJSONError) -> RawJSON {
        let (ptr, count) = try core.pointee.readRawValueRange()
        return RawJSON(uncheckedValidJSON: Data(bytes: ptr, count: count))
    }

    @inlinable
    @inline(__always)
    public mutating func readJSONValue() throws(DirectJSONError) -> JSONValue {
        try readValue(JSONValue.self)
    }

    @inlinable
    public mutating func readArray(_ body: (inout JSONReader) throws(DirectJSONError) -> Void)
        throws(DirectJSONError)
    {
        try core.pointee.expectArrayStart()
        if !core.pointee.consumeArrayEndIfPresent() {
            while true {
                try body(&self)
                if core.pointee.consumeArrayEndIfPresent() { break }
                try core.pointee.expectComma()
            }
        }
    }

    @inlinable
    public mutating func readObject(
        _ body: (_ key: String, _ value: inout JSONReader) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        try core.pointee.expectObjectStart()
        if !core.pointee.consumeObjectEndIfPresent() {
            while true {
                let key = try core.pointee.parseString()
                try core.pointee.expectColon()
                try body(key, &self)
                if core.pointee.consumeObjectEndIfPresent() { break }
                try core.pointee.expectComma()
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
