import CDirectJSONSIMD
import Foundation

#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

@usableFromInline
let directJSONTwoDigitLUT: StaticString =
    "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899"

@usableFromInline
let directJSONHexDigitsLower: StaticString = "0123456789abcdef"

public struct JSONWriter: ~Copyable {
    @usableFromInline
    var buffer: UnsafeMutablePointer<UInt8>
    @usableFromInline
    var count: Int
    @usableFromInline
    var capacity: Int
    @usableFromInline
    var isHeapAllocated: Bool

    @inlinable
    public init(initialCapacity: Int = 512) {
        let cap = Swift.max(64, initialCapacity)
        guard let raw = malloc(cap) else {
            fatalError("Out of memory allocating JSONWriter buffer")
        }
        self.buffer = raw.assumingMemoryBound(to: UInt8.self)
        self.count = 0
        self.capacity = cap
        self.isHeapAllocated = true
    }

    @inlinable
    @inline(__always)
    init(stackBuffer: UnsafeMutableBufferPointer<UInt8>) {
        if let base = stackBuffer.baseAddress, stackBuffer.count > 0 {
            self.buffer = base
            self.capacity = stackBuffer.count
        } else {
            self.buffer = UnsafeMutablePointer<UInt8>(bitPattern: 1)!
            self.capacity = 0
        }
        self.count = 0
        self.isHeapAllocated = false
    }

    deinit { if isHeapAllocated { free(buffer) } }

    /// Single-compare overflow- & negative-safe capacity guard (`0 <= count <= capacity` invariant).
    @inlinable
    @inline(__always)
    public mutating func ensureCapacity(_ additional: Int) {
        if UInt(bitPattern: additional) > UInt(bitPattern: capacity &- count) {
            grow(additional: additional)
        }
    }

    @usableFromInline
    @inline(never)
    mutating func grow(additional: Int) {
        precondition(
            additional >= 0,
            "JSONWriter.ensureCapacity requires non-negative additional bytes"
        )
        let (needed, overflow) = count.addingReportingOverflow(additional)
        precondition(!overflow && needed >= 0, "JSONWriter buffer size overflow")
        let doubled = capacity <= (Int.max >> 1) ? (capacity &<< 1) : Int.max
        let newCap = Swift.max(64, Swift.max(doubled, needed))
        if isHeapAllocated {
            guard let raw = realloc(buffer, newCap) else {
                fatalError("Out of memory growing JSONWriter buffer")
            }
            buffer = raw.assumingMemoryBound(to: UInt8.self)
        } else {
            guard let raw = malloc(newCap) else {
                fatalError("Out of memory growing JSONWriter buffer")
            }
            let ptr = raw.assumingMemoryBound(to: UInt8.self)
            if count > 0 { ptr.initialize(from: buffer, count: count) }
            buffer = ptr
            isHeapAllocated = true
        }
        capacity = newCap
    }

    @inlinable
    @inline(__always)
    public mutating func writeByte(_ byte: UInt8) {
        ensureCapacity(1)
        buffer.advanced(by: count).pointee = byte
        count &+= 1
    }

    @inlinable
    @inline(__always)
    public mutating func writeByteUnchecked(_ byte: UInt8) {
        buffer.advanced(by: count).pointee = byte
        count &+= 1
    }

    @inlinable
    @inline(__always)
    public mutating func writeStaticBytes(_ literal: StaticString) {
        if literal.hasPointerRepresentation {
            let len = literal.utf8CodeUnitCount
            guard len > 0 else { return }
            ensureCapacity(len)
            buffer.advanced(by: count).initialize(from: literal.utf8Start, count: len)
            count &+= len
        } else {
            literal.withUTF8Buffer { writeRawUTF8($0) }
        }
    }

    @inlinable
    @inline(__always)
    public mutating func writeRawUTF8(_ utf8: UnsafeBufferPointer<UInt8>) {
        guard let src = utf8.baseAddress, utf8.count > 0 else { return }
        ensureCapacity(utf8.count)
        buffer.advanced(by: count).initialize(from: src, count: utf8.count)
        count &+= utf8.count
    }

