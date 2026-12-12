/// Zero-copy slice referencing a JSON string directly inside the decoder's input buffer.
///
/// - Warning: `JSONStringSlice` borrows the underlying input buffer only for the duration of the
///   scoped decode callback (`withDecoded`, `forEachElement`, or `forEachLine`). It does not enforce
///   non-escapability at compile time; storing or returning a `JSONStringSlice` beyond that scope
///   results in undefined behavior.
public struct JSONStringSlice: DirectJSONViewDecodable, Equatable {
    @usableFromInline
    let start: UnsafePointer<UInt8>

    @usableFromInline
    let packedCount: UInt64

    @inlinable
    @inline(__always)
    init(start: UnsafePointer<UInt8>, count: Int, hasEscape: Bool) {
        self.start = start
        self.packedCount = UInt64(bitPattern: Int64(count)) | (hasEscape ? 0x8000_0000_0000_0000 : 0)
    }

    @inlinable
    @inline(__always)
    public var count: Int {
        Int(packedCount & 0x7FFF_FFFF_FFFF_FFFF)
    }

    @inlinable
    @inline(__always)
    public var hasEscape: Bool {
        (packedCount & 0x8000_0000_0000_0000) != 0
    }

    @inlinable
    @inline(__always)
    public var utf8: UnsafeBufferPointer<UInt8> {
        UnsafeBufferPointer(start: start, count: count)
    }

    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseStringSlice()
    }

    @inlinable
    @inline(__always)
    public func toString() throws(DirectJSONError) -> String {
        if !hasEscape {
            return makeStringFromValidUTF8(start, count: count)
        }
        return try materializeEscapedString()
    }

    @usableFromInline
    @inline(never)
    func materializeEscapedString() throws(DirectJSONError) -> String {
        let len = count
        if len == 0 {
            return ""
        }
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: len)
        defer { buf.deallocate() }
        let outCount = try _DirectJSONParser.decodeEscapedBytes(
            start: start,
            end: start.advanced(by: len),
            baseOffset: 0,
            into: buf
        )
        let utf8Buf = UnsafeBufferPointer(start: UnsafePointer(buf), count: outCount)
        try _DirectJSONParser.validateUTF8Bytes(utf8Buf, errorOffset: 0)
        return makeStringFromValidUTF8(UnsafePointer(buf), count: outCount)
    }

    @inlinable
    @inline(__always)
    public func equals(_ literal: StaticString) -> Bool {
        if !hasEscape {
            return literal.withUTF8Buffer { lit in
                count == lit.count && utf8.elementsEqual(lit)
            }
        }
        guard let str = try? toString() else {
            return false
        }
        return literal.withUTF8Buffer { lit in
            var copy = str
            return copy.withUTF8 { $0.elementsEqual(lit) }
        }
    }

    @inlinable
    public static func == (lhs: JSONStringSlice, rhs: JSONStringSlice) -> Bool {
        if !lhs.hasEscape && !rhs.hasEscape {
            return lhs.count == rhs.count && lhs.utf8.elementsEqual(rhs.utf8)
        }
        guard let ls = try? lhs.toString(), let rs = try? rhs.toString() else {
            return false
        }
        return ls == rs
    }
}

extension JSONStringSlice: DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 24 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { count &+ 2 }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeStringSlice(self)
    }
}
