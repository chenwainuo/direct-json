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
    dst[0] = p[0]
    dst[1] = p[1]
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
public func formatDoubleRyu(_ value: Double, into writer: inout JSONWriter) {
    let bits = value.bitPattern
    let ieeeSign = (bits &>> 63) != 0
    let ieeeMantissa = bits & ((UInt64(1) &<< 52) &- 1)
    let ieeeExponent = Int((bits &>> 52) & 0x7FF)
    if ieeeExponent == 0 && ieeeMantissa == 0 {
        writer.writeStaticBytes(ieeeSign ? "-0.0" : "0.0")
        return
    }

    // Fast path for exact 0...4 fractional-digit numbers in [1e-4, 1e11).
    let absVal = Double(bitPattern: bits & 0x7FFF_FFFF_FFFF_FFFF)
    if absVal >= 1e-4 && absVal < 1e11 {
        let scaled = UInt64((absVal * 10_000.0).rounded())
        if Double(scaled) / 10_000.0 == absVal {
            writer.ensureCapacity(22)
            let baseDst = writer.buffer.advanced(by: writer.count)
            var dst = baseDst
            if ieeeSign {
                dst[0] = 0x2D
                dst = dst.advanced(by: 1)
            }
            let intPart = scaled / 10_000
            let frac = Int(scaled &- intPart &* 10_000)
            if intPart < 10 {
                dst[0] = 0x30 &+ UInt8(truncatingIfNeeded: intPart)
                dst = dst.advanced(by: 1)
            } else if intPart < 100 {
                writeTwoDigits(Int(intPart), to: dst)
                dst = dst.advanced(by: 2)
            } else {
                let l = ryuDecimalLength17(intPart)
                writeDecimalDigits(intPart, length: l, to: dst)
                dst = dst.advanced(by: l)
            }

            dst[0] = 0x2E
            if frac == 0 {
                dst[1] = 0x30
                writer.count &+= baseDst.distance(to: dst) &+ 2
            } else {
                let fHi = frac / 100
                let fLo = frac &- fHi &* 100
                let lut = directJSONTwoDigitLUT.utf8Start
                let pHi = lut.advanced(by: fHi &<< 1)
                dst[1] = pHi[0]
                if fLo != 0 {
                    let pLo = lut.advanced(by: fLo &<< 1)
                    dst[2] = pHi[1]
                    dst[3] = pLo[0]
                    if pLo[1] != 0x30 {
                        dst[4] = pLo[1]
                        writer.count &+= baseDst.distance(to: dst) &+ 5
                    } else {
                        writer.count &+= baseDst.distance(to: dst) &+ 4
                    }
                } else {
                    if pHi[1] != 0x30 {
                        dst[2] = pHi[1]
                        writer.count &+= baseDst.distance(to: dst) &+ 3
                    } else {
                        writer.count &+= baseDst.distance(to: dst) &+ 2
                    }
                }
            }
            return
        }
    }

    let e2 = (ieeeExponent == 0 ? 1 : ieeeExponent) &- 1077
    let m2 = ieeeExponent == 0 ? ieeeMantissa : ((UInt64(1) &<< 52) | ieeeMantissa)
    formatRyuCore(
        ieeeSign: ieeeSign,
        m2: m2,
        e2: e2,
        mmShift: (ieeeMantissa != 0 || ieeeExponent <= 1) ? 1 : 0,
        into: &writer
    )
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
