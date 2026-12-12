// MARK: - SIMD & SWAR Bitmask Primitives

@inlinable
@inline(__always)
func simd64ToBitmask64(
    _ m0: SIMDMask<SIMD16<Int8>>,
    _ m1: SIMDMask<SIMD16<Int8>>,
    _ m2: SIMDMask<SIMD16<Int8>>,
    _ m3: SIMDMask<SIMD16<Int8>>
) -> UInt64 {
    let bitMask = SIMD16<UInt8>(1, 2, 4, 8, 16, 32, 64, 128, 1, 2, 4, 8, 16, 32, 64, 128)
    let t0 = unsafeBitCast(m0, to: SIMD16<UInt8>.self) & bitMask
    let t1 = unsafeBitCast(m1, to: SIMD16<UInt8>.self) & bitMask
    let t2 = unsafeBitCast(m2, to: SIMD16<UInt8>.self) & bitMask
    let t3 = unsafeBitCast(m3, to: SIMD16<UInt8>.self) & bitMask
    let s0 = SIMD16<UInt8>(lowHalf: t0.evenHalf &+ t0.oddHalf, highHalf: t1.evenHalf &+ t1.oddHalf)
    let s1 = SIMD16<UInt8>(lowHalf: t2.evenHalf &+ t2.oddHalf, highHalf: t3.evenHalf &+ t3.oddHalf)
    let u = SIMD16<UInt8>(lowHalf: s0.evenHalf &+ s0.oddHalf, highHalf: s1.evenHalf &+ s1.oddHalf)
    return unsafeBitCast(u.evenHalf &+ u.oddHalf, to: UInt64.self).littleEndian
}

@inlinable
@inline(__always)
func simd16ToBitmask16(_ mask: SIMDMask<SIMD16<Int8>>) -> UInt16 {
    let w = SIMD16<UInt8>(1, 2, 4, 8, 16, 32, 64, 128, 1, 2, 4, 8, 16, 32, 64, 128)
    let masked = unsafeBitCast(mask, to: SIMD16<UInt8>.self) & w
    return UInt16(masked.lowHalf.wrappedSum()) | (UInt16(masked.highHalf.wrappedSum()) &<< 8)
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
    if prevInString { strMask = ~strMask }
    prevInString = (strMask & (UInt64(1) &<< 63)) != 0
    return strMask
}

@inlinable
@inline(__always)
func simd16StringMask(
    quoteMask: UInt16,
    bsMask: UInt16,
    prevEscaped: inout Bool,
    prevInString: inout Bool
) -> UInt16 {
    let validQuotes: UInt16
    if bsMask == 0 && !prevEscaped {
        validQuotes = quoteMask
    } else {
        let firstEsc: UInt32 = prevEscaped ? 1 : 0
        let m = UInt32(bsMask) & ~firstEsc
        let starts = m & ~(m &<< 1)
        let escaped =
            ((m &+ (starts & 0x5555)) & 0xAAAA) | ((m &+ (starts & 0xAAAA)) & 0x15555) | firstEsc
        prevEscaped = (escaped &>> 16) != 0
        validQuotes = quoteMask & ~UInt16(truncatingIfNeeded: escaped)
    }
    var s = validQuotes
    s ^= s &<< 1
    s ^= s &<< 2
    s ^= s &<< 4
    s ^= s &<< 8
    if prevInString { s = ~s }
    prevInString = (s & 0x8000) != 0
    return s
}

/// Zero-call ARM64 NEON mask check: extracts a 16-byte SIMDMask directly as two 64-bit lanes
/// (`fmov` + `mov v.d[1]`, 2.5x faster than `SIMD8(truncatingIfNeeded:)`, zero stdlib calls).
@inlinable
@inline(__always)
func simd16MaskZero(_ mask: SIMDMask<SIMD16<Int8>>) -> Bool {
    let pair = unsafeBitCast(mask, to: SIMD2<UInt64>.self)
    return (pair[0] | pair[1]) == 0
}

@inlinable
@inline(__always)
func simd16FirstHitIndex(_ mask: SIMDMask<SIMD16<Int8>>) -> Int? {
    let pair = unsafeBitCast(mask, to: SIMD2<UInt64>.self)
    let lo = pair[0].littleEndian
    if lo != 0 { return lo.trailingZeroBitCount &>> 3 }
    let hi = pair[1].littleEndian
    if hi != 0 { return 8 &+ (hi.trailingZeroBitCount &>> 3) }
    return nil
}

@inlinable
@inline(__always)
func simd16StringSpecialMask(_ v: SIMD16<UInt8>) -> SIMDMask<SIMD16<Int8>> {
    (v .== SIMD16<UInt8>(repeating: 0x22)) .| (v .== SIMD16<UInt8>(repeating: 0x5C))
        .| (v .< SIMD16<UInt8>(repeating: 0x20))
}

/// Single-mask fast ASCII stop test: `SIMD16<Int8> .< 0x20` flags BOTH control chars (`0x00...0x1F`)
/// AND non-ASCII UTF-8 bytes (`0x80...0xFF`) in one vector compare.
@inlinable
@inline(__always)
func simd16StringFastStopMask(_ v: SIMD16<UInt8>) -> SIMDMask<SIMD16<Int8>> {
    let signed = unsafeBitCast(v, to: SIMD16<Int8>.self)
    return (signed .< SIMD16<Int8>(repeating: 0x20)) .| (v .== SIMD16<UInt8>(repeating: 0x22))
        .| (v .== SIMD16<UInt8>(repeating: 0x5C))
}

@inlinable
@inline(__always)
func simd16NonWhitespaceMask(_ v: SIMD16<UInt8>) -> SIMDMask<SIMD16<Int8>> {
    (v .!= SIMD16<UInt8>(repeating: 0x20)) .& (v .!= SIMD16<UInt8>(repeating: 0x0A))
        .& (v .!= SIMD16<UInt8>(repeating: 0x0D)) .& (v .!= SIMD16<UInt8>(repeating: 0x09))
}

@usableFromInline
let pow10Table: InlineArray<23, Double> = [
    1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10, 1e11, 1e12, 1e13, 1e14, 1e15, 1e16,
    1e17, 1e18, 1e19, 1e20, 1e21, 1e22,
]

@usableFromInline
let floatPow10Table: InlineArray<11, Float> = [
    1e0, 1e1, 1e2, 1e3, 1e4, 1e5, 1e6, 1e7, 1e8, 1e9, 1e10,
]

@inlinable
@inline(__always)
func swarPow10UInt64(_ len: Int) -> UInt64 {
    switch len {
    case 1: return 10
    case 2: return 100
    case 3: return 1_000
    case 4: return 10_000
    case 5: return 100_000
    case 6: return 1_000_000
    case 7: return 10_000_000
    default: return 1
    }
}

@inlinable
@inline(__always)
func inlinePow10Float(_ exp: Int) -> Float {
    switch exp {
    case 1: return 1e1
    case 2: return 1e2
    case 3: return 1e3
    case 4: return 1e4
    case 5: return 1e5
    case 6: return 1e6
    default: return 1e0
    }
}

@inlinable
@inline(__always)
func swarNonDigitMask(_ chunk: UInt64) -> UInt64 {
    ((chunk &+ 0x4646_4646_4646_4646) | (chunk &- 0x3030_3030_3030_3030)) & 0x8080_8080_8080_8080
}

@inlinable
@inline(__always)
func isEightDigits(_ chunk: UInt64) -> Bool { swarNonDigitMask(chunk) == 0 }

@inlinable
@inline(__always)
func parseEightDigits(_ chunk: UInt64) -> UInt64 {
    let val = chunk &- 0x3030_3030_3030_3030
    let det = ((val &* 10) &+ (val &>> 8)) & 0x00FF_00FF_00FF_00FF
    let det2 = ((det &* 100) &+ (det &>> 16)) & 0x0000_FFFF_0000_FFFF
    return ((det2 &* 10_000) &+ (det2 &>> 32)) & 0xFFFF_FFFF
}

/// Branchless SWAR parser for `len` (1...8) ASCII digits in the lowest `len` bytes of little-endian `chunk`.
@inlinable
@inline(__always)
func swarParseNDigits(_ chunk: UInt64, len: Int) -> UInt64 {
    let val = (chunk &- 0x3030_3030_3030_3030) &<< ((8 &- len) &<< 3)
    let det = ((val &* 10) &+ (val &>> 8)) & 0x00FF_00FF_00FF_00FF
    let det2 = ((det &* 100) &+ (det &>> 16)) & 0x0000_FFFF_0000_FFFF
    return ((det2 &* 10_000) &+ (det2 &>> 32)) & 0xFFFF_FFFF
}

@inlinable
@inline(__always)
func makeStringFromValidUTF8(
    _ start: UnsafePointer<UInt8>,
    count: Int,
    isKnownASCII: Bool = false
) -> String {
    if count == 0 { return "" }
    return String(
        copying: UTF8Span(
            unchecked: Span<UInt8>(_unsafeStart: start, count: count),
            isKnownASCII: isKnownASCII
        )
    )
}

/// Bounds upfront array preallocation to `4x` remaining input bytes (max 256 MB) to prevent OOM DoS.
@inlinable
@inline(__always)
func _directJSONMaxPreallocCount(remainingBytes: Int, stride: Int) -> Int {
    let elemStride = Swift.max(1, stride)
    let clampedRem = Swift.max(0, Swift.min(remainingBytes, 64_000_000))
    return Swift.max(16, Swift.max(65_536, clampedRem &* 4) / elemStride)
}

@usableFromInline
struct _ParsedDecimal {
    @usableFromInline
    let mantissa: UInt64
    @usableFromInline
    let totalExp10: Int
    @usableFromInline
    let significantDigits: Int
    @usableFromInline
    let isNegative: Bool
    @usableFromInline
    let isFloatSyntax: Bool
    @usableFromInline
    let needsFallback: Bool
    @usableFromInline
    let numStart: UnsafePointer<UInt8>
    @usableFromInline
    let numEnd: UnsafePointer<UInt8>
    @usableFromInline
    let startOffset: Int
}

@usableFromInline
struct _DirectJSONInternSlot {
    @usableFromInline
    var hash: UInt64 = 0
    @usableFromInline
    var count: Int = -1
    @usableFromInline
    var value: String = ""
    @inlinable
    init() {}
}

@usableFromInline
struct _DirectJSONColdState: ~Copyable {
    @usableFromInline
    var prescanHighWaterMark: UnsafePointer<UInt8>
    @usableFromInline
    var keyScratchPtr: UnsafeMutablePointer<UInt8>? = nil
    @usableFromInline
    var keyScratchCapacity: Int = 0
    @usableFromInline
    var internSlots: UnsafeMutablePointer<_DirectJSONInternSlot>? = nil
    @usableFromInline
    var arena: _DirectJSONArena = _DirectJSONArena()

    @inlinable
    init(base: UnsafePointer<UInt8>) { self.prescanHighWaterMark = base }

    @inlinable
    deinit {
        if let keyScratchPtr { keyScratchPtr.deallocate() }
        if let internSlots {
            internSlots.deinitialize(count: 128)
            internSlots.deallocate()
        }
    }
}

// MARK: - Escapable Slim Parser Core (40 Bytes, ~Copyable)

public struct _DirectJSONParserCore: ~Copyable {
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
    let flags: UInt8  // bit0: fastSkip, bit1: exactPrescan, bit2: stringInterning
    @usableFromInline
    var cold: UnsafeMutablePointer<_DirectJSONColdState>?

    @inlinable
    @inline(__always)
    var fastSkip: Bool { (flags & 1) != 0 }
    @inlinable
    @inline(__always)
    var arrayAllocationStrategy: DirectJSONArrayAllocationStrategy {
        (flags & 2) != 0 ? .exactPrescan : .adaptive
    }
    @inlinable
    @inline(__always)
    var stringInterning: Bool { (flags & 4) != 0 }
    @inlinable
    @inline(__always)
    var currentOffset: Int { base.distance(to: cur) }
    @inlinable
    @inline(__always)
    var remainingBytes: Int { cur.distance(to: end) }
    @inlinable
    @inline(__always)
    var nestingDepth: Int { Int(depth) }

    @inlinable
    @inline(__always)
    init(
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
        self.maxDepth = Int32(clamping: Swift.max(0, maxDepth))
        self.flags =
            (fastSkip ? 1 : 0) | (arrayAllocationStrategy == .exactPrescan ? 2 : 0)
            | (stringInterning ? 4 : 0)
        self.cold = nil
    }

