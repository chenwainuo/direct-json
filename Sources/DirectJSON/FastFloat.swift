// Fast IEEE-754 Float Parsing (Eisel-Lemire) & Formatting (Ryu d2s)
// Zero heap allocations; 100% IEEE-754 round-trip accurate; single shared 128-bit power-of-5 table.

@inlinable
@inline(__always)
func eiselLemireRound(mantissa: UInt64, exp10: Int, bias: Int, maxBiasedExp: Int, mantissaBits: Int)
    -> (power2: Int, mant: UInt64)?
{
    let lz = mantissa.leadingZeroBitCount
    let w = mantissa &<< lz
    let factor = fastFloatPow10Table128[unchecked: exp10 &+ 342]
    let (pHi, pLo) = w.multipliedFullWidth(by: factor.hi)
    let (p2Hi, _) = w.multipliedFullWidth(by: factor.lo)
    let (sumLo, carry) = pLo.addingReportingOverflow(p2Hi)
    if carry && pHi == UInt64.max { return nil }
    let upper = carry ? (pHi &+ 1) : pHi

    let upperBit = Int(upper &>> 63)
    var power2 = upperBit &+ ((217_706 &* exp10) >> 16) &+ 63 &+ bias &- lz
    if power2 <= 0 || power2 >= maxBiasedExp { return nil }

    let shift = (61 &- mantissaBits) &+ upperBit
    var mant = upper &>> shift
    let lowMask = (UInt64(1) &<< shift) &- 1
    let lowPart = upper & lowMask
    if ((mant & 1) == 1 && lowPart == 0 && sumLo <= 2)
        || (lowPart == lowMask && sumLo >= UInt64.max &- 2)
    {
        return nil
    }
    mant &+= (mant & 1)
    mant &>>= 1
    if mant >= (UInt64(1) &<< (mantissaBits &+ 1)) {
        mant &>>= 1
        power2 &+= 1
        if power2 >= maxBiasedExp { return nil }
    }
    return (power2, mant & ~(UInt64(1) &<< mantissaBits))
}

@inlinable
@inline(__always)
func parseDoubleEiselLemire(mantissa: UInt64, exp10: Int, isNegative: Bool) -> Double? {
    guard mantissa != 0, exp10 >= -342, exp10 <= 308,
        let (p2, mant) = eiselLemireRound(
            mantissa: mantissa,
            exp10: exp10,
            bias: 1023,
            maxBiasedExp: 2047,
            mantissaBits: 52
        )
    else { return nil }
    return Double(bitPattern: (isNegative ? (UInt64(1) &<< 63) : 0) | (UInt64(p2) &<< 52) | mant)
}

@inlinable
@inline(__always)
func parseFloatEiselLemire(mantissa: UInt64, exp10: Int, isNegative: Bool) -> Float? {
    guard mantissa != 0, exp10 >= -45, exp10 <= 38,
        let (p2, mant) = eiselLemireRound(
            mantissa: mantissa,
            exp10: exp10,
            bias: 127,
            maxBiasedExp: 255,
            mantissaBits: 23
        )
    else { return nil }
    return Float(
        bitPattern: (isNegative ? (UInt32(1) &<< 31) : 0) | (UInt32(p2) &<< 23)
            | UInt32(truncatingIfNeeded: mant)
    )
}

// MARK: - Shared Decimal Digit Formatter

@inlinable
@inline(__always)
func writeTwoDigits(_ value: Int, to dst: UnsafeMutablePointer<UInt8>) {
    let p = directJSONTwoDigitLUT.utf8Start.advanced(by: value &<< 1)
    let pair = UnsafeRawPointer(p).loadUnaligned(as: UInt16.self)
    UnsafeMutableRawPointer(dst).storeBytes(of: pair, as: UInt16.self)
}

@inlinable
@inline(__always)
func writeFourDigitsPadded(_ value: Int, to dst: UnsafeMutablePointer<UInt8>) {
    let hi = value / 100
    let lo = value &- hi &* 100
    writeTwoDigits(hi, to: dst)
    writeTwoDigits(lo, to: dst.advanced(by: 2))
}

