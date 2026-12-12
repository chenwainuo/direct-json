@inlinable
@inline(__always)
func simd64ToBitmask64(
    _ m0: SIMDMask<SIMD16<Int8>>,
    _ m1: SIMDMask<SIMD16<Int8>>,
    _ m2: SIMDMask<SIMD16<Int8>>,
    _ m3: SIMDMask<SIMD16<Int8>>
) -> UInt64 {
    let bitMask = SIMD16<UInt8>(
        0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80,
        0x01, 0x02, 0x04, 0x08, 0x10, 0x20, 0x40, 0x80
    )
    let t0 = unsafeBitCast(m0, to: SIMD16<UInt8>.self) & bitMask
    let t1 = unsafeBitCast(m1, to: SIMD16<UInt8>.self) & bitMask
    let t2 = unsafeBitCast(m2, to: SIMD16<UInt8>.self) & bitMask
    let t3 = unsafeBitCast(m3, to: SIMD16<UInt8>.self) & bitMask

    let s0 = SIMD16<UInt8>(lowHalf: t0.evenHalf &+ t0.oddHalf, highHalf: t1.evenHalf &+ t1.oddHalf)
    let s1 = SIMD16<UInt8>(lowHalf: t2.evenHalf &+ t2.oddHalf, highHalf: t3.evenHalf &+ t3.oddHalf)
    let u = SIMD16<UInt8>(lowHalf: s0.evenHalf &+ s0.oddHalf, highHalf: s1.evenHalf &+ s1.oddHalf)
    let packed = u.evenHalf &+ u.oddHalf
    return unsafeBitCast(packed, to: UInt64.self).littleEndian
}

@inlinable
@inline(__always)
func simd64StringMask(
    quoteMask: UInt64,
    bsMask: UInt64,
    hasBackslash: Bool,
    prevEscaped: inout Bool,
    prevInString: inout Bool
) -> UInt64 {
    let validQuotes: UInt64
    if !hasBackslash {
        if prevEscaped {
            prevEscaped = false
            validQuotes = quoteMask & ~UInt64(1)
        } else {
            validQuotes = quoteMask
        }
    } else {
        let prevEscBit: UInt64 = prevEscaped ? 1 : 0
        let m = bsMask & ~prevEscBit
        let starts = m & ~(m &<< 1)
        let evenMask: UInt64 = 0x5555_5555_5555_5555
        let oddMask: UInt64 = 0xAAAA_AAAA_AAAA_AAAA
        let evenFollows = (m &+ (starts & evenMask)) ^ m
        let oddFollows = (m &+ (starts & oddMask)) ^ m
        let escaped = (evenFollows & oddMask) | (oddFollows & evenMask) | prevEscBit
        prevEscaped = ((m & ~escaped) &>> 63) != 0
        validQuotes = quoteMask & ~escaped
    }

    var strMask = validQuotes
    strMask ^= strMask &<< 1
    strMask ^= strMask &<< 2
    strMask ^= strMask &<< 4
    strMask ^= strMask &<< 8
    strMask ^= strMask &<< 16
    strMask ^= strMask &<< 32
    if prevInString {
        strMask = ~strMask
    }
    prevInString = (strMask & (UInt64(1) &<< 63)) != 0
    return strMask
}

@inlinable
@inline(__always)
func simd16ToBitmask16(_ mask: SIMDMask<SIMD16<Int8>>) -> UInt16 {
    let bytes = unsafeBitCast(mask, to: SIMD16<UInt8>.self)
    let weights = SIMD16<UInt8>(
        1, 2, 4, 8, 16, 32, 64, 128,
        1, 2, 4, 8, 16, 32, 64, 128
    )
    let masked = bytes & weights
    let lo = UInt16(masked.lowHalf.wrappedSum())
    let hi = UInt16(masked.highHalf.wrappedSum())
    return lo | (hi &<< 8)
}

@usableFromInline
let pow10Table: InlineArray<23, Double> = [
    1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11,
    1e12, 1e13, 1e14, 1e15, 1e16, 1e17, 1e18, 1e19, 1e20, 1e21, 1e22,
]

@usableFromInline
let floatPow10Table: InlineArray<11, Float> = [
    1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10,
]

@inlinable
@inline(__always)
func simd16MaskBits(_ mask: SIMDMask<SIMD16<Int8>>) -> UInt64 {
    let bytes = unsafeBitCast(mask, to: SIMD16<UInt8>.self)
    let u16 = unsafeBitCast(bytes, to: SIMD8<UInt16>.self)
    let narrowed = SIMD8<UInt8>(truncatingIfNeeded: u16 &>> 4)
    return unsafeBitCast(narrowed, to: UInt64.self).littleEndian
}

@inlinable
@inline(__always)
func simd16StringSpecialBits(_ v: SIMD16<UInt8>) -> UInt64 {
    let special =
        (v .== SIMD16<UInt8>(repeating: 0x22))
        .| (v .== SIMD16<UInt8>(repeating: 0x5C))
        .| (v .< SIMD16<UInt8>(repeating: 0x20))
    return simd16MaskBits(special)
}

@inlinable
@inline(__always)
func simd16HighByteBits(_ v: SIMD16<UInt8>) -> UInt64 {
    simd16MaskBits(v .>= SIMD16<UInt8>(repeating: 0x80))
}

@inlinable
@inline(__always)
func simd16WhitespaceBits(_ v: SIMD16<UInt8>) -> UInt64 {
    let isWS =
        (v .== SIMD16<UInt8>(repeating: 0x20))
        .| (v .== SIMD16<UInt8>(repeating: 0x0A))
        .| (v .== SIMD16<UInt8>(repeating: 0x0D))
        .| (v .== SIMD16<UInt8>(repeating: 0x09))
    return simd16MaskBits(isWS)
}

@inlinable
@inline(__always)
func isEightDigits(_ chunk: UInt64) -> Bool {
    (((chunk &+ 0x4646_4646_4646_4646) | (chunk &- 0x3030_3030_3030_3030))
        & 0x8080_8080_8080_8080) == 0
}

@inlinable
@inline(__always)
func parseEightDigits(_ chunk: UInt64) -> UInt64 {
    let val = chunk &- 0x3030_3030_3030_3030
    let det = ((val &* 10) &+ (val &>> 8)) & 0x00FF_00FF_00FF_00FF
    let det2 = ((det &* 100) &+ (det &>> 16)) & 0x0000_FFFF_0000_FFFF
    return ((det2 &* 10_000) &+ (det2 &>> 32)) & 0xFFFF_FFFF
}

@inlinable
@inline(__always)
func makeStringFromValidUTF8(_ start: UnsafePointer<UInt8>, count: Int) -> String {
    if count == 0 {
        return ""
    }
    return String(unsafeUninitializedCapacity: count) { dst in
        dst.baseAddress!.initialize(from: start, count: count)
        return count
    }
}

@inlinable
@inline(__always)
func simd16StringMask(
    quoteMask: UInt16,
    bsMask: UInt16,
    prevEscaped: inout Bool,
    prevInString: inout Bool
) -> (strMask: UInt16, validQuotes: UInt16) {
    let validQuotes: UInt16
    if bsMask == 0 && !prevEscaped {
        validQuotes = quoteMask
    } else {
        let firstEscBit: UInt32 = prevEscaped ? 1 : 0
        let m = UInt32(bsMask) & ~firstEscBit
        let starts = m & ~(m &<< 1)
        let evenStarts = starts & 0x5555
        let evenCarries = (m &+ evenStarts) & 0xAAAA
        let oddStarts = starts & 0xAAAA
        let oddCarries = (m &+ oddStarts) & 0x15555
        let escaped = evenCarries | oddCarries | firstEscBit
        prevEscaped = (escaped &>> 16) != 0
        validQuotes = quoteMask & ~UInt16(truncatingIfNeeded: escaped)
    }

    var strMask = validQuotes
    strMask ^= strMask &<< 1
    strMask ^= strMask &<< 2
    strMask ^= strMask &<< 4
    strMask ^= strMask &<< 8
    if prevInString {
        strMask = ~strMask
    }
    prevInString = (strMask & 0x8000) != 0
    return (strMask, validQuotes)
}

public struct _DirectJSONParser: ~Copyable {
    @usableFromInline
    var cur: UnsafePointer<UInt8>

    @usableFromInline
    let end: UnsafePointer<UInt8>

    @usableFromInline
    let base: UnsafePointer<UInt8>

    @usableFromInline
    var depth: Int32

    @usableFromInline
    let maxDepth: Int32

    @usableFromInline
    let fastSkip: Bool

    @usableFromInline
    let arrayAllocationStrategy: DirectJSONArrayAllocationStrategy

    @usableFromInline
    let stringInterning: Bool

    @usableFromInline
    var prescanHighWaterMark: UnsafePointer<UInt8>

    @usableFromInline
    var keyScratchPtr: UnsafeMutablePointer<UInt8>?

    @usableFromInline
    var keyScratchCapacity: Int

    @usableFromInline
    var internSlots: UnsafeMutablePointer<String>?

    @inlinable
    public var currentOffset: Int {
        base.distance(to: cur)
    }

    @inlinable
    public var remainingBytes: Int {
        cur.distance(to: end)
    }

    @inlinable
    public var nestingDepth: Int {
        Int(depth)
    }

    @inlinable
    @inline(__always)
    public func saveCur() -> UnsafePointer<UInt8> {
        cur
    }

    @inlinable
    @inline(__always)
    public func saveDepth() -> Int32 {
        depth
    }

    @inlinable
    @inline(__always)
    public mutating func restore(cur: UnsafePointer<UInt8>, depth: Int32) {
        self.cur = cur
        self.depth = depth
    }

    @inlinable
    public init(
        buffer: UnsafeBufferPointer<UInt8>,
        maxDepth: Int = 512,
        fastSkip: Bool = false,
        arrayAllocationStrategy: DirectJSONArrayAllocationStrategy = .adaptive,
        stringInterning: Bool = false
    ) {
        if let baseAddress = buffer.baseAddress, buffer.count > 0 {
            self.cur = baseAddress
            self.end = baseAddress.advanced(by: buffer.count)
            self.base = baseAddress
        } else {
            let dummy = UnsafePointer<UInt8>(bitPattern: 1)!
            self.cur = dummy
            self.end = dummy
            self.base = dummy
        }
        self.depth = 0
        self.maxDepth = Int32(clamping: maxDepth)
        self.fastSkip = fastSkip
        self.arrayAllocationStrategy = arrayAllocationStrategy
        self.stringInterning = stringInterning
        self.prescanHighWaterMark = self.base
        self.keyScratchPtr = nil
        self.keyScratchCapacity = 0
        self.internSlots = nil
    }