    @inlinable
    @inline(__always)
    deinit { if let cold { Self.destroyCold(cold) } }

    @usableFromInline
    @inline(never)
    static func destroyCold(_ ptr: UnsafeMutablePointer<_DirectJSONColdState>) {
        ptr.deinitialize(count: 1)
        ptr.deallocate()
    }

    @usableFromInline
    @inline(never)
    mutating func ensureCold() -> UnsafeMutablePointer<_DirectJSONColdState> {
        if let cold { return cold }
        let ptr = UnsafeMutablePointer<_DirectJSONColdState>.allocate(capacity: 1)
        ptr.initialize(to: _DirectJSONColdState(base: base))
        self.cold = ptr
        return ptr
    }

    @inlinable
    @inline(__always)
    mutating func arenaAllocate(byteCount: Int, alignment: Int) -> UnsafeMutableRawPointer {
        let c = cold ?? ensureCold()
        return c.pointee.arena.allocate(byteCount: byteCount, alignment: alignment)
    }

    @inlinable
    @inline(__always)
    mutating func resetArena() { cold?.pointee.arena.reset() }

    // MARK: - String Interning & Cold Errors

    @usableFromInline
    @inline(never)
    mutating func internedString(start: UnsafePointer<UInt8>, count: Int) -> String {
        let c = ensureCold()
        let slots: UnsafeMutablePointer<_DirectJSONInternSlot>
        if let s = c.pointee.internSlots {
            slots = s
        } else {
            let alloc = UnsafeMutablePointer<_DirectJSONInternSlot>.allocate(capacity: 128)
            for i in 0..<128 { alloc.advanced(by: i).initialize(to: _DirectJSONInternSlot()) }
            c.pointee.internSlots = alloc
            slots = alloc
        }

        let lo = UnsafeRawPointer(start).loadUnaligned(as: UInt64.self).littleEndian
        let hi = UnsafeRawPointer(start.advanced(by: count &- 8)).loadUnaligned(as: UInt64.self)
            .littleEndian
        let mid = UnsafeRawPointer(start.advanced(by: (count &- 8) &>> 1)).loadUnaligned(
            as: UInt64.self
        ).littleEndian
        var h = lo ^ (hi &* 0x9E37_79B9_7F4A_7C15) ^ (mid &* 0xBF58_476D_1CE4_E5B9) ^ UInt64(count)
        h ^= h &>> 30
        h &*= 0xBF58_476D_1CE4_E5B9
        h ^= h &>> 27
        let slotPtr = slots.advanced(by: Int(h & 127))

        if slotPtr.pointee.count == count && slotPtr.pointee.hash == h {
            let existing = slotPtr.pointee.value
            let matched = existing.utf8Span.span.withUnsafeBytes { raw -> Bool in
                guard let ep = raw.baseAddress, raw.count == count else { return false }
                var i = 0
                while i + 8 <= count {
                    if ep.loadUnaligned(fromByteOffset: i, as: UInt64.self)
                        != UnsafeRawPointer(start).loadUnaligned(fromByteOffset: i, as: UInt64.self)
                    {
                        return false
                    }
                    i &+= 8
                }
                let tail = count &- 8
                return ep.loadUnaligned(fromByteOffset: tail, as: UInt64.self)
                    == UnsafeRawPointer(start).loadUnaligned(fromByteOffset: tail, as: UInt64.self)
            }
            if matched { return existing }
        }

        let created = makeStringFromValidUTF8(start, count: count)
        slotPtr.pointee.hash = h
        slotPtr.pointee.count = count
        slotPtr.pointee.value = created
        return created
    }

    @inlinable
    @inline(__always)
    mutating func makeParsedString(
        _ start: UnsafePointer<UInt8>,
        count: Int,
        isKnownASCII: Bool = false
    ) -> String {
        (stringInterning && count >= 16 && count <= 128)
            ? internedString(start: start, count: count)
            : makeStringFromValidUTF8(start, count: count, isKnownASCII: isKnownASCII)
    }

    @usableFromInline
    @inline(never)
    mutating func fail(_ error: DirectJSONError) throws(DirectJSONError) -> Never { throw error }

    @usableFromInline
    @inline(never)
    mutating func failUnexpected(_ byte: UInt8, expected: DirectJSONExpectedToken)
        throws(DirectJSONError) -> Never
    {
        if cur >= end { throw .unexpectedEOF }
        throw .unexpectedByte(byte, expected: expected, offset: UInt32(clamping: currentOffset))
    }

    // MARK: - Whitespace & Structural Tokens

    /// Ultra-compact loop-free inline whitespace check for scalar values (compact JSON or single space).
    @inlinable
    @inline(__always)
    mutating func peekNonWhitespaceByte() -> UInt8 {
        let p = cur
        if p < end {
            let b = p.pointee
            if b > 0x20 { return b }
            if b == 0x20 {
                let next = p.advanced(by: 1)
                if next < end && next.pointee > 0x20 {
                    cur = next
                    return next.pointee
                }
            }
        }
        return peekNonWhitespaceByteSlow()
    }

    /// Ultra-compact loop-free inline whitespace check for speculative fast-path tokens (compact, single space, or '\n    ').
    @inlinable
    @inline(__always)
    mutating func peekSpeculativeByte() -> UInt8 {
        let p = cur
        if p < end {
            let b = p.pointee
            if b > 0x20 { return b }
            if b == 0x20 {
                let next = p.advanced(by: 1)
                if next < end && next.pointee > 0x20 {
                    cur = next
                    return next.pointee
                }
            } else if b == 0x0A && p.distance(to: end) >= 6 {
                if UnsafeRawPointer(p.advanced(by: 1)).loadUnaligned(as: UInt32.self) == 0x2020_2020
                {
                    let n5 = p.advanced(by: 5)
                    if n5.pointee > 0x20 {
                        cur = n5
                        return n5.pointee
                    }
                }
            }
        }
        return peekNonWhitespaceByteSlow()
    }

    /// Loop-free parallel 16-byte whitespace skipper after `'\n'`.
    /// Issues both 8-byte space-mask loads in parallel (no serial dependency for 8...15 space indents)
    /// and returns `(pointer, xorByte)` where `xorByte == pointer.pointee ^ 0x20` (zero extra `ldrb` load!).
    @inlinable
    @inline(__always)
    func skipNewlineSpacesFast(_ nl: UnsafePointer<UInt8>) -> (
        ptr: UnsafePointer<UInt8>, xorByte: UInt8
    )? {
        let q = nl.advanced(by: 1)
        if q.distance(to: end) >= 16 {
            let d0 =
                UnsafeRawPointer(q).loadUnaligned(as: UInt64.self).littleEndian
                ^ 0x2020_2020_2020_2020
            let d1 =
                UnsafeRawPointer(q.advanced(by: 8)).loadUnaligned(as: UInt64.self).littleEndian
                ^ 0x2020_2020_2020_2020
            if d0 != 0 {
                let tz = d0.trailingZeroBitCount
                let idx = tz &>> 3
                return (q.advanced(by: idx), UInt8(truncatingIfNeeded: d0 &>> (idx &<< 3)))
            }
            if d1 != 0 {
                let tz = d1.trailingZeroBitCount
                let idx = tz &>> 3
                return (q.advanced(by: 8 &+ idx), UInt8(truncatingIfNeeded: d1 &>> (idx &<< 3)))
            }
        }
        return nil
    }

