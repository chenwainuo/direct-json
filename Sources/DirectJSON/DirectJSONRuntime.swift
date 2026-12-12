import Foundation

public enum _DirectJSONRuntime {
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
    public static func assertEscapable<T: DirectJSONDecodable>(_: T.Type) {}

    public struct _EscapableToken {
        @inlinable
        @inline(__always)
        public init() {}

        @inlinable
        @inline(__always)
        public func verify() {}
    }

    public struct _NonEscapableViewToken {
        @inlinable
        @inline(__always)
        public init() {}

        @available(*, unavailable, message: "Zero-copy view types cannot be stored in @DirectJSON / @DirectJSONDecodable models; use @DirectJSONView instead")
        public func verify() {}
    }

    @_disfavoredOverload
    @inlinable
    @inline(__always)
    public static func assertTransformEscapable<T>(_: T.Type) -> _EscapableToken {
        _EscapableToken()
    }

    @inlinable
    @inline(__always)
    public static func assertTransformEscapable<T: DirectJSONViewDecodable>(_: T.Type) -> _NonEscapableViewToken {
        _NonEscapableViewToken()
    }

    @inlinable
    @inline(__always)
    public static func assertTransformEscapable<T: DirectJSONDecodable>(_: T.Type) -> _EscapableToken {
        _EscapableToken()
    }

    // MARK: - Generic Dispatch Helpers

    @inlinable
    @inline(__always)
    public static func encodeValue<T: DirectJSONEncodable>(
        _ value: T,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        try value.encode(to: &writer)
    }

    // MARK: - Custom Field Transforms

