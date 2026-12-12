import Foundation

public enum _DirectJSONRuntime {
    @usableFromInline
    static let posixLocale = Locale(identifier: "en_US_POSIX")
    @usableFromInline
    static let base64EncodeTable: StaticString =
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    @usableFromInline
    static let base64DecodeTable = InlineArray<256, UInt8> { i in
        switch i {
        case 65...90: return UInt8(i &- 65)
        case 97...122: return UInt8(i &- 71)
        case 48...57: return UInt8(i &+ 4)
        case 43: return 62
        case 47: return 63
        default: return 0xFF
        }
    }

    @inlinable
    @inline(never)
    public static func failMissingField(_ field: StaticString) throws(DirectJSONError) -> Never {
        throw .missingRequiredField(DirectJSONFieldName(field))
    }
    @inlinable
    @inline(never)
    public static func failNumberOverflow(offset: Int) throws(DirectJSONError) -> Never {
        throw .numberOverflow(offset: offset)
    }
    @inlinable
    @inline(never)
    public static func failUnknownKey(offset: Int) throws(DirectJSONError) -> Never {
        throw .unknownKey(offset: offset)
    }
    @inlinable
    @inline(never)
    public static func failInvalidValue(offset: Int) throws(DirectJSONError) -> Never {
        throw .invalidValue(offset: offset)
    }

    @inlinable
    @inline(__always)
    public static func encodeValue<T: DirectJSONEncodable & ~Escapable>(
        _ value: borrowing T,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) { try value.encode(to: &writer) }

    @usableFromInline
    @inline(__always)
    static func withParsedStringUTF8<R>(
        from parser: inout _DirectJSONParser,
        _ parse: (UnsafeBufferPointer<UInt8>) -> R?
    ) throws(DirectJSONError) -> R {
        _ = parser.peekNonWhitespaceByte()
        let offset = parser.currentOffset
        let slice = try parser.parseStringSlice()
        if !slice.hasEscape {
            if let value = slice.withUTF8(parse) { return value }
            try failInvalidValue(offset: offset)
        }
        let str = try slice.toString()
        if let value = str.utf8Span.span.withUnsafeBytes({ parse($0.bindMemory(to: UInt8.self)) }) {
            return value
        }
        try failInvalidValue(offset: offset)
    }

    // MARK: - Custom Field Transforms

