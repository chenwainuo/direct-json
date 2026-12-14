/// Zero-byte compile-time lifetime witness (`MemoryLayout.size == 0`) binding `~Escapable` views
/// (`JSONStringSlice`, `RawJSONSlice`, `JSONViewArray`, `@DirectJSONView`) to the decoder's input
/// buffer without adding a single byte of storage overhead.
@frozen
public struct _DirectJSONLifetimeWitness: ~Escapable, BitwiseCopyable {
    @inlinable
    @inline(__always)
    @_lifetime(copy span)
    public init(_ span: Span<UInt8>) {}
}

/// 16-byte compile-time lifetime-bound zero-copy slice (`~Escapable`, `BitwiseCopyable`) referencing
/// a JSON string directly inside the decoder's input buffer.
@frozen
public struct JSONStringSlice: ~Escapable, BitwiseCopyable, DirectJSONViewDecodable,
    DirectJSONEncodable
{
    @usableFromInline
    let start: UnsafePointer<UInt8>

    @usableFromInline
    let packedCount: UInt64

    @usableFromInline
    let _witness: _DirectJSONLifetimeWitness

    @inlinable
    @inline(__always)
    @_lifetime(copy witness)
    init(
        start: UnsafePointer<UInt8>,
        count: Int,
        hasEscape: Bool,
        witness: _DirectJSONLifetimeWitness
    ) {
        self.start = start
        self.packedCount =
            UInt64(bitPattern: Int64(count)) | (hasEscape ? 0x8000_0000_0000_0000 : 0)
        self._witness = witness
    }

    @inlinable
    @inline(__always)
    public var count: Int { Int(packedCount & 0x7FFF_FFFF_FFFF_FFFF) }

    @inlinable
    @inline(__always)
    public var isEmpty: Bool { count == 0 }

    @inlinable
    @inline(__always)
    public var hasEscape: Bool { (packedCount & 0x8000_0000_0000_0000) != 0 }

    @inlinable
    @inline(__always)
    public var span: Span<UInt8> {
        @_lifetime(copy self)
        get {
            let len = count
            let buf =
                len > 0
                ? UnsafeBufferPointer(start: start, count: len)
                : UnsafeBufferPointer<UInt8>(start: nil, count: 0)
            return _overrideLifetime(Span<UInt8>(_unsafeElements: buf), copying: self)
        }
    }

    @inlinable
    @inline(__always)
    @_lifetime(copy parser)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseStringSlice()
    }

    @inlinable
    @inline(__always)
    public func withUTF8<R>(_ body: (UnsafeBufferPointer<UInt8>) throws -> R) rethrows -> R {
        let len = count
        let buf =
            len > 0
            ? UnsafeBufferPointer(start: start, count: len)
            : UnsafeBufferPointer<UInt8>(start: nil, count: 0)
        return try body(buf)
    }

    @inlinable
    @inline(__always)
    public func toString() throws(DirectJSONError) -> String {
        if !hasEscape { return makeStringFromValidUTF8(start, count: count) }
        return try materializeEscapedString()
    }

    @usableFromInline
    @inline(never)
    func materializeEscapedString() throws(DirectJSONError) -> String {
        let len = count
        if len == 0 { return "" }
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: len)
        defer { buf.deallocate() }
        let outCount = try _DirectJSONParserCore.decodeEscapedBytes(
            start: start,
            end: start.advanced(by: len),
            baseOffset: 0,
            into: buf
        )
        try _DirectJSONParserCore.validateUTF8Bytes(
            UnsafeBufferPointer(start: UnsafePointer(buf), count: outCount),
            errorOffset: 0
        )
        return makeStringFromValidUTF8(UnsafePointer(buf), count: outCount)
    }

    @inlinable
    @inline(__always)
    public func equals(_ literal: StaticString) -> Bool {
        if !hasEscape {
            return literal.withUTF8Buffer { lit in
                count == lit.count
                    && UnsafeBufferPointer(start: start, count: count).elementsEqual(lit)
            }
        }
        guard let str = try? toString() else { return false }
        return literal.withUTF8Buffer { lit in
            str.utf8Span.span.withUnsafeBytes { raw in
                raw.bindMemory(to: UInt8.self).elementsEqual(lit)
            }
        }
    }

    @inlinable
    public static func == (lhs: borrowing JSONStringSlice, rhs: borrowing JSONStringSlice) -> Bool {
        if !lhs.hasEscape && !rhs.hasEscape {
            let lBuf = UnsafeBufferPointer(start: lhs.start, count: lhs.count)
            let rBuf = UnsafeBufferPointer(start: rhs.start, count: rhs.count)
            return lhs.count == rhs.count && lBuf.elementsEqual(rBuf)
        }
        guard let ls = try? lhs.toString(), let rs = try? rhs.toString() else { return false }
        return ls == rs
    }

    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 24 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { count &+ 2 }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeStringSlice(self) }
}
