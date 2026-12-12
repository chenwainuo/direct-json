import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

@usableFromInline
let directJSONTwoDigitLUT: StaticString = "00010203040506070809101112131415161718192021222324252627282930313233343536373839404142434445464748495051525354555657585960616263646566676869707172737475767778798081828384858687888990919293949596979899"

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
        self.buffer = stackBuffer.baseAddress!
        self.count = 0
        self.capacity = stackBuffer.count
        self.isHeapAllocated = false
    }

    deinit {
        if isHeapAllocated {
            free(buffer)
        }
    }

    @inlinable
    @inline(__always)
    public mutating func ensureCapacity(_ additional: Int) {
        if count &+ additional > capacity {
            grow(additional: additional)
        }
    }

    @usableFromInline
    @inline(never)
    mutating func grow(additional: Int) {
        let needed = count &+ additional
        var newCap = capacity &<< 1
        if newCap < needed {
            newCap = needed
        }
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
            if count > 0 {
                ptr.initialize(from: buffer, count: count)
            }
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
        let len = literal.utf8CodeUnitCount
        guard len > 0 else { return }
        ensureCapacity(len)
        buffer.advanced(by: count).initialize(from: literal.utf8Start, count: len)
        count &+= len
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
    public mutating func writeNull() {
        ensureCapacity(4)
        let dst = UnsafeMutableRawPointer(buffer.advanced(by: count))
        dst.storeBytes(of: UInt32(0x6C6C_756E).littleEndian, as: UInt32.self) // "null"
        count &+= 4
    }

    @inlinable
    @inline(__always)
    public mutating func writeBool(_ value: Bool) {
        if value {
            ensureCapacity(4)
            let dst = UnsafeMutableRawPointer(buffer.advanced(by: count))
            dst.storeBytes(of: UInt32(0x6575_7274).littleEndian, as: UInt32.self) // "true"
            count &+= 4
        } else {
            ensureCapacity(5)
            let dst = UnsafeMutableRawPointer(buffer.advanced(by: count))
            dst.storeBytes(of: UInt32(0x736C_6166).littleEndian, as: UInt32.self) // "fals"
            buffer.advanced(by: count &+ 4).pointee = 0x65 // 'e'
            count &+= 5
        }
    }

    @inlinable
    @inline(__always)
    public mutating func writeInt(_ value: Int) {
        writeInt64(Int64(value))
    }

    @inlinable
    @inline(__always)
    public mutating func writeInt64(_ value: Int64) {
        if value >= 0 {
            writeUInt64(UInt64(value))
            return
        }
        ensureCapacity(21)
        writeByteUnchecked(0x2D) // '-'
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
            let pairPtr = directJSONTwoDigitLUT.utf8Start.advanced(by: Int(value) &<< 1)
            let dst = buffer.advanced(by: count)
            dst.pointee = pairPtr.pointee
            dst.advanced(by: 1).pointee = pairPtr.advanced(by: 1).pointee
            count &+= 2
            return
        }
        if value < 10_000 {
            let hi = Int(value / 100)
            let lo = Int(value &- UInt64(hi) &* 100)
            let lut = directJSONTwoDigitLUT.utf8Start
            if hi >= 10 {
                ensureCapacity(4)
                let dst = buffer.advanced(by: count)
                let pHi = lut.advanced(by: hi &<< 1)
                let pLo = lut.advanced(by: lo &<< 1)
                dst.pointee = pHi.pointee
                dst.advanced(by: 1).pointee = pHi.advanced(by: 1).pointee
                dst.advanced(by: 2).pointee = pLo.pointee
                dst.advanced(by: 3).pointee = pLo.advanced(by: 1).pointee
                count &+= 4
            } else {
                ensureCapacity(3)
                let dst = buffer.advanced(by: count)
                let pLo = lut.advanced(by: lo &<< 1)
                dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: hi)
                dst.advanced(by: 1).pointee = pLo.pointee
                dst.advanced(by: 2).pointee = pLo.advanced(by: 1).pointee
                count &+= 3
            }
            return
        }
        writeUInt64Slow(value)
    }

    @usableFromInline
    @inline(never)
    mutating func writeUInt64Slow(_ value: UInt64) {
        ensureCapacity(20)
        var n = value
        var scratch = (
            UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
            UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
            UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0),
            UInt8(0), UInt8(0), UInt8(0), UInt8(0), UInt8(0)
        )
        let lut = directJSONTwoDigitLUT.utf8Start
        withUnsafeMutableBytes(of: &scratch) { raw in
            let base = raw.bindMemory(to: UInt8.self).baseAddress!
            var pos = 20
            while n >= 100 {
                let q = n / 100
                let rem = Int(n &- q &* 100)
                n = q
                pos &-= 2
                let pair = lut.advanced(by: rem &<< 1)
                base.advanced(by: pos).pointee = pair.pointee
                base.advanced(by: pos &+ 1).pointee = pair.advanced(by: 1).pointee
            }
            if n >= 10 {
                let rem = Int(n)
                pos &-= 2
                let pair = lut.advanced(by: rem &<< 1)
                base.advanced(by: pos).pointee = pair.pointee
                base.advanced(by: pos &+ 1).pointee = pair.advanced(by: 1).pointee
            } else {
                pos &-= 1
                base.advanced(by: pos).pointee = 0x30 &+ UInt8(truncatingIfNeeded: n)
            }
            let len = 20 &- pos
            buffer.advanced(by: count).initialize(from: base.advanced(by: pos), count: len)
            count &+= len
        }
    }

    @inlinable
    @inline(__always)
    public mutating func writeDouble(_ value: Double) throws(DirectJSONError) {
        guard value.isFinite else {
            throw .nonConformingFloat
        }
        formatDoubleRyu(value, into: &self)
    }

    @inlinable
    @inline(__always)
    public mutating func writeFloat(_ value: Float) throws(DirectJSONError) {
        guard value.isFinite else {
            throw .nonConformingFloat
        }
        formatFloatRyu(value, into: &self)
    }

    @inlinable
    @inline(__always)
    public mutating func writeString(_ value: borrowing String) {
        value.utf8Span.span.withUnsafeBytes { raw in
            writeQuotedUTF8(raw.bindMemory(to: UInt8.self))
        }
    }

    @inlinable
    public mutating func writeQuotedUTF8(_ utf8: UnsafeBufferPointer<UInt8>) {
        let len = utf8.count
        guard let start = utf8.baseAddress, len > 0 else {
            ensureCapacity(2)
            let dst = buffer.advanced(by: count)
            dst.pointee = 0x22
            dst.advanced(by: 1).pointee = 0x22
            count &+= 2
            return
        }

        // Single upfront reserve: opening '"' + closing '"' + 32B slack for speculative SIMD16 stores.
        ensureCapacity(len &+ 34)
        var dptr = buffer.advanced(by: count)
        dptr.pointee = 0x22 // opening '"'
        dptr = dptr.advanced(by: 1)

        var p = start
        let end = start.advanced(by: len)

        while true {
            let rem = p.distance(to: end)
            if rem >= 16 {
                let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                UnsafeMutableRawPointer(dptr).storeBytes(of: v, as: SIMD16<UInt8>.self)
                let bits = simd16StringSpecialBits(v)
                if bits == 0 {
                    p = p.advanced(by: 16)
                    dptr = dptr.advanced(by: 16)
                    continue
                }
                let idx = bits.trailingZeroBitCount &>> 2
                p = p.advanced(by: idx)
                dptr = dptr.advanced(by: idx)
                count = buffer.distance(to: dptr)
                writeEscapedByte(p.pointee)
                p = p.advanced(by: 1)
                ensureCapacity(p.distance(to: end) &+ 34)
                dptr = buffer.advanced(by: count)
                continue
            }

            if rem == 0 {
                dptr.pointee = 0x22
                count = buffer.distance(to: dptr) &+ 1
                return
            }

            // Short string / tail (1...15 bytes): strictly in-bounds SWAR 8B + 4B + scalar tail.
            if rem >= 8 {
                let rawWord = UnsafeRawPointer(p).loadUnaligned(as: UInt64.self)
                UnsafeMutableRawPointer(dptr).storeBytes(of: rawWord, as: UInt64.self)
                let w = rawWord.littleEndian
                let eqQ = w ^ 0x2222_2222_2222_2222
                let eqB = w ^ 0x5C5C_5C5C_5C5C_5C5C
                let special =
                    (((eqQ &- 0x0101_0101_0101_0101) & ~eqQ)
                    | ((eqB &- 0x0101_0101_0101_0101) & ~eqB)
                    | ((w &- 0x2020_2020_2020_2020) & ~w))
                    & 0x8080_8080_8080_8080
                if special == 0 {
                    p = p.advanced(by: 8)
                    dptr = dptr.advanced(by: 8)
                    continue
                }
                let idx = special.trailingZeroBitCount &>> 3
                p = p.advanced(by: idx)
                dptr = dptr.advanced(by: idx)
                count = buffer.distance(to: dptr)
                writeEscapedByte(p.pointee)
                p = p.advanced(by: 1)
                ensureCapacity(p.distance(to: end) &+ 34)
                dptr = buffer.advanced(by: count)
                continue
            }

            if rem >= 4 {
                let rawWord = UnsafeRawPointer(p).loadUnaligned(as: UInt32.self)
                UnsafeMutableRawPointer(dptr).storeBytes(of: rawWord, as: UInt32.self)
                let w = rawWord.littleEndian
                let eqQ = w ^ 0x2222_2222
                let eqB = w ^ 0x5C5C_5C5C
                let special =
                    (((eqQ &- 0x0101_0101) & ~eqQ)
                    | ((eqB &- 0x0101_0101) & ~eqB)
                    | ((w &- 0x2020_2020) & ~w))
                    & 0x8080_8080
                if special == 0 {
                    p = p.advanced(by: 4)
                    dptr = dptr.advanced(by: 4)
                    continue
                }
                let idx = special.trailingZeroBitCount &>> 3
                p = p.advanced(by: idx)
                dptr = dptr.advanced(by: idx)
                count = buffer.distance(to: dptr)
                writeEscapedByte(p.pointee)
                p = p.advanced(by: 1)
                ensureCapacity(p.distance(to: end) &+ 34)
                dptr = buffer.advanced(by: count)
                continue
            }

            // Remaining 1...3 bytes: scalar fallback.
            while p < end {
                let b = p.pointee
                if b == 0x22 || b == 0x5C || b < 0x20 {
                    count = buffer.distance(to: dptr)
                    writeEscapedByte(b)
                    p = p.advanced(by: 1)
                    ensureCapacity(p.distance(to: end) &+ 34)
                    dptr = buffer.advanced(by: count)
                    continue
                }
                dptr.pointee = b
                p = p.advanced(by: 1)
                dptr = dptr.advanced(by: 1)
            }
            dptr.pointee = 0x22
            count = buffer.distance(to: dptr) &+ 1
            return
        }
    }

    @usableFromInline
    @inline(never)
    mutating func writeEscapedByte(_ b: UInt8) {
        switch b {
        case 0x22: // '"'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x22
            count &+= 2
        case 0x5C: // '\'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x5C
            count &+= 2
        case 0x08: // '\b'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x62
            count &+= 2
        case 0x0C: // '\f'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x66
            count &+= 2
        case 0x0A: // '\n'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x6E
            count &+= 2
        case 0x0D: // '\r'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x72
            count &+= 2
        case 0x09: // '\t'
            ensureCapacity(2)
            buffer.advanced(by: count).pointee = 0x5C
            buffer.advanced(by: count &+ 1).pointee = 0x74
            count &+= 2
        default:
            ensureCapacity(6)
            let dst = buffer.advanced(by: count)
            let hex = directJSONHexDigitsLower.utf8Start
            dst.pointee = 0x5C
            dst.advanced(by: 1).pointee = 0x75
            dst.advanced(by: 2).pointee = 0x30
            dst.advanced(by: 3).pointee = 0x30
            dst.advanced(by: 4).pointee = hex.advanced(by: Int(b >> 4)).pointee
            dst.advanced(by: 5).pointee = hex.advanced(by: Int(b & 0x0F)).pointee
            count &+= 6
        }
    }

    @inlinable
    @inline(__always)
    public mutating func writeValue<T: DirectJSONEncodable>(_ value: T) throws(DirectJSONError) {
        try value.encode(to: &self)
    }

    @inlinable
    @inline(__always)
    public mutating func writeRawJSON(_ raw: RawJSON) {
        raw.data.withUnsafeBytes { rawBuf in
            writeRawUTF8(rawBuf.bindMemory(to: UInt8.self))
        }
    }

    @inlinable
    @inline(__always)
    public mutating func writeRawJSONSlice(_ slice: RawJSONSlice) {
        writeRawUTF8(slice.utf8)
    }

    @inlinable
    @inline(__always)
    public mutating func writeStringSlice(_ slice: JSONStringSlice) {
        let len = slice.count
        ensureCapacity(len &+ 2)
        buffer.advanced(by: count).pointee = 0x22
        count &+= 1
        if len > 0 {
            buffer.advanced(by: count).initialize(from: slice.start, count: len)
            count &+= len
        }
        buffer.advanced(by: count).pointee = 0x22
        count &+= 1
    }

    @inlinable
    public mutating func writeObject(
        _ body: (inout JSONObjectWriter) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        writeByte(0x7B) // '{'
        var capturedError: DirectJSONError?
        withUnsafeMutablePointer(to: &self) { ptr in
            var obj = JSONObjectWriter(writer: ptr)
            do {
                try body(&obj)
            } catch let err as DirectJSONError {
                capturedError = err
            } catch {
                fatalError("Unexpected error: \(error)")
            }
        }
        if let capturedError {
            throw capturedError
        }
        writeByte(0x7D) // '}'
    }

    @inlinable
    public mutating func writeArray(
        _ body: (inout JSONArrayWriter) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        writeByte(0x5B) // '['
        var capturedError: DirectJSONError?
        withUnsafeMutablePointer(to: &self) { ptr in
            var arr = JSONArrayWriter(writer: ptr)
            do {
                try body(&arr)
            } catch let err as DirectJSONError {
                capturedError = err
            } catch {
                fatalError("Unexpected error: \(error)")
            }
        }
        if let capturedError {
            throw capturedError
        }
        writeByte(0x5D) // ']'
    }

    @usableFromInline
    static func freeBuffer(_ ptr: UnsafeMutablePointer<UInt8>) {
        free(ptr)
    }

    @usableFromInline
    consuming func detachHeapBuffer() -> (UnsafeMutablePointer<UInt8>, Int) {
        let ptr = buffer
        let len = count
        discard self
        return (ptr, len)
    }

    public consuming func takeData() -> Data {
        let ptr = buffer
        let len = count
        let heap = isHeapAllocated
        discard self
        if heap {
            return Data(
                bytesNoCopy: ptr,
                count: len,
                deallocator: .free
            )
        }
        return Data(bytes: ptr, count: len)
    }

    public consuming func takeBytes() -> [UInt8] {
        let src = buffer
        let len = count
        let heap = isHeapAllocated
        discard self
        defer {
            if heap {
                free(src)
            }
        }
        return Array<UInt8>(capacity: len) { (out: inout OutputSpan<UInt8>) in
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
        let span = Span<UInt8>(
            _unsafeElements: UnsafeBufferPointer(start: UnsafePointer(buffer), count: count)
        )
        return try body(span)
    }

    @inlinable
    public borrowing func copyBytes(into destination: inout [UInt8]) {
        destination.removeAll(keepingCapacity: true)
        if count > 0 {
            destination.reserveCapacity(count)
            destination.append(contentsOf: UnsafeBufferPointer(start: UnsafePointer(buffer), count: count))
        }
    }

    public consuming func takeString() -> String {
        let src = buffer
        let len = count
        let heap = isHeapAllocated
        discard self
        defer {
            if heap {
                free(src)
            }
        }
        return makeStringFromValidUTF8(UnsafePointer(src), count: len)
    }
}