    @inlinable
    deinit {
        if let keyScratchPtr {
            keyScratchPtr.deallocate()
        }
        if let internSlots {
            internSlots.deinitialize(count: 128)
            internSlots.deallocate()
        }
    }

    @usableFromInline
    @inline(never)
    mutating func internedString(start: UnsafePointer<UInt8>, count: Int) -> String {
        let slots: UnsafeMutablePointer<String>
        if let existingSlots = internSlots {
            slots = existingSlots
        } else {
            let allocated = UnsafeMutablePointer<String>.allocate(capacity: 128)
            allocated.initialize(repeating: "", count: 128)
            internSlots = allocated
            slots = allocated
        }

        let lo = UnsafeRawPointer(start).loadUnaligned(as: UInt64.self).littleEndian
        let hi = UnsafeRawPointer(start.advanced(by: count &- 8)).loadUnaligned(as: UInt64.self).littleEndian
        let mid = UnsafeRawPointer(start.advanced(by: (count &- 8) &>> 1)).loadUnaligned(as: UInt64.self).littleEndian
        var h = lo ^ (hi &* 0x9E37_79B9_7F4A_7C15) ^ (mid &* 0xBF58_476D_1CE4_E5B9) ^ UInt64(count)
        h ^= h &>> 30
        h &*= 0xBF58_476D_1CE4_E5B9
        h ^= h &>> 27
        let slotIdx = Int(h & 127)

        let existing = slots[slotIdx]
        if existing.utf8.count == count {
            var matched = true
            var existingMut = existing
            existingMut.withUTF8 { existingUTF8 in
                guard let ep = existingUTF8.baseAddress, existingUTF8.count == count else {
                    matched = false
                    return
                }
                var i = 0
                while i + 8 <= count {
                    if UnsafeRawPointer(ep.advanced(by: i)).loadUnaligned(as: UInt64.self)
                        != UnsafeRawPointer(start.advanced(by: i)).loadUnaligned(as: UInt64.self)
                    {
                        matched = false
                        return
                    }
                    i &+= 8
                }
                if i < count {
                    let tail = count &- 8
                    if UnsafeRawPointer(ep.advanced(by: tail)).loadUnaligned(as: UInt64.self)
                        != UnsafeRawPointer(start.advanced(by: tail)).loadUnaligned(as: UInt64.self)
                    {
                        matched = false
                    }
                }
            }
            if matched {
                return existing
            }
        }

        let created = makeStringFromValidUTF8(start, count: count)
        slots[slotIdx] = created
        return created
    }

    @inlinable
    @inline(__always)
    mutating func makeParsedString(_ start: UnsafePointer<UInt8>, count: Int) -> String {
        if stringInterning && count >= 16 && count <= 128 {
            return internedString(start: start, count: count)
        }
        return makeStringFromValidUTF8(start, count: count)
    }

    // MARK: - Cold Error Helpers

    @usableFromInline
    @inline(never)
    func failEOF() throws(DirectJSONError) -> Never {
        throw .unexpectedEOF
    }

    @usableFromInline
    @inline(never)
    func failUnexpectedByte(
        _ byte: UInt8,
        expected: DirectJSONExpectedToken,
        offset: Int
    ) throws(DirectJSONError) -> Never {
        throw .unexpectedByte(byte, expected: expected, offset: UInt32(clamping: offset))
    }

    @usableFromInline
    @inline(never)
    func failInvalidNumber(offset: Int) throws(DirectJSONError) -> Never {
        throw .invalidNumber(offset: offset)
    }

    @usableFromInline
    @inline(never)
    func failInvalidString(offset: Int) throws(DirectJSONError) -> Never {
        throw .invalidString(offset: offset)
    }

    @usableFromInline
    @inline(never)
    func failInvalidEscape(offset: Int) throws(DirectJSONError) -> Never {
        throw .invalidEscape(offset: offset)
    }

    @usableFromInline
    @inline(never)
    func failInvalidUTF8(offset: Int) throws(DirectJSONError) -> Never {
        throw .invalidUTF8(offset: offset)
    }

    @usableFromInline
    @inline(never)
    func failMaxDepth() throws(DirectJSONError) -> Never {
        throw .maxDepthExceeded(limit: Int(maxDepth))
    }

    @usableFromInline
    @inline(never)
    func failNumberOverflow(offset: Int) throws(DirectJSONError) -> Never {
        throw .numberOverflow(offset: offset)
    }

    @usableFromInline
    @inline(never)
    func failTrailingGarbage(offset: Int) throws(DirectJSONError) -> Never {
        throw .trailingGarbage(offset: offset)
    }

    // MARK: - Whitespace & Structure

    @inlinable
    @inline(__always)
    public mutating func peekNonWhitespaceByte() -> UInt8 {
        let p = cur
        if p < end {
            let b = p.pointee
            if b > 0x20 {
                return b
            }
            if b == 0x20 {
                let next = p.advanced(by: 1)
                if next < end {
                    let nb = next.pointee
                    if nb > 0x20 {
                        cur = next
                        return nb
                    }
                }
            } else if b == 0x0A {
                var next = p.advanced(by: 1)
                while next < end && next.pointee == 0x20 {
                    next = next.advanced(by: 1)
                }
                if next < end && next.pointee > 0x20 {
                    cur = next
                    return next.pointee
                }
            }
        }
        return peekNonWhitespaceByteSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func peekNonWhitespaceByteSlow() -> UInt8 {
        var p = cur
        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let nonWSBits = ~simd16WhitespaceBits(v)
            if nonWSBits != 0 {
                p = p.advanced(by: nonWSBits.trailingZeroBitCount &>> 2)
                cur = p
                return p.pointee
            }
            p = p.advanced(by: 16)
        }
        while p < end {
            switch p.pointee {
            case 0x20, 0x0A, 0x0D, 0x09:
                p = p.advanced(by: 1)
            default:
                cur = p
                return p.pointee
            }
        }
        cur = p
        return 0
    }

    @inlinable
    @inline(__always)
    public mutating func skipWhitespace() {
        _ = peekNonWhitespaceByte()
    }

    @inlinable
    @inline(__always)
    public mutating func skipWhitespaceAndCheckEOF() -> Bool {
        _ = peekNonWhitespaceByte()
        return cur >= end
    }

    @inlinable
    @inline(__always)
    public mutating func expectNewlineOrEOF() throws(DirectJSONError) {
        while cur < end {
            let b = cur.pointee
            if b == 0x20 || b == 0x09 {
                cur = cur.advanced(by: 1)
                continue
            }
            if b == 0x0A || b == 0x0D {
                return
            }
            try failTrailingGarbage(offset: currentOffset)
        }
    }

    @inlinable
    @inline(__always)
    public mutating func readRawValueSlice() throws(DirectJSONError) -> (UnsafePointer<UInt8>, Int) {
        let b = peekNonWhitespaceByte()
        guard cur < end else {
            try failEOF()
        }
        let start = cur
        try skipValueFromLead(b, allowFastSkip: false)
        return (start, start.distance(to: cur))
    }

    @inlinable
    public mutating func expectEOF() throws(DirectJSONError) {
        skipWhitespace()
        if cur < end {
            try failTrailingGarbage(offset: currentOffset)
        }
    }