    @usableFromInline
    @inline(__always)
    static func decodeTransformValue<T: JSONDecodingTransform>(
        _: T.Type,
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> T.Value {
        var result: T.Value?
        do {
            try withUnsafeMutablePointer(to: &parser) { ptr in
                var reader = JSONReader(parser: ptr)
                result = try T.decode(from: &reader)
            }
        } catch let error as DirectJSONError {
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
        return result!
    }

    @inlinable
    @inline(__always)
    public static func decodeTransform<T: JSONDecodingTransform>(
        _: T.Type,
        from parser: inout _DirectJSONParser,
        into target: inout T.Value?
    ) throws(DirectJSONError) {
        target = try decodeTransformValue(T.self, from: &parser)
    }

    @_disfavoredOverload
    @inlinable
    @inline(__always)
    public static func decodeTransform<T: JSONDecodingTransform>(
        _: T.Type,
        from parser: inout _DirectJSONParser,
        into target: inout T.Value??
    ) throws(DirectJSONError) {
        if parser.consumeNullIfPresent() {
            target = .some(nil)
        } else {
            target = .some(try decodeTransformValue(T.self, from: &parser))
        }
    }

    @inlinable
    @inline(__always)
    public static func encodeTransform<T: JSONEncodingTransform>(
        _: T.Type,
        _ value: T.Value,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        try T.encode(value, to: &writer)
    }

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
    public static func decodeSecondsSince1970Date(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Date {
        Date(timeIntervalSince1970: try parser.parseDouble())
    }

    @inlinable
    @inline(__always)
    public static func decodeOptionalSecondsSince1970Date(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Date? {
        if parser.consumeNullIfPresent() {
            return nil
        }
        return try decodeSecondsSince1970Date(from: &parser)
    }

    @inlinable
    @inline(__always)
    public static func decodeMillisecondsSince1970Date(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Date {
        Date(timeIntervalSince1970: try parser.parseDouble() / 1000.0)
    }

    @inlinable
    @inline(__always)
    public static func decodeOptionalMillisecondsSince1970Date(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Date? {
        if parser.consumeNullIfPresent() {
            return nil
        }
        return try decodeMillisecondsSince1970Date(from: &parser)
    }

    @inlinable
    @inline(__always)
    public static func decodeOptionalISO8601Date(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Date? {
        if parser.consumeNullIfPresent() {
            return nil
        }
        return try decodeISO8601Date(from: &parser)
    }

    @inlinable
    public static func decodeISO8601Date(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Date {
        let offset = parser.currentOffset
        let slice = try parser.parseStringSlice()
        if !slice.hasEscape {
            guard let date = parseISO8601UTF8(slice.utf8) else {
                try failInvalidValue(offset: offset)
            }
            return date
        }
        var str = try slice.toString()
        guard let date = str.withUTF8({ parseISO8601UTF8($0) }) else {
            try failInvalidValue(offset: offset)
        }
        return date
    }

    @usableFromInline
    static func parseISO8601UTF8(_ utf8: UnsafeBufferPointer<UInt8>) -> Date? {
        let n = utf8.count
        // Minimum: YYYY-MM-DDTHH:MM:SSZ = 20 bytes
        guard n >= 20 else { return nil }

        @inline(__always)
        func digit(_ index: Int) -> Int? {
            let b = utf8[index]
            guard b >= 0x30 && b <= 0x39 else { return nil }
            return Int(b &- 0x30)
        }

        guard let y0 = digit(0), let y1 = digit(1), let y2 = digit(2), let y3 = digit(3),
              utf8[4] == 0x2D,
              let m0 = digit(5), let m1 = digit(6),
              utf8[7] == 0x2D,
              let d0 = digit(8), let d1 = digit(9),
              (utf8[10] == 0x54 || utf8[10] == 0x74), // 'T' or 't'
              let h0 = digit(11), let h1 = digit(12),
              utf8[13] == 0x3A,
              let min0 = digit(14), let min1 = digit(15),
              utf8[16] == 0x3A,
              let s0 = digit(17), let s1 = digit(18)
        else {
            return nil
        }

        let year = y0 * 1000 + y1 * 100 + y2 * 10 + y3
        let month = m0 * 10 + m1
        let day = d0 * 10 + d1
        let hour = h0 * 10 + h1
        let minute = min0 * 10 + min1
        let second = s0 * 10 + s1

        guard (1...12).contains(month),
              (0...23).contains(hour),
              (0...59).contains(minute),
              (0...59).contains(second)
        else {
            return nil
        }

        let isLeap = (year % 4 == 0 && year % 100 != 0) || (year % 400 == 0)
        let maxDay: Int
        switch month {
        case 2:
            maxDay = isLeap ? 29 : 28
        case 4, 6, 9, 11:
            maxDay = 30
        default:
            maxDay = 31
        }
        guard (1...maxDay).contains(day) else {
            return nil
        }

        var idx = 19
        var fraction = 0.0
        if idx < n && utf8[idx] == 0x2E { // '.'
            idx += 1
            guard idx < n, let firstFrac = digit(idx) else {
                return nil
            }
            var scale = 0.1
            fraction += Double(firstFrac) * scale
            idx += 1
            while idx < n, let fracDigit = digit(idx) {
                scale *= 0.1
                fraction += Double(fracDigit) * scale
                idx += 1
            }
        }

        guard idx < n else { return nil }
        let tzOffsetSeconds: Int64
        let tzLead = utf8[idx]
        if tzLead == 0x5A || tzLead == 0x7A { // 'Z' or 'z'
            idx += 1
            guard idx == n else { return nil }
            tzOffsetSeconds = 0
        } else if tzLead == 0x2B || tzLead == 0x2D { // '+' or '-'
            let sign: Int64 = (tzLead == 0x2B) ? 1 : -1
            idx += 1
            guard idx + 2 <= n, let th0 = digit(idx), let th1 = digit(idx + 1) else {
                return nil
            }
            idx += 2
            let tzHour = th0 * 10 + th1
            guard (0...23).contains(tzHour) else { return nil }

            var tzMin = 0
            if idx < n {
                if utf8[idx] == 0x3A { // ':'
                    idx += 1
                    guard idx + 2 == n, let tm0 = digit(idx), let tm1 = digit(idx + 1) else {
                        return nil
                    }
                    idx += 2
                    tzMin = tm0 * 10 + tm1
                } else {
                    guard idx + 2 == n, let tm0 = digit(idx), let tm1 = digit(idx + 1) else {
                        return nil
                    }
                    idx += 2
                    tzMin = tm0 * 10 + tm1
                }
            }
            guard (0...59).contains(tzMin) else { return nil }
            tzOffsetSeconds = sign * Int64(tzHour * 3600 + tzMin * 60)
        } else {
            return nil
        }

        // Howard Hinnant days-from-civil algorithm (seconds since 1970-01-01T00:00:00Z)
        let y = Int64(year) - (month <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let m = Int64(month)
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + Int64(day) - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        let days = era * 146_097 + doe - 719_468

        let wholeSeconds = days * 86_400 + Int64(hour) * 3600 + Int64(minute) * 60 + Int64(second) - tzOffsetSeconds
        return Date(timeIntervalSince1970: Double(wholeSeconds) + fraction)
    }

    @inlinable
    @inline(__always)
    public static func encodeSecondsSince1970Date(
        _ date: Date,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        try writer.writeDouble(date.timeIntervalSince1970)
    }

    @inlinable
    @inline(__always)
    public static func encodeOptionalSecondsSince1970Date(
        _ date: Date?,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        guard let date else {
            writer.writeNull()
            return
        }
        try writer.writeDouble(date.timeIntervalSince1970)
    }

    @inlinable
    @inline(__always)
    public static func encodeMillisecondsSince1970Date(
        _ date: Date,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        try writer.writeDouble(date.timeIntervalSince1970 * 1000.0)
    }

    @inlinable
    @inline(__always)
    public static func encodeOptionalMillisecondsSince1970Date(
        _ date: Date?,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        guard let date else {
            writer.writeNull()
            return
        }
        try writer.writeDouble(date.timeIntervalSince1970 * 1000.0)
    }

    @inlinable
    @inline(__always)
    public static func encodeOptionalISO8601Date(
        _ date: Date?,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        guard let date else {
            writer.writeNull()
            return
        }
        try encodeISO8601Date(date, to: &writer)
    }

    @inlinable
    public static func encodeISO8601Date(
        _ date: Date,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        let ti = date.timeIntervalSince1970
        guard ti.isFinite else {
            throw .nonConformingFloat
        }
        guard ti >= -62_167_219_200.0 && ti < 253_402_300_800.0 else {
            try failInvalidValue(offset: 0)
        }
        let floored = floor(ti)
        var wholeSeconds = Int64(floored)
        var millis = Int((ti - floored) * 1000.0 + 0.5)
        if millis >= 1000 {
            millis -= 1000
            wholeSeconds &+= 1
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
        let y = yoe &+ era &* 400
        let doy = doe &- (365 &* yoe &+ yoe / 4 &- yoe / 100)
        let mp = (5 &* doy &+ 2) / 153
        let day = Int(doy &- (153 &* mp &+ 2) / 5 &+ 1)
        let month = Int(mp &+ (mp < 10 ? 3 : -9))
        let year = Int(y &+ (month <= 2 ? 1 : 0))

        guard (0...9999).contains(year) else {
            try failInvalidValue(offset: 0)
        }
        let hour = Int(daySec / 3600)
        let remHour = Int(daySec % 3600)
        let minute = remHour / 60
        let second = remHour % 60

        writer.ensureCapacity(27)
        let dst = writer.buffer.advanced(by: writer.count)
        let lut = directJSONTwoDigitLUT.utf8Start

        @inline(__always)
        func write2(_ pos: Int, _ val: Int) {
            let p = lut.advanced(by: val &<< 1)
            dst.advanced(by: pos).pointee = p.pointee
            dst.advanced(by: pos &+ 1).pointee = p.advanced(by: 1).pointee
        }

        dst.pointee = 0x22 // '"'
        write2(1, year / 100)
        write2(3, year % 100)
        dst.advanced(by: 5).pointee = 0x2D
        write2(6, month)
        dst.advanced(by: 8).pointee = 0x2D
        write2(9, day)
        dst.advanced(by: 11).pointee = 0x54 // 'T'
        write2(12, hour)
        dst.advanced(by: 14).pointee = 0x3A
        write2(15, minute)
        dst.advanced(by: 17).pointee = 0x3A
        write2(18, second)

        var outLen = 20
        if millis > 0 {
            dst.advanced(by: 20).pointee = 0x2E // '.'
            let d0 = UInt8(millis / 100)
            let d1 = UInt8((millis / 10) % 10)
            let d2 = UInt8(millis % 10)
            dst.advanced(by: 21).pointee = 0x30 &+ d0
            outLen = 22
            if d1 != 0 || d2 != 0 {
                dst.advanced(by: 22).pointee = 0x30 &+ d1
                outLen = 23
                if d2 != 0 {
                    dst.advanced(by: 23).pointee = 0x30 &+ d2
                    outLen = 24
                }
            }
        }
        dst.advanced(by: outLen).pointee = 0x5A // 'Z'
        dst.advanced(by: outLen &+ 1).pointee = 0x22 // '"'
        writer.count &+= outLen &+ 2
    }

    // MARK: - Base64 Data

    @inlinable
    @inline(__always)
    public static func decodeOptionalBase64Data(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Data? {
        if parser.consumeNullIfPresent() {
            return nil
        }
        return try decodeBase64Data(from: &parser)
    }

    @inlinable
    public static func decodeBase64Data(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> Data {
        let offset = parser.currentOffset
        let slice = try parser.parseStringSlice()
        if !slice.hasEscape {
            guard let data = decodeBase64UTF8(slice.utf8) else {
                try failInvalidValue(offset: offset)
            }
            return data
        }
        var str = try slice.toString()
        guard let data = str.withUTF8({ decodeBase64UTF8($0) }) else {
            try failInvalidValue(offset: offset)
        }
        return data
    }

    @usableFromInline
    static let base64DecodeTable = InlineArray<256, UInt8> { i in
        switch i {
        case Int(UInt8(ascii: "A"))...Int(UInt8(ascii: "Z")):
            return UInt8(i &- Int(UInt8(ascii: "A")))
        case Int(UInt8(ascii: "a"))...Int(UInt8(ascii: "z")):
            return UInt8(26 &+ i &- Int(UInt8(ascii: "a")))
        case Int(UInt8(ascii: "0"))...Int(UInt8(ascii: "9")):
            return UInt8(52 &+ i &- Int(UInt8(ascii: "0")))
        case Int(UInt8(ascii: "+")):
            return 62
        case Int(UInt8(ascii: "/")):
            return 63
        default:
            return 0xFF
        }
    }

    @usableFromInline
    static func decodeBase64UTF8(_ utf8: UnsafeBufferPointer<UInt8>) -> Data? {
        let count = utf8.count
        if count == 0 {
            return Data()
        }
        guard (count & 3) == 0 else {
            return nil
        }
        var padCount = 0
        if utf8[count - 1] == 0x3D { // '='
            padCount += 1
            if utf8[count - 2] == 0x3D {
                padCount += 1
            }
        }
        let outCount = (count / 4) * 3 - padCount
        var data = Data(count: outCount)
        let ok = data.withUnsafeMutableBytes { outRaw -> Bool in
            guard let dst = outRaw.bindMemory(to: UInt8.self).baseAddress else {
                return true
            }
            var inIdx = 0
            var outIdx = 0
            let fullQuadEnd = padCount == 0 ? count : count - 4

            while inIdx < fullQuadEnd {
                let c0 = base64DecodeTable[unchecked: Int(utf8[inIdx])]
                let c1 = base64DecodeTable[unchecked: Int(utf8[inIdx + 1])]
                let c2 = base64DecodeTable[unchecked: Int(utf8[inIdx + 2])]
                let c3 = base64DecodeTable[unchecked: Int(utf8[inIdx + 3])]
                if (c0 | c1 | c2 | c3) >= 64 {
                    return false
                }
                let combined = (UInt32(c0) << 18) | (UInt32(c1) << 12) | (UInt32(c2) << 6) | UInt32(c3)
                dst[outIdx] = UInt8((combined >> 16) & 0xFF)
                dst[outIdx + 1] = UInt8((combined >> 8) & 0xFF)
                dst[outIdx + 2] = UInt8(combined & 0xFF)
                inIdx += 4
                outIdx += 3
            }

            if padCount > 0 {
                let c0 = base64DecodeTable[unchecked: Int(utf8[inIdx])]
                let c1 = base64DecodeTable[unchecked: Int(utf8[inIdx + 1])]
                if (c0 | c1) >= 64 {
                    return false
                }
                if padCount == 2 {
                    dst[outIdx] = (c0 << 2) | (c1 >> 4)
                } else {
                    let c2 = base64DecodeTable[unchecked: Int(utf8[inIdx + 2])]
                    if c2 >= 64 {
                        return false
                    }
                    let combined = (UInt32(c0) << 12) | (UInt32(c1) << 6) | UInt32(c2)
                    dst[outIdx] = UInt8((combined >> 10) & 0xFF)
                    dst[outIdx + 1] = UInt8((combined >> 2) & 0xFF)
                }
            }
            return true
        }
        return ok ? data : nil
    }

    @usableFromInline
    static let base64EncodeTable: StaticString = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

    @inlinable
    @inline(__always)
    public static func encodeOptionalBase64Data(
        _ data: Data?,
        to writer: inout JSONWriter
    ) {
        guard let data else {
            writer.writeNull()
            return
        }
        encodeBase64Data(data, to: &writer)
    }

    @inlinable
    public static func encodeBase64Data(_ data: Data, to writer: inout JSONWriter) {
        let len = data.count
        if len == 0 {
            writer.writeStaticBytes("\"\"")
            return
        }
        let encodedLen = ((len + 2) / 3) * 4
        writer.ensureCapacity(encodedLen &+ 2)
        let dst = writer.buffer.advanced(by: writer.count)
        let tbl = base64EncodeTable.utf8Start
        dst.pointee = 0x22 // '"'

        data.withUnsafeBytes { raw in
            let src = raw.bindMemory(to: UInt8.self).baseAddress!
            var i = 0
            var o = 1
            while i + 2 < len {
                let b0 = UInt32(src[i])
                let b1 = UInt32(src[i + 1])
                let b2 = UInt32(src[i + 2])
                let tri = (b0 << 16) | (b1 << 8) | b2
                dst.advanced(by: o).pointee = tbl.advanced(by: Int((tri >> 18) & 0x3F)).pointee
                dst.advanced(by: o + 1).pointee = tbl.advanced(by: Int((tri >> 12) & 0x3F)).pointee
                dst.advanced(by: o + 2).pointee = tbl.advanced(by: Int((tri >> 6) & 0x3F)).pointee
                dst.advanced(by: o + 3).pointee = tbl.advanced(by: Int(tri & 0x3F)).pointee
                i += 3
                o += 4
            }
            let rem = len - i
            if rem == 1 {
                let b0 = UInt32(src[i])
                dst.advanced(by: o).pointee = tbl.advanced(by: Int(b0 >> 2)).pointee
                dst.advanced(by: o + 1).pointee = tbl.advanced(by: Int((b0 & 0x03) << 4)).pointee
                dst.advanced(by: o + 2).pointee = 0x3D
                dst.advanced(by: o + 3).pointee = 0x3D
            } else if rem == 2 {
                let b0 = UInt32(src[i])
                let b1 = UInt32(src[i + 1])
                let tri = (b0 << 10) | (b1 << 2)
                dst.advanced(by: o).pointee = tbl.advanced(by: Int((tri >> 12) & 0x3F)).pointee
                dst.advanced(by: o + 1).pointee = tbl.advanced(by: Int((tri >> 6) & 0x3F)).pointee
                dst.advanced(by: o + 2).pointee = tbl.advanced(by: Int(tri & 0x3F)).pointee
                dst.advanced(by: o + 3).pointee = 0x3D
            }
        }
        dst.advanced(by: encodedLen &+ 1).pointee = 0x22
        writer.count &+= encodedLen &+ 2
    }

    @inlinable
    public static func encodeUUID(_ uuid: UUID, to writer: inout JSONWriter) {
        writer.ensureCapacity(38)
        let dst = writer.buffer.advanced(by: writer.count)
        let hex = directJSONHexDigitsLower.utf8Start
        dst.pointee = 0x22

        @inline(__always)
        func writeHex(_ pos: Int, _ byte: UInt8) {
            dst.advanced(by: pos).pointee = hex.advanced(by: Int(byte >> 4)).pointee
            dst.advanced(by: pos &+ 1).pointee = hex.advanced(by: Int(byte & 0x0F)).pointee
        }

        let u = uuid.uuid
        writeHex(1, u.0); writeHex(3, u.1); writeHex(5, u.2); writeHex(7, u.3)
        dst.advanced(by: 9).pointee = 0x2D
        writeHex(10, u.4); writeHex(12, u.5)
        dst.advanced(by: 14).pointee = 0x2D
        writeHex(15, u.6); writeHex(17, u.7)
        dst.advanced(by: 19).pointee = 0x2D
        writeHex(20, u.8); writeHex(22, u.9)
        dst.advanced(by: 24).pointee = 0x2D
        writeHex(25, u.10); writeHex(27, u.11); writeHex(29, u.12)
        writeHex(31, u.13); writeHex(33, u.14); writeHex(35, u.15)
        dst.advanced(by: 37).pointee = 0x22
        writer.count &+= 38
    }

    // MARK: - UUID

    @inlinable
    public static func decodeUUID(from parser: inout _DirectJSONParser) throws(DirectJSONError) -> UUID {
        let offset = parser.currentOffset
        let slice = try parser.parseStringSlice()
        if !slice.hasEscape {
            guard let uuid = parseUUIDUTF8(slice.utf8) else {
                try failInvalidValue(offset: offset)
            }
            return uuid
        }
        var str = try slice.toString()
        guard let uuid = str.withUTF8({ parseUUIDUTF8($0) }) else {
            try failInvalidValue(offset: offset)
        }
        return uuid
    }

    @usableFromInline
    static func parseUUIDUTF8(_ utf8: UnsafeBufferPointer<UInt8>) -> UUID? {
        guard utf8.count == 36,
              utf8[8] == 0x2D,
              utf8[13] == 0x2D,
              utf8[18] == 0x2D,
              utf8[23] == 0x2D
        else {
            return nil
        }

        @inline(__always)
        func hexNibble(_ b: UInt8) -> UInt8? {
            if b >= 0x30 && b <= 0x39 { return b &- 0x30 }
            if b >= 0x61 && b <= 0x66 { return b &- 0x61 &+ 10 }
            if b >= 0x41 && b <= 0x46 { return b &- 0x41 &+ 10 }
            return nil
        }

        @inline(__always)
        func hexByte(_ idx: Int) -> UInt8? {
            guard let hi = hexNibble(utf8[idx]), let lo = hexNibble(utf8[idx + 1]) else {
                return nil
            }
            return (hi << 4) | lo
        }

        guard let b0 = hexByte(0), let b1 = hexByte(2), let b2 = hexByte(4), let b3 = hexByte(6),
              let b4 = hexByte(9), let b5 = hexByte(11),
              let b6 = hexByte(14), let b7 = hexByte(16),
              let b8 = hexByte(19), let b9 = hexByte(21),
              let b10 = hexByte(24), let b11 = hexByte(26), let b12 = hexByte(28),
              let b13 = hexByte(30), let b14 = hexByte(32), let b15 = hexByte(34)
        else {
            return nil
        }

        return UUID(uuid: (b0, b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15))
    }

    // MARK: - Codable Bridge

    @inlinable
    public static func decodeCodableBridge<T: Decodable>(
        _ type: T.Type,
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> T {
        let offset = parser.currentOffset
        let (ptr, count) = try parser.readRawValueSlice()
        let rawData = Data(
            bytesNoCopy: UnsafeMutableRawPointer(mutating: ptr),
            count: count,
            deallocator: .none
        )
        do {
            return try JSONDecoder().decode(T.self, from: rawData)
        } catch {
            try failInvalidValue(offset: offset)
        }
    }

    @inlinable
    public static func encodeCodableBridge<T: Encodable>(
        _ value: T,
        to writer: inout JSONWriter
    ) throws(DirectJSONError) {
        let data: Data
        do {
            data = try JSONEncoder().encode(value)
        } catch {
            try failInvalidValue(offset: 0)
        }
        data.withUnsafeBytes { raw in
            writer.writeRawUTF8(raw.bindMemory(to: UInt8.self))
        }
    }
}