@inlinable
@inline(__always)
func writeUInt32Small(_ value: UInt32, to dst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
    if value < 100 {
        if value < 10 {
            dst[0] = 0x30 &+ UInt8(truncatingIfNeeded: value)
            return dst.advanced(by: 1)
        }
        writeTwoDigits(Int(value), to: dst)
        return dst.advanced(by: 2)
    }
    let hi = Int(value / 100)
    let lo = Int(value &- UInt32(hi) &* 100)
    if hi >= 10 {
        writeTwoDigits(hi, to: dst)
        writeTwoDigits(lo, to: dst.advanced(by: 2))
        return dst.advanced(by: 4)
    }
    dst[0] = 0x30 &+ UInt8(truncatingIfNeeded: hi)
    writeTwoDigits(lo, to: dst.advanced(by: 1))
    return dst.advanced(by: 3)
}

@inlinable
@inline(__always)
public func _djWriteUInt64Unchecked(_ value: UInt64, to dst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
    if value < 10_000 {
        return writeUInt32Small(UInt32(truncatingIfNeeded: value), to: dst)
    }
    return _djWriteUInt64WideUnchecked(value, to: dst)
}

@usableFromInline
@inline(never)
func _djWriteUInt64WideUnchecked(_ value: UInt64, to dst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
    if value < 100_000_000 {
        let hi = UInt32(truncatingIfNeeded: value / 10_000)
        let lo = Int(value &- UInt64(hi) &* 10_000)
        let p = writeUInt32Small(hi, to: dst)
        writeFourDigitsPadded(lo, to: p)
        return p.advanced(by: 4)
    }
    if value < 10_000_000_000_000_000 {
        let hi8 = value / 100_000_000
        let lo8 = UInt32(truncatingIfNeeded: value &- hi8 &* 100_000_000)
        var p: UnsafeMutablePointer<UInt8>
        if hi8 < 10_000 {
            p = writeUInt32Small(UInt32(truncatingIfNeeded: hi8), to: dst)
        } else {
            let hhi = UInt32(truncatingIfNeeded: hi8 / 10_000)
            let hlo = Int(hi8 &- UInt64(hhi) &* 10_000)
            p = writeUInt32Small(hhi, to: dst)
            writeFourDigitsPadded(hlo, to: p)
            p = p.advanced(by: 4)
        }
        let lhi = Int(lo8 / 10_000)
        let llo = Int(lo8 &- UInt32(lhi) &* 10_000)
        writeFourDigitsPadded(lhi, to: p)
        writeFourDigitsPadded(llo, to: p.advanced(by: 4))
        return p.advanced(by: 8)
    }
    let hi4 = value / 10_000_000_000_000_000
    let rem16 = value &- hi4 &* 10_000_000_000_000_000
    let mid8 = UInt32(truncatingIfNeeded: rem16 / 100_000_000)
    let lo8 = UInt32(truncatingIfNeeded: rem16 &- UInt64(mid8) &* 100_000_000)
    let p = writeUInt32Small(UInt32(truncatingIfNeeded: hi4), to: dst)
    let mhi = Int(mid8 / 10_000)
    let mlo = Int(mid8 &- UInt32(mhi) &* 10_000)
    writeFourDigitsPadded(mhi, to: p)
    writeFourDigitsPadded(mlo, to: p.advanced(by: 4))
    let lhi = Int(lo8 / 10_000)
    let llo = Int(lo8 &- UInt32(lhi) &* 10_000)
    writeFourDigitsPadded(lhi, to: p.advanced(by: 8))
    writeFourDigitsPadded(llo, to: p.advanced(by: 12))
    return p.advanced(by: 16)
}

@inlinable
@inline(__always)
public func _djWriteInt64Unchecked(_ value: Int64, to dst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
    if value >= 0 {
        return _djWriteUInt64Unchecked(UInt64(bitPattern: value), to: dst)
    }
    dst[0] = 0x2D
    return _djWriteUInt64Unchecked(0 &- UInt64(bitPattern: value), to: dst.advanced(by: 1))
}