    @inlinable
    @inline(__always)
    public mutating func expectObjectStart() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard b == 0x7B else { // '{'
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(b, expected: .objectStart, offset: currentOffset)
        }
        cur = cur.advanced(by: 1)
        depth &+= 1
        if depth > maxDepth {
            try failMaxDepth()
        }
    }

    @inlinable
    @inline(__always)
    public mutating func consumeObjectEndIfPresent() -> Bool {
        if peekNonWhitespaceByte() == 0x7D { // '}'
            cur = cur.advanced(by: 1)
            depth &-= 1
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    public mutating func expectArrayStart() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard b == 0x5B else { // '['
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(b, expected: .arrayStart, offset: currentOffset)
        }
        cur = cur.advanced(by: 1)
        depth &+= 1
        if depth > maxDepth {
            try failMaxDepth()
        }
    }

    @inlinable
    @inline(__always)
    public mutating func consumeArrayEndIfPresent() -> Bool {
        if peekNonWhitespaceByte() == 0x5D { // ']'
            cur = cur.advanced(by: 1)
            depth &-= 1
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    public mutating func expectColon() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard b == 0x3A else { // ':'
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(b, expected: .colon, offset: currentOffset)
        }
        cur = cur.advanced(by: 1)
    }

    @inlinable
    @inline(__always)
    public mutating func expectComma() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard b == 0x2C else { // ','
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(b, expected: .comma, offset: currentOffset)
        }
        cur = cur.advanced(by: 1)
    }

    @inlinable
    @inline(__always)
    public mutating func expectCommaOrObjectEnd() throws(DirectJSONError) -> Bool {
        let b = peekNonWhitespaceByte()
        if b == 0x2C { // ','
            cur = cur.advanced(by: 1)
            return true
        }
        if b == 0x7D { // '}'
            cur = cur.advanced(by: 1)
            depth &-= 1
            return false
        }
        if cur >= end {
            try failEOF()
        }
        try failUnexpectedByte(b, expected: .commaOrObjectEnd, offset: currentOffset)
    }

    @inlinable
    @inline(__always)
    public mutating func consumeCommaIfPresent() -> Bool {
        if peekNonWhitespaceByte() == 0x2C { // ','
            cur = cur.advanced(by: 1)
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    public mutating func consumeNullIfPresent() -> Bool {
        if peekNonWhitespaceByte() == 0x6E && cur.distance(to: end) >= 4 {
            let word = UnsafeRawPointer(cur).loadUnaligned(as: UInt32.self).littleEndian
            if word == 0x6C6C_756E { // "null"
                cur = cur.advanced(by: 4)
                return true
            }
        }
        return false
    }

    // MARK: - Speculative Field-Order Helpers

    @inlinable
    @inline(__always)
    public mutating func prepareSpeculativeKey(minLength: Int) -> Bool {
        peekNonWhitespaceByte() == 0x22 && cur.distance(to: end) >= minLength
    }

    @inlinable
    @inline(__always)
    public func curByte(at offset: Int) -> UInt8 {
        cur.advanced(by: offset).pointee
    }

    @inlinable
    @inline(__always)
    public func curMatches2(_ offset: Int, _ b0: UInt8, _ b1: UInt8) -> Bool {
        let expected = UInt16(b0) | (UInt16(b1) &<< 8)
        let actual = UnsafeRawPointer(cur.advanced(by: offset))
            .loadUnaligned(as: UInt16.self)
            .littleEndian
        return actual == expected
    }

    @inlinable
    @inline(__always)
    public func curMatches4(
        _ offset: Int,
        _ b0: UInt8,
        _ b1: UInt8,
        _ b2: UInt8,
        _ b3: UInt8
    ) -> Bool {
        let expected =
            UInt32(b0)
            | (UInt32(b1) &<< 8)
            | (UInt32(b2) &<< 16)
            | (UInt32(b3) &<< 24)
        let actual = UnsafeRawPointer(cur.advanced(by: offset))
            .loadUnaligned(as: UInt32.self)
            .littleEndian
        return actual == expected
    }

    @inlinable
    @inline(__always)
    public func curMatches8(
        _ offset: Int,
        _ b0: UInt8,
        _ b1: UInt8,
        _ b2: UInt8,
        _ b3: UInt8,
        _ b4: UInt8,
        _ b5: UInt8,
        _ b6: UInt8,
        _ b7: UInt8
    ) -> Bool {
        let expected =
            UInt64(b0)
            | (UInt64(b1) &<< 8)
            | (UInt64(b2) &<< 16)
            | (UInt64(b3) &<< 24)
            | (UInt64(b4) &<< 32)
            | (UInt64(b5) &<< 40)
            | (UInt64(b6) &<< 48)
            | (UInt64(b7) &<< 56)
        let actual = UnsafeRawPointer(cur.advanced(by: offset))
            .loadUnaligned(as: UInt64.self)
            .littleEndian
        return actual == expected
    }

    @inlinable
    @inline(__always)
    public mutating func advanceCur(by offset: Int) {
        cur = cur.advanced(by: offset)
    }

    // MARK: - Key Scanning (SIMD16)

    @inlinable
    @inline(__always)
    public mutating func readRawKeySlice() throws(DirectJSONError) -> _DirectJSONKeySlice {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { // '"'
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(opening, expected: .quote, offset: currentOffset)
        }
        let keyStart = cur.advanced(by: 1)
        if keyStart.distance(to: end) >= 16 {
            let v0 = UnsafeRawPointer(keyStart).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits0 = simd16StringSpecialBits(v0)
            if bits0 != 0 {
                let idx = bits0.trailingZeroBitCount &>> 2
                let hit = keyStart.advanced(by: idx)
                if hit.pointee == 0x22 {
                    let beforeMask = (bits0 &- 1) & ~bits0
                    if (simd16HighByteBits(v0) & beforeMask) == 0 {
                        cur = hit.advanced(by: 1)
                        return _DirectJSONKeySlice(start: keyStart, count: idx, hasEscape: false)
                    }
                }
            }
        }
        cur = keyStart
        return try readKeyBodySlow(from: keyStart)
    }

    @inlinable
    @inline(__always)
    public mutating func readKeySliceAndColon() throws(DirectJSONError) -> _DirectJSONKeySlice {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { // '"'
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(opening, expected: .quote, offset: currentOffset)
        }
        let keyStart = cur.advanced(by: 1)
        if keyStart.distance(to: end) >= 16 {
            let v0 = UnsafeRawPointer(keyStart).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits0 = simd16StringSpecialBits(v0)
            if bits0 != 0 {
                let idx = bits0.trailingZeroBitCount &>> 2
                let hit = keyStart.advanced(by: idx)
                if hit.pointee == 0x22 {
                    let beforeMask = (bits0 &- 1) & ~bits0
                    if (simd16HighByteBits(v0) & beforeMask) == 0 {
                        let after = hit.advanced(by: 1)
                        if after < end && after.pointee == 0x3A { // ':'
                            cur = after.advanced(by: 1)
                        } else {
                            cur = after
                            try expectColon()
                        }
                        return _DirectJSONKeySlice(start: keyStart, count: idx, hasEscape: false)
                    }
                }
            }
        }
        cur = keyStart
        return try readKeySliceAndColonSlow(from: keyStart)
    }

    @usableFromInline
    @inline(never)
    mutating func readKeySliceAndColonSlow(
        from keyStart: UnsafePointer<UInt8>
    ) throws(DirectJSONError) -> _DirectJSONKeySlice {
        var slice = try readKeyBodySlow(from: keyStart)
        try expectColon()
        if slice.hasEscape {
            slice = try materializeUnescapedKey(slice)
        }
        return slice
    }

    @usableFromInline
    @inline(never)
    mutating func readKeyBodySlow(
        from keyStart: UnsafePointer<UInt8>
    ) throws(DirectJSONError) -> _DirectJSONKeySlice {
        var p = keyStart
        var hasEscape = false
        var orVec = SIMD16<UInt8>.zero

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits = simd16StringSpecialBits(v)
            if bits == 0 {
                orVec |= v
                p = p.advanced(by: 16)
                continue
            }
            let idx = bits.trailingZeroBitCount &>> 2
            p = p.advanced(by: idx)
            let b = p.pointee
            if b == 0x22 {
                let count = keyStart.distance(to: p)
                cur = p.advanced(by: 1)
                let beforeMask = (bits &- 1) & ~bits
                let nonASCII =
                    simd16HighByteBits(orVec) != 0
                    || (simd16HighByteBits(v) & beforeMask) != 0
                if nonASCII {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: keyStart, count: count),
                        errorOffset: base.distance(to: keyStart)
                    )
                }
                return _DirectJSONKeySlice(start: keyStart, count: count, hasEscape: hasEscape)
            }
            if b == 0x5C {
                let beforeMask = (bits &- 1) & ~bits
                if (simd16HighByteBits(v) & beforeMask) != 0 {
                    orVec = SIMD16<UInt8>(repeating: 0x80)
                }
                hasEscape = true
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
                default:
                    cur = p
                    try failInvalidEscape(offset: base.distance(to: p) - 1)
                }
                continue
            }
            cur = p
            try failInvalidString(offset: base.distance(to: p))
        }

        var orBits: UInt8 = simd16HighByteBits(orVec) != 0 ? 0x80 : 0
        while p < end {
            let b = p.pointee
            if b == 0x22 {
                let count = keyStart.distance(to: p)
                cur = p.advanced(by: 1)
                if (orBits & 0x80) != 0 {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: keyStart, count: count),
                        errorOffset: base.distance(to: keyStart)
                    )
                }
                return _DirectJSONKeySlice(start: keyStart, count: count, hasEscape: hasEscape)
            }
            if b == 0x5C {
                hasEscape = true
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
                default:
                    cur = p
                    try failInvalidEscape(offset: base.distance(to: p) - 1)
                }
                continue
            }
            if b < 0x20 {
                cur = p
                try failInvalidString(offset: base.distance(to: p))
            }
            orBits |= b
            p = p.advanced(by: 1)
        }

        cur = p
        try failEOF()
    }

    @inline(never)
    public mutating func materializeUnescapedKey(
        _ raw: _DirectJSONKeySlice
    ) throws(DirectJSONError) -> _DirectJSONKeySlice {
        let rawOffset = base.distance(to: raw.start)
        if keyScratchCapacity < raw.count {
            if let old = keyScratchPtr {
                old.deallocate()
            }
            let newCap = max(raw.count, 64)
            keyScratchPtr = UnsafeMutablePointer<UInt8>.allocate(capacity: newCap)
            keyScratchCapacity = newCap
        }
        let dst = keyScratchPtr!
        let count = try Self.decodeEscapedBytes(
            start: raw.start,
            end: raw.start.advanced(by: raw.count),
            baseOffset: rawOffset,
            into: dst
        )
        let buf = UnsafeBufferPointer(start: UnsafePointer(dst), count: count)
        try Self.validateUTF8Bytes(buf, errorOffset: rawOffset)
        return _DirectJSONKeySlice(start: UnsafePointer(dst), count: count, hasEscape: false)
    }

    // MARK: - Booleans

    @inlinable
    @inline(__always)
    public mutating func parseBool() throws(DirectJSONError) -> Bool {
        let b = peekNonWhitespaceByte()
        let p = cur
        let rem = p.distance(to: end)
        if b == 0x74 { // 't'
            if rem >= 4 {
                let word = UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian
                if word == 0x6575_7274 { // "true"
                    cur = p.advanced(by: 4)
                    return true
                }
            }
            try failUnexpectedByte(b, expected: .boolean, offset: currentOffset)
        }
        if b == 0x66 { // 'f'
            if rem >= 5 {
                let tail = UnsafeRawPointer(p.advanced(by: 1))
                    .loadUnaligned(as: UInt32.self)
                    .littleEndian
                if tail == 0x6573_6C61 { // "alse"
                    cur = p.advanced(by: 5)
                    return false
                }
            }
            try failUnexpectedByte(b, expected: .boolean, offset: currentOffset)
        }
        if p >= end {
            try failEOF()
        }
        try failUnexpectedByte(b, expected: .boolean, offset: currentOffset)
    }

    // MARK: - Strings (SIMD16 + Zero-Rescan + Zero-Copy Slice)

    @inlinable
    @inline(__always)
    public mutating func parseString() throws(DirectJSONError) -> String {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { // '"'
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(opening, expected: .string, offset: currentOffset)
        }
        var p = cur.advanced(by: 1)
        let start = p
        if p.distance(to: end) >= 16 {
            let v0 = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits0 = simd16StringSpecialBits(v0)
            if bits0 != 0 {
                let idx = bits0.trailingZeroBitCount &>> 2
                let hit = p.advanced(by: idx)
                if hit.pointee == 0x22 {
                    let beforeMask = (bits0 &- 1) & ~bits0
                    if (simd16HighByteBits(v0) & beforeMask) == 0 {
                        cur = hit.advanced(by: 1)
                        return makeParsedString(start, count: idx)
                    }
                }
                cur = p
                return try parseStringSlow(from: start, orVec: .zero)
            }
            var orVec = v0
            p = p.advanced(by: 16)
            while p.distance(to: end) >= 16 {
                let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                let bits = simd16StringSpecialBits(v)
                if bits == 0 {
                    orVec |= v
                    p = p.advanced(by: 16)
                    continue
                }
                let idx = bits.trailingZeroBitCount &>> 2
                let hit = p.advanced(by: idx)
                if hit.pointee == 0x22 {
                    let beforeMask = (bits &- 1) & ~bits
                    let nonASCII =
                        simd16HighByteBits(orVec) != 0
                        || (simd16HighByteBits(v) & beforeMask) != 0
                    if !nonASCII {
                        cur = hit.advanced(by: 1)
                        return makeParsedString(start, count: start.distance(to: hit))
                    }
                }
                cur = p
                return try parseStringSlow(from: start, orVec: orVec)
            }
            cur = p
            return try parseStringSlow(from: start, orVec: orVec)
        }

        cur = p
        return try parseStringSlow(from: start, orVec: .zero)
    }

    @usableFromInline
    @inline(never)
    mutating func parseStringSlow(
        from start: UnsafePointer<UInt8>,
        orVec initialOrVec: SIMD16<UInt8>
    ) throws(DirectJSONError) -> String {
        var p = cur
        var orVec = initialOrVec

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits = simd16StringSpecialBits(v)
            if bits == 0 {
                orVec |= v
                p = p.advanced(by: 16)
                continue
            }
            let idx = bits.trailingZeroBitCount &>> 2
            p = p.advanced(by: idx)
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                let beforeMask = (bits &- 1) & ~bits
                let nonASCII =
                    simd16HighByteBits(orVec) != 0
                    || (simd16HighByteBits(v) & beforeMask) != 0
                if nonASCII {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return makeParsedString(start, count: count)
            }
            if b == 0x5C {
                cur = p
                return try parseEscapedString(from: start)
            }
            cur = p
            try failInvalidString(offset: base.distance(to: p))
        }

        var orBits: UInt8 = simd16HighByteBits(orVec) != 0 ? 0x80 : 0
        while p < end {
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                if (orBits & 0x80) != 0 {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return makeParsedString(start, count: count)
            }
            if b == 0x5C {
                cur = p
                return try parseEscapedString(from: start)
            }
            if b < 0x20 {
                cur = p
                try failInvalidString(offset: base.distance(to: p))
            }
            orBits |= b
            p = p.advanced(by: 1)
        }

        cur = p
        try failEOF()
    }

    @inlinable
    @inline(__always)
    public mutating func parseStringSlice() throws(DirectJSONError) -> JSONStringSlice {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { // '"'
            if cur >= end {
                try failEOF()
            }
            try failUnexpectedByte(opening, expected: .string, offset: currentOffset)
        }
        var p = cur.advanced(by: 1)
        let start = p
        if p.distance(to: end) >= 16 {
            let v0 = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits0 = simd16StringSpecialBits(v0)
            if bits0 != 0 {
                let idx = bits0.trailingZeroBitCount &>> 2
                let hit = p.advanced(by: idx)
                if hit.pointee == 0x22 {
                    let beforeMask = (bits0 &- 1) & ~bits0
                    if (simd16HighByteBits(v0) & beforeMask) == 0 {
                        cur = hit.advanced(by: 1)
                        return JSONStringSlice(start: start, count: idx, hasEscape: false)
                    }
                }
                cur = p
                return try parseStringSliceSlow(from: start, orVec: .zero)
            }
            var orVec = v0
            p = p.advanced(by: 16)
            while p.distance(to: end) >= 16 {
                let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                let bits = simd16StringSpecialBits(v)
                if bits == 0 {
                    orVec |= v
                    p = p.advanced(by: 16)
                    continue
                }
                let idx = bits.trailingZeroBitCount &>> 2
                let hit = p.advanced(by: idx)
                if hit.pointee == 0x22 {
                    let beforeMask = (bits &- 1) & ~bits
                    let nonASCII =
                        simd16HighByteBits(orVec) != 0
                        || (simd16HighByteBits(v) & beforeMask) != 0
                    if !nonASCII {
                        cur = hit.advanced(by: 1)
                        return JSONStringSlice(start: start, count: start.distance(to: hit), hasEscape: false)
                    }
                }
                cur = p
                return try parseStringSliceSlow(from: start, orVec: orVec)
            }
            cur = p
            return try parseStringSliceSlow(from: start, orVec: orVec)
        }

        cur = p
        return try parseStringSliceSlow(from: start, orVec: .zero)
    }

    @usableFromInline
    @inline(never)
    mutating func parseStringSliceSlow(
        from start: UnsafePointer<UInt8>,
        orVec initialOrVec: SIMD16<UInt8>
    ) throws(DirectJSONError) -> JSONStringSlice {
        var p = cur
        var orVec = initialOrVec
        var hasEscape = false

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits = simd16StringSpecialBits(v)
            if bits == 0 {
                orVec |= v
                p = p.advanced(by: 16)
                continue
            }
            let idx = bits.trailingZeroBitCount &>> 2
            p = p.advanced(by: idx)
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                let beforeMask = (bits &- 1) & ~bits
                let nonASCII =
                    simd16HighByteBits(orVec) != 0
                    || (simd16HighByteBits(v) & beforeMask) != 0
                if nonASCII {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return JSONStringSlice(start: start, count: count, hasEscape: hasEscape)
            }
            if b == 0x5C {
                let beforeMask = (bits &- 1) & ~bits
                if (simd16HighByteBits(v) & beforeMask) != 0 {
                    orVec = SIMD16<UInt8>(repeating: 0x80)
                }
                hasEscape = true
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
                default:
                    cur = p
                    try failInvalidEscape(offset: base.distance(to: p) - 1)
                }
                continue
            }
            cur = p
            try failInvalidString(offset: base.distance(to: p))
        }

        var orBits: UInt8 = simd16HighByteBits(orVec) != 0 ? 0x80 : 0
        while p < end {
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                if (orBits & 0x80) != 0 {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return JSONStringSlice(start: start, count: count, hasEscape: hasEscape)
            }
            if b == 0x5C {
                hasEscape = true
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
                default:
                    cur = p
                    try failInvalidEscape(offset: base.distance(to: p) - 1)
                }
                continue
            }
            if b < 0x20 {
                cur = p
                try failInvalidString(offset: base.distance(to: p))
            }
            orBits |= b
            p = p.advanced(by: 1)
        }

        cur = p
        try failEOF()
    }

    @usableFromInline
    @inline(never)
    mutating func parseEscapedString(from start: UnsafePointer<UInt8>) throws(DirectJSONError) -> String {
        let startOffset = base.distance(to: start)
        let prefixCount = start.distance(to: cur)

        var inlineBuf = InlineArray<256, UInt8>(repeating: 0)
        var inlineCount = 0
        var heapBytes: [UInt8] = []
        var usingHeap = prefixCount > 256

        if usingHeap {
            heapBytes.reserveCapacity(prefixCount &+ 16)
            heapBytes.append(contentsOf: UnsafeBufferPointer(start: start, count: prefixCount))
        } else if prefixCount > 0 {
            var ms = inlineBuf.mutableSpan
            ms.withUnsafeMutableBytes { dst in
                dst.baseAddress!.assumingMemoryBound(to: UInt8.self).initialize(from: start, count: prefixCount)
            }
            inlineCount = prefixCount
        }

        @inline(__always)
        func pushByte(_ byte: UInt8) {
            if usingHeap {
                heapBytes.append(byte)
                return
            }
            if inlineCount < 256 {
                inlineBuf[unchecked: inlineCount] = byte
                inlineCount &+= 1
            } else {
                heapBytes.reserveCapacity(512)
                inlineBuf.span.withUnsafeBytes { raw in
                    heapBytes.append(contentsOf: raw.bindMemory(to: UInt8.self))
                }
                heapBytes.append(byte)
                usingHeap = true
            }
        }

        var p = cur
        while p < end {
            let b = p.pointee
            if b == 0x22 {
                cur = p.advanced(by: 1)
                if usingHeap {
                    return try heapBytes.withUnsafeBufferPointer { buf throws(DirectJSONError) in
                        try Self.validateUTF8Bytes(buf, errorOffset: startOffset)
                        guard let addr = buf.baseAddress else { return "" }
                        return makeStringFromValidUTF8(addr, count: buf.count)
                    }
                }
                return try inlineBuf.span.withUnsafeBytes { raw throws(DirectJSONError) in
                    let ptr = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
                    let buf = UnsafeBufferPointer(start: ptr, count: inlineCount)
                    try Self.validateUTF8Bytes(buf, errorOffset: startOffset)
                    return makeStringFromValidUTF8(ptr, count: inlineCount)
                }
            }
            if b == 0x5C {
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                try Self.decodeEscapedUnit(
                    ptr: &p,
                    limit: end,
                    errorBaseOffset: base.distance(to: p),
                    scanBase: p
                ) { unit in
                    pushByte(unit)
                }
                continue
            }
            if b < 0x20 {
                cur = p
                try failInvalidString(offset: base.distance(to: p))
            }
            pushByte(b)
            p = p.advanced(by: 1)
        }

        cur = p
        try failEOF()
    }

    @usableFromInline
    static func decodeEscapedBytes(
        start: UnsafePointer<UInt8>,
        end rawEnd: UnsafePointer<UInt8>,
        baseOffset: Int,
        into dst: UnsafeMutablePointer<UInt8>
    ) throws(DirectJSONError) -> Int {
        var p = start
        var outCount = 0

        while p < rawEnd {
            let b = p.pointee
            if b == 0x5C { // '\'
                p = p.advanced(by: 1)
                guard p < rawEnd else {
                    throw .invalidEscape(offset: baseOffset + start.distance(to: p))
                }
                try decodeEscapedUnit(
                    ptr: &p,
                    limit: rawEnd,
                    errorBaseOffset: baseOffset,
                    scanBase: start
                ) { unit in
                    dst.advanced(by: outCount).pointee = unit
                    outCount &+= 1
                }
            } else {
                dst.advanced(by: outCount).pointee = b
                outCount &+= 1
                p = p.advanced(by: 1)
            }
        }
        return outCount
    }

    @usableFromInline
    @inline(__always)
    static func decodeEscapedUnit(
        ptr p: inout UnsafePointer<UInt8>,
        limit: UnsafePointer<UInt8>,
        errorBaseOffset: Int,
        scanBase: UnsafePointer<UInt8>,
        emit: (UInt8) -> Void
    ) throws(DirectJSONError) {
        let esc = p.pointee
        p = p.advanced(by: 1)
        switch esc {
        case 0x22: emit(0x22)
        case 0x5C: emit(0x5C)
        case 0x2F: emit(0x2F)
        case 0x62: emit(0x08)
        case 0x66: emit(0x0C)
        case 0x6E: emit(0x0A)
        case 0x72: emit(0x0D)
        case 0x74: emit(0x09)
        case 0x75:
            let scalar = try parseUnicodeEscape(
                ptr: &p,
                limit: limit,
                errorOffset: errorBaseOffset + scanBase.distance(to: p)
            )
            UTF8.encode(scalar, into: emit)
        default:
            throw .invalidEscape(offset: errorBaseOffset + scanBase.distance(to: p) - 1)
        }
    }

    @usableFromInline
    static func parseUnicodeEscape(
        ptr: inout UnsafePointer<UInt8>,
        limit: UnsafePointer<UInt8>,
        errorOffset: Int
    ) throws(DirectJSONError) -> Unicode.Scalar {
        guard ptr.distance(to: limit) >= 4 else {
            throw .invalidEscape(offset: errorOffset)
        }
        let code1 = try parseHex4(ptr, errorOffset: errorOffset)
        ptr = ptr.advanced(by: 4)

        if (0xD800...0xDBFF).contains(code1) {
            guard ptr.distance(to: limit) >= 6,
                  ptr.pointee == 0x5C,
                  ptr.advanced(by: 1).pointee == 0x75
            else {
                throw .invalidEscape(offset: errorOffset)
            }
            let code2 = try parseHex4(ptr.advanced(by: 2), errorOffset: errorOffset)
            guard (0xDC00...0xDFFF).contains(code2) else {
                throw .invalidEscape(offset: errorOffset)
            }
            ptr = ptr.advanced(by: 6)
            let combined = 0x10000 &+ ((UInt32(code1) &- 0xD800) &<< 10) &+ (UInt32(code2) &- 0xDC00)
            guard let scalar = Unicode.Scalar(combined) else {
                throw .invalidEscape(offset: errorOffset)
            }
            return scalar
        }

        if (0xDC00...0xDFFF).contains(code1) {
            throw .invalidEscape(offset: errorOffset)
        }
        guard let scalar = Unicode.Scalar(code1) else {
            throw .invalidEscape(offset: errorOffset)
        }
        return scalar
    }

    @inline(__always)
    static func parseHex4(_ p: UnsafePointer<UInt8>, errorOffset: Int) throws(DirectJSONError) -> UInt16 {
        let d0 = try hexVal(p.pointee, errorOffset: errorOffset)
        let d1 = try hexVal(p.advanced(by: 1).pointee, errorOffset: errorOffset)
        let d2 = try hexVal(p.advanced(by: 2).pointee, errorOffset: errorOffset)
        let d3 = try hexVal(p.advanced(by: 3).pointee, errorOffset: errorOffset)
        return (UInt16(d0) &<< 12) | (UInt16(d1) &<< 8) | (UInt16(d2) &<< 4) | UInt16(d3)
    }

    @inline(__always)
    static func hexVal(_ b: UInt8, errorOffset: Int) throws(DirectJSONError) -> UInt8 {
        switch b {
        case 0x30...0x39: return b &- 0x30
        case 0x41...0x46: return b &- 0x41 &+ 10
        case 0x61...0x66: return b &- 0x61 &+ 10
        default: throw .invalidEscape(offset: errorOffset)
        }
    }

    @usableFromInline
    static func validateUTF8Bytes(
        _ bytes: UnsafeBufferPointer<UInt8>,
        errorOffset: Int
    ) throws(DirectJSONError) {
        var decoder = UTF8()
        var iter = bytes.makeIterator()
        while true {
            switch decoder.decode(&iter) {
            case .scalarValue:
                continue
            case .emptyInput:
                return
            case .error:
                throw .invalidUTF8(offset: errorOffset)
            }
        }
    }

    // MARK: - Integers (Inline Fast Path + SWAR 8-Digit Slow Path)

    @inlinable
    @inline(__always)
    public mutating func parseInt64() throws(DirectJSONError) -> Int64 {
        let first = peekNonWhitespaceByte()
        let p0 = cur
        if p0 < end {
            let d0 = first &- 0x31
            if d0 < 9 { // '1'...'9'
                var value = Int64(d0 &+ 1)
                var p = p0.advanced(by: 1)
                var digits = 1
                while p < end && digits < 18 {
                    let b = p.pointee
                    let d = b &- 0x30
                    if d > 9 {
                        if b == 0x2E || b == 0x65 || b == 0x45 {
                            return try parseInt64Slow()
                        }
                        cur = p
                        return value
                    }
                    value = value &* 10 &+ Int64(d)
                    digits &+= 1
                    p = p.advanced(by: 1)
                }
                if p == end && digits <= 18 {
                    cur = p
                    return value
                }
            }
        }
        return try parseInt64Slow()
    }

    @usableFromInline
    @inline(never)
    mutating func parseInt64Slow() throws(DirectJSONError) -> Int64 {
        let first = peekNonWhitespaceByte()
        guard cur < end else {
            try failEOF()
        }
        let startOffset = currentOffset
        var isNegative = false
        if first == 0x2D { // '-'
            isNegative = true
            cur = cur.advanced(by: 1)
            guard cur < end else {
                try failInvalidNumber(offset: startOffset)
            }
        }

        let magnitude = try parseUnsignedMagnitude(startOffset: startOffset)
        if cur < end {
            let next = cur.pointee
            if next == 0x2E || next == 0x65 || next == 0x45 {
                try failInvalidNumber(offset: startOffset)
            }
        }

        if isNegative {
            if magnitude == 0x8000_0000_0000_0000 {
                return Int64.min
            }
            if magnitude > 0x7FFF_FFFF_FFFF_FFFF {
                try failNumberOverflow(offset: startOffset)
            }
            return -Int64(magnitude)
        } else {
            if magnitude > UInt64(Int64.max) {
                try failNumberOverflow(offset: startOffset)
            }
            return Int64(magnitude)
        }
    }

    @inlinable
    public mutating func parseUInt64() throws(DirectJSONError) -> UInt64 {
        let first = peekNonWhitespaceByte()
        guard cur < end else {
            try failEOF()
        }
        let startOffset = currentOffset
        if first == 0x2D {
            try failNumberOverflow(offset: startOffset)
        }
        let magnitude = try parseUnsignedMagnitude(startOffset: startOffset)
        if cur < end {
            let next = cur.pointee
            if next == 0x2E || next == 0x65 || next == 0x45 {
                try failInvalidNumber(offset: startOffset)
            }
        }
        return magnitude
    }

    @inlinable
    @inline(__always)
    mutating func parseUnsignedMagnitude(startOffset: Int) throws(DirectJSONError) -> UInt64 {
        var p = cur
        let first = p.pointee
        if first == 0x30 { // '0'
            p = p.advanced(by: 1)
            if p < end {
                let after = p.pointee
                if after >= 0x30 && after <= 0x39 {
                    cur = p
                    try failInvalidNumber(offset: startOffset)
                }
            }
            cur = p
            return 0
        }

        guard first >= 0x31 && first <= 0x39 else {
            try failInvalidNumber(offset: startOffset)
        }

        var value = UInt64(first &- 0x30)
        p = p.advanced(by: 1)
        var digits = 1

        while p.distance(to: end) >= 8 && digits <= 11 {
            let chunk = UnsafeRawPointer(p).loadUnaligned(as: UInt64.self).littleEndian
            if !isEightDigits(chunk) {
                break
            }
            value = value &* 100_000_000 &+ parseEightDigits(chunk)
            digits &+= 8
            p = p.advanced(by: 8)
        }

        while p < end {
            let digit = p.pointee &- 0x30
            if digit > 9 {
                break
            }
            digits &+= 1
            if digits <= 19 {
                value = value &* 10 &+ UInt64(digit)
            } else {
                let (mul, overflow1) = value.multipliedReportingOverflow(by: 10)
                let (sum, overflow2) = mul.addingReportingOverflow(UInt64(digit))
                if overflow1 || overflow2 {
                    cur = p
                    try failNumberOverflow(offset: startOffset)
                }
                value = sum
            }
            p = p.advanced(by: 1)
        }

        cur = p
        return value
    }

    // MARK: - Floating Point (Inline Fast Path + Clinger/Fallback Slow Path)

    @inlinable
    @inline(__always)
    public mutating func parseDouble() throws(DirectJSONError) -> Double {
        let first = peekNonWhitespaceByte()
        let p0 = cur
        if p0 < end {
            let d0 = first &- 0x31
            if d0 < 9 { // '1'...'9'
                var mantissa = UInt64(d0 &+ 1)
                var digits = 1
                var p = p0.advanced(by: 1)
                while p < end {
                    let d = p.pointee &- 0x30
                    if d > 9 { break }
                    if digits >= 15 {
                        return try parseDoubleSlow()
                    }
                    mantissa = mantissa &* 10 &+ UInt64(d)
                    digits &+= 1
                    p = p.advanced(by: 1)
                }
                if p < end && p.pointee == 0x2E { // '.'
                    p = p.advanced(by: 1)
                    guard p < end else {
                        return try parseDoubleSlow()
                    }
                    let firstFrac = p.pointee &- 0x30
                    guard firstFrac <= 9 else {
                        return try parseDoubleSlow()
                    }
                    var fracDigits = 0
                    while p < end {
                        let d = p.pointee &- 0x30
                        if d > 9 { break }
                        if digits >= 15 {
                            return try parseDoubleSlow()
                        }
                        mantissa = mantissa &* 10 &+ UInt64(d)
                        digits &+= 1
                        fracDigits &+= 1
                        p = p.advanced(by: 1)
                    }
                    if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
                        return try parseDoubleSlow()
                    }
                    if fracDigits <= 22 {
                        cur = p
                        return Double(mantissa) / pow10Table[unchecked: fracDigits]
                    }
                    return try parseDoubleSlow()
                }
                if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
                    return try parseDoubleSlow()
                }
                cur = p
                return Double(mantissa)
            }
        }
        return try parseDoubleSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func parseDoubleSlow() throws(DirectJSONError) -> Double {
        let leading = peekNonWhitespaceByte()
        guard cur < end else {
            try failEOF()
        }
        var p = cur
        let numStart = p
        let startOffset = currentOffset

        var isNegative = false
        if leading == 0x2D { // '-'
            isNegative = true
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
        }

        var mantissa: UInt64 = 0
        var significantDigits = 0
        var extraIntDigits = 0
        var fracScale = 0
        var needsFallback = false

        let first = p.pointee
        if first == 0x30 { // '0'
            p = p.advanced(by: 1)
            if p < end {
                let next = p.pointee
                if next >= 0x30 && next <= 0x39 {
                    cur = p
                    try failInvalidNumber(offset: startOffset)
                }
            }
        } else if first >= 0x31 && first <= 0x39 {
            mantissa = UInt64(first &- 0x30)
            significantDigits = 1
            p = p.advanced(by: 1)
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if significantDigits < 19 {
                    mantissa = mantissa &* 10 &+ UInt64(d)
                    significantDigits &+= 1
                } else {
                    if d != 0 { needsFallback = true }
                    extraIntDigits &+= 1
                }
                p = p.advanced(by: 1)
            }
        } else {
            cur = p
            try failInvalidNumber(offset: startOffset)
        }

        if p < end && p.pointee == 0x2E { // '.'
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            let firstFrac = p.pointee &- 0x30
            guard firstFrac <= 9 else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if mantissa == 0 && d == 0 {
                    fracScale &-= 1
                } else if significantDigits < 19 {
                    mantissa = mantissa &* 10 &+ UInt64(d)
                    significantDigits &+= 1
                    fracScale &-= 1
                } else if d != 0 {
                    needsFallback = true
                }
                p = p.advanced(by: 1)
            }
        }

        var expVal = 0
        if p < end && (p.pointee == 0x65 || p.pointee == 0x45) { // 'e' or 'E'
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            var expNegative = false
            if p.pointee == 0x2D {
                expNegative = true
                p = p.advanced(by: 1)
            } else if p.pointee == 0x2B {
                p = p.advanced(by: 1)
            }
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            let firstExp = p.pointee &- 0x30
            guard firstExp <= 9 else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            var absExp = 0
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if absExp < 100_000 {
                    absExp = absExp &* 10 &+ Int(d)
                } else {
                    needsFallback = true
                }
                p = p.advanced(by: 1)
            }
            expVal = expNegative ? -absExp : absExp
        }

        cur = p

        if mantissa == 0 {
            return isNegative ? -0.0 : 0.0
        }

        let totalExp10 = fracScale &+ extraIntDigits &+ expVal
        if !needsFallback && significantDigits <= 15 && totalExp10 >= -22 && totalExp10 <= 22 {
            var value = Double(mantissa)
            if totalExp10 > 0 {
                value *= pow10Table[unchecked: totalExp10]
            } else if totalExp10 < 0 {
                value /= pow10Table[unchecked: -totalExp10]
            }
            return isNegative ? -value : value
        }

        if !needsFallback,
           let value = parseDoubleEiselLemire(
               mantissa: mantissa,
               exp10: totalExp10,
               isNegative: isNegative
           ) {
            return value
        }

        return try parseDoubleFallback(start: numStart, end: p, errorOffset: startOffset)
    }

    @usableFromInline
    @inline(never)
    func parseDoubleFallback(
        start: UnsafePointer<UInt8>,
        end rawEnd: UnsafePointer<UInt8>,
        errorOffset: Int
    ) throws(DirectJSONError) -> Double {
        let len = start.distance(to: rawEnd)
        let str = makeStringFromValidUTF8(start, count: len)
        guard let result = Double(str) else {
            try failInvalidNumber(offset: errorOffset)
        }
        if !result.isFinite {
            try failNumberOverflow(offset: errorOffset)
        }
        return result
    }

    @inlinable
    @inline(__always)
    public mutating func parseFloat() throws(DirectJSONError) -> Float {
        let first = peekNonWhitespaceByte()
        let p0 = cur
        if p0 < end {
            let d0 = first &- 0x31
            if d0 < 9 { // '1'...'9'
                var mantissa = UInt32(d0 &+ 1)
                var digits = 1
                var p = p0.advanced(by: 1)
                while p < end {
                    let d = p.pointee &- 0x30
                    if d > 9 { break }
                    if digits >= 7 {
                        return try parseFloatSlow()
                    }
                    mantissa = mantissa &* 10 &+ UInt32(d)
                    digits &+= 1
                    p = p.advanced(by: 1)
                }
                if p < end && p.pointee == 0x2E { // '.'
                    p = p.advanced(by: 1)
                    guard p < end else {
                        return try parseFloatSlow()
                    }
                    let firstFrac = p.pointee &- 0x30
                    guard firstFrac <= 9 else {
                        return try parseFloatSlow()
                    }
                    var fracDigits = 0
                    while p < end {
                        let d = p.pointee &- 0x30
                        if d > 9 { break }
                        if digits >= 7 {
                            return try parseFloatSlow()
                        }
                        mantissa = mantissa &* 10 &+ UInt32(d)
                        digits &+= 1
                        fracDigits &+= 1
                        p = p.advanced(by: 1)
                    }
                    if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
                        return try parseFloatSlow()
                    }
                    if fracDigits <= 10 {
                        cur = p
                        return Float(mantissa) / floatPow10Table[unchecked: fracDigits]
                    }
                    return try parseFloatSlow()
                }
                if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
                    return try parseFloatSlow()
                }
                cur = p
                return Float(mantissa)
            }
        }
        return try parseFloatSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func parseFloatSlow() throws(DirectJSONError) -> Float {
        let leading = peekNonWhitespaceByte()
        guard cur < end else {
            try failEOF()
        }
        var p = cur
        let numStart = p
        let startOffset = currentOffset

        var isNegative = false
        if leading == 0x2D { // '-'
            isNegative = true
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
        }

        var mantissa: UInt64 = 0
        var significantDigits = 0
        var extraIntDigits = 0
        var fracScale = 0
        var needsFallback = false

        let first = p.pointee
        if first == 0x30 { // '0'
            p = p.advanced(by: 1)
            if p < end {
                let next = p.pointee
                if next >= 0x30 && next <= 0x39 {
                    cur = p
                    try failInvalidNumber(offset: startOffset)
                }
            }
        } else if first >= 0x31 && first <= 0x39 {
            mantissa = UInt64(first &- 0x30)
            significantDigits = 1
            p = p.advanced(by: 1)
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if significantDigits < 19 {
                    mantissa = mantissa &* 10 &+ UInt64(d)
                    significantDigits &+= 1
                } else {
                    if d != 0 { needsFallback = true }
                    extraIntDigits &+= 1
                }
                p = p.advanced(by: 1)
            }
        } else {
            cur = p
            try failInvalidNumber(offset: startOffset)
        }

        if p < end && p.pointee == 0x2E { // '.'
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            let firstFrac = p.pointee &- 0x30
            guard firstFrac <= 9 else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if mantissa == 0 && d == 0 {
                    fracScale &-= 1
                } else if significantDigits < 19 {
                    mantissa = mantissa &* 10 &+ UInt64(d)
                    significantDigits &+= 1
                    fracScale &-= 1
                } else if d != 0 {
                    needsFallback = true
                }
                p = p.advanced(by: 1)
            }
        }

        var expVal = 0
        if p < end && (p.pointee == 0x65 || p.pointee == 0x45) { // 'e' or 'E'
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            var expNegative = false
            if p.pointee == 0x2D {
                expNegative = true
                p = p.advanced(by: 1)
            } else if p.pointee == 0x2B {
                p = p.advanced(by: 1)
            }
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            let firstExp = p.pointee &- 0x30
            guard firstExp <= 9 else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            var absExp = 0
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if absExp < 100_000 {
                    absExp = absExp &* 10 &+ Int(d)
                } else {
                    needsFallback = true
                }
                p = p.advanced(by: 1)
            }
            expVal = expNegative ? -absExp : absExp
        }

        cur = p

        if mantissa == 0 {
            return isNegative ? -0.0 : 0.0
        }

        let totalExp10 = fracScale &+ extraIntDigits &+ expVal
        if !needsFallback && mantissa < 16_777_216 && totalExp10 >= -10 && totalExp10 <= 10 {
            var value = Float(mantissa)
            if totalExp10 > 0 {
                value *= floatPow10Table[unchecked: totalExp10]
            } else if totalExp10 < 0 {
                value /= floatPow10Table[unchecked: -totalExp10]
            }
            return isNegative ? -value : value
        }

        if !needsFallback,
           let value = parseFloatEiselLemire(
               mantissa: mantissa,
               exp10: totalExp10,
               isNegative: isNegative
           ) {
            return value
        }

        return try parseFloatFallback(start: numStart, end: p, errorOffset: startOffset)
    }

    @usableFromInline
    @inline(never)
    func parseFloatFallback(
        start: UnsafePointer<UInt8>,
        end rawEnd: UnsafePointer<UInt8>,
        errorOffset: Int
    ) throws(DirectJSONError) -> Float {
        let len = start.distance(to: rawEnd)
        let str = makeStringFromValidUTF8(start, count: len)
        guard let result = Float(str) else {
            try failInvalidNumber(offset: errorOffset)
        }
        if !result.isFinite {
            try failNumberOverflow(offset: errorOffset)
        }
        return result
    }

    // MARK: - Generic Value Skipper (Zero Redundant WS + Non-Recursive Containers)

    @inlinable
    public mutating func skipValue() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard cur < end else {
            try failEOF()
        }
        try skipValueFromLead(b)
    }

    @inlinable
    @inline(__always)
    mutating func skipValueFromLead(_ b: UInt8, allowFastSkip: Bool = true) throws(DirectJSONError) {
        switch b {
        case 0x7B, 0x5B: // '{', '['
            if allowFastSkip && fastSkip {
                try skipContainerSIMD(opening: b)
            } else {
                try skipContainer(opening: b)
            }
        case 0x22: // '"'
            try skipStringFromQuote()
        case 0x74, 0x66: // 't', 'f'
            try skipBoolFromLead(b)
        case 0x6E: // 'n'
            try skipNullFromLead()
        case 0x2D, 0x30...0x39:
            try skipNumberFromLead()
        default:
            try failUnexpectedByte(b, expected: .value, offset: currentOffset)
        }
    }

    @usableFromInline
    @inline(never)
    mutating func skipContainer(opening: UInt8) throws(DirectJSONError) {
        cur = cur.advanced(by: 1)
        depth &+= 1
        if depth > maxDepth {
            try failMaxDepth()
        }

        var kindBits: UInt64 = (opening == 0x7B) ? 1 : 0
        var localDepth = 1
        var allowEmpty = true

        outer: while localDepth > 0 {
            let isObject = ((kindBits &>> (localDepth &- 1)) & 1) != 0
            var b = peekNonWhitespaceByte()

            if allowEmpty && b == (isObject ? 0x7D : 0x5D) {
                cur = cur.advanced(by: 1)
                depth &-= 1
                localDepth &-= 1
                while localDepth > 0 {
                    let parentIsObject = ((kindBits &>> (localDepth &- 1)) & 1) != 0
                    let after = peekNonWhitespaceByte()
                    if after == 0x2C { // ','
                        cur = cur.advanced(by: 1)
                        allowEmpty = false
                        continue outer
                    }
                    let expectedClose: UInt8 = parentIsObject ? 0x7D : 0x5D
                    if after == expectedClose {
                        cur = cur.advanced(by: 1)
                        depth &-= 1
                        localDepth &-= 1
                        continue
                    }
                    if cur >= end { try failEOF() }
                    try failUnexpectedByte(
                        after,
                        expected: parentIsObject ? .commaOrObjectEnd : .comma,
                        offset: currentOffset
                    )
                }
                return
            }

            if isObject {
                guard b == 0x22 else {
                    if cur >= end { try failEOF() }
                    try failUnexpectedByte(b, expected: .quote, offset: currentOffset)
                }
                try skipStringFromQuote()
                try expectColon()
                b = peekNonWhitespaceByte()
            }

            guard cur < end else {
                try failEOF()
            }
            switch b {
            case 0x7B, 0x5B: // '{', '['
                if localDepth < 64 {
                    cur = cur.advanced(by: 1)
                    depth &+= 1
                    if depth > maxDepth {
                        try failMaxDepth()
                    }
                    let mask: UInt64 = UInt64(1) &<< localDepth
                    if b == 0x7B {
                        kindBits |= mask
                    } else {
                        kindBits &= ~mask
                    }
                    localDepth &+= 1
                    allowEmpty = true
                    continue outer
                } else {
                    try skipValueFromLead(b, allowFastSkip: false)
                }
            case 0x22:
                try skipStringFromQuote()
            case 0x74, 0x66:
                try skipBoolFromLead(b)
            case 0x6E:
                try skipNullFromLead()
            case 0x2D, 0x30...0x39:
                try skipNumberFromLead()
            default:
                try failUnexpectedByte(b, expected: .value, offset: currentOffset)
            }

            while localDepth > 0 {
                let parentIsObject = ((kindBits &>> (localDepth &- 1)) & 1) != 0
                let after = peekNonWhitespaceByte()
                if after == 0x2C { // ','
                    cur = cur.advanced(by: 1)
                    allowEmpty = false
                    continue outer
                }
                let expectedClose: UInt8 = parentIsObject ? 0x7D : 0x5D
                if after == expectedClose {
                    cur = cur.advanced(by: 1)
                    depth &-= 1
                    localDepth &-= 1
                    continue
                }
                if cur >= end { try failEOF() }
                try failUnexpectedByte(
                    after,
                    expected: parentIsObject ? .commaOrObjectEnd : .comma,
                    offset: currentOffset
                )
            }
            return
        }
    }

    @usableFromInline
    @inline(never)
    mutating func skipContainerSIMD(opening _: UInt8) throws(DirectJSONError) {
        let baseDepth = depth
        var localDepth = 1
        var p = cur.advanced(by: 1)
        if baseDepth &+ 1 > maxDepth {
            cur = p
            depth = baseDepth &+ 1
            try failMaxDepth()
        }

        var prevInString = false
        var prevEscaped = false

        let vQuote = SIMD16<UInt8>(repeating: 0x22)
        let vBackslash = SIMD16<UInt8>(repeating: 0x5C)
        let vOpenCurly = SIMD16<UInt8>(repeating: 0x7B)
        let vOpenSquare = SIMD16<UInt8>(repeating: 0x5B)
        let vCloseCurly = SIMD16<UInt8>(repeating: 0x7D)
        let vCloseSquare = SIMD16<UInt8>(repeating: 0x5D)

        while p.distance(to: end) >= 64 {
            let v0 = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let v1 = UnsafeRawPointer(p.advanced(by: 16)).loadUnaligned(as: SIMD16<UInt8>.self)
            let v2 = UnsafeRawPointer(p.advanced(by: 32)).loadUnaligned(as: SIMD16<UInt8>.self)
            let v3 = UnsafeRawPointer(p.advanced(by: 48)).loadUnaligned(as: SIMD16<UInt8>.self)

            let b0 = v0 .== vBackslash
            let b1 = v1 .== vBackslash
            let b2 = v2 .== vBackslash
            let b3 = v3 .== vBackslash
            let anyBS = unsafeBitCast(b0 .| b1 .| b2 .| b3, to: SIMD2<UInt64>.self) != .zero
            let quoteMask = simd64ToBitmask64(v0 .== vQuote, v1 .== vQuote, v2 .== vQuote, v3 .== vQuote)
            let bsMask = anyBS ? simd64ToBitmask64(b0, b1, b2, b3) : 0
            let strMask = simd64StringMask(
                quoteMask: quoteMask,
                bsMask: bsMask,
                hasBackslash: anyBS,
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )

            let nonStr = ~strMask
            let openMask = simd64ToBitmask64(
                (v0 .== vOpenCurly) .| (v0 .== vOpenSquare),
                (v1 .== vOpenCurly) .| (v1 .== vOpenSquare),
                (v2 .== vOpenCurly) .| (v2 .== vOpenSquare),
                (v3 .== vOpenCurly) .| (v3 .== vOpenSquare)
            ) & nonStr
            let closeMask = simd64ToBitmask64(
                (v0 .== vCloseCurly) .| (v0 .== vCloseSquare),
                (v1 .== vCloseCurly) .| (v1 .== vCloseSquare),
                (v2 .== vCloseCurly) .| (v2 .== vCloseSquare),
                (v3 .== vCloseCurly) .| (v3 .== vCloseSquare)
            ) & nonStr

            var combined = openMask | closeMask
            if combined == 0 {
                p = p.advanced(by: 64)
                continue
            }

            let openCount = openMask.nonzeroBitCount
            let closeCount = closeMask.nonzeroBitCount
            if localDepth > closeCount && (baseDepth &+ Int32(localDepth &+ openCount)) <= maxDepth {
                localDepth = localDepth &+ openCount &- closeCount
                p = p.advanced(by: 64)
                continue
            }

            while combined != 0 {
                let tz = combined.trailingZeroBitCount
                combined &= combined &- 1
                if ((openMask &>> tz) & 1) != 0 {
                    localDepth &+= 1
                    if baseDepth &+ Int32(localDepth) > maxDepth {
                        cur = p.advanced(by: tz)
                        depth = baseDepth &+ Int32(localDepth)
                        try failMaxDepth()
                    }
                } else {
                    localDepth &-= 1
                    if localDepth == 0 {
                        cur = p.advanced(by: tz &+ 1)
                        return
                    }
                }
            }
            p = p.advanced(by: 64)
        }

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let quoteMask = simd16ToBitmask16(v .== vQuote)
            let bsMask = simd16ToBitmask16(v .== vBackslash)
            let (strMask, _) = simd16StringMask(
                quoteMask: quoteMask,
                bsMask: bsMask,
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )

            let openMask = simd16ToBitmask16((v .== vOpenCurly) .| (v .== vOpenSquare)) & ~strMask
            let closeMask = simd16ToBitmask16((v .== vCloseCurly) .| (v .== vCloseSquare)) & ~strMask

            var combined = openMask | closeMask
            if combined == 0 {
                p = p.advanced(by: 16)
                continue
            }

            let openCount = openMask.nonzeroBitCount
            let closeCount = closeMask.nonzeroBitCount
            if localDepth > closeCount && (baseDepth &+ Int32(localDepth &+ openCount)) <= maxDepth {
                localDepth = localDepth &+ openCount &- closeCount
                p = p.advanced(by: 16)
                continue
            }

            while combined != 0 {
                let tz = combined.trailingZeroBitCount
                combined &= combined &- 1
                if ((openMask &>> tz) & 1) != 0 {
                    localDepth &+= 1
                    if baseDepth &+ Int32(localDepth) > maxDepth {
                        cur = p.advanced(by: tz)
                        depth = baseDepth &+ Int32(localDepth)
                        try failMaxDepth()
                    }
                } else {
                    localDepth &-= 1
                    if localDepth == 0 {
                        cur = p.advanced(by: tz &+ 1)
                        return
                    }
                }
            }
            p = p.advanced(by: 16)
        }

        while p < end {
            let b = p.pointee
            if prevInString {
                if prevEscaped {
                    prevEscaped = false
                } else if b == 0x5C {
                    prevEscaped = true
                } else if b == 0x22 {
                    prevInString = false
                }
            } else {
                switch b {
                case 0x22:
                    prevInString = true
                case 0x7B, 0x5B:
                    localDepth &+= 1
                    if baseDepth &+ Int32(localDepth) > maxDepth {
                        cur = p
                        depth = baseDepth &+ Int32(localDepth)
                        try failMaxDepth()
                    }
                case 0x7D, 0x5D:
                    localDepth &-= 1
                    if localDepth == 0 {
                        cur = p.advanced(by: 1)
                        return
                    }
                default:
                    break
                }
            }
            p = p.advanced(by: 1)
        }

        cur = p
        try failEOF()
    }

    @inlinable
    public mutating func advanceToPath(_ path: [JSONPathSegment]) throws(DirectJSONError) -> Bool {
        for segment in path {
            switch segment {
            case let .key(targetKey):
                try expectObjectStart()
                if consumeObjectEndIfPresent() {
                    return false
                }
                var copy = targetKey
                while true {
                    var keySlice = try readRawKeySlice()
                    try expectColon()
                    if keySlice.hasEscape {
                        keySlice = try materializeUnescapedKey(keySlice)
                    }
                    let matched = copy.withUTF8 { keySlice.equals($0) }
                    if matched {
                        break
                    }
                    try skipValue()
                    if consumeObjectEndIfPresent() {
                        return false
                    }
                    try expectComma()
                }
            case let .index(targetIndex):
                guard targetIndex >= 0 else {
                    return false
                }
                try expectArrayStart()
                if consumeArrayEndIfPresent() {
                    return false
                }
                for _ in 0..<targetIndex {
                    try skipValue()
                    if consumeArrayEndIfPresent() {
                        return false
                    }
                    try expectComma()
                }
            }
        }
        return true
    }

    @inlinable
    @inline(__always)
    mutating func skipBoolFromLead(_ b: UInt8) throws(DirectJSONError) {
        let p = cur
        let rem = p.distance(to: end)
        if b == 0x74 { // 't'
            if rem >= 4 {
                let word = UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian
                if word == 0x6575_7274 { // "true"
                    cur = p.advanced(by: 4)
                    return
                }
            }
            try failUnexpectedByte(b, expected: .boolean, offset: currentOffset)
        }
        if rem >= 5 {
            let tail = UnsafeRawPointer(p.advanced(by: 1))
                .loadUnaligned(as: UInt32.self)
                .littleEndian
            if tail == 0x6573_6C61 { // "alse"
                cur = p.advanced(by: 5)
                return
            }
        }
        try failUnexpectedByte(b, expected: .boolean, offset: currentOffset)
    }

    @inlinable
    @inline(__always)
    mutating func skipNullFromLead() throws(DirectJSONError) {
        let p = cur
        if p.distance(to: end) >= 4 {
            let word = UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian
            if word == 0x6C6C_756E { // "null"
                cur = p.advanced(by: 4)
                return
            }
        }
        try failUnexpectedByte(0x6E, expected: .null, offset: currentOffset)
    }

    @inlinable
    @inline(__always)
    mutating func skipStringFromQuote() throws(DirectJSONError) {
        var p = cur.advanced(by: 1)
        let start = p
        var orVec = SIMD16<UInt8>.zero

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let bits = simd16StringSpecialBits(v)
            if bits == 0 {
                orVec |= v
                p = p.advanced(by: 16)
                continue
            }
            let idx = bits.trailingZeroBitCount &>> 2
            p = p.advanced(by: idx)
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                let beforeMask = (bits &- 1) & ~bits
                let nonASCII =
                    simd16HighByteBits(orVec) != 0
                    || (simd16HighByteBits(v) & beforeMask) != 0
                if nonASCII {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return
            }
            if b == 0x5C {
                let beforeMask = (bits &- 1) & ~bits
                if (simd16HighByteBits(v) & beforeMask) != 0 {
                    orVec = SIMD16<UInt8>(repeating: 0x80)
                }
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
                default:
                    cur = p
                    try failInvalidEscape(offset: base.distance(to: p) - 1)
                }
                continue
            }
            cur = p
            try failInvalidString(offset: base.distance(to: p))
        }

        var orBits: UInt8 = simd16HighByteBits(orVec) != 0 ? 0x80 : 0
        while p < end {
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                if (orBits & 0x80) != 0 {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return
            }
            if b == 0x5C {
                p = p.advanced(by: 1)
                guard p < end else {
                    cur = p
                    try failEOF()
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74:
                    continue
                case 0x75:
                    _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
                default:
                    cur = p
                    try failInvalidEscape(offset: base.distance(to: p) - 1)
                }
                continue
            }
            if b < 0x20 {
                cur = p
                try failInvalidString(offset: base.distance(to: p))
            }
            orBits |= b
            p = p.advanced(by: 1)
        }
        cur = p
        try failEOF()
    }

    /// NEON SIMD array element pre-counter with strict O(N) high-water-mark guard.
    @usableFromInline
    @inline(never)
    mutating func prescanArrayCount() -> Int? {
        guard cur >= prescanHighWaterMark else {
            return nil
        }

        var p = cur
        var localDepth = 1
        var commaCount = 0
        var prevInString = false
        var prevEscaped = false

        let vQuote = SIMD16<UInt8>(repeating: 0x22)
        let vBackslash = SIMD16<UInt8>(repeating: 0x5C)
        let vOpenCurly = SIMD16<UInt8>(repeating: 0x7B)
        let vOpenSquare = SIMD16<UInt8>(repeating: 0x5B)
        let vCloseCurly = SIMD16<UInt8>(repeating: 0x7D)
        let vCloseSquare = SIMD16<UInt8>(repeating: 0x5D)
        let vComma = SIMD16<UInt8>(repeating: 0x2C)

        while p.distance(to: end) >= 64 {
            let v0 = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let v1 = UnsafeRawPointer(p.advanced(by: 16)).loadUnaligned(as: SIMD16<UInt8>.self)
            let v2 = UnsafeRawPointer(p.advanced(by: 32)).loadUnaligned(as: SIMD16<UInt8>.self)
            let v3 = UnsafeRawPointer(p.advanced(by: 48)).loadUnaligned(as: SIMD16<UInt8>.self)

            let b0 = v0 .== vBackslash
            let b1 = v1 .== vBackslash
            let b2 = v2 .== vBackslash
            let b3 = v3 .== vBackslash
            let anyBS = unsafeBitCast(b0 .| b1 .| b2 .| b3, to: SIMD2<UInt64>.self) != .zero
            let quoteMask = simd64ToBitmask64(v0 .== vQuote, v1 .== vQuote, v2 .== vQuote, v3 .== vQuote)
            let bsMask = anyBS ? simd64ToBitmask64(b0, b1, b2, b3) : 0
            let strMask = simd64StringMask(
                quoteMask: quoteMask,
                bsMask: bsMask,
                hasBackslash: anyBS,
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )

            if strMask == ~UInt64(0) {
                p = p.advanced(by: 64)
                continue
            }

            let nonStr = ~strMask
            let openMask = simd64ToBitmask64(
                (v0 .== vOpenCurly) .| (v0 .== vOpenSquare),
                (v1 .== vOpenCurly) .| (v1 .== vOpenSquare),
                (v2 .== vOpenCurly) .| (v2 .== vOpenSquare),
                (v3 .== vOpenCurly) .| (v3 .== vOpenSquare)
            ) & nonStr
            let closeMask = simd64ToBitmask64(
                (v0 .== vCloseCurly) .| (v0 .== vCloseSquare),
                (v1 .== vCloseCurly) .| (v1 .== vCloseSquare),
                (v2 .== vCloseCurly) .| (v2 .== vCloseSquare),
                (v3 .== vCloseCurly) .| (v3 .== vCloseSquare)
            ) & nonStr
            let commaMask = simd64ToBitmask64(v0 .== vComma, v1 .== vComma, v2 .== vComma, v3 .== vComma) & nonStr

            if (openMask | closeMask) == 0 {
                if localDepth == 1 {
                    commaCount &+= commaMask.nonzeroBitCount
                }
                p = p.advanced(by: 64)
                continue
            }

            let openCount = openMask.nonzeroBitCount
            let closeCount = closeMask.nonzeroBitCount
            if localDepth > closeCount && (commaMask == 0 || localDepth > closeCount &+ 1) {
                localDepth = localDepth &+ openCount &- closeCount
                p = p.advanced(by: 64)
                continue
            }

            var combined = openMask | closeMask | commaMask
            while combined != 0 {
                let tz = combined.trailingZeroBitCount
                let bit = UInt64(1) &<< tz
                combined &= combined &- 1
                if (commaMask & bit) != 0 {
                    if localDepth == 1 {
                        commaCount &+= 1
                    }
                } else if (openMask & bit) != 0 {
                    localDepth &+= 1
                } else {
                    localDepth &-= 1
                    if localDepth == 0 {
                        let closePtr = p.advanced(by: tz)
                        prescanHighWaterMark = closePtr.advanced(by: 1)
                        return closePtr.pointee == 0x5D ? (commaCount &+ 1) : nil
                    }
                }
            }
            p = p.advanced(by: 64)
        }

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let quoteMask = simd16ToBitmask16(v .== vQuote)
            let bsMask = simd16ToBitmask16(v .== vBackslash)
            let (strMask, _) = simd16StringMask(
                quoteMask: quoteMask,
                bsMask: bsMask,
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )

            if strMask == 0xFFFF {
                p = p.advanced(by: 16)
                continue
            }

            let nonStr = ~strMask
            let openMask = simd16ToBitmask16((v .== vOpenCurly) .| (v .== vOpenSquare)) & nonStr
            let closeMask = simd16ToBitmask16((v .== vCloseCurly) .| (v .== vCloseSquare)) & nonStr
            let commaMask = simd16ToBitmask16(v .== vComma) & nonStr

            if (openMask | closeMask) == 0 {
                if localDepth == 1 {
                    commaCount &+= commaMask.nonzeroBitCount
                }
                p = p.advanced(by: 16)
                continue
            }

            let openCount = openMask.nonzeroBitCount
            let closeCount = closeMask.nonzeroBitCount
            if localDepth > closeCount && (commaMask == 0 || localDepth > closeCount &+ 1) {
                localDepth = localDepth &+ openCount &- closeCount
                p = p.advanced(by: 16)
                continue
            }

            var combined = openMask | closeMask | commaMask
            while combined != 0 {
                let tz = combined.trailingZeroBitCount
                let bit = UInt16(1) &<< tz
                combined &= combined &- 1
                if (commaMask & bit) != 0 {
                    if localDepth == 1 {
                        commaCount &+= 1
                    }
                } else if (openMask & bit) != 0 {
                    localDepth &+= 1
                } else {
                    localDepth &-= 1
                    if localDepth == 0 {
                        let closePtr = p.advanced(by: tz)
                        prescanHighWaterMark = closePtr.advanced(by: 1)
                        return closePtr.pointee == 0x5D ? (commaCount &+ 1) : nil
                    }
                }
            }
            p = p.advanced(by: 16)
        }

        while p < end {
            let b = p.pointee
            if prevInString {
                if prevEscaped {
                    prevEscaped = false
                } else if b == 0x5C {
                    prevEscaped = true
                } else if b == 0x22 {
                    prevInString = false
                }
            } else {
                switch b {
                case 0x22:
                    prevInString = true
                case 0x2C:
                    if localDepth == 1 {
                        commaCount &+= 1
                    }
                case 0x7B, 0x5B:
                    localDepth &+= 1
                case 0x7D, 0x5D:
                    localDepth &-= 1
                    if localDepth == 0 {
                        prescanHighWaterMark = p.advanced(by: 1)
                        return b == 0x5D ? (commaCount &+ 1) : nil
                    }
                default:
                    break
                }
            }
            p = p.advanced(by: 1)
        }

        prescanHighWaterMark = end
        return nil
    }

    @inlinable
    @inline(__always)
    mutating func skipNumberFromLead() throws(DirectJSONError) {
        let startOffset = currentOffset
        var p = cur
        if p.pointee == 0x2D {
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
        }
        let first = p.pointee
        if first == 0x30 {
            p = p.advanced(by: 1)
            if p < end && p.pointee >= 0x30 && p.pointee <= 0x39 {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
        } else if first >= 0x31 && first <= 0x39 {
            p = p.advanced(by: 1)
            while p < end && p.pointee >= 0x30 && p.pointee <= 0x39 {
                p = p.advanced(by: 1)
            }
        } else {
            cur = p
            try failInvalidNumber(offset: startOffset)
        }

        if p < end && p.pointee == 0x2E {
            p = p.advanced(by: 1)
            guard p < end && p.pointee >= 0x30 && p.pointee <= 0x39 else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            while p < end && p.pointee >= 0x30 && p.pointee <= 0x39 {
                p = p.advanced(by: 1)
            }
        }

        if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
            p = p.advanced(by: 1)
            if p < end && (p.pointee == 0x2D || p.pointee == 0x2B) {
                p = p.advanced(by: 1)
            }
            guard p < end && p.pointee >= 0x30 && p.pointee <= 0x39 else {
                cur = p
                try failInvalidNumber(offset: startOffset)
            }
            while p < end && p.pointee >= 0x30 && p.pointee <= 0x39 {
                p = p.advanced(by: 1)
            }
        }
        cur = p
    }
}
