// Fast IEEE-754 Float Parsing (Eisel-Lemire) & Formatting (Ryu d2s)
// Zero heap allocations; 100% IEEE-754 round-trip accurate.

@inlinable
@inline(__always)
func parseDoubleEiselLemire(
    mantissa: UInt64,
    exp10: Int,
    isNegative: Bool
) -> Double? {
    guard mantissa != 0, exp10 >= -342, exp10 <= 308 else {
        return nil
    }

    let lz = mantissa.leadingZeroBitCount
    let w = mantissa &<< lz // normalized: bit 63 is 1
    let factor = fastFloatPow10Table128[unchecked: exp10 &+ 342]

    let (pHi, pLo) = w.multipliedFullWidth(by: factor.hi)
    let (p2Hi, _) = w.multipliedFullWidth(by: factor.lo)
    let (sumLo, carry) = pLo.addingReportingOverflow(p2Hi)
    if carry && pHi == UInt64.max {
        return nil
    }
    let upper = carry ? (pHi &+ 1) : pHi

    // upper >= 2^62 because w >= 2^63 and factor.hi >= 2^63 -> bit 62 or 63 is set
    let upperBit = Int(upper &>> 63)
    var power2 = upperBit &+ ((217_706 &* exp10) >> 16) &+ 63 &+ 1023 &- lz
    if power2 <= 0 || power2 >= 2047 {
        return nil // Subnormal or overflow handled by exact fallback
    }

    let shift = 9 &+ upperBit
    var mant = upper &>> shift
    let lowMask = (UInt64(1) &<< shift) &- 1
    let lowPart = upper & lowMask

    // Guard against the +-2 ULP truncation bound of the 128-bit table straddling a halfway tie
    if ((mant & 1) == 1 && lowPart == 0 && sumLo <= 2)
        || (lowPart == lowMask && sumLo >= UInt64.max &- 2)
    {
        return nil
    }

    mant &+= (mant & 1)
    mant &>>= 1
    if mant >= (UInt64(1) &<< 53) {
        mant &>>= 1
        power2 &+= 1
        if power2 >= 2047 {
            return nil
        }
    }
    mant &= ~(UInt64(1) &<< 52)

    let signBit: UInt64 = isNegative ? (UInt64(1) &<< 63) : 0
    let bits = signBit | (UInt64(power2) &<< 52) | mant
    return Double(bitPattern: bits)
}

@inlinable
@inline(__always)
func parseFloatEiselLemire(
    mantissa: UInt64,
    exp10: Int,
    isNegative: Bool
) -> Float? {
    guard mantissa != 0, exp10 >= -45, exp10 <= 38 else {
        return nil
    }

    let lz = mantissa.leadingZeroBitCount
    let w = mantissa &<< lz
    let factor = fastFloatPow10Table128[unchecked: exp10 &+ 342]

    let (pHi, pLo) = w.multipliedFullWidth(by: factor.hi)
    let (p2Hi, _) = w.multipliedFullWidth(by: factor.lo)
    let (sumLo, carry) = pLo.addingReportingOverflow(p2Hi)
    if carry && pHi == UInt64.max {
        return nil
    }
    let upper = carry ? (pHi &+ 1) : pHi

    let upperBit = Int(upper &>> 63)
    var power2 = upperBit &+ ((217_706 &* exp10) >> 16) &+ 63 &+ 127 &- lz
    if power2 <= 0 || power2 >= 255 {
        return nil
    }

    let shift = 38 &+ upperBit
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
    if mant >= (UInt64(1) &<< 24) {
        mant &>>= 1
        power2 &+= 1
        if power2 >= 255 {
            return nil
        }
    }
    mant &= ~(UInt64(1) &<< 23)

    let signBit: UInt32 = isNegative ? (UInt32(1) &<< 31) : 0
    let bits = signBit | (UInt32(power2) &<< 23) | UInt32(truncatingIfNeeded: mant)
    return Float(bitPattern: bits)
}

// MARK: - Ryu d2s Formatting

@inlinable
@inline(__always)
func ryuPow5Bits(_ e: Int) -> Int {
    e == 0 ? 1 : (((e &* 1_217_359) >> 19) &+ 1)
}

@inlinable
@inline(__always)
func ryuLog10Pow2(_ e: Int) -> Int {
    (e &* 78_913) >> 18
}