    @inlinable
    @inline(__always)
    public mutating func writeRawSpan(_ span: Span<UInt8>) {
        span.withUnsafeBytes { writeRawUTF8($0.bindMemory(to: UInt8.self)) }
    }

    @inlinable
    @inline(__always)
    public mutating func writeNull() {
        ensureCapacity(4)
        UnsafeMutableRawPointer(buffer.advanced(by: count)).storeBytes(
            of: UInt32(0x6C6C_756E).littleEndian,
            as: UInt32.self
        )
        count &+= 4
    }

    @inlinable
    @inline(__always)
    public mutating func writeBool(_ value: Bool) {
        if value {
            ensureCapacity(4)
            UnsafeMutableRawPointer(buffer.advanced(by: count)).storeBytes(
                of: UInt32(0x6575_7274).littleEndian,
                as: UInt32.self
            )
            count &+= 4
        } else {
            ensureCapacity(5)
            UnsafeMutableRawPointer(buffer.advanced(by: count)).storeBytes(
                of: UInt32(0x736C_6166).littleEndian,
                as: UInt32.self
            )
            buffer.advanced(by: count &+ 4).pointee = 0x65
            count &+= 5
        }
    }

    @inlinable
    @inline(__always)
    public mutating func writeInt(_ value: Int) { writeInt64(Int64(value)) }

    @inlinable
    @inline(__always)
    public mutating func writeInt64(_ value: Int64) {
        ensureCapacity(21)
        let start = buffer.advanced(by: count)
        let end = _djWriteInt64Unchecked(value, to: start)
        count &+= start.distance(to: end)
    }

    @inlinable
    @inline(__always)
    public mutating func writeUInt64(_ value: UInt64) {
        ensureCapacity(20)
        let start = buffer.advanced(by: count)
        let end = _djWriteUInt64Unchecked(value, to: start)
        count &+= start.distance(to: end)
    }

    @inlinable
    @inline(__always)
    public mutating func writeDouble(_ value: Double) throws(DirectJSONError) {
        guard value.isFinite else { throw .nonConformingFloat }
        formatDoubleRyu(value, into: &self)
    }

    @inlinable
    @inline(__always)
    public mutating func writeFloat(_ value: Float) throws(DirectJSONError) {
        guard value.isFinite else { throw .nonConformingFloat }
        formatFloatRyu(value, into: &self)
    }

    @inlinable
    @inline(__always)
    public mutating func _djBeginUnchecked(_ needed: Int) -> UnsafeMutablePointer<UInt8> {
        ensureCapacity(needed)
        return buffer.advanced(by: count)
    }

    @inlinable
    @inline(__always)
    public mutating func _djCommitUnchecked(_ dst: UnsafeMutablePointer<UInt8>) {
        count = buffer.distance(to: dst)
    }

    @inlinable
    @inline(__always)
    public static func _djFastStringBytes(_ value: borrowing String) -> Int {
        #if (arch(x86_64) || arch(arm64)) && _endian(little)
            let (w0, w1) = unsafeBitCast(value, to: (UInt64, UInt64).self)
            let disc = UInt8(truncatingIfNeeded: w1 &>> 56)
            if (disc & 0x20) != 0 { return Int(disc & 0x0F) }
            if (disc & 0x7F) == 0 && (w0 & 0x1000_0000_0000_0000) != 0 {
                return Int(w0 & 0x0000_FFFF_FFFF_FFFF)
            }
        #endif
        return value.utf8.count
    }

    @inlinable
    @inline(__always)
    public static func _djStore2(_ dst: UnsafeMutablePointer<UInt8>, _ offset: Int, _ val: UInt16) {
        UnsafeMutableRawPointer(dst.advanced(by: offset)).storeBytes(
            of: val.littleEndian,
            as: UInt16.self
        )
    }

    @inlinable
    @inline(__always)
    public static func _djStore4(_ dst: UnsafeMutablePointer<UInt8>, _ offset: Int, _ val: UInt32) {
        UnsafeMutableRawPointer(dst.advanced(by: offset)).storeBytes(
            of: val.littleEndian,
            as: UInt32.self
        )
    }