@inlinable
@inline(__always)
func writeDecimalDigits(_ value: UInt64, length: Int, to dst: UnsafeMutablePointer<UInt8>) {
    var rem = value
    var i = length &- 1
    while rem >= 100 {
        let q = rem / 100
        writeTwoDigits(Int(rem &- q &* 100), to: dst.advanced(by: i &- 1))
        rem = q
        i &-= 2
    }
    if rem >= 10 {
        writeTwoDigits(Int(rem), to: dst)
    } else {
        dst[0] = 0x30 &+ UInt8(truncatingIfNeeded: rem)
    }
}

// MARK: - Ryu d2s Formatting (Unified Table)

@inlinable
@inline(__always)
func ryuPow5Split(_ i: Int) -> (lo: UInt64, hi: UInt64) {
    let e = fastFloatPow10Table128[unchecked: 342 &+ i]
    return ((e.lo &>> 3) | (e.hi &<< 61), e.hi &>> 3)
}

@inlinable
@inline(__always)
func ryuPow5InvSplit(_ q: Int) -> (lo: UInt64, hi: UInt64) {
    if q == 0 { return (1, 0x2000_0000_0000_0000) }
    let e = fastFloatPow10Table128[unchecked: 342 &- q]
    let (loSub, borrow) = e.lo.subtractingReportingOverflow(1)
    let hiSub = borrow ? (e.hi &- 1) : e.hi
    let (lo, carry) = ((loSub &>> 3) | (hiSub &<< 61)).addingReportingOverflow(1)
    return (lo, (hiSub &>> 3) &+ (carry ? 1 : 0))
}

@inlinable
@inline(__always)
func ryuPow5Bits(_ e: Int) -> Int { e == 0 ? 1 : (((e &* 1_217_359) >> 19) &+ 1) }

@inlinable
@inline(__always)
func ryuPow5Factor(_ value: UInt64) -> Int {
    var v = value
    var count = 0
    while true {
        let q = v / 5
        if v &- q &* 5 != 0 { return count }
        v = q
        count &+= 1
    }
}

@inlinable
@inline(__always)
func ryuMulShift64(_ m: UInt64, _ mul: (lo: UInt64, hi: UInt64), _ j: Int) -> UInt64 {
    let (b0Hi, _) = m.multipliedFullWidth(by: mul.lo)
    let (b2Hi, b2Lo) = m.multipliedFullWidth(by: mul.hi)
    let (mid, carry) = b0Hi.addingReportingOverflow(b2Lo)
    let high = b2Hi &+ (carry ? 1 : 0)
    let s = j &- 64
    return s >= 64 ? (high &>> (s &- 64)) : ((high &<< (64 &- s)) | (mid &>> s))
}

@inlinable
@inline(__always)
func ryuDecimalLength17(_ v: UInt64) -> Int {
    if v >= 100_000_000 {
        if v >= 10_000_000_000_000 {
            return v >= 1_000_000_000_000_000
                ? (v >= 10_000_000_000_000_000 ? 17 : 16) : (v >= 100_000_000_000_000 ? 15 : 14)
        }
        return v >= 10_000_000_000
            ? (v >= 1_000_000_000_000 ? 13 : (v >= 100_000_000_000 ? 12 : 11))
            : (v >= 1_000_000_000 ? 10 : 9)
    }
    if v >= 10_000 { return v >= 1_000_000 ? (v >= 10_000_000 ? 8 : 7) : (v >= 100_000 ? 6 : 5) }
    return v >= 100 ? (v >= 1_000 ? 4 : 3) : (v >= 10 ? 2 : 1)
}

@inlinable
@inline(__always)
func schubfachRop(_ gHi: UInt64, _ gLo: UInt64, _ cp: UInt64) -> UInt64 {
    let (x1Hi, _) = gLo.multipliedFullWidth(by: cp)
    let (y0Hi, y0Lo) = gHi.multipliedFullWidth(by: cp)
    let (sLo, c1) = y0Lo.addingReportingOverflow(x1Hi)
    let y1 = y0Hi &+ (c1 ? 1 : 0)
    return y1 | (sLo != 0 ? 1 : 0)
}