@inlinable
@inline(__always)
func ryuLog10Pow5(_ e: Int) -> Int {
    (e &* 732_923) >> 20
}

@inlinable
@inline(__always)
func ryuPow5Factor(_ value: UInt64) -> Int {
    var v = value
    var count = 0
    while true {
        let q = v / 5
        let r = v &- q &* 5
        if r != 0 {
            break
        }
        v = q
        count &+= 1
    }
    return count
}

@inlinable
@inline(__always)
func ryuMultipleOfPowerOf5(_ value: UInt64, _ p: Int) -> Bool {
    ryuPow5Factor(value) >= p
}

@inlinable
@inline(__always)
func ryuMultipleOfPowerOf2(_ value: UInt64, _ p: Int) -> Bool {
    (value & ((UInt64(1) &<< p) &- 1)) == 0
}

@inlinable
@inline(__always)
func ryuMulShift64(_ m: UInt64, _ mul: (lo: UInt64, hi: UInt64), _ j: Int) -> UInt64 {
    let (b0Hi, _) = m.multipliedFullWidth(by: mul.lo)
    let (b2Hi, b2Lo) = m.multipliedFullWidth(by: mul.hi)
    let (mid, carry) = b0Hi.addingReportingOverflow(b2Lo)
    let high = carry ? (b2Hi &+ 1) : b2Hi
    let s = j &- 64
    if s >= 64 {
        return high &>> (s &- 64)
    }
    return (high &<< (64 &- s)) | (mid &>> s)
}

@inlinable
@inline(__always)
func ryuMulShiftAll64(
    _ m2: UInt64,
    _ mul: (lo: UInt64, hi: UInt64),
    _ j: Int,
    _ vp: inout UInt64,
    _ vm: inout UInt64,
    _ mmShift: UInt32
) -> UInt64 {
    vp = ryuMulShift64(4 &* m2 &+ 2, mul, j)
    vm = ryuMulShift64(4 &* m2 &- 1 &- UInt64(mmShift), mul, j)
    return ryuMulShift64(4 &* m2, mul, j)
}

@inlinable
@inline(__always)
func ryuDecimalLength17(_ v: UInt64) -> Int {
    if v >= 10_000_000_000_000_000 { return 17 }
    if v >= 1_000_000_000_000_000 { return 16 }
    if v >= 100_000_000_000_000 { return 15 }
    if v >= 10_000_000_000_000 { return 14 }
    if v >= 1_000_000_000_000 { return 13 }
    if v >= 100_000_000_000 { return 12 }
    if v >= 10_000_000_000 { return 11 }
    if v >= 1_000_000_000 { return 10 }
    if v >= 100_000_000 { return 9 }
    if v >= 10_000_000 { return 8 }
    if v >= 1_000_000 { return 7 }
    if v >= 100_000 { return 6 }
    if v >= 10_000 { return 5 }
    if v >= 1_000 { return 4 }
    if v >= 100 { return 3 }
    if v >= 10 { return 2 }
    return 1
}