    @inlinable
    @inline(__always)
    public static func _djStore8(_ dst: UnsafeMutablePointer<UInt8>, _ offset: Int, _ val: UInt64) {
        UnsafeMutableRawPointer(dst.advanced(by: offset)).storeBytes(
            of: val.littleEndian,
            as: UInt64.self
        )
    }

    @inlinable
    @inline(__always)
    public static func _djWriteNullUnchecked(_ dst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
        UnsafeMutableRawPointer(dst).storeBytes(
            of: UInt32(0x6C6C_756E).littleEndian,
            as: UInt32.self
        )
        return dst.advanced(by: 4)
    }

    @inlinable
    @inline(__always)
    public static func _djWriteBoolUnchecked(_ value: Bool, to dst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
        if value {
            UnsafeMutableRawPointer(dst).storeBytes(
                of: UInt32(0x6575_7274).littleEndian,
                as: UInt32.self
            )
            return dst.advanced(by: 4)
        }
        UnsafeMutableRawPointer(dst).storeBytes(
            of: UInt32(0x736C_6166).littleEndian,
            as: UInt32.self
        )
        dst[4] = 0x65
        return dst.advanced(by: 5)
    }

    @inlinable
    @inline(__always)
    public mutating func _djWriteDoubleInto(
        _ value: Double,
        dst: inout UnsafeMutablePointer<UInt8>
    ) throws(DirectJSONError) {
        guard value.isFinite else {
            count = buffer.distance(to: dst)
            throw .nonConformingFloat
        }
        dst = _djWriteDoubleUnchecked(value, to: dst)
    }

    @inlinable
    @inline(__always)
    public mutating func _djWriteStringInto(
        _ value: borrowing String,
        dst: inout UnsafeMutablePointer<UInt8>,
        remainingReserve: Int
    ) {
        #if (arch(x86_64) || arch(arm64)) && _endian(little)
            let (w0, w1) = unsafeBitCast(value, to: (UInt64, UInt64).self)
            let disc = UInt8(truncatingIfNeeded: w1 &>> 56)
            if (disc & 0x20) != 0 {
                let len = Int(disc & 0x0F)
                if len == 0 {
                    UnsafeMutableRawPointer(dst).storeBytes(
                        of: UInt16(0x2222).littleEndian,
                        as: UInt16.self
                    )
                    dst = dst.advanced(by: 2)
                    return
                }
                if len <= 8 {
                    let pad: UInt64 = len == 8 ? 0 : (0x2020_2020_2020_2020 &<< (len &<< 3))
                    if Self.swarQuoteSpecial64(w0 | pad) == 0 {
                        dst[0] = 0x22
                        UnsafeMutableRawPointer(dst.advanced(by: 1)).storeBytes(
                            of: w0.littleEndian,
                            as: UInt64.self
                        )
                        dst[len &+ 1] = 0x22
                        dst = dst.advanced(by: len &+ 2)
                        return
                    }
                } else {
                    let rem = len &- 8
                    let mask1 = ~UInt64(0) &>> ((8 &- rem) &<< 3)
                    let pad1: UInt64 = 0x2020_2020_2020_2020 &<< (rem &<< 3)
                    let v1 = (w1 & mask1) | pad1
                    if (Self.swarQuoteSpecial64(w0) | Self.swarQuoteSpecial64(v1)) == 0 {
                        dst[0] = 0x22
                        UnsafeMutableRawPointer(dst.advanced(by: 1)).storeBytes(
                            of: w0.littleEndian,
                            as: UInt64.self
                        )
                        UnsafeMutableRawPointer(dst.advanced(by: 9)).storeBytes(
                            of: w1.littleEndian,
                            as: UInt64.self
                        )
                        dst[len &+ 1] = 0x22
                        dst = dst.advanced(by: len &+ 2)
                        return
                    }
                }
                dst = _djWriteSmallStringEscapedInto(w0: w0, w1: w1, len: len, dst: dst, remainingReserve: remainingReserve)
                return
            }
            if (disc & 0x7F) == 0 && (w0 & 0x1000_0000_0000_0000) != 0 {
                let len = Int(w0 & 0x0000_FFFF_FFFF_FFFF)
                let start = UnsafePointer<UInt8>(bitPattern: UInt(w1 & 0x00FF_FFFF_FFFF_FFFF) &+ 32)!
                dst = _djWriteLargeUTF8Into(start: start, len: len, dst: dst, remainingReserve: remainingReserve)
                _fixLifetime(value)
                return
            }
        #endif
        dst = _djWriteFallbackStringInto(value, dst: dst, remainingReserve: remainingReserve)
    }