/// Unchecked ultra-fast exact IEEE-754 Double formatter.
/// Caller MUST ensure at least 26 bytes of free capacity at `dst`.
@inlinable
@inline(__always)
public func _djWriteDoubleUnchecked(_ value: Double, to startDst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
    let bits = value.bitPattern
    let absBits = bits & 0x7FFF_FFFF_FFFF_FFFF
    if absBits == 0 {
        var d = startDst
        if (bits &>> 63) != 0 {
            d[0] = 0x2D
            d = d.advanced(by: 1)
        }
        d[0] = 0x30
        d[1] = 0x2E
        d[2] = 0x30
        return d.advanced(by: 3)
    }
    // Zero-FP-instruction exact binary-quarter fast path (.0, .25, .5, .75) for [0.25, 2^47).
    // Only 3 integer instructions to check; zero wasted FP ops on non-quarter doubles!
    let exp = Int(absBits &>> 52)
    let q = exp &- 1023
    if UInt(bitPattern: q &+ 2) <= 48 {
        let shift = 50 &- q
        let fracMask = (UInt64(1) &<< shift) &- 1
        if (bits & fracMask) == 0 {
            var d = startDst
            if (bits &>> 63) != 0 {
                d[0] = 0x2D
                d = d.advanced(by: 1)
            }
            let u4 = ((bits & 0x000F_FFFF_FFFF_FFFF) | 0x0010_0000_0000_0000) &>> shift
            d = _djWriteUInt64Unchecked(u4 &>> 2, to: d)
            let frac4 = u4 & 3
            if frac4 == 0 {
                UnsafeMutableRawPointer(d).storeBytes(of: UInt16(0x302E).littleEndian, as: UInt16.self)
                return d.advanced(by: 2)
            } else if frac4 == 2 {
                UnsafeMutableRawPointer(d).storeBytes(of: UInt16(0x352E).littleEndian, as: UInt16.self)
                return d.advanced(by: 2)
            } else {
                d[0] = 0x2E
                UnsafeMutableRawPointer(d.advanced(by: 1)).storeBytes(
                    of: (frac4 == 1 ? UInt16(0x3532) : UInt16(0x3537)).littleEndian,
                    as: UInt16.self
                )
                return d.advanced(by: 3)
            }
        }
    }
    // Fast path for exact 2-decimal-digit numbers in [0.01, 1e11) (prices, scores, metrics).
    // For [0.01, 1e11), ulp <= 2^-16 << 0.005 so scaled100 / 100 is guaranteed unique shortest IEEE-754 decimal.
    if absBits >= 0x3F84_7AE1_47AE_147B && absBits < 0x4237_4876_E800_0000 {
        let absVal = Double(bitPattern: absBits)
        let scaled = UInt64((absVal * 100.0).rounded(.toNearestOrEven))
        if Double(Int64(bitPattern: scaled)) / 100.0 == absVal {
            var d = startDst
            if (bits &>> 63) != 0 {
                d[0] = 0x2D
                d = d.advanced(by: 1)
            }
            let intPart = scaled / 100
            let frac = Int(scaled &- intPart &* 100)
            d = _djWriteUInt64Unchecked(intPart, to: d)
            d[0] = 0x2E
            let p = directJSONTwoDigitLUT.utf8Start.advanced(by: frac &<< 1)
            d[1] = p[0]
            if p[1] != 0x30 {
                d[2] = p[1]
                return d.advanced(by: 3)
            }
            return d.advanced(by: 2)
        }
    }
    return _djWriteDoubleSchubfach(bits: bits, to: startDst)
}