public struct JSONObjectWriter: ~Copyable {
    @usableFromInline
    let writer: UnsafeMutablePointer<JSONWriter>

    @usableFromInline
    var isFirst: Bool

    @inlinable
    @inline(__always)
    init(writer: UnsafeMutablePointer<JSONWriter>) {
        self.writer = writer
        self.isFirst = true
    }

    @inlinable
    @inline(__always)
    mutating func writeCommaAndKey(_ key: String) {
        if isFirst {
            isFirst = false
        } else {
            writer.pointee.writeByte(0x2C) // ','
        }
        writer.pointee.writeString(key)
        writer.pointee.writeByte(0x3A) // ':'
    }

    @inlinable
    @inline(__always)
    mutating func writeCommaAndStaticKey(_ key: StaticString) {
        if isFirst {
            isFirst = false
        } else {
            writer.pointee.writeByte(0x2C) // ','
        }
        key.withUTF8Buffer { utf8 in
            writer.pointee.writeQuotedUTF8(utf8)
        }
        writer.pointee.writeByte(0x3A) // ':'
    }

    @inlinable
    @inline(__always)
    public mutating func writeField<T: DirectJSONEncodable>(
        _ key: String,
        _ value: T
    ) throws(DirectJSONError) {
        writeCommaAndKey(key)
        try value.encode(to: &writer.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func writeField<T: DirectJSONEncodable>(
        _ key: StaticString,
        _ value: T
    ) throws(DirectJSONError) {
        writeCommaAndStaticKey(key)
        try value.encode(to: &writer.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func writeField(
        _ key: String,
        value body: (inout JSONWriter) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        writeCommaAndKey(key)
        try body(&writer.pointee)
    }
}

public struct JSONArrayWriter: ~Copyable {
    @usableFromInline
    let writer: UnsafeMutablePointer<JSONWriter>

    @usableFromInline
    var isFirst: Bool

    @inlinable
    @inline(__always)
    init(writer: UnsafeMutablePointer<JSONWriter>) {
        self.writer = writer
        self.isFirst = true
    }

    @inlinable
    @inline(__always)
    public mutating func write<T: DirectJSONEncodable>(
        _ value: T
    ) throws(DirectJSONError) {
        if isFirst {
            isFirst = false
        } else {
            writer.pointee.writeByte(0x2C) // ','
        }
        try value.encode(to: &writer.pointee)
    }

    @inlinable
    @inline(__always)
    public mutating func write(
        _ body: (inout JSONWriter) throws(DirectJSONError) -> Void
    ) throws(DirectJSONError) {
        if isFirst {
            isFirst = false
        } else {
            writer.pointee.writeByte(0x2C) // ','
        }
        try body(&writer.pointee)
    }
}