    @usableFromInline
    @inline(never)
    mutating func _djWriteSmallStringEscapedInto(
        w0: UInt64,
        w1: UInt64,
        len: Int,
        dst: UnsafeMutablePointer<UInt8>,
        remainingReserve: Int
    ) -> UnsafeMutablePointer<UInt8> {
        count = buffer.distance(to: dst)
        writeSmallStringEscapedSlow(w0: w0, w1: w1, len: len)
        if remainingReserve > 0 { ensureCapacity(remainingReserve) }
        return buffer.advanced(by: count)
    }

    @usableFromInline
    @inline(never)
    mutating func _djWriteLargeUTF8Into(
        start: UnsafePointer<UInt8>,
        len: Int,
        dst: UnsafeMutablePointer<UInt8>,
        remainingReserve: Int
    ) -> UnsafeMutablePointer<UInt8> {
        dst[0] = 0x22
        let dptr = dst.advanced(by: 1)
        if len >= 32 {
            var p = start
            var d = dptr
            let lastStart = start.advanced(by: len &- 32)
            while p < lastStart {
                if dj_copy_check_escape32(p, d) != 0 {
                    count = buffer.distance(to: dst)
                    writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: p, writtenDst: d)
                    if remainingReserve > 0 { ensureCapacity(remainingReserve) }
                    return buffer.advanced(by: count)
                }
                p = p.advanced(by: 32)
                d = d.advanced(by: 32)
            }
            if dj_copy_check_escape32(lastStart, dptr.advanced(by: len &- 32)) == 0 {
                dptr[len] = 0x22
                return dptr.advanced(by: len &+ 1)
            }
            count = buffer.distance(to: dst)
            writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: p, writtenDst: d)
            if remainingReserve > 0 { ensureCapacity(remainingReserve) }
            return buffer.advanced(by: count)
        }
        if len >= 16 {
            if dj_copy_check_escape16(start, dptr) == 0
                && (len == 16
                    || dj_copy_check_escape16(
                        start.advanced(by: len &- 16), dptr.advanced(by: len &- 16)) == 0)
            {
                dptr[len] = 0x22
                return dptr.advanced(by: len &+ 1)
            }
            count = buffer.distance(to: dst)
            writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: start, writtenDst: dptr)
            if remainingReserve > 0 { ensureCapacity(remainingReserve) }
            return buffer.advanced(by: count)
        }
        count = buffer.distance(to: dst)
        writeQuotedUTF8(UnsafeBufferPointer(start: start, count: len))
        if remainingReserve > 0 { ensureCapacity(remainingReserve) }
        return buffer.advanced(by: count)
    }

    @usableFromInline
    @inline(never)
    mutating func _djWriteFallbackStringInto(
        _ value: borrowing String,
        dst: UnsafeMutablePointer<UInt8>,
        remainingReserve: Int
    ) -> UnsafeMutablePointer<UInt8> {
        count = buffer.distance(to: dst)
        writeString(value)
        if remainingReserve > 0 { ensureCapacity(remainingReserve) }
        return buffer.advanced(by: count)
    }

    @inlinable
    @inline(__always)
    public mutating func writeString(_ value: borrowing String) {
        #if (arch(x86_64) || arch(arm64)) && _endian(little)
            let (w0, w1) = unsafeBitCast(value, to: (UInt64, UInt64).self)
            let disc = UInt8(truncatingIfNeeded: w1 &>> 56)
            if (disc & 0x20) != 0 {
                // Swift 64-bit Small String (0...15 UTF-8 bytes directly in w0, w1)
                let len = Int(disc & 0x0F)
                if len == 0 {
                    ensureCapacity(2)
                    UnsafeMutableRawPointer(buffer.advanced(by: count)).storeBytes(
                        of: UInt16(0x2222).littleEndian,
                        as: UInt16.self
                    )
                    count &+= 2
                    return
                }
                if len <= 8 {
                    let pad: UInt64 = len == 8 ? 0 : (0x2020_2020_2020_2020 &<< (len &<< 3))
                    if Self.swarQuoteSpecial64(w0 | pad) == 0 {
                        ensureCapacity(10)
                        let dst = buffer.advanced(by: count)
                        dst[0] = 0x22
                        UnsafeMutableRawPointer(dst.advanced(by: 1)).storeBytes(
                            of: w0.littleEndian,
                            as: UInt64.self
                        )
                        dst[len &+ 1] = 0x22
                        count &+= len &+ 2
                        return
                    }
                    writeSmallStringEscapedSlow(w0: w0, w1: w1, len: len)
                    return
                }
                let rem = len &- 8
                let mask1 = ~UInt64(0) &>> ((8 &- rem) &<< 3)
                let pad1: UInt64 = 0x2020_2020_2020_2020 &<< (rem &<< 3)
                let v1 = (w1 & mask1) | pad1
                if (Self.swarQuoteSpecial64(w0) | Self.swarQuoteSpecial64(v1)) == 0 {
                    ensureCapacity(18)
                    let dst = buffer.advanced(by: count)
                    dst[0] = 0x22
                    UnsafeMutableRawPointer(dst.advanced(by: 1)).storeBytes(
                        of: w0.littleEndian,
                        as: UInt64.self
                    )
                    UnsafeMutableRawPointer(dst.advanced(by: 9)).storeBytes(
                        of: w1.littleEndian,
                        as: UInt64.self
                    )
                    dst[len &+ 1] = 0x22
                    count &+= len &+ 2
                    return
                }
                writeSmallStringEscapedSlow(w0: w0, w1: w1, len: len)
                return
            }
            if (disc & 0x7F) == 0 && (w0 & 0x1000_0000_0000_0000) != 0 {
                let len = Int(w0 & 0x0000_FFFF_FFFF_FFFF)
                let ptr = UnsafePointer<UInt8>(bitPattern: UInt(w1 & 0x00FF_FFFF_FFFF_FFFF) &+ 32)!
                writeQuotedUTF8(UnsafeBufferPointer(start: ptr, count: len))
                _fixLifetime(value)
                return
            }
        #endif
        value.utf8Span.span.withUnsafeBytes { writeQuotedUTF8($0.bindMemory(to: UInt8.self)) }
    }

    @usableFromInline
    @inline(never)
    mutating func writeSmallStringEscapedSlow(w0: UInt64, w1: UInt64, len: Int) {
        var pair = (w0.littleEndian, w1.littleEndian)
        withUnsafeBytes(of: &pair) { raw in
            let p = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
            ensureCapacity(len &+ 2)
            buffer.advanced(by: count).pointee = 0x22
            count &+= 1
            writeQuotedUTF8EscapedSlow(
                start: p,
                len: len,
                resumeAt: p,
                writtenDst: buffer.advanced(by: count)
            )
        }
    }

    @inlinable
    @inline(__always)
    static func swarQuoteSpecial64(_ w: UInt64) -> UInt64 {
        let q = w ^ 0x2222_2222_2222_2222
        let b = w ^ 0x5C5C_5C5C_5C5C_5C5C
        return
            (((q &- 0x0101_0101_0101_0101) & ~q) | ((b &- 0x0101_0101_0101_0101) & ~b)
            | ((w &- 0x2020_2020_2020_2020) & ~w)) & 0x8080_8080_8080_8080
    }

    @inlinable
    @inline(__always)
    static func swarQuoteSpecial32(_ w: UInt32) -> UInt32 {
        let q = w ^ 0x2222_2222
        let b = w ^ 0x5C5C_5C5C
        return (((q &- 0x0101_0101) & ~q) | ((b &- 0x0101_0101) & ~b) | ((w &- 0x2020_2020) & ~w))
            & 0x8080_8080
    }

    @inlinable
    @inline(__always)
    public mutating func writeQuotedUTF8(_ utf8: UnsafeBufferPointer<UInt8>) {
        let len = utf8.count
        guard let start = utf8.baseAddress, len > 0 else {
            ensureCapacity(2)
            let dst = buffer.advanced(by: count)
            dst[0] = 0x22
            dst[1] = 0x22
            count &+= 2
            return
        }

        ensureCapacity(len &+ 2)
        let openDst = buffer.advanced(by: count)
        openDst[0] = 0x22
        let dptr = openDst.advanced(by: 1)

        if len >= 32 {
            var p = start
            var d = dptr
            let lastStart = start.advanced(by: len &- 32)
            while p < lastStart {
                if dj_copy_check_escape32(p, d) != 0 {
                    writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: p, writtenDst: d)
                    return
                }
                p = p.advanced(by: 32)
                d = d.advanced(by: 32)
            }
            if dj_copy_check_escape32(lastStart, dptr.advanced(by: len &- 32)) != 0 {
                writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: p, writtenDst: d)
                return
            }
            dptr[len] = 0x22
            count &+= len &+ 2
            return
        }

        if len >= 16 {
            if dj_copy_check_escape16(start, dptr) != 0 {
                writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: start, writtenDst: dptr)
                return
            }
            if len > 16
                && dj_copy_check_escape16(
                    start.advanced(by: len &- 16), dptr.advanced(by: len &- 16)) != 0
            {
                writeQuotedUTF8EscapedSlow(
                    start: start,
                    len: len,
                    resumeAt: start.advanced(by: 16),
                    writtenDst: dptr.advanced(by: 16)
                )
                return
            }
            dptr[len] = 0x22
            count &+= len &+ 2
            return
        }

        if len >= 8 {
            let r0 = UnsafeRawPointer(start).loadUnaligned(as: UInt64.self)
            let r1 = UnsafeRawPointer(start.advanced(by: len &- 8)).loadUnaligned(as: UInt64.self)
            if (Self.swarQuoteSpecial64(r0.littleEndian) | Self.swarQuoteSpecial64(r1.littleEndian))
                == 0
            {
                UnsafeMutableRawPointer(dptr).storeBytes(of: r0, as: UInt64.self)
                UnsafeMutableRawPointer(dptr.advanced(by: len &- 8)).storeBytes(
                    of: r1,
                    as: UInt64.self
                )
                dptr[len] = 0x22
                count &+= len &+ 2
                return
            }
            writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: start, writtenDst: dptr)
            return
        }

        if len >= 4 {
            let r0 = UnsafeRawPointer(start).loadUnaligned(as: UInt32.self)
            let r1 = UnsafeRawPointer(start.advanced(by: len &- 4)).loadUnaligned(as: UInt32.self)
            if (Self.swarQuoteSpecial32(r0.littleEndian) | Self.swarQuoteSpecial32(r1.littleEndian))
                == 0
            {
                UnsafeMutableRawPointer(dptr).storeBytes(of: r0, as: UInt32.self)
                UnsafeMutableRawPointer(dptr.advanced(by: len &- 4)).storeBytes(
                    of: r1,
                    as: UInt32.self
                )
                dptr[len] = 0x22
                count &+= len &+ 2
                return
            }
            writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: start, writtenDst: dptr)
            return
        }

        // 1...3 bytes
        var i = 0
        while i < len {
            let b = start[i]
            if b == 0x22 || b == 0x5C || b < 0x20 {
                writeQuotedUTF8EscapedSlow(
                    start: start,
                    len: len,
                    resumeAt: start.advanced(by: i),
                    writtenDst: dptr.advanced(by: i)
                )
                return
            }
            dptr[i] = b
            i &+= 1
        }
        dptr[len] = 0x22
        count &+= len &+ 2
    }

    @usableFromInline
    @inline(never)
    mutating func writeQuotedUTF8EscapedSlow(
        start: UnsafePointer<UInt8>,
        len: Int,
        resumeAt: UnsafePointer<UInt8>,
        writtenDst: UnsafeMutablePointer<UInt8>
    ) {
        count = buffer.distance(to: writtenDst)
        var p = resumeAt
        let end = start.advanced(by: len)
        while p < end {
            let b = p.pointee
            if b == 0x22 || b == 0x5C || b < 0x20 { writeEscapedByte(b) } else { writeByte(b) }
            p = p.advanced(by: 1)
        }
        writeByte(0x22)
    }

    @usableFromInline
    @inline(never)
    mutating func writeEscapedByte(_ b: UInt8) {
        let shortCode: UInt8
        switch b {
        case 0x22: shortCode = 0x22
        case 0x5C: shortCode = 0x5C
        case 0x08: shortCode = 0x62
        case 0x0C: shortCode = 0x66
        case 0x0A: shortCode = 0x6E
        case 0x0D: shortCode = 0x72
        case 0x09: shortCode = 0x74
        default:
            ensureCapacity(6)
            let dst = buffer.advanced(by: count)
            let hex = directJSONHexDigitsLower.utf8Start
            UnsafeMutableRawPointer(dst).storeBytes(
                of: UInt32(0x3030_755C).littleEndian,
                as: UInt32.self
            )
            dst[4] = hex[Int(b &>> 4)]
            dst[5] = hex[Int(b & 0x0F)]
            count &+= 6
            return
        }
        ensureCapacity(2)
        buffer[count] = 0x5C
        buffer[count &+ 1] = shortCode
        count &+= 2
    }

    @inlinable
    @inline(__always)
    public mutating func writeValue<T: DirectJSONEncodable & ~Escapable>(_ value: borrowing T)
        throws(DirectJSONError)
    { try value.encode(to: &self) }

    @inlinable
    @inline(__always)
    public mutating func writeRawJSON(_ raw: RawJSON) {
        raw.data.withUnsafeBytes { writeRawUTF8($0.bindMemory(to: UInt8.self)) }
    }

    @inlinable
    @inline(__always)
    public mutating func writeRawJSONSlice(_ slice: borrowing RawJSONSlice) {
        guard slice.count > 0 else { return }
        ensureCapacity(slice.count)
        buffer.advanced(by: count).initialize(from: slice.start, count: slice.count)
        count &+= slice.count
    }

    @inlinable
    @inline(__always)
    public mutating func writeStringSlice(_ slice: borrowing JSONStringSlice) {
        let len = slice.count
        ensureCapacity(len &+ 2)
        writeByteUnchecked(0x22)
        if len > 0 {
            buffer.advanced(by: count).initialize(from: slice.start, count: len)
            count &+= len
        }
        writeByteUnchecked(0x22)
    }

    @inlinable
    public mutating func writeObject(
        _ body: (inout JSONObjectWriter) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        writeByte(0x7B)
        var captured: DirectJSONError?
        withUnsafeMutablePointer(to: &self) { ptr in
            var obj = JSONObjectWriter(writer: ptr)
            do throws(DirectJSONError) { try body(&obj) } catch { captured = error }
        }
        if let captured { throw captured }
        writeByte(0x7D)
    }

    @inlinable
    public mutating func writeArray(_ body: (inout JSONArrayWriter) throws(DirectJSONError) -> Void)
        throws(DirectJSONError)
    {
        writeByte(0x5B)
        var captured: DirectJSONError?
        withUnsafeMutablePointer(to: &self) { ptr in
            var arr = JSONArrayWriter(writer: ptr)
            do throws(DirectJSONError) { try body(&arr) } catch { captured = error }
        }
        if let captured { throw captured }
        writeByte(0x5D)
    }

    @usableFromInline
    static func freeBuffer(_ ptr: UnsafeMutablePointer<UInt8>) { free(ptr) }

    @usableFromInline
    consuming func detachHeapBuffer() -> (UnsafeMutablePointer<UInt8>, Int) {
        let (ptr, len) = (buffer, count)
        discard self
        return (ptr, len)
    }

    public consuming func takeData() -> Data {
        let (ptr, len, cap, heap) = (buffer, count, capacity, isHeapAllocated)
        discard self
        if heap {
            if len == 0 {
                free(ptr)
                return Data()
            }
            var finalPtr = ptr
            if cap > 4096 && cap > len &+ (len &>> 1), let shrunk = realloc(ptr, len) {
                finalPtr = shrunk.assumingMemoryBound(to: UInt8.self)
            }
            return Data(bytesNoCopy: finalPtr, count: len, deallocator: .free)
        }
        return len == 0 ? Data() : Data(bytes: ptr, count: len)
    }

    public consuming func takeBytes() -> [UInt8] {
        let (src, len, heap) = (buffer, count, isHeapAllocated)
        discard self
        defer { if heap { free(src) } }
        return [UInt8](capacity: len) { out in
            out.withUnsafeMutableBufferPointer { dst, initializedCount in
                if len > 0 {
                    dst.baseAddress!.initialize(from: UnsafePointer(src), count: len)
                    initializedCount = len
                }
            }
        }
    }

    @inlinable
    @inline(__always)
    public borrowing func withSpan<R>(_ body: (Span<UInt8>) throws -> R) throws -> R {
        let buf =
            count > 0
            ? UnsafeBufferPointer(start: UnsafePointer(buffer), count: count)
            : UnsafeBufferPointer<UInt8>(start: nil, count: 0)
        return try body(Span<UInt8>(_unsafeElements: buf))
    }

    @inlinable
    public borrowing func copyBytes(into destination: inout [UInt8]) {
        destination.removeAll(keepingCapacity: true)
        if count > 0 {
            destination.reserveCapacity(count)
            destination.append(
                contentsOf: UnsafeBufferPointer(start: UnsafePointer(buffer), count: count)
            )
        }
    }

    public consuming func takeString() -> String {
        let (src, len, heap) = (buffer, count, isHeapAllocated)
        discard self
        defer { if heap { free(src) } }
        return len == 0 ? "" : makeStringFromValidUTF8(UnsafePointer(src), count: len)
    }
}