@usableFromInline
@inline(never)
func _djWriteDoubleSchubfach(bits: UInt64, to startDst: UnsafeMutablePointer<UInt8>) -> UnsafeMutablePointer<UInt8> {
    let ieeeSign = (bits &>> 63) != 0
    let rawSig = bits & ((UInt64(1) &<< 52) &- 1)
    let rawExp = Int((bits &>> 52) & 0x7FF)

    let c: UInt64
    let q: Int
    let isRegular: Bool
    if rawExp != 0 {
        c = (UInt64(1) &<< 52) | rawSig
        q = rawExp &- 1075
        isRegular = (rawSig != 0) || (rawExp == 1)
    } else {
        c = rawSig
        q = -1074
        isRegular = true
    }

    let out: UInt64 = c & 1
    let cb = c &<< 2
    let k = isRegular ? ((q &* 315_653) >> 20) : ((q &* 315_653 &- 131_008) >> 20)
    let negK = -k
    let log2Pow10 = (negK &* 1_741_647) >> 19
    let h = q &+ log2Pow10 &+ 1

    let entry = fastFloatPow10Table128[unchecked: 342 &+ negK]
    var gHi = entry.hi
    var gLo = entry.lo
    if negK > 55 {
        let (nl, carry) = gLo.addingReportingOverflow(1)
        gLo = nl
        if carry { gHi &+= 1 }
    }

    // SINGLE 64x128 multiply: P = (cb << h) * (gHi, gLo)
    let cp = cb &<< h
    let (x1Hi, x1Lo) = gLo.multipliedFullWidth(by: cp)
    let (y0Hi, y0Lo) = gHi.multipliedFullWidth(by: cp)
    let (sLo, c1) = y0Lo.addingReportingOverflow(x1Hi)
    let y1 = y0Hi &+ (c1 ? 1 : 0)
    let vb = y1 | (sLo != 0 ? 1 : 0)

    let shR = h &+ 1
    let invShR = 64 &- shR
    let drHi = gHi &>> invShR
    let drMid = (gHi &<< shR) | (gLo &>> invShR)
    let drLo = gLo &<< shR

    let (_, cr0) = x1Lo.addingReportingOverflow(drLo)
    let (sr1, cr1) = sLo.addingReportingOverflow(drMid)
    let (srMid, cr2) = sr1.addingReportingOverflow(cr0 ? 1 : 0)
    let yrHi = y1 &+ drHi &+ ((cr1 || cr2) ? 1 : 0)
    let vbr = yrHi | (srMid != 0 ? 1 : 0)

    let dlHi: UInt64
    let dlMid: UInt64
    let dlLo: UInt64
    if isRegular {
        dlHi = drHi
        dlMid = drMid
        dlLo = drLo
    } else if h == 0 {
        dlHi = 0
        dlMid = gHi
        dlLo = gLo
    } else {
        let invH = 64 &- h
        dlHi = gHi &>> invH
        dlMid = (gHi &<< h) | (gLo &>> invH)
        dlLo = gLo &<< h
    }
    let (_, bl0) = x1Lo.subtractingReportingOverflow(dlLo)
    let (sl1, bl1) = sLo.subtractingReportingOverflow(dlMid)
    let (slMid, bl2) = sl1.subtractingReportingOverflow(bl0 ? 1 : 0)
    let ylHi = y1 &- dlHi &- ((bl1 || bl2) ? 1 : 0)
    let vbl = ylHi | (slMid != 0 ? 1 : 0)

    let lower = vbl &+ out
    let upper = vbr &- out

    var output: UInt64
    var e10 = k
    let s = vb &>> 2
    var pickedSp10 = false
    if s >= 100 {
        let sp = s / 10
        let sp10 = sp &* 10
        let upin = (sp10 &<< 2) >= lower
        let wpin = ((sp10 &+ 10) &<< 2) <= upper
        if upin != wpin {
            output = upin ? sp : (sp &+ 1)
            e10 = k &+ 1
            pickedSp10 = true
        } else {
            output = 0
        }
    } else {
        output = 0
    }
    if !pickedSp10 {
        let uin = (s &<< 2) >= lower
        let win = ((s &+ 1) &<< 2) <= upper
        if uin != win {
            output = uin ? s : (s &+ 1)
        } else {
            let cmp = Int64(bitPattern: vb) &- Int64(bitPattern: (s &+ s &+ 1) &<< 1)
            output = (cmp < 0 || (cmp == 0 && (s & 1) == 0)) ? s : (s &+ 1)
        }
    }

    if output >= 100_000_000 {
        let q8 = output / 100_000_000
        if output == q8 &* 100_000_000 {
            output = q8
            e10 &+= 8
        }
    }
    if output >= 10_000 {
        let q4 = output / 10_000
        if output == q4 &* 10_000 {
            output = q4
            e10 &+= 4
        }
    }
    if output >= 100 {
        let q2 = output / 100
        if output == q2 &* 100 {
            output = q2
            e10 &+= 2
        }
    }
    if output >= 10 {
        let q1 = output / 10
        if output == q1 &* 10 {
            output = q1
            e10 &+= 1
        }
    }

    var dst = startDst
    if ieeeSign {
        dst[0] = 0x2D
        dst = dst.advanced(by: 1)
    }

    let olength = ryuDecimalLength17(output)
    let exp = e10 &+ olength &- 1

    if exp >= -4 && exp <= 15 {
        let intDigits = exp &+ 1
        if intDigits <= 0 {
            let zeros = -intDigits
            dst[0] = 0x30
            dst[1] = 0x2E
            for z in 0..<zeros { dst[2 &+ z] = 0x30 }
            writeDecimalDigits(output, length: olength, to: dst.advanced(by: 2 &+ zeros))
            return dst.advanced(by: 2 &+ zeros &+ olength)
        } else if intDigits >= olength {
            writeDecimalDigits(output, length: olength, to: dst)
            for z in 0..<(intDigits &- olength) { dst[olength &+ z] = 0x30 }
            dst[intDigits] = 0x2E
            dst[intDigits &+ 1] = 0x30
            return dst.advanced(by: intDigits &+ 2)
        } else {
            var rem = output
            var idx = olength
            var remFrac = olength &- intDigits
            while remFrac >= 2 {
                let q = rem / 100
                writeTwoDigits(Int(rem &- q &* 100), to: dst.advanced(by: idx &- 1))
                rem = q
                idx &-= 2
                remFrac &-= 2
            }
            if remFrac == 1 {
                let q = rem / 10
                dst[idx] = 0x30 &+ UInt8(rem &- q &* 10)
                rem = q
                idx &-= 1
            }
            dst[idx] = 0x2E
            writeDecimalDigits(rem, length: intDigits, to: dst)
            return dst.advanced(by: olength &+ 1)
        }
    }

    // Scientific notation: d[.ddd]e[+-]exp
    var pos: Int
    if olength > 1 {
        writeDecimalDigits(output, length: olength, to: dst.advanced(by: 1))
        dst[0] = dst[1]
        dst[1] = 0x2E
        pos = olength &+ 1
    } else {
        dst[0] = 0x30 &+ UInt8(truncatingIfNeeded: output)
        pos = 1
    }
    dst[pos] = 0x65
    pos &+= 1
    let absExp: Int
    if exp < 0 {
        dst[pos] = 0x2D
        pos &+= 1
        absExp = -exp
    } else {
        absExp = exp
    }
    if absExp >= 100 {
        let d0 = absExp / 100
        dst[pos] = 0x30 &+ UInt8(d0)
        writeTwoDigits(absExp &- d0 &* 100, to: dst.advanced(by: pos &+ 1))
        pos &+= 3
    } else if absExp >= 10 {
        writeTwoDigits(absExp, to: dst.advanced(by: pos))
        pos &+= 2
    } else {
        dst[pos] = 0x30 &+ UInt8(absExp)
        pos &+= 1
    }
    return dst.advanced(by: pos)
}