    @usableFromInline
    @inline(__always)
    static func decodeTransformValue<T: JSONDecodingTransform>(
        _: T.Type,
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> T.Value {
        let witness = parser._witness
        var result: T.Value?
        var caught: DirectJSONError?
        withUnsafeMutablePointer(to: &parser.core) { ptr in
            var reader = JSONReader(core: ptr, witness: witness)
            do throws(DirectJSONError) { result = try T.decode(from: &reader) } catch {
                caught = error
            }
        }
        if let caught { throw caught }
        return result!
    }

    @inlinable
    @inline(__always)
    public static func decodeTransform<T: JSONDecodingTransform>(
        _: T.Type,
        from parser: inout _DirectJSONParser,
        into target: inout T.Value?
    ) throws(DirectJSONError) { target = try decodeTransformValue(T.self, from: &parser) }

    @_disfavoredOverload
    @inlinable
    @inline(__always)
    public static func decodeTransform<T: JSONDecodingTransform>(
        _: T.Type,
        from parser: inout _DirectJSONParser,
        into target: inout T.Value??
    ) throws(DirectJSONError) {
        target =
            parser.consumeNullIfPresent()
            ? .some(nil) : .some(try decodeTransformValue(T.self, from: &parser))
    }

    @inlinable
    @inline(__always)
    public static func encodeTransform<T: JSONEncodingTransform>(
        _: T.Type,
        _ value: T.Value,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) { try T.encode(value, to: &writer) }

    @_disfavoredOverload
    @inlinable
    @inline(__always)
    public static func encodeTransform<T: JSONEncodingTransform>(
        _: T.Type,
        _ value: T.Value?,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        guard let value else {
            writer.writeNull()
            return
        }
        try T.encode(value, to: &writer)
    }

    // MARK: - Date Strategies

    @inlinable
    @inline(__always)
    public static func decodeSecondsSince1970Date(from parser: inout _DirectJSONParser)
        throws(DirectJSONError) -> Date
    { Date(timeIntervalSince1970: try parser.parseDouble()) }
    @inlinable
    @inline(__always)
    public static func decodeMillisecondsSince1970Date(from parser: inout _DirectJSONParser)
        throws(DirectJSONError) -> Date
    { Date(timeIntervalSince1970: try parser.parseDouble() / 1000.0) }
    @inlinable
    @inline(__always)
    public static func decodeISO8601Date(from parser: inout _DirectJSONParser)
        throws(DirectJSONError) -> Date
    { try withParsedStringUTF8(from: &parser, parseISO8601UTF8) }
    @inlinable
    @inline(__always)
    public static func encodeSecondsSince1970Date(_ date: Date, to writer: inout JSONWriter)
        throws(DirectJSONError)
    { try writer.writeDouble(date.timeIntervalSince1970) }
    @inlinable
    @inline(__always)
    public static func encodeMillisecondsSince1970Date(_ date: Date, to writer: inout JSONWriter)
        throws(DirectJSONError)
    { try writer.writeDouble(date.timeIntervalSince1970 * 1000.0) }

    @usableFromInline
    static func parseISO8601UTF8(_ utf8: UnsafeBufferPointer<UInt8>) -> Date? {
        let n = utf8.count
        guard n >= 20, let base = utf8.baseAddress else { return nil }
        @inline(__always)
        func d(_ i: Int) -> Int? {
            let v = base[i] &- 0x30
            return v <= 9 ? Int(v) : nil
        }
        guard base[4] == 0x2D, base[7] == 0x2D, base[10] == 0x54 || base[10] == 0x74,
            base[13] == 0x3A, base[16] == 0x3A, let y0 = d(0), let y1 = d(1), let y2 = d(2),
            let y3 = d(3), let m0 = d(5), let m1 = d(6), let d0 = d(8), let d1 = d(9),
            let h0 = d(11), let h1 = d(12), let min0 = d(14), let min1 = d(15), let s0 = d(17),
            let s1 = d(18)
        else { return nil }

        let year = y0 * 1000 + y1 * 100 + y2 * 10 + y3
        let month = m0 * 10 + m1
        let day = d0 * 10 + d1
        let hour = h0 * 10 + h1
        let minute = min0 * 10 + min1
        let second = s0 * 10 + s1
        let isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
        let maxDay = month == 2 ? (isLeap ? 29 : 28) : ([4, 6, 9, 11].contains(month) ? 30 : 31)
        guard (1...12).contains(month), (1...maxDay).contains(day), (0...23).contains(hour),
            (0...59).contains(minute), (0...59).contains(second)
        else { return nil }

        var idx = 19
        var fraction = 0.0
        if idx < n && base[idx] == 0x2E {
            idx += 1
            guard idx < n, let firstFrac = d(idx) else { return nil }
            var fracInt = UInt64(firstFrac)
            var fracDigits = 1
            idx += 1
            while idx < n, let fd = d(idx) {
                if fracDigits < 15 {
                    fracInt = fracInt &* 10 &+ UInt64(fd)
                    fracDigits &+= 1
                }
                idx += 1
            }
            fraction = Double(fracInt) / pow10Table[unchecked: fracDigits]
        }

        guard idx < n else { return nil }
        let tzOffsetSeconds: Int64
        let tzLead = base[idx]
        if tzLead == 0x5A || tzLead == 0x7A {
            guard idx + 1 == n else { return nil }
            tzOffsetSeconds = 0
        } else if tzLead == 0x2B || tzLead == 0x2D {
            let sign: Int64 = (tzLead == 0x2B) ? 1 : -1
            idx += 1
            guard idx + 2 <= n, let th0 = d(idx), let th1 = d(idx + 1) else { return nil }
            idx += 2
            let tzHour = th0 * 10 + th1
            var tzMin = 0
            if idx < n {
                if base[idx] == 0x3A { idx += 1 }
                guard idx + 2 == n, let tm0 = d(idx), let tm1 = d(idx + 1) else { return nil }
                tzMin = tm0 * 10 + tm1
            }
            guard (0...23).contains(tzHour), (0...59).contains(tzMin) else { return nil }
            tzOffsetSeconds = sign * Int64(tzHour * 3600 + tzMin * 60)
        } else {
            return nil
        }

        let y = Int64(year) - (month <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let m = Int64(month)
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + Int64(day) - 1
        let days = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468
        let wholeSeconds =
            days * 86_400 + Int64(hour) * 3600 + Int64(minute) * 60 + Int64(second)
            - tzOffsetSeconds
        return Date(timeIntervalSince1970: Double(wholeSeconds) + fraction)
    }

    @inlinable
    public static func encodeISO8601Date(_ date: Date, to writer: inout JSONWriter)
        throws(DirectJSONError)
    {
        let ti = date.timeIntervalSince1970
        guard ti.isFinite else { throw .nonConformingFloat }
        guard ti >= -62_167_219_200.0 && ti < 253_402_300_800.0 else {
            try failInvalidValue(offset: 0)
        }
        let floored = floor(ti)
        var wholeSeconds = Int64(floored)
        var millis = Int((ti - floored) * 1000.0 + 0.5)
        if millis >= 1000 {
            if wholeSeconds == 253_402_300_799 {
                millis = 999
            } else {
                millis -= 1000
                wholeSeconds &+= 1
            }
        }
        var daySec = wholeSeconds % 86_400
        var days = wholeSeconds / 86_400
        if daySec < 0 {
            daySec &+= 86_400
            days &-= 1
        }
        let z = days &+ 719_468
        let era = (z >= 0 ? z : z &- 146_096) / 146_097
        let doe = z &- era &* 146_097
        let yoe = (doe &- doe / 1460 &+ doe / 36524 &- doe / 146_096) / 365
        let doy = doe &- (365 &* yoe &+ yoe / 4 &- yoe / 100)
        let mp = (5 &* doy &+ 2) / 153
        let day = Int(doy &- (153 &* mp &+ 2) / 5 &+ 1)
        let month = Int(mp &+ (mp < 10 ? 3 : -9))
        let year = Int(yoe &+ era &* 400 &+ (month <= 2 ? 1 : 0))
        guard (0...9999).contains(year) else { try failInvalidValue(offset: 0) }

        writer.ensureCapacity(27)
        let dst = writer.buffer.advanced(by: writer.count)
        dst[0] = 0x22
        writeTwoDigits(year / 100, to: dst.advanced(by: 1))
        writeTwoDigits(year % 100, to: dst.advanced(by: 3))
        dst[5] = 0x2D
        writeTwoDigits(month, to: dst.advanced(by: 6))
        dst[8] = 0x2D
        writeTwoDigits(day, to: dst.advanced(by: 9))
        dst[11] = 0x54
        writeTwoDigits(Int(daySec / 3600), to: dst.advanced(by: 12))
        dst[14] = 0x3A
        writeTwoDigits(Int((daySec % 3600) / 60), to: dst.advanced(by: 15))
        dst[17] = 0x3A
        writeTwoDigits(Int(daySec % 60), to: dst.advanced(by: 18))

        var outLen = 20
        if millis > 0 {
            dst[20] = 0x2E
            let d0 = UInt8(millis / 100)
            let d1 = UInt8((millis / 10) % 10)
            let d2 = UInt8(millis % 10)
            dst[21] = 0x30 &+ d0
            outLen = 22
            if d1 != 0 || d2 != 0 {
                dst[22] = 0x30 &+ d1
                outLen = 23
                if d2 != 0 {
                    dst[23] = 0x30 &+ d2
                    outLen = 24
                }
            }
        }
        dst[outLen] = 0x5A
        dst[outLen &+ 1] = 0x22
        writer.count &+= outLen &+ 2
    }

    // MARK: - Base64 Data & UUID

    @inlinable
    public static func decodeBase64Data(from parser: inout _DirectJSONParser)
        throws(DirectJSONError) -> Data
    { try withParsedStringUTF8(from: &parser, decodeBase64UTF8) }

    @usableFromInline
    static func decodeBase64UTF8(_ utf8: UnsafeBufferPointer<UInt8>) -> Data? {
        let count = utf8.count
        if count == 0 { return Data() }
        guard (count & 3) == 0, let src = utf8.baseAddress else { return nil }
        let padCount = src[count - 1] == 0x3D ? (src[count - 2] == 0x3D ? 2 : 1) : 0
        var data = Data(count: (count >> 2) * 3 - padCount)
        let ok = data.withUnsafeMutableBytes { outRaw -> Bool in
            guard let dst = outRaw.bindMemory(to: UInt8.self).baseAddress else { return true }
            var i = 0
            var o = 0
            let fullEnd = padCount == 0 ? count : count - 4
            while i < fullEnd {
                let c0 = base64DecodeTable[unchecked: Int(src[i])]
                let c1 = base64DecodeTable[unchecked: Int(src[i &+ 1])]
                let c2 = base64DecodeTable[unchecked: Int(src[i &+ 2])]
                let c3 = base64DecodeTable[unchecked: Int(src[i &+ 3])]
                if (c0 | c1 | c2 | c3) >= 64 { return false }
                let comb =
                    (UInt32(c0) &<< 18) | (UInt32(c1) &<< 12) | (UInt32(c2) &<< 6) | UInt32(c3)
                dst[o] = UInt8(truncatingIfNeeded: comb &>> 16)
                dst[o &+ 1] = UInt8(truncatingIfNeeded: comb &>> 8)
                dst[o &+ 2] = UInt8(truncatingIfNeeded: comb)
                i &+= 4
                o &+= 3
            }
            if padCount > 0 {
                let c0 = base64DecodeTable[unchecked: Int(src[i])]
                let c1 = base64DecodeTable[unchecked: Int(src[i &+ 1])]
                if (c0 | c1) >= 64 { return false }
                if padCount == 2 {
                    if (c1 & 0x0F) != 0 { return false }
                    dst[o] = (c0 &<< 2) | (c1 &>> 4)
                } else {
                    let c2 = base64DecodeTable[unchecked: Int(src[i &+ 2])]
                    if c2 >= 64 || (c2 & 0x03) != 0 { return false }
                    let comb = (UInt32(c0) &<< 12) | (UInt32(c1) &<< 6) | UInt32(c2)
                    dst[o] = UInt8(truncatingIfNeeded: comb &>> 10)
                    dst[o &+ 1] = UInt8(truncatingIfNeeded: comb &>> 2)
                }
            }
            return true
        }
        return ok ? data : nil
    }

    @inlinable
    public static func encodeBase64Data(_ data: Data, to writer: inout JSONWriter) {
        let len = data.count
        if len == 0 {
            writer.writeStaticBytes("\"\"")
            return
        }
        let encLen = ((len + 2) / 3) * 4
        writer.ensureCapacity(encLen &+ 2)
        let dst = writer.buffer.advanced(by: writer.count)
        let tbl = base64EncodeTable.utf8Start
        dst[0] = 0x22
        data.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: UInt8.self).baseAddress!
            var i = 0
            var o = 1
            while i + 2 < len {
                let tri =
                    (UInt32(src[i]) &<< 16) | (UInt32(src[i &+ 1]) &<< 8) | UInt32(src[i &+ 2])
                dst[o] = tbl[Int((tri &>> 18) & 0x3F)]
                dst[o &+ 1] = tbl[Int((tri &>> 12) & 0x3F)]
                dst[o &+ 2] = tbl[Int((tri &>> 6) & 0x3F)]
                dst[o &+ 3] = tbl[Int(tri & 0x3F)]
                i &+= 3
                o &+= 4
            }
            let rem = len &- i
            if rem == 1 {
                let b0 = UInt32(src[i])
                dst[o] = tbl[Int(b0 &>> 2)]
                dst[o &+ 1] = tbl[Int((b0 & 0x03) &<< 4)]
                dst[o &+ 2] = 0x3D
                dst[o &+ 3] = 0x3D
            } else if rem == 2 {
                let tri = (UInt32(src[i]) &<< 10) | (UInt32(src[i &+ 1]) &<< 2)
                dst[o] = tbl[Int((tri &>> 12) & 0x3F)]
                dst[o &+ 1] = tbl[Int((tri &>> 6) & 0x3F)]
                dst[o &+ 2] = tbl[Int(tri & 0x3F)]
                dst[o &+ 3] = 0x3D
            }
        }
        dst[encLen &+ 1] = 0x22
        writer.count &+= encLen &+ 2
    }

