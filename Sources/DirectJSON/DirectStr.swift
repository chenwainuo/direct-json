import CDirectJSONSIMD
import Foundation

/// 23-byte inline Small String Optimization (SSO) owned UTF-8 string.
/// Strings up to 23 UTF-8 bytes are stored completely inline with zero heap allocation and zero ARC overhead.
/// Strings of 24+ UTF-8 bytes store an owned Swift `String` in `.heap`.
@frozen
public struct DirectStr: Equatable, Hashable, Sendable, CustomStringConvertible,
    ExpressibleByStringLiteral, DirectJSONDecodable, DirectJSONEncodable
{
    @frozen
    @usableFromInline
    enum _Storage: Sendable {
        case inline(UInt64, UInt64, UInt64)  // bytes 0..22 + byte 23 = inline length (0...23)
        case heap(String)
    }

    @usableFromInline
    var _storage: _Storage

    @inlinable
    @inline(__always)
    public init() {
        self._storage = .inline(0, 0, 0)
    }

    @inlinable
    @inline(__always)
    init(inlineW0: UInt64, w1: UInt64, w2: UInt64) {
        self._storage = .inline(inlineW0, w1, w2)
    }

    @inlinable
    @inline(__always)
    init(heap string: String) {
        self._storage = .heap(string)
    }

    @inlinable
    @inline(__always)
    public init(_ string: String) {
        let len = JSONWriter._djFastStringBytes(string)
        if len <= 23 {
            if len == 0 {
                self._storage = .inline(0, 0, 0)
                return
            }
            var tmp = (UInt64(0), UInt64(0), UInt64(0))
            string.utf8Span.span.withUnsafeBytes { raw in
                withUnsafeMutableBytes(of: &tmp) { dst in
                    if let src = raw.baseAddress, let d = dst.baseAddress {
                        d.copyMemory(from: src, byteCount: len)
                    }
                }
            }
            let b0 = tmp.0.littleEndian
            let b1 = tmp.1.littleEndian
            let b2 = (tmp.2.littleEndian & 0x00FF_FFFF_FFFF_FFFF) | (UInt64(len) &<< 56)
            self._storage = .inline(b0, b1, b2)
        } else {
            self._storage = .heap(string)
        }
    }

    @inlinable
    @inline(__always)
    public init(stringLiteral value: String) {
        self.init(value)
    }

    @inlinable
    @inline(__always)
    public var isInline: Bool {
        if case .inline = _storage { return true }
        return false
    }

    @inlinable
    @inline(__always)
    public var utf8Count: Int {
        switch _storage {
        case .inline(_, _, let w2): return Int(w2 &>> 56)
        case .heap(let s): return JSONWriter._djFastStringBytes(s)
        }
    }

    @inlinable
    @inline(__always)
    public var count: Int { utf8Count }

    @inlinable
    @inline(__always)
    public var isEmpty: Bool { utf8Count == 0 }

    @inlinable
    @inline(__always)
    public var description: String { toString() }

    @inlinable
    public func toString() -> String {
        switch _storage {
        case .heap(let s): return s
        case .inline(let w0, let w1, let w2):
            let tag = Int(w2 &>> 56)
            if tag == 0 { return "" }
            var words = (w0.littleEndian, w1.littleEndian, w2.littleEndian, UInt64(0))
            return withUnsafeBytes(of: &words) { raw in
                makeStringFromValidUTF8(
                    raw.baseAddress!.assumingMemoryBound(to: UInt8.self),
                    count: tag,
                    isKnownASCII: false
                )
            }
        }
    }

    @inlinable
    @inline(__always)
    public static func == (lhs: DirectStr, rhs: DirectStr) -> Bool {
        switch (lhs._storage, rhs._storage) {
        case (.inline(let a0, let a1, let a2), .inline(let b0, let b1, let b2)):
            return a2 == b2 && a0 == b0 && a1 == b1
        case (.heap(let a), .heap(let b)):
            return a == b
        default:
            return false
        }
    }

    @inlinable
    public func hash(into hasher: inout Hasher) {
        switch _storage {
        case .inline(let w0, let w1, let w2):
            hasher.combine(w0)
            hasher.combine(w1)
            hasher.combine(w2)
        case .heap(let s):
            hasher.combine(s)
        }
    }

    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 24 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { utf8Count &+ 2 }

    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseDirectStr()
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        switch _storage {
        case .heap(let s):
            writer.writeString(s)
        case .inline(let w0, let w1, let w2):
            let tag = Int(w2 &>> 56)
            if tag == 0 {
                writer.writeStaticBytes("\"\"")
                return
            }
            var words = (w0.littleEndian, w1.littleEndian, w2.littleEndian, UInt64(0))
            withUnsafeBytes(of: &words) { raw in
                writer.writeQuotedUTF8(
                    UnsafeBufferPointer(
                        start: raw.baseAddress!.assumingMemoryBound(to: UInt8.self),
                        count: tag
                    )
                )
            }
        }
    }

    @inlinable
    @inline(__always)
    public func _djWriteInto(
        writer: inout JSONWriter,
        dst: inout UnsafeMutablePointer<UInt8>,
        remainingReserve: Int
    ) {
        switch _storage {
        case .heap(let s):
            writer._djWriteStringInto(s, dst: &dst, remainingReserve: remainingReserve)
        case .inline(let w0, let w1, let w2):
            let len = Int(w2 &>> 56)
            if len == 0 {
                JSONWriter._djStore2(dst, 0, 0x2222)
                dst = dst.advanced(by: 2)
                return
            }
            var words = (w0.littleEndian, w1.littleEndian, w2.littleEndian, UInt64(0))
            var needsEscape = false
            withUnsafeBytes(of: &words) { raw in
                let src = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
                let m = dj_string_special_mask32(src)
                let validMask: UInt32 = (UInt32(1) &<< len) &- 1
                if (m & validMask) == 0 {
                    dst[0] = 0x22
                    let out = dst.advanced(by: 1)
                    UnsafeMutableRawPointer(out).storeBytes(of: w0.littleEndian, as: UInt64.self)
                    if len > 8 {
                        UnsafeMutableRawPointer(out.advanced(by: 8)).storeBytes(
                            of: w1.littleEndian, as: UInt64.self)
                    }
                    if len > 16 {
                        UnsafeMutableRawPointer(out.advanced(by: 16)).storeBytes(
                            of: w2.littleEndian, as: UInt64.self)
                    }
                    out[len] = 0x22
                    dst = out.advanced(by: len &+ 1)
                } else {
                    needsEscape = true
                }
            }
            if needsEscape {
                writer._djCommitUnchecked(dst)
                self.encode(to: &writer)
                dst = writer._djBeginUnchecked(remainingReserve)
            }
        }
    }

    /// Branchless inline construction from `>= 24` readable ASCII bytes (`0 <= count <= 23`).
    @inlinable
    @inline(__always)
    static func makeInline24(_ start: UnsafePointer<UInt8>, count: Int) -> DirectStr {
        let r0 = UnsafeRawPointer(start).loadUnaligned(as: UInt64.self).littleEndian
        let r1 = UnsafeRawPointer(start.advanced(by: 8)).loadUnaligned(as: UInt64.self)
            .littleEndian
        let r2 = UnsafeRawPointer(start.advanced(by: 16)).loadUnaligned(as: UInt64.self)
            .littleEndian
        let c = Int32(count)
        return DirectStr(
            inlineW0: r0 & dj_mask24_w0(c),
            w1: r1 & dj_mask24_w1(c),
            w2: (r2 & dj_mask24_w2(c)) | (UInt64(count) &<< 56)
        )
    }
}