@inlinable
public func formatDoubleRyu(_ value: Double, into writer: inout JSONWriter) {
    let bits = value.bitPattern
    let ieeeSign = (bits &>> 63) != 0
    let ieeeMantissa = bits & ((UInt64(1) &<< 52) &- 1)
    let ieeeExponent = Int((bits &>> 52) & 0x7FF)

    if ieeeExponent == 0 && ieeeMantissa == 0 {
        if ieeeSign {
            writer.writeStaticBytes("-0.0")
        } else {
            writer.writeStaticBytes("0.0")
        }
        return
    }

    // Fast path for exact 0...4 fractional-digit JSON numbers in [1e-4, 1e11).
    // Note: scaled < 1e15 < 2^53 and 10_000 < 2^53 are both exact IEEE doubles, so
    // IEEE hardware fdiv produces the exact nearest-even result matching Double("...").
    let absVal = Double(bitPattern: bits & 0x7FFF_FFFF_FFFF_FFFF)
    if absVal >= 1e-4 && absVal < 1e11 {
        let scaled = UInt64((absVal * 10_000.0).rounded())
        if Double(scaled) / 10_000.0 == absVal {
            writer.ensureCapacity(22)
            let baseDst = writer.buffer.advanced(by: writer.count)
            var dst = baseDst
            if ieeeSign {
                dst.pointee = 0x2D // '-'
                dst = dst.advanced(by: 1)
            }
            let intPart = scaled / 10_000
            let frac = Int(scaled &- intPart &* 10_000)
            let lut = directJSONTwoDigitLUT.utf8Start

            if intPart < 10 {
                dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: intPart)
                dst = dst.advanced(by: 1)
            } else if intPart < 100 {
                let p = lut.advanced(by: Int(intPart) &<< 1)
                dst.pointee = p.pointee
                dst.advanced(by: 1).pointee = p.advanced(by: 1).pointee
                dst = dst.advanced(by: 2)
            } else if intPart < 10_000 {
                let hi = Int(intPart / 100)
                let lo = Int(intPart &- UInt64(hi) &* 100)
                let pLo = lut.advanced(by: lo &<< 1)
                if hi >= 10 {
                    let pHi = lut.advanced(by: hi &<< 1)
                    dst.pointee = pHi.pointee
                    dst.advanced(by: 1).pointee = pHi.advanced(by: 1).pointee
                    dst.advanced(by: 2).pointee = pLo.pointee
                    dst.advanced(by: 3).pointee = pLo.advanced(by: 1).pointee
                    dst = dst.advanced(by: 4)
                } else {
                    dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: hi)
                    dst.advanced(by: 1).pointee = pLo.pointee
                    dst.advanced(by: 2).pointee = pLo.advanced(by: 1).pointee
                    dst = dst.advanced(by: 3)
                }
            } else {
                let intLen = ryuDecimalLength17(intPart)
                var rem = intPart
                var i = intLen &- 1
                while rem >= 100 {
                    let q = rem / 100
                    let c = Int(rem &- q &* 100) &<< 1
                    rem = q
                    dst.advanced(by: i &- 1).pointee = lut.advanced(by: c).pointee
                    dst.advanced(by: i).pointee = lut.advanced(by: c &+ 1).pointee
                    i &-= 2
                }
                if rem >= 10 {
                    let c = Int(rem) &<< 1
                    dst.pointee = lut.advanced(by: c).pointee
                    dst.advanced(by: 1).pointee = lut.advanced(by: c &+ 1).pointee
                } else {
                    dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: rem)
                }
                dst = dst.advanced(by: intLen)
            }

            dst.pointee = 0x2E // '.'
            if frac == 0 {
                dst.advanced(by: 1).pointee = 0x30 // '0'
                writer.count &+= baseDst.distance(to: dst) &+ 2
            } else {
                let fHi = frac / 100
                let fLo = frac &- fHi &* 100
                let pHi = lut.advanced(by: fHi &<< 1)
                dst.advanced(by: 1).pointee = pHi.pointee
                if fLo != 0 {
                    let pLo = lut.advanced(by: fLo &<< 1)
                    dst.advanced(by: 2).pointee = pHi.advanced(by: 1).pointee
                    dst.advanced(by: 3).pointee = pLo.pointee
                    let d3 = pLo.advanced(by: 1).pointee
                    if d3 != 0x30 {
                        dst.advanced(by: 4).pointee = d3
                        writer.count &+= baseDst.distance(to: dst) &+ 5
                    } else {
                        writer.count &+= baseDst.distance(to: dst) &+ 4
                    }
                } else {
                    let d1 = pHi.advanced(by: 1).pointee
                    if d1 != 0x30 {
                        dst.advanced(by: 2).pointee = d1
                        writer.count &+= baseDst.distance(to: dst) &+ 3
                    } else {
                        writer.count &+= baseDst.distance(to: dst) &+ 2
                    }
                }
            }
            return
        }
    }

    let e2: Int
    let m2: UInt64
    if ieeeExponent == 0 {
        e2 = 1 &- 1023 &- 52 &- 2
        m2 = ieeeMantissa
    } else {
        e2 = ieeeExponent &- 1023 &- 52 &- 2
        m2 = (UInt64(1) &<< 52) | ieeeMantissa
    }
    let mmShift: UInt32 = (ieeeMantissa != 0 || ieeeExponent <= 1) ? 1 : 0
    formatRyuCore(ieeeSign: ieeeSign, m2: m2, e2: e2, mmShift: mmShift, into: &writer)
}