public struct JSONObjectWriter: ~Copyable {
    @usableFromInline
    let writer: UnsafeMutablePointer<JSONWriter>
    @usableFromInline
    var isFirst: Bool = true

    @inlinable
    @inline(__always)
    init(writer: UnsafeMutablePointer<JSONWriter>) { self.writer = writer }
    @inlinable
    @inline(__always)
    mutating func sep() { if isFirst { isFirst = false } else { writer.pointee.writeByte(0x2C) } }

    @inlinable
    @inline(__always)
    public mutating func writeField<T: DirectJSONEncodable & ~Escapable>(
        _ key: String,
        _ value: borrowing T
    ) throws(DirectJSONError) {
        sep()
        writer.pointee.writeString(key)
        writer.pointee.writeByte(0x3A)
        try value.encode(to: &writer.pointee)
    }
    @inlinable
    @inline(__always)
    public mutating func writeField<T: DirectJSONEncodable & ~Escapable>(
        _ key: StaticString,
        _ value: borrowing T
    ) throws(DirectJSONError) {
        sep()
        key.withUTF8Buffer { writer.pointee.writeQuotedUTF8($0) }
        writer.pointee.writeByte(0x3A)
        try value.encode(to: &writer.pointee)
    }
    @inlinable
    @inline(__always)
    public mutating func writeField(
        _ key: String,
        value body: (inout JSONWriter) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        sep()
        writer.pointee.writeString(key)
        writer.pointee.writeByte(0x3A)
        try body(&writer.pointee)
    }
}

public struct JSONArrayWriter: ~Copyable {
    @usableFromInline
    let writer: UnsafeMutablePointer<JSONWriter>
    @usableFromInline
    var isFirst: Bool = true

    @inlinable
    @inline(__always)
    init(writer: UnsafeMutablePointer<JSONWriter>) { self.writer = writer }
    @inlinable
    @inline(__always)
    mutating func sep() { if isFirst { isFirst = false } else { writer.pointee.writeByte(0x2C) } }

    @inlinable
    @inline(__always)
    public mutating func write<T: DirectJSONEncodable & ~Escapable>(_ value: borrowing T)
        throws(DirectJSONError)
    {
        sep()
        try value.encode(to: &writer.pointee)
    }
    @inlinable
    @inline(__always)
    public mutating func write(_ body: (inout JSONWriter) throws(DirectJSONError) -> Void)
        throws(DirectJSONError)
    {
        sep()
        try body(&writer.pointee)
    }
}