    @inlinable
    public static func encodeUUID(_ uuid: UUID, to writer: inout JSONWriter) {
        writer.ensureCapacity(38)
        let dst = writer.buffer.advanced(by: writer.count)
        let hex = directJSONHexDigitsLower.utf8Start
        @inline(__always)
        func wh(_ p: Int, _ b: UInt8) {
            dst[p] = hex[Int(b &>> 4)]
            dst[p &+ 1] = hex[Int(b & 0x0F)]
        }
        let u = uuid.uuid
        dst[0] = 0x22
        wh(1, u.0)
        wh(3, u.1)
        wh(5, u.2)
        wh(7, u.3)
        dst[9] = 0x2D
        wh(10, u.4)
        wh(12, u.5)
        dst[14] = 0x2D
        wh(15, u.6)
        wh(17, u.7)
        dst[19] = 0x2D
        wh(20, u.8)
        wh(22, u.9)
        dst[24] = 0x2D
        wh(25, u.10)
        wh(27, u.11)
        wh(29, u.12)
        wh(31, u.13)
        wh(33, u.14)
        wh(35, u.15)
        dst[37] = 0x22
        writer.count &+= 38
    }

    @inlinable
    public static func decodeUUID(from parser: inout _DirectJSONParser) throws(DirectJSONError)
        -> UUID
    { try withParsedStringUTF8(from: &parser, parseUUIDUTF8) }