@inlinable
@inline(__always)
public func formatDoubleRyu(_ value: Double, into writer: inout JSONWriter) {
    writer.ensureCapacity(26)
    let start = writer.buffer.advanced(by: writer.count)
    let end = _djWriteDoubleUnchecked(value, to: start)
    writer.count &+= start.distance(to: end)
}

@inlinable
public func formatFloatRyu(_ value: Float, into writer: inout JSONWriter) {
    let bits = value.bitPattern
    let ieeeSign = (bits &>> 31) != 0
    let ieeeMantissa = bits & ((UInt32(1) &<< 23) &- 1)
    let ieeeExponent = Int((bits &>> 23) & 0xFF)
    if ieeeExponent == 0 && ieeeMantissa == 0 {
        writer.writeStaticBytes(ieeeSign ? "-0.0" : "0.0")
        return
    }
    let e2 = (ieeeExponent == 0 ? 1 : ieeeExponent) &- 152
    let m2 = ieeeExponent == 0 ? UInt64(ieeeMantissa) : ((UInt64(1) &<< 23) | UInt64(ieeeMantissa))
    formatRyuCore(
        ieeeSign: ieeeSign,
        m2: m2,
        e2: e2,
        mmShift: (ieeeMantissa != 0 || ieeeExponent <= 1) ? 1 : 0,
        into: &writer
    )
}