    /// Loop-free inline structural peek handling compact JSON (2 inst), single space,
    /// and pretty-printed '\n' + 0...15 spaces of indentation with zero slow-path calls.
    @inlinable
    @inline(__always)
    mutating func peekStructuralByte() -> UInt8 {
        let p = cur
        if p < end {
            let b = p.pointee
            if b > 0x20 { return b }
            if b == 0x0A {
                if let hit = skipNewlineSpacesFast(p) {
                    let nb = hit.xorByte ^ 0x20
                    if nb > 0x20 {
                        cur = hit.ptr
                        return nb
                    }
                } else {
                    let q = p.advanced(by: 1)
                    if q < end && q.pointee > 0x20 {
                        cur = q
                        return q.pointee
                    }
                }
            } else if b == 0x20 {
                let next = p.advanced(by: 1)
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
        // SWAR fast path for pretty-printed JSON: '\n' followed by 0...16 spaces of indentation
        if p < end && p.pointee == 0x0A {
            p = p.advanced(by: 1)
            while p.distance(to: end) >= 8 {
                let w = UnsafeRawPointer(p).loadUnaligned(as: UInt64.self).littleEndian
                let diff = w ^ 0x2020_2020_2020_2020
                if diff == 0 {
                    p = p.advanced(by: 8)
                    continue
                }
                let idx = diff.trailingZeroBitCount &>> 3
                p = p.advanced(by: idx)
                let nb = p.pointee
                if nb > 0x20 {
                    cur = p
                    return nb
                }
                break
            }
        }
        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            if let idx = simd16FirstHitIndex(simd16NonWhitespaceMask(v)) {
                p = p.advanced(by: idx)
                cur = p
                return p.pointee
            }
            p = p.advanced(by: 16)
        }
        while p < end {
            switch p.pointee {
            case 0x20, 0x0A, 0x0D, 0x09: p = p.advanced(by: 1)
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
    mutating func expectEOF() throws(DirectJSONError) {
        _ = peekNonWhitespaceByte()
        if cur < end { try fail(.trailingGarbage(offset: currentOffset)) }
    }

    @inlinable
    @inline(__always)
    mutating func expectValueDelimiterOrEOF() throws(DirectJSONError) {
        guard cur < end else { return }
        switch cur.pointee {
        case 0x20, 0x0A, 0x0D, 0x09, 0x2C, 0x7D, 0x5D: return
        default: try fail(.trailingGarbage(offset: currentOffset))
        }
    }

    @inlinable
    @inline(__always)
    mutating func expectNewlineOrEOF() throws(DirectJSONError) {
        while cur < end {
            let b = cur.pointee
            if b == 0x20 || b == 0x09 {
                cur = cur.advanced(by: 1)
                continue
            }
            if b == 0x0A || b == 0x0D { return }
            try fail(.trailingGarbage(offset: currentOffset))
        }
    }

    @inlinable
    @inline(__always)
    mutating func expectObjectStart() throws(DirectJSONError) {
        let b = peekStructuralByte()
        guard b == 0x7B else { try failUnexpected(b, expected: .objectStart) }
        cur = cur.advanced(by: 1)
        depth &+= 1
        if depth > maxDepth { try fail(.maxDepthExceeded(limit: Int(maxDepth))) }
    }

    @inlinable
    @inline(__always)
    mutating func consumeObjectEndIfPresent() -> Bool {
        if peekSpeculativeByte() == 0x7D {
            cur = cur.advanced(by: 1)
            depth &-= 1
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    mutating func consumeObjectEndAtCurrent() -> Bool {
        if cur < end && cur.pointee == 0x7D {
            cur = cur.advanced(by: 1)
            depth &-= 1
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    mutating func expectArrayStart() throws(DirectJSONError) {
        let b = peekSpeculativeByte()
        guard b == 0x5B else { try failUnexpected(b, expected: .arrayStart) }
        cur = cur.advanced(by: 1)
        depth &+= 1
        if depth > maxDepth { try fail(.maxDepthExceeded(limit: Int(maxDepth))) }
    }

    @inlinable
    @inline(__always)
    mutating func consumeArrayEndIfPresent() -> Bool {
        if peekStructuralByte() == 0x5D {
            cur = cur.advanced(by: 1)
            depth &-= 1
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    mutating func expectColon() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard b == 0x3A else { try failUnexpected(b, expected: .colon) }
        cur = cur.advanced(by: 1)
    }

    @inlinable
    @inline(__always)
    mutating func expectComma() throws(DirectJSONError) {
        let b = peekSpeculativeByte()
        guard b == 0x2C else { try failUnexpected(b, expected: .comma) }
        cur = cur.advanced(by: 1)
    }

    @inlinable
    @inline(__always)
    mutating func expectCommaOrObjectEnd() throws(DirectJSONError) -> Bool {
        let b = peekStructuralByte()
        if b == 0x2C {
            cur = cur.advanced(by: 1)
            return true
        }
        if b == 0x7D {
            cur = cur.advanced(by: 1)
            depth &-= 1
            return false
        }
        try failUnexpected(b, expected: .commaOrObjectEnd)
    }

    @inlinable
    @inline(__always)
    mutating func expectCommaOrArrayEnd() throws(DirectJSONError) -> Bool {
        let p = cur
        if p < end {
            let b = p.pointee
            if b == 0x2C {
                cur = p.advanced(by: 1)
                return true
            }
            if b == 0x5D {
                cur = p.advanced(by: 1)
                depth &-= 1
                return false
            }
        }
        return try expectCommaOrArrayEndSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func expectCommaOrArrayEndSlow() throws(DirectJSONError) -> Bool {
        let b = peekNonWhitespaceByteSlow()
        if b == 0x2C {
            cur = cur.advanced(by: 1)
            return true
        }
        if b == 0x5D {
            cur = cur.advanced(by: 1)
            depth &-= 1
            return false
        }
        try failUnexpected(b, expected: .comma)
    }

    @inlinable
    @inline(__always)
    mutating func consumeCommaIfPresent() -> Bool {
        if peekNonWhitespaceByte() == 0x2C {
            cur = cur.advanced(by: 1)
            return true
        }
        return false
    }

    @inlinable
    @inline(__always)
    mutating func expectQuoteAtCurrent() throws(DirectJSONError) {
        if cur < end && cur.pointee == 0x22 { return }
        try failUnexpected(cur < end ? cur.pointee : 0, expected: .quote)
    }

    @inlinable
    @inline(__always)
    mutating func prepareKeyStart() throws(DirectJSONError) {
        let p = cur
        if p < end && p.pointee == 0x22 { return }
        let b = peekStructuralByte()
        guard b == 0x22 else { try failUnexpected(b, expected: .quote) }
    }

    /// Fused object loop step after a field value:
    /// - Consumes `,`, skips whitespace/pretty indentation, verifies opening `"`, and returns `true` (`cur` points at `"`).
    /// - Or consumes `}` (skipping whitespace/pretty indentation), decrements `depth`, and returns `false`.
    @inlinable
    @inline(__always)
    mutating func advanceToNextKeyOrObjectEnd() throws(DirectJSONError) -> Bool {
        let p0 = cur
        let rem = p0.distance(to: end)
        if rem >= 2 {
            let w = UnsafeRawPointer(p0).loadUnaligned(as: UInt16.self).littleEndian
            if w == 0x222C {  // ',"' — compact JSON hot path (1 load, 1 compare!)
                cur = p0.advanced(by: 1)
                return true
            }
            if w == 0x0A2C {  // ',\n' — pretty JSON hot path (parallel 16B indent skip, zero extra load!)
                if let hit = skipNewlineSpacesFast(p0.advanced(by: 1)),
                    hit.xorByte == (0x22 ^ 0x20)
                {
                    cur = hit.ptr
                    return true
                }
                return try advanceToNextKeyOrObjectEndSlow()
            }
            let b0 = UInt8(truncatingIfNeeded: w)
            if b0 == 0x7D {
                cur = p0.advanced(by: 1)
                depth &-= 1
                return false
            }
            if b0 == 0x0A, let hit = skipNewlineSpacesFast(p0), hit.xorByte == (0x7D ^ 0x20) {
                cur = hit.ptr.advanced(by: 1)
                depth &-= 1
                return false
            }
        } else if rem == 1 && p0.pointee == 0x7D {
            cur = p0.advanced(by: 1)
            depth &-= 1
            return false
        }
        return try advanceToNextKeyOrObjectEndSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func advanceToNextKeyOrObjectEndSlow() throws(DirectJSONError) -> Bool {
        let b = peekNonWhitespaceByteSlow()
        if b == 0x2C {
            cur = cur.advanced(by: 1)
            let kb = peekNonWhitespaceByteSlow()
            guard kb == 0x22 else { try failUnexpected(kb, expected: .quote) }
            return true
        }
        if b == 0x7D {
            cur = cur.advanced(by: 1)
            depth &-= 1
            return false
        }
        try failUnexpected(b, expected: .commaOrObjectEnd)
    }

    @inlinable
    @inline(__always)
    mutating func consumeColonAfterKey(offset: Int) throws(DirectJSONError) {
        let p = cur.advanced(by: offset)
        if p.distance(to: end) >= 4 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian
            if (v & 0xFF) == 0x3A {
                cur = p.advanced(by: (v & 0xFF00) == 0x2000 ? 2 : 1)
                return
            }
            if (v & 0x00FF_FFFF) == 0x0020_3A20 {
                cur = p.advanced(by: 3)
                return
            }
        }
        cur = p
        try expectColon()
    }

    @inlinable
    @inline(__always)
    mutating func consumeNullIfPresent() -> Bool {
        if peekNonWhitespaceByte() == 0x6E && cur.distance(to: end) >= 4
            && UnsafeRawPointer(cur).loadUnaligned(as: UInt32.self).littleEndian == 0x6C6C_756E
        {
            cur = cur.advanced(by: 4)
            return true
        }
        return false
    }

    // MARK: - Unified String & Key Scanner (One Fast NEON Path + One Cold Slow Path)

    @usableFromInline
    @inline(never)
    mutating func scanRawStringBodySlow(from start: UnsafePointer<UInt8>) throws(DirectJSONError)
        -> (count: Int, hasEscape: Bool)
    {
        var p = cur
        var hasEscape = false
        var nonASCII = false

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            guard let idx = simd16FirstHitIndex(simd16StringSpecialMask(v)) else {
                if !nonASCII && unsafeBitCast(v, to: SIMD16<Int8>.self).min() < 0 {
                    nonASCII = true
                }
                p = p.advanced(by: 16)
                continue
            }
            if !nonASCII {
                var k = 0
                while k < idx {
                    if p[k] >= 0x80 {
                        nonASCII = true
                        break
                    }
                    k &+= 1
                }
            }
            p = p.advanced(by: idx)
            let b = p.pointee
            if b == 0x22 {
                let count = start.distance(to: p)
                cur = p.advanced(by: 1)
                if nonASCII {
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: start, count: count),
                        errorOffset: base.distance(to: start)
                    )
                }
                return (count, hasEscape)
            }
            if b == 0x5C {
                hasEscape = true
                try advanceValidatedEscape(&p)
                continue
            }
            cur = p
            try fail(.invalidString(offset: base.distance(to: p)))
        }

        var orBits: UInt8 = nonASCII ? 0x80 : 0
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
                return (count, hasEscape)
            }
            if b == 0x5C {
                hasEscape = true
                try advanceValidatedEscape(&p)
                continue
            }
            if b < 0x20 {
                cur = p
                try fail(.invalidString(offset: base.distance(to: p)))
            }
            orBits |= b
            p = p.advanced(by: 1)
        }
        cur = p
        try fail(.unexpectedEOF)
    }

    @inline(__always)
    mutating func advanceValidatedEscape(_ p: inout UnsafePointer<UInt8>) throws(DirectJSONError) {
        p = p.advanced(by: 1)
        guard p < end else {
            cur = p
            try fail(.unexpectedEOF)
        }
        let esc = p.pointee
        p = p.advanced(by: 1)
        switch esc {
        case 0x22, 0x5C, 0x2F, 0x62, 0x66, 0x6E, 0x72, 0x74: return
        case 0x75:
            _ = try Self.parseUnicodeEscape(ptr: &p, limit: end, errorOffset: base.distance(to: p))
        default:
            cur = p
            try fail(.invalidEscape(offset: base.distance(to: p) - 1))
        }
    }

    @inlinable
    @inline(__always)
    mutating func scanStringBodyFromStart(_ start: UnsafePointer<UInt8>) throws(DirectJSONError)
        -> (count: Int, hasEscape: Bool)
    {
        var p = start
        if p.distance(to: end) >= 16 {
            if let idx = simd16FirstHitIndex(
                simd16StringFastStopMask(UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self))
            ) {
                let hit = p.advanced(by: idx)
                if hit.pointee == 0x22 {
                    cur = hit.advanced(by: 1)
                    return (idx, false)
                }
                cur = p
                return try scanRawStringBodySlow(from: start)
            }
            p = p.advanced(by: 16)
            while p.distance(to: end) >= 16 {
                let m = simd16StringFastStopMask(
                    UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                )
                if simd16MaskZero(m) {
                    p = p.advanced(by: 16)
                    continue
                }
                let hit = p.advanced(by: simd16FirstHitIndex(m)!)
                if hit.pointee == 0x22 {
                    cur = hit.advanced(by: 1)
                    return (start.distance(to: hit), false)
                }
                cur = p
                return try scanRawStringBodySlow(from: start)
            }
        }
        cur = p
        return try scanRawStringBodySlow(from: start)
    }

    @inlinable
    @inline(__always)
    mutating func scanFastASCIIStringRange() throws(DirectJSONError) -> (
        start: UnsafePointer<UInt8>, count: Int, hasEscape: Bool
    ) {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { try failUnexpected(opening, expected: .string) }
        let start = cur.advanced(by: 1)
        let (count, hasEscape) = try scanStringBodyFromStart(start)
        return (start, count, hasEscape)
    }

    @inlinable
    @inline(__always)
    mutating func readRawKeySlice() throws(DirectJSONError) -> _DirectJSONKeySlice {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { try failUnexpected(opening, expected: .quote) }
        let start = cur.advanced(by: 1)
        let (count, hasEscape) = try scanStringBodyFromStart(start)
        return _DirectJSONKeySlice(start: start, count: count, hasEscape: hasEscape)
    }

    @inlinable
    @inline(__always)
    mutating func readKeySliceAndColon() throws(DirectJSONError) -> _DirectJSONKeySlice {
        let p = cur
        if p.distance(to: end) >= 18 && p.pointee == 0x22 {
            let keyStart = p.advanced(by: 1)
            if let idx = simd16FirstHitIndex(
                simd16StringFastStopMask(
                    UnsafeRawPointer(keyStart).loadUnaligned(as: SIMD16<UInt8>.self)
                )
            ) {
                let hit = keyStart.advanced(by: idx)
                if hit.pointee == 0x22 && hit[1] == 0x3A {
                    cur = hit.advanced(by: 2)
                    return _DirectJSONKeySlice(start: keyStart, count: idx, hasEscape: false)
                }
            }
        }
        return try readKeySliceAndColonSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func readKeySliceAndColonSlow() throws(DirectJSONError) -> _DirectJSONKeySlice {
        var p = cur
        if p < end && p.pointee <= 0x20 {
            if p.pointee == 0x0A {
                p = p.advanced(by: 1)
                while p.distance(to: end) >= 8 {
                    let diff =
                        UnsafeRawPointer(p).loadUnaligned(as: UInt64.self).littleEndian
                        ^ 0x2020_2020_2020_2020
                    if diff == 0 {
                        p = p.advanced(by: 8)
                        continue
                    }
                    p = p.advanced(by: diff.trailingZeroBitCount &>> 3)
                    break
                }
            }
            if p < end && p.pointee <= 0x20 {
                cur = p
                _ = peekNonWhitespaceByteSlow()
                p = cur
            }
        }
        guard p < end else {
            cur = p
            try fail(.unexpectedEOF)
        }
        let opening = p.pointee
        guard opening == 0x22 else {
            cur = p
            try failUnexpected(opening, expected: .quote)
        }
        let keyStart = p.advanced(by: 1)
        p = keyStart
        var hasEscape = false
        let count: Int
        if p.distance(to: end) >= 16,
            let idx = simd16FirstHitIndex(
                simd16StringFastStopMask(
                    UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                )
            ), p[idx] == 0x22
        {
            count = idx
            p = p.advanced(by: idx &+ 1)
        } else {
            cur = keyStart
            let res = try scanRawStringBodySlow(from: keyStart)
            count = res.count
            hasEscape = res.hasEscape
            p = cur
        }
        if p < end && p.pointee == 0x3A {
            p = p.advanced(by: 1)
            if p < end && p.pointee == 0x20 { p = p.advanced(by: 1) }
            cur = p
        } else if p.distance(to: end) >= 2 && p.pointee == 0x20 && p[1] == 0x3A {
            p = p.advanced(by: 2)
            if p < end && p.pointee == 0x20 { p = p.advanced(by: 1) }
            cur = p
        } else {
            cur = p
            try expectColon()
        }
        let raw = _DirectJSONKeySlice(start: keyStart, count: count, hasEscape: hasEscape)
        return hasEscape ? try materializeUnescapedKey(raw) : raw
    }

    /// Register-resident loop that skips one or more consecutive unescaped unknown fields
    /// whose first key byte is NOT in `knownFirstByteMask` (bits 0...63 map ASCII 0x40...0x7F;
    /// bit 0x1C for '\\' is always set by the macro).
    /// Precondition: `cur` points at the opening `"` (`0x22`) of a key that ALREADY missed the direct trie.
    /// Returns:
    /// - `0`: consumed closing `}` and decremented `depth` (object finished).
    /// - `1`: stopped at the next key's opening `"` (`cur` points at `"`) which may match a known/escaped key.
    /// - `2`: current key could not be fast-skipped (escaped, >15B, or spaced colon); `cur` points at its `"`.
    @usableFromInline
    @inline(never)
    mutating func skipUnknownFieldsLoop(knownFirstByteMask: UInt64) throws(DirectJSONError)
        -> UInt8
    {
        var p = cur
        let end = self.end
        let isFastSkip = self.fastSkip
        var first = true

        while true {
            if !first {
                guard p.distance(to: end) >= 2 else {
                    cur = p
                    return 2
                }
                let c = p[1] &- 0x40
                if c >= 64 || ((knownFirstByteMask &>> c) & 1) != 0 {
                    cur = p
                    return 1
                }
            }
            first = false

            guard p.distance(to: end) >= 18 else {
                cur = p
                return 2
            }
            let keyStart = p.advanced(by: 1)
            guard
                let idx = simd16FirstHitIndex(
                    simd16StringFastStopMask(
                        UnsafeRawPointer(keyStart).loadUnaligned(as: SIMD16<UInt8>.self)
                    )
                )
            else {
                cur = p
                return 2
            }
            let hit = keyStart.advanced(by: idx)
            guard hit.pointee == 0x22 && hit[1] == 0x3A else {
                cur = p
                return 2
            }

            p = hit.advanced(by: 2)
            guard p < end else {
                cur = p
                try fail(.unexpectedEOF)
            }
            let vb = p.pointee
            if vb == 0x22 {
                p = p.advanced(by: 1)
                try skipStringReg(&p)
            } else if vb == 0x7B || vb == 0x5B {
                cur = p
                if isFastSkip {
                    try skipContainerSIMD()
                } else {
                    try skipContainer(opening: vb)
                }
                p = cur
            } else if vb &- 0x31 < 9 && p.distance(to: end) >= 8 {
                let chunk = UnsafeRawPointer(p).loadUnaligned(as: UInt64.self).littleEndian
                let nd = swarNonDigitMask(chunk)
                if nd != 0 {
                    let len = nd.trailingZeroBitCount &>> 3
                    let stop = p[len]
                    if stop != 0x2E && (stop | 0x20) != 0x65 {
                        p = p.advanced(by: len)
                    } else if stop == 0x2E {
                        let fp = p.advanced(by: len &+ 1)
                        if fp.distance(to: end) >= 8 {
                            let fChunk = UnsafeRawPointer(fp).loadUnaligned(as: UInt64.self)
                                .littleEndian
                            let fnd = swarNonDigitMask(fChunk)
                            if fnd != 0 && (fnd & 0x80) == 0 {
                                let flen = fnd.trailingZeroBitCount &>> 3
                                if (fp[flen] | 0x20) != 0x65 {
                                    p = fp.advanced(by: flen)
                                } else {
                                    cur = p
                                    try skipNumberSlow()
                                    p = cur
                                }
                            } else {
                                cur = p
                                try skipNumberSlow()
                                p = cur
                            }
                        } else {
                            cur = p
                            try skipNumberSlow()
                            p = cur
                        }
                    } else {
                        cur = p
                        try skipNumberSlow()
                        p = cur
                    }
                } else {
                    cur = p
                    try skipNumberSlow()
                    p = cur
                }
            } else if vb == 0x74 || vb == 0x66 || vb == 0x6E {
                try skipLiteralReg(&p, lead: vb)
            } else {
                cur = p
                try skipValueSlow()
                p = cur
            }

            guard p < end else {
                cur = p
                try fail(.unexpectedEOF)
            }
            let sep = p.pointee
            if sep == 0x2C {
                p = p.advanced(by: 1)
                if p < end && p.pointee == 0x22 { continue }
                cur = p
                try prepareKeyStart()
                return 1
            }
            if sep == 0x7D {
                cur = p.advanced(by: 1)
                depth &-= 1
                return 0
            }
            cur = p
            return (try advanceToNextKeyOrObjectEnd()) ? 1 : 0
        }
    }

    /// Fallback scanner invoked only when direct-from-cur key dispatch misses (unknown or escaped key).
    /// Precondition: `cur` already points at the opening `"` (`0x22`).
    /// Returns a slice with `hasEscape == true` ONLY if the raw key contained escapes (already unescaped into scratch).
    @inlinable
    @inline(__always)
    mutating func skipOrReadEscapedKeyAndColon() throws(DirectJSONError) -> _DirectJSONKeySlice {
        let p = cur
        if p.distance(to: end) >= 18 {
            let keyStart = p.advanced(by: 1)
            if let idx = simd16FirstHitIndex(
                simd16StringFastStopMask(
                    UnsafeRawPointer(keyStart).loadUnaligned(as: SIMD16<UInt8>.self)
                )
            ) {
                let hit = keyStart.advanced(by: idx)
                if hit.pointee == 0x22 && hit[1] == 0x3A {
                    cur = hit.advanced(by: 2)
                    return _DirectJSONKeySlice(start: keyStart, count: idx, hasEscape: false)
                }
            }
        }
        return try readFallbackKeyAndColonSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func readFallbackKeyAndColonSlow() throws(DirectJSONError) -> _DirectJSONKeySlice {
        let keyStart = cur.advanced(by: 1)
        cur = keyStart
        let (count, hasEscape) = try scanRawStringBodySlow(from: keyStart)
        var p = cur
        if p < end && p.pointee == 0x3A {
            p = p.advanced(by: 1)
            if p < end && p.pointee == 0x20 { p = p.advanced(by: 1) }
            cur = p
        } else if p.distance(to: end) >= 2 && p.pointee == 0x20 && p[1] == 0x3A {
            p = p.advanced(by: 2)
            if p < end && p.pointee == 0x20 { p = p.advanced(by: 1) }
            cur = p
        } else {
            try expectColon()
        }
        let raw = _DirectJSONKeySlice(start: keyStart, count: count, hasEscape: hasEscape)
        if !hasEscape { return raw }
        let unescaped = try materializeUnescapedKey(raw)
        return _DirectJSONKeySlice(start: unescaped.start, count: unescaped.count, hasEscape: true)
    }

    @usableFromInline
    @inline(never)
    mutating func materializeUnescapedKey(_ raw: _DirectJSONKeySlice) throws(DirectJSONError)
        -> _DirectJSONKeySlice
    {
        let c = ensureCold()
        let rawOffset = base.distance(to: raw.start)
        if c.pointee.keyScratchCapacity < raw.count {
            c.pointee.keyScratchPtr?.deallocate()
            c.pointee.keyScratchCapacity = Swift.max(raw.count, 64)
            c.pointee.keyScratchPtr = .allocate(capacity: c.pointee.keyScratchCapacity)
        }
        let dst = c.pointee.keyScratchPtr!
        let count = try Self.decodeEscapedBytes(
            start: raw.start,
            end: raw.start.advanced(by: raw.count),
            baseOffset: rawOffset,
            into: dst
        )
        try Self.validateUTF8Bytes(
            UnsafeBufferPointer(start: UnsafePointer(dst), count: count),
            errorOffset: rawOffset
        )
        return _DirectJSONKeySlice(start: UnsafePointer(dst), count: count, hasEscape: false)
    }

    @inlinable
    @inline(__always)
    mutating func parseString() throws(DirectJSONError) -> String {
        var p = cur
        if p < end {
            if p.pointee == 0x20 { p = p.advanced(by: 1) }
            if p.distance(to: end) >= 17 && p.pointee == 0x22 {
                let start = p.advanced(by: 1)
                if let idx = simd16FirstHitIndex(
                    simd16StringFastStopMask(
                        UnsafeRawPointer(start).loadUnaligned(as: SIMD16<UInt8>.self)
                    )
                ) {
                    let hit = start.advanced(by: idx)
                    if hit.pointee == 0x22 {
                        cur = hit.advanced(by: 1)
                        return makeStringFromValidUTF8(start, count: idx, isKnownASCII: true)
                    }
                }
            }
        }
        return try parseStringSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func parseStringSlow() throws(DirectJSONError) -> String {
        let opening = peekNonWhitespaceByte()
        guard opening == 0x22 else { try failUnexpected(opening, expected: .string) }
        let start = cur.advanced(by: 1)
        var p = start
        if p.distance(to: end) >= 16 {
            if let idx = simd16FirstHitIndex(
                simd16StringFastStopMask(UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self))
            ) {
                let hit = p.advanced(by: idx)
                if hit.pointee == 0x22 {
                    cur = hit.advanced(by: 1)
                    return makeStringFromValidUTF8(start, count: idx, isKnownASCII: true)
                }
                cur = p
                let (count, hasEscape) = try scanRawStringBodySlow(from: start)
                if !hasEscape { return makeParsedString(start, count: count) }
                return try materializeEscapedString(start: start, count: count)
            }
            p = p.advanced(by: 16)
            while p.distance(to: end) >= 16 {
                let m = simd16StringFastStopMask(
                    UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
                )
                if simd16MaskZero(m) {
                    p = p.advanced(by: 16)
                    continue
                }
                let hit = p.advanced(by: simd16FirstHitIndex(m)!)
                if hit.pointee == 0x22 {
                    cur = hit.advanced(by: 1)
                    return makeParsedString(
                        start, count: start.distance(to: hit), isKnownASCII: true)
                }
                cur = p
                let (count, hasEscape) = try scanRawStringBodySlow(from: start)
                if !hasEscape { return makeParsedString(start, count: count) }
                return try materializeEscapedString(start: start, count: count)
            }
        }
        cur = p
        let (count, hasEscape) = try scanRawStringBodySlow(from: start)
        if !hasEscape { return makeParsedString(start, count: count) }
        return try materializeEscapedString(start: start, count: count)
    }

    @usableFromInline
    @inline(never)
    mutating func materializeEscapedString(start: UnsafePointer<UInt8>, count: Int)
        throws(DirectJSONError) -> String
    {
        let offset = base.distance(to: start)
        if count <= 256 {
            var stackBuf = InlineArray<256, UInt8>(repeating: 0)
            var outCount = 0
            var caught: DirectJSONError?
            var ms = stackBuf.mutableSpan
            ms.withUnsafeMutableBytes { raw in
                let dst = raw.baseAddress!.assumingMemoryBound(to: UInt8.self)
                do throws(DirectJSONError) {
                    outCount = try Self.decodeEscapedBytes(
                        start: start,
                        end: start.advanced(by: count),
                        baseOffset: offset,
                        into: dst
                    )
                    try Self.validateUTF8Bytes(
                        UnsafeBufferPointer(start: UnsafePointer(dst), count: outCount),
                        errorOffset: offset
                    )
                } catch { caught = error }
            }
            if let caught { throw caught }
            return stackBuf.span.withUnsafeBytes {
                makeParsedString(
                    $0.baseAddress!.assumingMemoryBound(to: UInt8.self),
                    count: outCount
                )
            }
        }
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: count)
        defer { buf.deallocate() }
        let outCount = try Self.decodeEscapedBytes(
            start: start,
            end: start.advanced(by: count),
            baseOffset: offset,
            into: buf
        )
        try Self.validateUTF8Bytes(
            UnsafeBufferPointer(start: UnsafePointer(buf), count: outCount),
            errorOffset: offset
        )
        return makeParsedString(UnsafePointer(buf), count: outCount)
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
            if b == 0x5C {
                p = p.advanced(by: 1)
                guard p < rawEnd else {
                    throw .invalidEscape(offset: baseOffset + start.distance(to: p))
                }
                let esc = p.pointee
                p = p.advanced(by: 1)
                switch esc {
                case 0x22:
                    dst[outCount] = 0x22
                    outCount &+= 1
                case 0x5C:
                    dst[outCount] = 0x5C
                    outCount &+= 1
                case 0x2F:
                    dst[outCount] = 0x2F
                    outCount &+= 1
                case 0x62:
                    dst[outCount] = 0x08
                    outCount &+= 1
                case 0x66:
                    dst[outCount] = 0x0C
                    outCount &+= 1
                case 0x6E:
                    dst[outCount] = 0x0A
                    outCount &+= 1
                case 0x72:
                    dst[outCount] = 0x0D
                    outCount &+= 1
                case 0x74:
                    dst[outCount] = 0x09
                    outCount &+= 1
                case 0x75:
                    let scalar = try parseUnicodeEscape(
                        ptr: &p,
                        limit: rawEnd,
                        errorOffset: baseOffset + start.distance(to: p)
                    )
                    UTF8.encode(scalar) {
                        dst[outCount] = $0
                        outCount &+= 1
                    }
                default: throw .invalidEscape(offset: baseOffset + start.distance(to: p) - 1)
                }
            } else {
                dst[outCount] = b
                outCount &+= 1
                p = p.advanced(by: 1)
            }
        }
        return outCount
    }

    @usableFromInline
    static func parseUnicodeEscape(
        ptr: inout UnsafePointer<UInt8>,
        limit: UnsafePointer<UInt8>,
        errorOffset: Int
    ) throws(DirectJSONError) -> Unicode.Scalar {
        guard ptr.distance(to: limit) >= 4 else { throw .invalidEscape(offset: errorOffset) }
        let code1 = try parseHex4(ptr, errorOffset: errorOffset)
        ptr = ptr.advanced(by: 4)
        if (0xD800...0xDBFF).contains(code1) {
            guard ptr.distance(to: limit) >= 6, ptr[0] == 0x5C, ptr[1] == 0x75 else {
                throw .invalidEscape(offset: errorOffset)
            }
            let code2 = try parseHex4(ptr.advanced(by: 2), errorOffset: errorOffset)
            guard (0xDC00...0xDFFF).contains(code2) else {
                throw .invalidEscape(offset: errorOffset)
            }
            ptr = ptr.advanced(by: 6)
            guard
                let scalar = Unicode.Scalar(
                    0x10000 &+ ((UInt32(code1) &- 0xD800) &<< 10) &+ (UInt32(code2) &- 0xDC00)
                )
            else { throw .invalidEscape(offset: errorOffset) }
            return scalar
        }
        guard !(0xDC00...0xDFFF).contains(code1), let scalar = Unicode.Scalar(code1) else {
            throw .invalidEscape(offset: errorOffset)
        }
        return scalar
    }

    @inline(__always)
    static func parseHex4(_ p: UnsafePointer<UInt8>, errorOffset: Int) throws(DirectJSONError)
        -> UInt16
    {
        @inline(__always)
        func hv(_ b: UInt8) throws(DirectJSONError) -> UInt8 {
            if b >= 0x30 && b <= 0x39 { return b &- 0x30 }
            if b >= 0x41 && b <= 0x46 { return b &- 0x37 }
            if b >= 0x61 && b <= 0x66 { return b &- 0x57 }
            throw .invalidEscape(offset: errorOffset)
        }
        return (UInt16(try hv(p[0])) &<< 12) | (UInt16(try hv(p[1])) &<< 8)
            | (UInt16(try hv(p[2])) &<< 4) | UInt16(try hv(p[3]))
    }

    @usableFromInline
    static func validateUTF8Bytes(_ bytes: UnsafeBufferPointer<UInt8>, errorOffset: Int)
        throws(DirectJSONError)
    {
        var decoder = UTF8()
        var iter = bytes.makeIterator()
        while true {
            switch decoder.decode(&iter) {
            case .scalarValue: continue
            case .emptyInput: return
            case .error: throw .invalidUTF8(offset: errorOffset)
            }
        }
    }

    // MARK: - Booleans & Integers

    @inlinable
    @inline(__always)
    mutating func parseBool() throws(DirectJSONError) -> Bool {
        let b = peekNonWhitespaceByte()
        let p = cur
        let rem = p.distance(to: end)
        if b == 0x74 {
            if rem >= 4
                && UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian == 0x6575_7274
            {
                cur = p.advanced(by: 4)
                return true
            }
            try failUnexpected(b, expected: .boolean)
        }
        if b == 0x66 {
            if rem >= 5
                && UnsafeRawPointer(p.advanced(by: 1)).loadUnaligned(as: UInt32.self).littleEndian
                    == 0x6573_6C61
            {
                cur = p.advanced(by: 5)
                return false
            }
            try failUnexpected(b, expected: .boolean)
        }
        try failUnexpected(b, expected: .boolean)
    }

    @inlinable
    @inline(__always)
    mutating func parseInt64() throws(DirectJSONError) -> Int64 {
        let first = peekNonWhitespaceByte()
        let p0 = cur
        if p0 < end {
            let d0 = first &- 0x31
            if d0 < 9 {  // '1'...'9'
                if p0.distance(to: end) >= 8 {
                    let chunk = UnsafeRawPointer(p0).loadUnaligned(as: UInt64.self).littleEndian
                    let nd = swarNonDigitMask(chunk)
                    if nd != 0 {
                        let len = nd.trailingZeroBitCount &>> 3
                        let stop = p0[len]
                        if stop != 0x2E && stop != 0x65 && stop != 0x45 {
                            cur = p0.advanced(by: len)
                            return Int64(swarParseNDigits(chunk, len: len))
                        }
                        return try parseInt64Slow()
                    }
                }
            } else if first == 0x30 {
                let p1 = p0.advanced(by: 1)
                if p1 == end
                    || (p1.pointee &- 0x30 > 9 && p1.pointee != 0x2E && p1.pointee != 0x65
                        && p1.pointee != 0x45)
                {
                    cur = p1
                    return 0
                }
            }
        }
        return try parseInt64Slow()
    }

    @usableFromInline
    @inline(never)
    mutating func parseInt64Slow() throws(DirectJSONError) -> Int64 {
        let first = peekNonWhitespaceByte()
        guard cur < end else { try fail(.unexpectedEOF) }
        let startOffset = currentOffset
        let isNegative = first == 0x2D
        let p0 = isNegative ? cur.advanced(by: 1) : cur
        if p0 < end && p0.pointee &- 0x31 < 9 && p0.distance(to: end) >= 16 {
            let c1 = UnsafeRawPointer(p0).loadUnaligned(as: UInt64.self).littleEndian
            let nd1 = swarNonDigitMask(c1)
            if nd1 != 0 {
                let len1 = nd1.trailingZeroBitCount &>> 3
                let stop = p0[len1]
                if stop != 0x2E && stop != 0x65 && stop != 0x45 {
                    cur = p0.advanced(by: len1)
                    let v = Int64(swarParseNDigits(c1, len: len1))
                    return isNegative ? -v : v
                }
            } else {
                let c2 = UnsafeRawPointer(p0.advanced(by: 8))
                    .loadUnaligned(as: UInt64.self).littleEndian
                let nd2 = swarNonDigitMask(c2)
                if nd2 != 0 {
                    let len2 = nd2.trailingZeroBitCount &>> 3
                    let stop = p0[8 &+ len2]
                    if stop != 0x2E && stop != 0x65 && stop != 0x45 {
                        let hi = parseEightDigits(c1)
                        cur = p0.advanced(by: 8 &+ len2)
                        let mag =
                            len2 == 0
                            ? hi
                            : (hi &* swarPow10UInt64(len2) &+ swarParseNDigits(c2, len: len2))
                        return isNegative ? -Int64(mag) : Int64(mag)
                    }
                }
            }
        }
        if isNegative {
            cur = cur.advanced(by: 1)
            guard cur < end else { try fail(.invalidNumber(offset: startOffset)) }
        }
        let magnitude = try parseUnsignedMagnitude(startOffset: startOffset)
        if cur < end && (cur.pointee == 0x2E || cur.pointee == 0x65 || cur.pointee == 0x45) {
            try fail(.invalidNumber(offset: startOffset))
        }
        if isNegative {
            if magnitude == 0x8000_0000_0000_0000 { return Int64.min }
            if magnitude > 0x7FFF_FFFF_FFFF_FFFF { try fail(.numberOverflow(offset: startOffset)) }
            return -Int64(magnitude)
        }
        if magnitude > UInt64(Int64.max) { try fail(.numberOverflow(offset: startOffset)) }
        return Int64(magnitude)
    }

    @inlinable
    mutating func parseUInt64() throws(DirectJSONError) -> UInt64 {
        let first = peekNonWhitespaceByte()
        guard cur < end else { try fail(.unexpectedEOF) }
        let startOffset = currentOffset
        if first == 0x2D { try fail(.numberOverflow(offset: startOffset)) }
        let magnitude = try parseUnsignedMagnitude(startOffset: startOffset)
        if cur < end && (cur.pointee == 0x2E || cur.pointee == 0x65 || cur.pointee == 0x45) {
            try fail(.invalidNumber(offset: startOffset))
        }
        return magnitude
    }

    @inlinable
    @inline(__always)
    mutating func parseUnsignedMagnitude(startOffset: Int) throws(DirectJSONError) -> UInt64 {
        var p = cur
        let first = p.pointee
        if first == 0x30 {
            p = p.advanced(by: 1)
            if p < end && p.pointee >= 0x30 && p.pointee <= 0x39 {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
            cur = p
            return 0
        }
        guard first >= 0x31 && first <= 0x39 else { try fail(.invalidNumber(offset: startOffset)) }
        var value = UInt64(first &- 0x30)
        p = p.advanced(by: 1)
        var digits = 1
        while p.distance(to: end) >= 8 && digits <= 11 {
            let chunk = UnsafeRawPointer(p).loadUnaligned(as: UInt64.self).littleEndian
            if !isEightDigits(chunk) { break }
            value = value &* 100_000_000 &+ parseEightDigits(chunk)
            digits &+= 8
            p = p.advanced(by: 8)
        }
        while p < end {
            let digit = p.pointee &- 0x30
            if digit > 9 { break }
            digits &+= 1
            if digits <= 19 {
                value = value &* 10 &+ UInt64(digit)
            } else {
                let (mul, ov1) = value.multipliedReportingOverflow(by: 10)
                let (sum, ov2) = mul.addingReportingOverflow(UInt64(digit))
                if ov1 || ov2 {
                    cur = p
                    try fail(.numberOverflow(offset: startOffset))
                }
                value = sum
            }
            p = p.advanced(by: 1)
        }
        cur = p
        return value
    }

    // MARK: - Unified Floating-Point & Decimal Parsing

    @inlinable
    @inline(__always)
    mutating func parseDouble() throws(DirectJSONError) -> Double {
        let first = peekNonWhitespaceByte()
        let p0 = cur
        if p0.distance(to: end) >= 10 {
            let d0 = first &- 0x31
            if d0 < 9 {
                var m = UInt64(d0 &+ 1)
                var p = p0.advanced(by: 1)
                let d1 = p.pointee &- 0x30
                if d1 <= 9 {
                    m = m &* 10 &+ UInt64(d1)
                    p = p.advanced(by: 1)
                    let d2 = p.pointee &- 0x30
                    if d2 <= 9 {
                        m = m &* 10 &+ UInt64(d2)
                        p = p.advanced(by: 1)
                        let d3 = p.pointee &- 0x30
                        if d3 <= 9 {
                            m = m &* 10 &+ UInt64(d3)
                            p = p.advanced(by: 1)
                        }
                    }
                }
                let b = p.pointee
                if b == 0x2E {
                    let f0 = p[1] &- 0x30
                    if f0 <= 9 {
                        m = m &* 10 &+ UInt64(f0)
                        let f1 = p[2] &- 0x30
                        if f1 <= 9 {
                            m = m &* 10 &+ UInt64(f1)
                            let stop = p[3]
                            if stop &- 0x30 > 9 && (stop | 0x20) != 0x65 {
                                cur = p.advanced(by: 3)
                                return Double(m) / 100.0
                            }
                        } else {
                            let stop = p[2]
                            if (stop | 0x20) != 0x65 {
                                cur = p.advanced(by: 2)
                                return Double(m) / 10.0
                            }
                        }
                    }
                } else if b &- 0x30 > 9 && (b | 0x20) != 0x65 {
                    cur = p
                    return Double(m)
                }
            }
        }
        return try parseDoubleSlow()
    }

    @inlinable
    @inline(__always)
    mutating func parseFloat() throws(DirectJSONError) -> Float {
        let first = peekNonWhitespaceByte()
        let p0 = cur
        if p0 < end, let d0 = (first &- 0x31) as UInt8?, d0 < 9 {
            var m = UInt32(d0 &+ 1)
            var digits = 1
            var p = p0.advanced(by: 1)
            while p < end {
                let d = p.pointee &- 0x30
                if d > 9 { break }
                if digits >= 7 { return try parseFloatSlow() }
                m = m &* 10 &+ UInt32(d)
                digits &+= 1
                p = p.advanced(by: 1)
            }
            if p < end && p.pointee == 0x2E {
                p = p.advanced(by: 1)
                guard p < end, p.pointee &- 0x30 <= 9 else { return try parseFloatSlow() }
                var frac = 0
                while p < end {
                    let d = p.pointee &- 0x30
                    if d > 9 { break }
                    if digits >= 7 { return try parseFloatSlow() }
                    m = m &* 10 &+ UInt32(d)
                    digits &+= 1
                    frac &+= 1
                    p = p.advanced(by: 1)
                }
                if frac <= 6 && (p == end || (p.pointee | 0x20) != 0x65) {
                    cur = p
                    return Float(m) / inlinePow10Float(frac)
                }
                return try parseFloatSlow()
            }
            if p == end || (p.pointee != 0x65 && p.pointee != 0x45) {
                cur = p
                return Float(m)
            }
        }
        return try parseFloatSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func parseDecimalSlow() throws(DirectJSONError) -> _ParsedDecimal {
        let leading = peekNonWhitespaceByte()
        guard cur < end else { try fail(.unexpectedEOF) }
        var p = cur
        let numStart = p
        let startOffset = currentOffset
        let isNegative = leading == 0x2D
        if isNegative {
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
        }

        var mantissa: UInt64 = 0
        var significantDigits = 0
        var extraIntDigits = 0
        var fracScale = 0
        var isFloatSyntax = false
        var needsFallback = false

        let first = p.pointee
        if first == 0x30 {
            p = p.advanced(by: 1)
            if p < end && p.pointee >= 0x30 && p.pointee <= 0x39 {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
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
            try fail(.invalidNumber(offset: startOffset))
        }

        if p < end && p.pointee == 0x2E {
            isFloatSyntax = true
            p = p.advanced(by: 1)
            guard p < end, p.pointee &- 0x30 <= 9 else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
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
        if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
            isFloatSyntax = true
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
            var expNegative = false
            if p.pointee == 0x2D {
                expNegative = true
                p = p.advanced(by: 1)
            } else if p.pointee == 0x2B {
                p = p.advanced(by: 1)
            }
            guard p < end, p.pointee &- 0x30 <= 9 else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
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
        return _ParsedDecimal(
            mantissa: mantissa,
            totalExp10: fracScale &+ extraIntDigits &+ expVal,
            significantDigits: significantDigits,
            isNegative: isNegative,
            isFloatSyntax: isFloatSyntax,
            needsFallback: needsFallback,
            numStart: numStart,
            numEnd: p,
            startOffset: startOffset
        )
    }

    @usableFromInline
    @inline(never)
    mutating func parseDoubleSlow() throws(DirectJSONError) -> Double {
        try resolveDouble(from: try parseDecimalSlow())
    }

    @usableFromInline
    mutating func resolveDouble(from dec: _ParsedDecimal) throws(DirectJSONError) -> Double {
        if dec.mantissa == 0 { return dec.isNegative ? -0.0 : 0.0 }
        if !dec.needsFallback && dec.significantDigits <= 15 && dec.totalExp10 >= -22
            && dec.totalExp10 <= 22
        {
            var v = Double(dec.mantissa)
            if dec.totalExp10 > 0 {
                v *= pow10Table[unchecked: dec.totalExp10]
            } else if dec.totalExp10 < 0 {
                v /= pow10Table[unchecked: -dec.totalExp10]
            }
            return dec.isNegative ? -v : v
        }
        if !dec.needsFallback,
            let v = parseDoubleEiselLemire(
                mantissa: dec.mantissa,
                exp10: dec.totalExp10,
                isNegative: dec.isNegative
            )
        {
            return v
        }
        let str = makeStringFromValidUTF8(
            dec.numStart,
            count: dec.numStart.distance(to: dec.numEnd)
        )
        guard let result = Double(str) else { try fail(.invalidNumber(offset: dec.startOffset)) }
        if !result.isFinite { try fail(.numberOverflow(offset: dec.startOffset)) }
        return result
    }

    @usableFromInline
    @inline(never)
    mutating func parseFloatSlow() throws(DirectJSONError) -> Float {
        let dec = try parseDecimalSlow()
        if dec.mantissa == 0 { return dec.isNegative ? -0.0 : 0.0 }
        if !dec.needsFallback && dec.mantissa < 16_777_216 && dec.totalExp10 >= -10
            && dec.totalExp10 <= 10
        {
            var v = Float(dec.mantissa)
            if dec.totalExp10 > 0 {
                v *= floatPow10Table[unchecked: dec.totalExp10]
            } else if dec.totalExp10 < 0 {
                v /= floatPow10Table[unchecked: -dec.totalExp10]
            }
            return dec.isNegative ? -v : v
        }
        if !dec.needsFallback,
            let v = parseFloatEiselLemire(
                mantissa: dec.mantissa,
                exp10: dec.totalExp10,
                isNegative: dec.isNegative
            )
        {
            return v
        }
        let str = makeStringFromValidUTF8(
            dec.numStart,
            count: dec.numStart.distance(to: dec.numEnd)
        )
        guard let result = Float(str) else { try fail(.invalidNumber(offset: dec.startOffset)) }
        if !result.isFinite { try fail(.numberOverflow(offset: dec.startOffset)) }
        return result
    }

    // MARK: - Value Skipper & 64B/16B NEON Structural Scanners

    @inlinable
    @inline(__always)
    static func skipWhitespaceReg(_ p: inout UnsafePointer<UInt8>, end: UnsafePointer<UInt8>)
        -> UInt8
    {
        if p < end {
            let b = p.pointee
            if b > 0x20 { return b }
            while p < end {
                let c = p.pointee
                if c == 0x20 || c == 0x0A || c == 0x0D || c == 0x09 {
                    p = p.advanced(by: 1)
                } else {
                    return c
                }
            }
        }
        return 0
    }

    @inlinable
    @inline(__always)
    mutating func skipStringReg(_ p: inout UnsafePointer<UInt8>) throws(DirectJSONError) {
        let start = p
        while p.distance(to: end) >= 16 {
            let m = simd16StringFastStopMask(
                UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            )
            if simd16MaskZero(m) {
                p = p.advanced(by: 16)
                continue
            }
            let hit = p.advanced(by: simd16FirstHitIndex(m)!)
            if hit.pointee == 0x22 {
                p = hit.advanced(by: 1)
                return
            }
            cur = p
            _ = try scanRawStringBodySlow(from: start)
            p = cur
            return
        }
        cur = p
        _ = try scanRawStringBodySlow(from: start)
        p = cur
    }

    /// Slim non-throwing fast number skipper (always inlined into `skipContainer` & `skipValueSlow`).
    /// Handles positive/negative integers and decimals without exponent; returns `false` for exponent/EOF/invalid.
    @inlinable
    @inline(__always)
    static func trySkipNumberFast(_ p: inout UnsafePointer<UInt8>, end: UnsafePointer<UInt8>)
        -> Bool
    {
        var q = p
        if q.pointee == 0x2D {
            q = q.advanced(by: 1)
            if q >= end { return false }
        }
        let first = q.pointee
        if first &- 0x31 < 9 {
            q = q.advanced(by: 1)
            while q < end && q.pointee &- 0x30 <= 9 { q = q.advanced(by: 1) }
        } else if first == 0x30 {
            q = q.advanced(by: 1)
            if q < end && q.pointee &- 0x30 <= 9 { return false }
        } else {
            return false
        }
        if q < end && q.pointee == 0x2E {
            q = q.advanced(by: 1)
            if q >= end || q.pointee &- 0x30 > 9 { return false }
            q = q.advanced(by: 1)
            while q < end && q.pointee &- 0x30 <= 9 { q = q.advanced(by: 1) }
        }
        if q < end && (q.pointee == 0x65 || q.pointee == 0x45) { return false }
        p = q
        return true
    }

    @usableFromInline
    @inline(never)
    mutating func skipNumberSlow() throws(DirectJSONError) {
        let startOffset = currentOffset
        var p = cur
        if p.pointee == 0x2D {
            p = p.advanced(by: 1)
            guard p < end else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
        }
        let first = p.pointee
        if first == 0x30 {
            p = p.advanced(by: 1)
            if p < end && p.pointee &- 0x30 <= 9 {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
        } else if first &- 0x31 < 9 {
            p = p.advanced(by: 1)
            while p < end && p.pointee &- 0x30 <= 9 { p = p.advanced(by: 1) }
        } else {
            cur = p
            try fail(.invalidNumber(offset: startOffset))
        }
        if p < end && p.pointee == 0x2E {
            p = p.advanced(by: 1)
            guard p < end && p.pointee &- 0x30 <= 9 else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
            p = p.advanced(by: 1)
            while p < end && p.pointee &- 0x30 <= 9 { p = p.advanced(by: 1) }
        }
        if p < end && (p.pointee == 0x65 || p.pointee == 0x45) {
            p = p.advanced(by: 1)
            if p < end && (p.pointee == 0x2D || p.pointee == 0x2B) { p = p.advanced(by: 1) }
            guard p < end && p.pointee &- 0x30 <= 9 else {
                cur = p
                try fail(.invalidNumber(offset: startOffset))
            }
            p = p.advanced(by: 1)
            while p < end && p.pointee &- 0x30 <= 9 { p = p.advanced(by: 1) }
        }
        cur = p
    }

    @inlinable
    @inline(__always)
    mutating func skipLiteralReg(_ p: inout UnsafePointer<UInt8>, lead b: UInt8)
        throws(DirectJSONError)
    {
        if b == 0x74 {
            if p.distance(to: end) >= 4
                && UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian == 0x6575_7274
            {
                p = p.advanced(by: 4)
                return
            }
            cur = p
            try failUnexpected(b, expected: .boolean)
        } else if b == 0x66 {
            if p.distance(to: end) >= 5
                && UnsafeRawPointer(p.advanced(by: 1)).loadUnaligned(as: UInt32.self).littleEndian
                    == 0x6573_6C61
            {
                p = p.advanced(by: 5)
                return
            }
            cur = p
            try failUnexpected(b, expected: .boolean)
        } else {
            if p.distance(to: end) >= 4
                && UnsafeRawPointer(p).loadUnaligned(as: UInt32.self).littleEndian == 0x6C6C_756E
            {
                p = p.advanced(by: 4)
                return
            }
            cur = p
            try failUnexpected(b, expected: .null)
        }
    }

    @inlinable
    @inline(__always)
    mutating func readRawValueRange() throws(DirectJSONError) -> (UnsafePointer<UInt8>, Int) {
        let b = peekNonWhitespaceByte()
        guard cur < end else { try fail(.unexpectedEOF) }
        let start = cur
        try skipValueFromLead(b, allowFastSkip: false)
        return (start, start.distance(to: cur))
    }

    @inlinable
    @inline(__always)
    mutating func skipValue() throws(DirectJSONError) {
        let p = cur
        if p < end {
            let b = p.pointee
            if b == 0x22 {
                var s = p.advanced(by: 1)
                if s.distance(to: end) >= 16 {
                    let m = simd16StringFastStopMask(
                        UnsafeRawPointer(s).loadUnaligned(as: SIMD16<UInt8>.self)
                    )
                    if let idx = simd16FirstHitIndex(m) {
                        let hit = s.advanced(by: idx)
                        if hit.pointee == 0x22 {
                            cur = hit.advanced(by: 1)
                            return
                        }
                    } else {
                        s = s.advanced(by: 16)
                        if s.distance(to: end) >= 16,
                            let idx2 = simd16FirstHitIndex(
                                simd16StringFastStopMask(
                                    UnsafeRawPointer(s).loadUnaligned(as: SIMD16<UInt8>.self)
                                )
                            ), s[idx2] == 0x22
                        {
                            cur = s.advanced(by: idx2 &+ 1)
                            return
                        }
                    }
                }
            } else if b == 0x7B || b == 0x5B {
                if fastSkip {
                    try skipContainerSIMD()
                } else {
                    try skipContainer(opening: b)
                }
                return
            } else if b &- 0x31 < 9 && p.distance(to: end) >= 8 {
                let chunk = UnsafeRawPointer(p).loadUnaligned(as: UInt64.self).littleEndian
                let nd = swarNonDigitMask(chunk)
                if nd != 0 {
                    let len = nd.trailingZeroBitCount &>> 3
                    let stop = p[len]
                    if stop != 0x2E && stop != 0x65 && stop != 0x45 {
                        cur = p.advanced(by: len)
                        return
                    }
                }
            }
        }
        try skipValueSlow()
    }

    @usableFromInline
    @inline(never)
    mutating func skipValueSlow() throws(DirectJSONError) {
        let b = peekNonWhitespaceByte()
        guard cur < end else { try fail(.unexpectedEOF) }
        try skipValueFromLead(b, allowFastSkip: true)
    }

    @inlinable
    @inline(__always)
    mutating func skipValueFromLead(_ b: UInt8, allowFastSkip: Bool) throws(DirectJSONError) {
        switch b {
        case 0x22:
            var p = cur.advanced(by: 1)
            try skipStringReg(&p)
            cur = p
        case 0x7B, 0x5B:
            if allowFastSkip && fastSkip {
                try skipContainerSIMD()
            } else {
                try skipContainer(opening: b)
            }
        case 0x2D, 0x30...0x39:
            var p = cur
            if Self.trySkipNumberFast(&p, end: end) {
                cur = p
            } else {
                try skipNumberSlow()
            }
        case 0x74, 0x66, 0x6E:
            var p = cur
            try skipLiteralReg(&p, lead: b)
            cur = p
        default: try failUnexpected(b, expected: .value)
        }
    }

    @usableFromInline
    @inline(never)
    mutating func skipContainer(opening: UInt8) throws(DirectJSONError) {
        var p = cur.advanced(by: 1)
        depth &+= 1
        if depth > maxDepth {
            cur = p
            try fail(.maxDepthExceeded(limit: Int(maxDepth)))
        }
        var kindBits: UInt64 = (opening == 0x7B) ? 1 : 0
        var localDepth = 1
        var allowEmpty = true

        outer: while localDepth > 0 {
            let isObject = ((kindBits &>> (localDepth &- 1)) & 1) != 0
            var b = Self.skipWhitespaceReg(&p, end: end)
            if allowEmpty && b == (isObject ? 0x7D : 0x5D) {
                p = p.advanced(by: 1)
                depth &-= 1
                localDepth &-= 1
            } else {
                if isObject {
                    guard b == 0x22 else {
                        cur = p
                        try failUnexpected(b, expected: .quote)
                    }
                    p = p.advanced(by: 1)
                    try skipStringReg(&p)
                    if p < end && p.pointee == 0x3A {
                        p = p.advanced(by: 1)
                    } else {
                        let cb = Self.skipWhitespaceReg(&p, end: end)
                        guard cb == 0x3A else {
                            cur = p
                            try failUnexpected(cb, expected: .colon)
                        }
                        p = p.advanced(by: 1)
                    }
                    b = Self.skipWhitespaceReg(&p, end: end)
                }
                guard p < end else {
                    cur = p
                    try fail(.unexpectedEOF)
                }
                switch b {
                case 0x22:
                    p = p.advanced(by: 1)
                    try skipStringReg(&p)
                case 0x2D, 0x30...0x39:
                    if !Self.trySkipNumberFast(&p, end: end) {
                        cur = p
                        try skipNumberSlow()
                        p = cur
                    }
                case 0x7B, 0x5B:
                    if localDepth < 64 {
                        p = p.advanced(by: 1)
                        depth &+= 1
                        if depth > maxDepth {
                            cur = p
                            try fail(.maxDepthExceeded(limit: Int(maxDepth)))
                        }
                        let mask: UInt64 = UInt64(1) &<< localDepth
                        if b == 0x7B { kindBits |= mask } else { kindBits &= ~mask }
                        localDepth &+= 1
                        allowEmpty = true
                        continue outer
                    }
                    cur = p
                    try skipValueFromLead(b, allowFastSkip: false)
                    p = cur
                case 0x74, 0x66, 0x6E: try skipLiteralReg(&p, lead: b)
                default:
                    cur = p
                    try failUnexpected(b, expected: .value)
                }
            }
            while localDepth > 0 {
                let parentIsObject = ((kindBits &>> (localDepth &- 1)) & 1) != 0
                let after = Self.skipWhitespaceReg(&p, end: end)
                if after == 0x2C {
                    p = p.advanced(by: 1)
                    allowEmpty = false
                    continue outer
                }
                if after == (parentIsObject ? 0x7D : 0x5D) {
                    p = p.advanced(by: 1)
                    depth &-= 1
                    localDepth &-= 1
                    continue
                }
                cur = p
                try failUnexpected(after, expected: parentIsObject ? .commaOrObjectEnd : .comma)
            }
            cur = p
            return
        }
        cur = p
    }

    @usableFromInline
    @inline(__always)
    static func simd64BlockMasks(
        at p: UnsafePointer<UInt8>,
        includeCommas: Bool,
        prevEscaped: inout Bool,
        prevInString: inout Bool
    ) -> (open: UInt64, close: UInt64, comma: UInt64, strMask: UInt64) {
        let vQuote = SIMD16<UInt8>(repeating: 0x22)
        let vBS = SIMD16<UInt8>(repeating: 0x5C)
        let vOC = SIMD16<UInt8>(repeating: 0x7B)
        let vOS = SIMD16<UInt8>(repeating: 0x5B)
        let vCC = SIMD16<UInt8>(repeating: 0x7D)
        let vCS = SIMD16<UInt8>(repeating: 0x5D)
        let vComma = SIMD16<UInt8>(repeating: 0x2C)

        let v0 = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
        let v1 = UnsafeRawPointer(p.advanced(by: 16)).loadUnaligned(as: SIMD16<UInt8>.self)
        let v2 = UnsafeRawPointer(p.advanced(by: 32)).loadUnaligned(as: SIMD16<UInt8>.self)
        let v3 = UnsafeRawPointer(p.advanced(by: 48)).loadUnaligned(as: SIMD16<UInt8>.self)

        let b0 = v0 .== vBS
        let b1 = v1 .== vBS
        let b2 = v2 .== vBS
        let b3 = v3 .== vBS
        let anyBS = unsafeBitCast(b0 .| b1 .| b2 .| b3, to: SIMD2<UInt64>.self) != .zero
        let qMask = simd64ToBitmask64(v0 .== vQuote, v1 .== vQuote, v2 .== vQuote, v3 .== vQuote)
        let strMask = simd64StringMask(
            quoteMask: qMask,
            bsMask: anyBS ? simd64ToBitmask64(b0, b1, b2, b3) : 0,
            hasBackslash: anyBS,
            prevEscaped: &prevEscaped,
            prevInString: &prevInString
        )
        let nonStr = ~strMask
        let open =
            simd64ToBitmask64(
                (v0 .== vOC) .| (v0 .== vOS),
                (v1 .== vOC) .| (v1 .== vOS),
                (v2 .== vOC) .| (v2 .== vOS),
                (v3 .== vOC) .| (v3 .== vOS)
            ) & nonStr
        let close =
            simd64ToBitmask64(
                (v0 .== vCC) .| (v0 .== vCS),
                (v1 .== vCC) .| (v1 .== vCS),
                (v2 .== vCC) .| (v2 .== vCS),
                (v3 .== vCC) .| (v3 .== vCS)
            ) & nonStr
        let comma =
            includeCommas
            ? (simd64ToBitmask64(v0 .== vComma, v1 .== vComma, v2 .== vComma, v3 .== vComma)
                & nonStr) : 0
        return (open, close, comma, strMask)
    }

    @usableFromInline
    @inline(never)
    mutating func skipContainerSIMD() throws(DirectJSONError) {
        let baseDepth = Int(depth)
        let maxDepthInt = Int(maxDepth)
        var localDepth = 1
        var p = cur.advanced(by: 1)
        if baseDepth + 1 > maxDepthInt {
            cur = p
            depth = Int32(clamping: baseDepth + 1)
            try fail(.maxDepthExceeded(limit: maxDepthInt))
        }
        var prevInString = false
        var prevEscaped = false

        @inline(__always)
        func stepMasks<M: FixedWidthInteger & UnsignedInteger>(openMask: M, closeMask: M)
            throws(DirectJSONError) -> Bool
        {
            var combined = openMask | closeMask
            if combined == 0 { return false }
            let oc = openMask.nonzeroBitCount
            let cc = closeMask.nonzeroBitCount
            if localDepth > cc && (baseDepth + localDepth + oc) <= maxDepthInt {
                localDepth = localDepth &+ oc &- cc
                return false
            }
            while combined != 0 {
                let tz = combined.trailingZeroBitCount
                combined &= combined &- 1
                if ((openMask &>> tz) & 1) != 0 {
                    localDepth &+= 1
                    if baseDepth + localDepth > maxDepthInt {
                        cur = p.advanced(by: tz)
                        depth = Int32(clamping: baseDepth + localDepth)
                        try fail(.maxDepthExceeded(limit: maxDepthInt))
                    }
                } else {
                    localDepth &-= 1
                    if localDepth == 0 {
                        cur = p.advanced(by: tz &+ 1)
                        return true
                    }
                }
            }
            return false
        }

        let vQuote = SIMD16<UInt8>(repeating: 0x22)
        let vBS = SIMD16<UInt8>(repeating: 0x5C)
        let vOC = SIMD16<UInt8>(repeating: 0x7B)
        let vOS = SIMD16<UInt8>(repeating: 0x5B)
        let vCC = SIMD16<UInt8>(repeating: 0x7D)
        let vCS = SIMD16<UInt8>(repeating: 0x5D)

        while p.distance(to: end) >= 64 {
            let (openMask, closeMask, _, _) = Self.simd64BlockMasks(
                at: p,
                includeCommas: false,
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )
            if try stepMasks(openMask: openMask, closeMask: closeMask) { return }
            p = p.advanced(by: 64)
        }

        while p.distance(to: end) >= 16 {
            let v = UnsafeRawPointer(p).loadUnaligned(as: SIMD16<UInt8>.self)
            let nonStr = ~simd16StringMask(
                quoteMask: simd16ToBitmask16(v .== vQuote),
                bsMask: simd16ToBitmask16(v .== vBS),
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )
            let openMask = simd16ToBitmask16((v .== vOC) .| (v .== vOS)) & nonStr
            let closeMask = simd16ToBitmask16((v .== vCC) .| (v .== vCS)) & nonStr
            if try stepMasks(openMask: openMask, closeMask: closeMask) { return }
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
                case 0x22: prevInString = true
                case 0x7B, 0x5B:
                    localDepth &+= 1
                    if baseDepth + localDepth > maxDepthInt {
                        cur = p
                        depth = Int32(clamping: baseDepth + localDepth)
                        try fail(.maxDepthExceeded(limit: maxDepthInt))
                    }
                case 0x7D, 0x5D:
                    localDepth &-= 1
                    if localDepth == 0 {
                        cur = p.advanced(by: 1)
                        return
                    }
                default: break
                }
            }
            p = p.advanced(by: 1)
        }
        cur = p
        try fail(.unexpectedEOF)
    }

    @usableFromInline
    @inline(never)
    mutating func prescanArrayCount() -> Int? {
        let c = ensureCold()
        guard cur >= c.pointee.prescanHighWaterMark else { return nil }
        var p = cur
        var localDepth = 1
        var commaCount = 0
        var prevInString = false
        var prevEscaped = false

        while p.distance(to: end) >= 64 {
            let (openMask, closeMask, commaMask, strMask) = Self.simd64BlockMasks(
                at: p,
                includeCommas: true,
                prevEscaped: &prevEscaped,
                prevInString: &prevInString
            )
            if strMask == ~UInt64(0) {
                p = p.advanced(by: 64)
                continue
            }
            if (openMask | closeMask) == 0 {
                if localDepth == 1 { commaCount &+= commaMask.nonzeroBitCount }
                p = p.advanced(by: 64)
                continue
            }
            let oc = openMask.nonzeroBitCount
            let cc = closeMask.nonzeroBitCount
            if localDepth > cc && (commaMask == 0 || localDepth > cc &+ 1) {
                localDepth = localDepth &+ oc &- cc
                p = p.advanced(by: 64)
                continue
            }
            var combined = openMask | closeMask | commaMask
            while combined != 0 {
                let tz = combined.trailingZeroBitCount
                let bit = UInt64(1) &<< tz
                combined &= combined &- 1
                if (commaMask & bit) != 0 {
                    if localDepth == 1 { commaCount &+= 1 }
                } else if (openMask & bit) != 0 {
                    localDepth &+= 1
                } else {
                    localDepth &-= 1
                    if localDepth == 0 {
                        let closePtr = p.advanced(by: tz)
                        c.pointee.prescanHighWaterMark = closePtr.advanced(by: 1)
                        return closePtr.pointee == 0x5D ? (commaCount &+ 1) : nil
                    }
                }
            }
            p = p.advanced(by: 64)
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
                case 0x22: prevInString = true
                case 0x2C: if localDepth == 1 { commaCount &+= 1 }
                case 0x7B, 0x5B: localDepth &+= 1
                case 0x7D, 0x5D:
                    localDepth &-= 1
                    if localDepth == 0 {
                        c.pointee.prescanHighWaterMark = p.advanced(by: 1)
                        return b == 0x5D ? (commaCount &+ 1) : nil
                    }
                default: break
                }
            }
            p = p.advanced(by: 1)
        }
        c.pointee.prescanHighWaterMark = end
        return nil
    }

    @inlinable
    mutating func advanceToPath(_ path: [JSONPathSegment]) throws(DirectJSONError) -> Bool {
        for segment in path {
            switch segment {
            case .key(let targetKey):
                try expectObjectStart()
                if consumeObjectEndIfPresent() { return false }
                while true {
                    var keySlice = try readRawKeySlice()
                    try expectColon()
                    if keySlice.hasEscape { keySlice = try materializeUnescapedKey(keySlice) }
                    if targetKey.utf8Span.span.withUnsafeBytes({
                        keySlice.equals($0.bindMemory(to: UInt8.self))
                    }) {
                        break
                    }
                    try skipValue()
                    if consumeObjectEndIfPresent() { return false }
                    try expectComma()
                }
            case .index(let targetIndex):
                guard targetIndex >= 0 else { return false }
                try expectArrayStart()
                if consumeArrayEndIfPresent() { return false }
                for _ in 0..<targetIndex {
                    try skipValue()
                    if consumeArrayEndIfPresent() { return false }
                    try expectComma()
                }
            }
        }
        return true
    }
}

// MARK: - Zero-Overhead Lifetime-Bound Parser Wrapper (~Copyable, ~Escapable)

public struct _DirectJSONParser: ~Copyable, ~Escapable {
    @usableFromInline
    var core: _DirectJSONParserCore
    public let _witness: _DirectJSONLifetimeWitness

    @inlinable
    @_lifetime(copy span)
    init(
        span: Span<UInt8>,
        buffer: UnsafeBufferPointer<UInt8>,
        maxDepth: Int = 512,
        fastSkip: Bool = false,
        arrayAllocationStrategy: DirectJSONArrayAllocationStrategy = .adaptive,
        stringInterning: Bool = false
    ) {
        self.core = _DirectJSONParserCore(
            buffer: buffer,
            maxDepth: maxDepth,
            fastSkip: fastSkip,
            arrayAllocationStrategy: arrayAllocationStrategy,
            stringInterning: stringInterning
        )
        self._witness = _DirectJSONLifetimeWitness(span)
    }

    @inlinable
    @_lifetime(copy witness)
    init(witness: _DirectJSONLifetimeWitness, core: consuming _DirectJSONParserCore) {
        self.core = core
        self._witness = witness
    }

    @inlinable
    @inline(__always)
    consuming func takeCore() -> _DirectJSONParserCore { core }

    @inlinable
    @inline(__always)
    public var currentOffset: Int { core.currentOffset }
    @inlinable
    @inline(__always)
    public var remainingBytes: Int { core.remainingBytes }
    @inlinable
    @inline(__always)
    public var nestingDepth: Int { core.nestingDepth }
    @inlinable
    @inline(__always)
    var arrayAllocationStrategy: DirectJSONArrayAllocationStrategy { core.arrayAllocationStrategy }

    @inlinable
    @inline(__always)
    public mutating func peekNonWhitespaceByte() -> UInt8 { core.peekNonWhitespaceByte() }
    @inlinable
    @inline(__always)
    public mutating func skipWhitespace() { _ = core.peekNonWhitespaceByte() }
    @inlinable
    @inline(__always)
    public mutating func skipWhitespaceAndCheckEOF() -> Bool {
        _ = core.peekNonWhitespaceByte()
        return core.cur >= core.end
    }
    @inlinable
    @inline(__always)
    public mutating func expectEOF() throws(DirectJSONError) { try core.expectEOF() }
    @inlinable
    @inline(__always)
    public mutating func expectValueDelimiterOrEOF() throws(DirectJSONError) {
        try core.expectValueDelimiterOrEOF()
    }
    @inlinable
    @inline(__always)
    public mutating func expectNewlineOrEOF() throws(DirectJSONError) {
        try core.expectNewlineOrEOF()
    }
    @inlinable
    @inline(__always)
    public mutating func expectObjectStart() throws(DirectJSONError) {
        try core.expectObjectStart()
    }
    @inlinable
    @inline(__always)
    public mutating func consumeObjectEndIfPresent() -> Bool { core.consumeObjectEndIfPresent() }
    @inlinable
    @inline(__always)
    public mutating func consumeObjectEndAtCurrent() -> Bool { core.consumeObjectEndAtCurrent() }
    @inlinable
    @inline(__always)
    public mutating func expectArrayStart() throws(DirectJSONError) { try core.expectArrayStart() }
    @inlinable
    @inline(__always)
    public mutating func consumeArrayEndIfPresent() -> Bool { core.consumeArrayEndIfPresent() }
    @inlinable
    @inline(__always)
    public mutating func expectColon() throws(DirectJSONError) { try core.expectColon() }
    @inlinable
    @inline(__always)
    public mutating func expectComma() throws(DirectJSONError) { try core.expectComma() }
    @inlinable
    @inline(__always)
    public mutating func expectCommaOrObjectEnd() throws(DirectJSONError) -> Bool {
        try core.expectCommaOrObjectEnd()
    }
    @inlinable
    @inline(__always)
    public mutating func expectCommaOrArrayEnd() throws(DirectJSONError) -> Bool {
        try core.expectCommaOrArrayEnd()
    }
    @inlinable
    @inline(__always)
    public mutating func consumeCommaIfPresent() -> Bool { core.consumeCommaIfPresent() }
    @inlinable
    @inline(__always)
    public mutating func consumeNullIfPresent() -> Bool { core.consumeNullIfPresent() }

    @inlinable
    @inline(__always)
    public mutating func prepareFirstSpeculativeKey(minLength: Int) -> Bool {
        core.peekStructuralByte() == 0x22 && core.remainingBytes >= minLength
    }
    @inlinable
    @inline(__always)
    public mutating func prepareSpeculativeKey(minLength: Int) -> Bool {
        core.peekSpeculativeByte() == 0x22 && core.remainingBytes >= minLength
    }
    @inlinable
    @inline(__always)
    public mutating func expectQuoteAtCurrent() throws(DirectJSONError) {
        try core.expectQuoteAtCurrent()
    }
    @inlinable
    @inline(__always)
    public mutating func prepareKeyStart() throws(DirectJSONError) {
        try core.prepareKeyStart()
    }
    @inlinable
    @inline(__always)
    public mutating func advanceToNextKeyOrObjectEnd() throws(DirectJSONError) -> Bool {
        try core.advanceToNextKeyOrObjectEnd()
    }
    @inlinable
    @inline(__always)
    public mutating func advanceToNextKeyOrObjectEndCold() throws(DirectJSONError) -> Bool {
        try core.advanceToNextKeyOrObjectEndSlow()
    }
    @inlinable
    @inline(__always)
    public mutating func consumeColonAfterKey(offset: Int) throws(DirectJSONError) {
        try core.consumeColonAfterKey(offset: offset)
    }
    @inlinable
    @inline(__always)
    public mutating func skipUnknownFieldsLoop(knownFirstByteMask: UInt64) throws(DirectJSONError)
        -> UInt8
    {
        try core.skipUnknownFieldsLoop(knownFirstByteMask: knownFirstByteMask)
    }
    @inlinable
    @inline(__always)
    public mutating func skipOrReadEscapedKeyAndColon() throws(DirectJSONError)
        -> _DirectJSONKeySlice
    {
        try core.skipOrReadEscapedKeyAndColon()
    }
    @inlinable
    @inline(__always)
    public mutating func readFallbackKeyAndColonSlow() throws(DirectJSONError)
        -> _DirectJSONKeySlice
    {
        try core.readFallbackKeyAndColonSlow()
    }
    @inlinable
    @inline(__always)
    public mutating func skipValueSlow() throws(DirectJSONError) { try core.skipValueSlow() }
    @inlinable
    @inline(__always)
    public func curByte(at offset: Int) -> UInt8 { core.cur.advanced(by: offset).pointee }
    @inlinable
    @inline(__always)
    public func curMatches2(_ offset: Int, _ b0: UInt8, _ b1: UInt8) -> Bool {
        _djMatches2(core.cur, offset, b0, b1)
    }
    @inlinable
    @inline(__always)
    public func curMatches4(_ offset: Int, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8)
        -> Bool
    { _djMatches4(core.cur, offset, b0, b1, b2, b3) }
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
    ) -> Bool { _djMatches8(core.cur, offset, b0, b1, b2, b3, b4, b5, b6, b7) }
    @inlinable
    @inline(__always)
    public mutating func advanceCur(by offset: Int) { core.cur = core.cur.advanced(by: offset) }

    @inlinable
    @inline(__always)
    public mutating func readRawKeySlice() throws(DirectJSONError) -> _DirectJSONKeySlice {
        try core.readRawKeySlice()
    }
    @inlinable
    @inline(__always)
    public mutating func readKeySliceAndColon() throws(DirectJSONError) -> _DirectJSONKeySlice {
        try core.readKeySliceAndColon()
    }
    @inlinable
    @inline(__always)
    public mutating func materializeUnescapedKey(_ raw: _DirectJSONKeySlice) throws(DirectJSONError)
        -> _DirectJSONKeySlice
    { try core.materializeUnescapedKey(raw) }

    @inlinable
    @inline(__always)
    public mutating func parseBool() throws(DirectJSONError) -> Bool { try core.parseBool() }
    @inlinable
    @inline(__always)
    public mutating func parseString() throws(DirectJSONError) -> String { try core.parseString() }
    @inlinable
    @inline(__always)
    public mutating func parseInt() throws(DirectJSONError) -> Int {
        #if arch(arm64) || arch(x86_64)
            return Int(try core.parseInt64())
        #else
            _ = core.peekNonWhitespaceByte()
            let offset = core.currentOffset
            let raw = try core.parseInt64()
            guard let v = Int(exactly: raw) else { try core.fail(.numberOverflow(offset: offset)) }
            return v
        #endif
    }
    @inlinable
    @inline(__always)
    public mutating func parseInt64() throws(DirectJSONError) -> Int64 { try core.parseInt64() }
    @inlinable
    @inline(__always)
    public mutating func parseUInt64() throws(DirectJSONError) -> UInt64 { try core.parseUInt64() }
    @inlinable
    @inline(__always)
    public mutating func parseDouble() throws(DirectJSONError) -> Double { try core.parseDouble() }
    @inlinable
    @inline(__always)
    public mutating func parseFloat() throws(DirectJSONError) -> Float { try core.parseFloat() }
    @inlinable
    @inline(__always)
    public mutating func skipValue() throws(DirectJSONError) { try core.skipValue() }
    @inlinable
    @inline(__always)
    mutating func prescanArrayCount() -> Int? { core.prescanArrayCount() }
    @inlinable
    @inline(__always)
    mutating func advanceToPath(_ path: [JSONPathSegment]) throws(DirectJSONError) -> Bool {
        try core.advanceToPath(path)
    }
    @inlinable
    @inline(__always)
    mutating func resetArena() { core.resetArena() }

    @inlinable
    @inline(__always)
    @_lifetime(copy self)
    public mutating func parseStringSlice() throws(DirectJSONError) -> JSONStringSlice {
        let (start, count, hasEscape) = try core.scanFastASCIIStringRange()
        return JSONStringSlice(start: start, count: count, hasEscape: hasEscape, witness: _witness)
    }

    @inlinable
    @inline(__always)
    @_lifetime(copy self)
    public mutating func readRawJSONSlice() throws(DirectJSONError) -> RawJSONSlice {
        let (start, count) = try core.readRawValueRange()
        return RawJSONSlice(start: start, count: count, witness: _witness)
    }
}