    @usableFromInline
    static func parseUUIDUTF8(_ utf8: UnsafeBufferPointer<UInt8>) -> UUID? {
        guard utf8.count == 36, utf8[8] == 0x2D, utf8[13] == 0x2D, utf8[18] == 0x2D,
            utf8[23] == 0x2D
        else { return nil }
        @inline(__always)
        func nib(_ b: UInt8) -> UInt8? {
            if b >= 0x30 && b <= 0x39 { return b &- 0x30 }
            if b >= 0x61 && b <= 0x66 { return b &- 0x57 }
            if b >= 0x41 && b <= 0x46 { return b &- 0x37 }
            return nil
        }
        @inline(__always)
        func byte(_ i: Int) -> UInt8? {
            guard let hi = nib(utf8[i]), let lo = nib(utf8[i &+ 1]) else { return nil }
            return (hi &<< 4) | lo
        }
        guard let b0 = byte(0), let b1 = byte(2), let b2 = byte(4), let b3 = byte(6),
            let b4 = byte(9), let b5 = byte(11), let b6 = byte(14), let b7 = byte(16),
            let b8 = byte(19), let b9 = byte(21), let b10 = byte(24), let b11 = byte(26),
            let b12 = byte(28), let b13 = byte(30), let b14 = byte(32), let b15 = byte(34)
        else { return nil }
        return UUID(uuid: (b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15))
    }

    // MARK: - Codable Bridge

    @inlinable
    public static func decodeCodableBridge<T: Decodable>(
        _ type: T.Type,
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> T {
        _ = parser.peekNonWhitespaceByte()
        let offset = parser.currentOffset
        let (ptr, count) = try parser.core.readRawValueRange()
        let rawData = Data(
            bytesNoCopy: UnsafeMutableRawPointer(mutating: ptr),
            count: count,
            deallocator: .none
        )
        do { return try JSONDecoder().decode(T.self, from: rawData) } catch {
            try failInvalidValue(offset: offset)
        }
    }

    @inlinable
    public static func encodeCodableBridge<T: Encodable>(_ value: T, to writer: inout JSONWriter)
        throws(DirectJSONError)
    {
        let data: Data
        do { data = try JSONEncoder().encode(value) } catch { try failInvalidValue(offset: 0) }
        data.withUnsafeBytes { writer.writeRawUTF8($0.bindMemory(to: UInt8.self)) }
    }
}