@inlinable
@inline(__always)
func formatRyuCore(
    ieeeSign: Bool,
    m2: UInt64,
    e2: Int,
    mmShift: UInt32,
    into writer: inout JSONWriter
) {
    let even = (m2 & 1) == 0
    let acceptBounds = even
    let mv = 4 &* m2

    var vr: UInt64 = 0
    var vp: UInt64 = 0
    var vm: UInt64 = 0
    let e10: Int
    var vrIsTrailingZeros = false
    var vmIsTrailingZeros = false

    if e2 >= 0 {
        let q = Swift.max(0, ryuLog10Pow2(e2) &- (e2 > 3 ? 1 : 0))
        e10 = q
        let k = 125 &+ ryuPow5Bits(q) &- 1
        let i = -e2 &+ q &+ k
        vr = ryuMulShiftAll64(m2, ryuPow5InvSplit[unchecked: q], i, &vp, &vm, mmShift)
        if q <= 21 {
            if (mv % 5) == 0 {
                vrIsTrailingZeros = ryuMultipleOfPowerOf5(mv, q)
            } else if acceptBounds {
                vmIsTrailingZeros = ryuMultipleOfPowerOf5(mv &- 1 &- UInt64(mmShift), q)
            } else {
                vp &-= ryuMultipleOfPowerOf5(mv &+ 2, q) ? 1 : 0
            }
        }
    } else {
        let q = Swift.max(0, ryuLog10Pow5(-e2) &- ((-e2) > 1 ? 1 : 0))
        e10 = q &+ e2
        let i = -e2 &- q
        let k = ryuPow5Bits(i) &- 125
        let j = q &- k
        vr = ryuMulShiftAll64(m2, ryuPow5Split[unchecked: i], j, &vp, &vm, mmShift)
        if q <= 1 {
            vrIsTrailingZeros = true
            if acceptBounds {
                vmIsTrailingZeros = mmShift == 1
            } else {
                vp &-= 1
            }
        } else if q < 63 {
            vrIsTrailingZeros = ryuMultipleOfPowerOf2(mv, q)
        }
    }

    var removed = 0
    var lastRemovedDigit: UInt8 = 0
    var output: UInt64

    if vmIsTrailingZeros || vrIsTrailingZeros {
        while true {
            let vpDiv10 = vp / 10
            let vmDiv10 = vm / 10
            if vpDiv10 <= vmDiv10 {
                break
            }
            let vmMod10 = UInt32(vm &- vmDiv10 &* 10)
            let vrDiv10 = vr / 10
            let vrMod10 = UInt8(vr &- vrDiv10 &* 10)
            vmIsTrailingZeros = vmIsTrailingZeros && (vmMod10 == 0)
            vrIsTrailingZeros = vrIsTrailingZeros && (lastRemovedDigit == 0)
            lastRemovedDigit = vrMod10
            vr = vrDiv10
            vp = vpDiv10
            vm = vmDiv10
            removed &+= 1
        }
        if vmIsTrailingZeros {
            while true {
                let vmDiv10 = vm / 10
                let vmMod10 = UInt32(vm &- vmDiv10 &* 10)
                if vmMod10 != 0 {
                    break
                }
                let vpDiv10 = vp / 10
                let vrDiv10 = vr / 10
                let vrMod10 = UInt8(vr &- vrDiv10 &* 10)
                vrIsTrailingZeros = vrIsTrailingZeros && (lastRemovedDigit == 0)
                lastRemovedDigit = vrMod10
                vr = vrDiv10
                vp = vpDiv10
                vm = vmDiv10
                removed &+= 1
            }
        }
        if vrIsTrailingZeros && lastRemovedDigit == 5 && (vr & 1) == 0 {
            lastRemovedDigit = 4
        }
        output = vr &+ (((vr == vm && (!acceptBounds || !vmIsTrailingZeros)) || lastRemovedDigit >= 5) ? 1 : 0)
    } else {
        var roundUp = false
        let vpDiv100 = vp / 100
        let vmDiv100 = vm / 100
        if vpDiv100 > vmDiv100 {
            let vrDiv100 = vr / 100
            let vrMod100 = UInt32(vr &- vrDiv100 &* 100)
            roundUp = vrMod100 >= 50
            vr = vrDiv100
            vp = vpDiv100
            vm = vmDiv100
            removed &+= 2
        }
        while true {
            let vpDiv10 = vp / 10
            let vmDiv10 = vm / 10
            if vpDiv10 <= vmDiv10 {
                break
            }
            let vrDiv10 = vr / 10
            let vrMod10 = UInt32(vr &- vrDiv10 &* 10)
            roundUp = vrMod10 >= 5
            vr = vrDiv10
            vp = vpDiv10
            vm = vmDiv10
            removed &+= 1
        }
        output = vr &+ ((vr == vm || roundUp) ? 1 : 0)
    }

    let olength = ryuDecimalLength17(output)
    let exp = e10 &+ removed &+ olength &- 1 // scientific exponent: d.ddd * 10^exp

    if ieeeSign {
        writer.writeByte(0x2D) // '-'
    }

    let lut = directJSONTwoDigitLUT.utf8Start

    // Clean decimal formatting for -4 <= exp <= 15 (matches common JSON output like 19.99, 0.001, 100.0),
    // scientific notation outside that range.
    if exp >= -4 && exp <= 15 {
        let integerDigits = exp &+ 1
        if integerDigits <= 0 {
            // 0.00...digits (e.g. exp = -2 -> 0.0 + digits)
            let zeroFracCount = -integerDigits
            writer.ensureCapacity(2 &+ zeroFracCount &+ olength)
            let dst = writer.buffer.advanced(by: writer.count)
            dst.pointee = 0x30 // '0'
            dst.advanced(by: 1).pointee = 0x2E // '.'
            var pos = 2
            for _ in 0..<zeroFracCount {
                dst.advanced(by: pos).pointee = 0x30
                pos &+= 1
            }
            var rem = output
            var i = olength &- 1
            while rem >= 100 {
                let q = rem / 100
                let c = Int(rem &- q &* 100) &<< 1
                rem = q
                dst.advanced(by: pos &+ i &- 1).pointee = lut.advanced(by: c).pointee
                dst.advanced(by: pos &+ i).pointee = lut.advanced(by: c &+ 1).pointee
                i &-= 2
            }
            if rem >= 10 {
                let c = Int(rem) &<< 1
                dst.advanced(by: pos).pointee = lut.advanced(by: c).pointee
                dst.advanced(by: pos &+ 1).pointee = lut.advanced(by: c &+ 1).pointee
            } else {
                dst.advanced(by: pos).pointee = 0x30 &+ UInt8(truncatingIfNeeded: rem)
            }
            writer.count &+= 2 &+ zeroFracCount &+ olength
            return
        }

        if integerDigits >= olength {
            // Integer value in decimal (e.g., 12300.0 or 5.0)
            let trailingZeros = integerDigits &- olength
            writer.ensureCapacity(integerDigits &+ 2)
            let dst = writer.buffer.advanced(by: writer.count)
            var rem = output
            var i = olength &- 1
            while rem >= 100 {
                let q = rem / 100
                let c = Int(rem &- q &* 100) &<< 1
                rem = q
                dst.advanced(by: i &- 1).pointee = lut.advanced(by: c).pointee
                dst.advanced(by: i).pointee = lut.advanced(by: c &+ 1).pointee
                i &-= 2
            }
            if rem >= 10 {
                let c = Int(rem) &<< 1
                dst.pointee = lut.advanced(by: c).pointee
                dst.advanced(by: 1).pointee = lut.advanced(by: c &+ 1).pointee
            } else {
                dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: rem)
            }
            for z in 0..<trailingZeros {
                dst.advanced(by: olength &+ z).pointee = 0x30
            }
            dst.advanced(by: integerDigits).pointee = 0x2E // '.'
            dst.advanced(by: integerDigits &+ 1).pointee = 0x30 // '0'
            writer.count &+= integerDigits &+ 2
            return
        }

        // Mixed integer + fraction (e.g., 19.99)
        writer.ensureCapacity(olength &+ 1)
        let dst = writer.buffer.advanced(by: writer.count)
        let fracDigits = olength &- integerDigits
        var rem = output
        var writeIdx = olength // includes '.' shift
        var remainingFrac = fracDigits
        while remainingFrac >= 2 {
            let q = rem / 100
            let c = Int(rem &- q &* 100) &<< 1
            rem = q
            dst.advanced(by: writeIdx &- 1).pointee = lut.advanced(by: c).pointee
            dst.advanced(by: writeIdx).pointee = lut.advanced(by: c &+ 1).pointee
            writeIdx &-= 2
            remainingFrac &-= 2
        }
        if remainingFrac == 1 {
            let q = rem / 10
            let d = UInt8(rem &- q &* 10)
            rem = q
            dst.advanced(by: writeIdx).pointee = 0x30 &+ d
            writeIdx &-= 1
        }
        dst.advanced(by: writeIdx).pointee = 0x2E // '.'
        writeIdx &-= 1
        while rem >= 100 {
            let q = rem / 100
            let c = Int(rem &- q &* 100) &<< 1
            rem = q
            dst.advanced(by: writeIdx &- 1).pointee = lut.advanced(by: c).pointee
            dst.advanced(by: writeIdx).pointee = lut.advanced(by: c &+ 1).pointee
            writeIdx &-= 2
        }
        if rem >= 10 {
            let c = Int(rem) &<< 1
            dst.pointee = lut.advanced(by: c).pointee
            dst.advanced(by: 1).pointee = lut.advanced(by: c &+ 1).pointee
        } else {
            dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: rem)
        }
        writer.count &+= olength &+ 1
        return
    }

    // Scientific notation: d[.ddd]e[+-]exp
    writer.ensureCapacity(olength &+ 7)
    let dst = writer.buffer.advanced(by: writer.count)
    var rem = output
    var pos: Int
    if olength > 1 {
        var i = olength
        while rem >= 100 {
            let q = rem / 100
            let c = Int(rem &- q &* 100) &<< 1
            rem = q
            dst.advanced(by: i &- 1).pointee = lut.advanced(by: c).pointee
            dst.advanced(by: i).pointee = lut.advanced(by: c &+ 1).pointee
            i &-= 2
        }
        if rem >= 10 {
            let c = Int(rem) &<< 1
            dst.pointee = lut.advanced(by: c).pointee
            dst.advanced(by: 1).pointee = 0x2E // '.'
            dst.advanced(by: 2).pointee = lut.advanced(by: c &+ 1).pointee
        } else {
            dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: rem)
            dst.advanced(by: 1).pointee = 0x2E // '.'
        }
        pos = olength &+ 1
    } else {
        dst.pointee = 0x30 &+ UInt8(truncatingIfNeeded: rem)
        pos = 1
    }

    dst.advanced(by: pos).pointee = 0x65 // 'e'
    pos &+= 1
    let absExp: Int
    if exp < 0 {
        dst.advanced(by: pos).pointee = 0x2D // '-'
        pos &+= 1
        absExp = -exp
    } else {
        absExp = exp
    }
    if absExp >= 100 {
        let d0 = absExp / 100
        let c = (absExp &- d0 &* 100) &<< 1
        dst.advanced(by: pos).pointee = 0x30 &+ UInt8(d0)
        dst.advanced(by: pos &+ 1).pointee = lut.advanced(by: c).pointee
        dst.advanced(by: pos &+ 2).pointee = lut.advanced(by: c &+ 1).pointee
        pos &+= 3
    } else if absExp >= 10 {
        let c = absExp &<< 1
        dst.advanced(by: pos).pointee = lut.advanced(by: c).pointee
        dst.advanced(by: pos &+ 1).pointee = lut.advanced(by: c &+ 1).pointee
        pos &+= 2
    } else {
        dst.advanced(by: pos).pointee = 0x30 &+ UInt8(absExp)
        pos &+= 1
    }
    writer.count &+= pos
}

@inlinable
public func formatFloatRyu(_ value: Float, into writer: inout JSONWriter) {
    let bits = value.bitPattern
    let ieeeSign = (bits &>> 31) != 0
    let ieeeMantissa = bits & ((UInt32(1) &<< 23) &- 1)
    let ieeeExponent = Int((bits &>> 23) & 0xFF)

    if ieeeExponent == 0 && ieeeMantissa == 0 {
        if ieeeSign {
            writer.writeStaticBytes("-0.0")
        } else {
            writer.writeStaticBytes("0.0")
        }
        return
    }

    let e2: Int
    let m2: UInt64
    if ieeeExponent == 0 {
        e2 = 1 &- 127 &- 23 &- 2
        m2 = UInt64(ieeeMantissa)
    } else {
        e2 = ieeeExponent &- 127 &- 23 &- 2
        m2 = (UInt64(1) &<< 23) | UInt64(ieeeMantissa)
    }
    let mmShift: UInt32 = (ieeeMantissa != 0 || ieeeExponent <= 1) ? 1 : 0
    formatRyuCore(ieeeSign: ieeeSign, m2: m2, e2: e2, mmShift: mmShift, into: &writer)
}