@usableFromInline
@inline(never)
func formatRyuCore(
    ieeeSign: Bool,
    m2: UInt64,
    e2: Int,
    mmShift: UInt32,
    into writer: inout JSONWriter
) {
    let acceptBounds = (m2 & 1) == 0
    let mv = 4 &* m2
    var vr: UInt64
    var vp: UInt64
    var vm: UInt64
    let e10: Int
    var vrIsTrailingZeros = false
    var vmIsTrailingZeros = false

    if e2 >= 0 {
        let q = Swift.max(0, ((e2 &* 78_913) >> 18) &- (e2 > 3 ? 1 : 0))
        e10 = q
        let i = -e2 &+ q &+ 124 &+ ryuPow5Bits(q)
        let mul = ryuPow5InvSplit(q)
        vp = ryuMulShift64(mv &+ 2, mul, i)
        vm = ryuMulShift64(mv &- 1 &- UInt64(mmShift), mul, i)
        vr = ryuMulShift64(mv, mul, i)
        if q <= 21 {
            if (mv % 5) == 0 {
                vrIsTrailingZeros = ryuPow5Factor(mv) >= q
            } else if acceptBounds {
                vmIsTrailingZeros = ryuPow5Factor(mv &- 1 &- UInt64(mmShift)) >= q
            } else if ryuPow5Factor(mv &+ 2) >= q {
                vp &-= 1
            }
        }
    } else {
        let q = Swift.max(0, (((-e2) &* 732_923) >> 20) &- ((-e2) > 1 ? 1 : 0))
        e10 = q &+ e2
        let i = -e2 &- q
        let j = q &- (ryuPow5Bits(i) &- 125)
        let mul = ryuPow5Split(i)
        vp = ryuMulShift64(mv &+ 2, mul, j)
        vm = ryuMulShift64(mv &- 1 &- UInt64(mmShift), mul, j)
        vr = ryuMulShift64(mv, mul, j)
        if q <= 1 {
            vrIsTrailingZeros = true
            if acceptBounds { vmIsTrailingZeros = mmShift == 1 } else { vp &-= 1 }
        } else if q < 63 {
            vrIsTrailingZeros = (mv & ((UInt64(1) &<< q) &- 1)) == 0
        }
    }

    var removed = 0
    var lastRemovedDigit: UInt8 = 0
    let output: UInt64
    if vmIsTrailingZeros || vrIsTrailingZeros {
        while true {
            let vp10 = vp / 10
            let vm10 = vm / 10
            if vp10 <= vm10 { break }
            let vr10 = vr / 10
            vmIsTrailingZeros = vmIsTrailingZeros && (vm &- vm10 &* 10 == 0)
            vrIsTrailingZeros = vrIsTrailingZeros && (lastRemovedDigit == 0)
            lastRemovedDigit = UInt8(vr &- vr10 &* 10)
            vr = vr10
            vp = vp10
            vm = vm10
            removed &+= 1
        }
        if vmIsTrailingZeros {
            while true {
                let vm10 = vm / 10
                if vm &- vm10 &* 10 != 0 { break }
                let vr10 = vr / 10
                vrIsTrailingZeros = vrIsTrailingZeros && (lastRemovedDigit == 0)
                lastRemovedDigit = UInt8(vr &- vr10 &* 10)
                vr = vr10
                vp /= 10
                vm = vm10
                removed &+= 1
            }
        }
        if vrIsTrailingZeros && lastRemovedDigit == 5 && (vr & 1) == 0 { lastRemovedDigit = 4 }
        output =
            vr
            &+ (((vr == vm && (!acceptBounds || !vmIsTrailingZeros)) || lastRemovedDigit >= 5)
                ? 1 : 0)
    } else {
        var roundUp = false
        let vp100 = vp / 100
        let vm100 = vm / 100
        if vp100 > vm100 {
            let vr100 = vr / 100
            roundUp = (vr &- vr100 &* 100) >= 50
            vr = vr100
            vp = vp100
            vm = vm100
            removed &+= 2
        }
        while true {
            let vp10 = vp / 10
            let vm10 = vm / 10
            if vp10 <= vm10 { break }
            let vr10 = vr / 10
            roundUp = (vr &- vr10 &* 10) >= 5
            vr = vr10
            vp = vp10
            vm = vm10
            removed &+= 1
        }
        output = vr &+ ((vr == vm || roundUp) ? 1 : 0)
    }

    let olength = ryuDecimalLength17(output)
    let exp = e10 &+ removed &+ olength &- 1
    if ieeeSign { writer.writeByte(0x2D) }

    if exp >= -4 && exp <= 15 {
        let intDigits = exp &+ 1
        if intDigits <= 0 {
            let zeros = -intDigits
            writer.ensureCapacity(2 &+ zeros &+ olength)
            let dst = writer.buffer.advanced(by: writer.count)
            dst[0] = 0x30
            dst[1] = 0x2E
            for z in 0..<zeros { dst[2 &+ z] = 0x30 }
            writeDecimalDigits(output, length: olength, to: dst.advanced(by: 2 &+ zeros))
            writer.count &+= 2 &+ zeros &+ olength
        } else if intDigits >= olength {
            writer.ensureCapacity(intDigits &+ 2)
            let dst = writer.buffer.advanced(by: writer.count)
            writeDecimalDigits(output, length: olength, to: dst)
            for z in 0..<(intDigits &- olength) { dst[olength &+ z] = 0x30 }
            dst[intDigits] = 0x2E
            dst[intDigits &+ 1] = 0x30
            writer.count &+= intDigits &+ 2
        } else {
            writer.ensureCapacity(olength &+ 1)
            let dst = writer.buffer.advanced(by: writer.count)
            var rem = output
            var idx = olength
            var remFrac = olength &- intDigits
            while remFrac >= 2 {
                let q = rem / 100
                writeTwoDigits(Int(rem &- q &* 100), to: dst.advanced(by: idx &- 1))
                rem = q
                idx &-= 2
                remFrac &-= 2
            }
            if remFrac == 1 {
                let q = rem / 10
                dst[idx] = 0x30 &+ UInt8(rem &- q &* 10)
                rem = q
                idx &-= 1
            }
            dst[idx] = 0x2E
            writeDecimalDigits(rem, length: intDigits, to: dst)
            writer.count &+= olength &+ 1
        }
        return
    }

    // Scientific notation: d[.ddd]e[+-]exp
    writer.ensureCapacity(olength &+ 7)
    let dst = writer.buffer.advanced(by: writer.count)
    var pos: Int
    if olength > 1 {
        writeDecimalDigits(output, length: olength, to: dst.advanced(by: 1))
        dst[0] = dst[1]
        dst[1] = 0x2E
        pos = olength &+ 1
    } else {
        dst[0] = 0x30 &+ UInt8(truncatingIfNeeded: output)
        pos = 1
    }
    dst[pos] = 0x65
    pos &+= 1
    let absExp =
        exp < 0
        ? {
            dst[pos] = 0x2D
            pos &+= 1
            return -exp
        }() : exp
    if absExp >= 100 {
        let d0 = absExp / 100
        dst[pos] = 0x30 &+ UInt8(d0)
        writeTwoDigits(absExp &- d0 &* 100, to: dst.advanced(by: pos &+ 1))
        pos &+= 3
    } else if absExp >= 10 {
        writeTwoDigits(absExp, to: dst.advanced(by: pos))
        pos &+= 2
    } else {
        dst[pos] = 0x30 &+ UInt8(absExp)
        pos &+= 1
    }
    writer.count &+= pos
}
