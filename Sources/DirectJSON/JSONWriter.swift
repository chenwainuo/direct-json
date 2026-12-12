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
        if value >= 0 {
            writeUInt64(UInt64(value))
            return
        }
        ensureCapacity(21)
        writeByteUnchecked(0x2D)
        writeUInt64(0 &- UInt64(bitPattern: value))
    }

    @inlinable
    @inline(__always)
    public mutating func writeUInt64(_ value: UInt64) {
        if value < 10 {
            writeByte(0x30 &+ UInt8(truncatingIfNeeded: value))
            return
        }
        if value < 100 {
            ensureCapacity(2)
            writeTwoDigits(Int(value), to: buffer.advanced(by: count))
            count &+= 2
            return
        }
        if value < 10_000 {
            let hi = Int(value / 100)
            let lo = Int(value &- UInt64(hi) &* 100)
            if hi >= 10 {
                ensureCapacity(4)
                let dst = buffer.advanced(by: count)
                writeTwoDigits(hi, to: dst)
                writeTwoDigits(lo, to: dst.advanced(by: 2))
                count &+= 4
            } else {
                ensureCapacity(3)
                let dst = buffer.advanced(by: count)
                dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: hi)
                writeTwoDigits(lo, to: dst.advanced(by: 1))
                count &+= 3
            }
            return
        }
        writeUInt64Slow(value)
    }

    @usableFromInline
    @inline(never)
    mutating func writeUInt64Slow(_ value: UInt64) {
        let len: Int =
            value < 100_000_000_000_000_000
            ? ryuDecimalLength17(value)
            : (value < 1_000_000_000_000_000_000
                ? 18 : (value < 10_000_000_000_000_000_000 ? 19 : 20))
        ensureCapacity(len)
        writeDecimalDigits(value, length: len, to: buffer.advanced(by: count))
        count &+= len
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
    public mutating func writeString(_ value: borrowing String) {
        value.utf8Span.span.withUnsafeBytes { writeQuotedUTF8($0.bindMemory(to: UInt8.self)) }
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

        if len >= 16 {
            var p = start
            var d = dptr
            let lastStart = start.advanced(by: len &- 16)
            while p < lastStart {
                let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                if !simd16MaskZero(simd16StringSpecialMask(v)) {
                    writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: p, writtenDst: d)
                    return
                }
                UnsafeMutableRawPointer(d).storeBytes(of: v, as: SIMD16<UInt8>.self)
                p = p.advanced(by: 16)
                d = d.advanced(by: 16)
            }
            let vTail = UnsafeRawPointer(lastStart).loadUnaligned(as: SIMD16<UInt8>.self)
            if !simd16MaskZero(simd16StringSpecialMask(vTail)) {
                writeQuotedUTF8EscapedSlow(start: start, len: len, resumeAt: p, writtenDst: d)
                return
            }
            UnsafeMutableRawPointer(dptr.advanced(by: len &- 16)).storeBytes(
                of: vTail,
                as: SIMD16<UInt8>.self
            )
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
