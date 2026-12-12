import Foundation

extension Bool: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 5 }

    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseBool()
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeBool(self)
    }
}

extension String: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 24 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { utf8.count &+ 2 }

    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseString()
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeString(self)
    }
}

extension Double: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 12 }

    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseDouble()
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeDouble(self)
    }
}

extension Float: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 12 }

    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let value = try parser.parseDouble()
        let converted = Float(value)
        guard converted.isFinite else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeFloat(self)
    }
}

extension Int: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseInt64()
        guard let converted = Int(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeInt(self)
    }
}

extension Int8: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseInt64()
        guard let converted = Int8(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeInt64(Int64(self))
    }
}

extension Int16: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseInt64()
        guard let converted = Int16(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeInt64(Int64(self))
    }
}

extension Int32: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseInt64()
        guard let converted = Int32(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeInt64(Int64(self))
    }
}

extension Int64: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseInt64()
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeInt64(self)
    }
}

extension UInt: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseUInt64()
        guard let converted = UInt(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeUInt64(UInt64(self))
    }
}

extension UInt8: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseUInt64()
        guard let converted = UInt8(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeUInt64(UInt64(self))
    }
}

extension UInt16: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseUInt64()
        guard let converted = UInt16(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeUInt64(UInt64(self))
    }
}

extension UInt32: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try parser.parseUInt64()
        guard let converted = UInt32(exactly: raw) else {
            try _DirectJSONRuntime.failNumberOverflow(offset: offset)
        }
        self = converted
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeUInt64(UInt64(self))
    }
}

extension UInt64: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseUInt64()
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        writer.writeUInt64(self)
    }
}

extension Date: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 26 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _DirectJSONRuntime.decodeISO8601Date(from: &parser)
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try _DirectJSONRuntime.encodeISO8601Date(self, to: &writer)
    }
}

extension Data: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 64 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { ((count &+ 2) / 3) &* 4 &+ 2 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _DirectJSONRuntime.decodeBase64Data(from: &parser)
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        _DirectJSONRuntime.encodeBase64Data(self, to: &writer)
    }
}

extension UUID: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 38 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _DirectJSONRuntime.decodeUUID(from: &parser)
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) {
        _DirectJSONRuntime.encodeUUID(self, to: &writer)
    }
}

extension URL: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let str = try parser.parseString()
        guard !str.isEmpty, let url = URL(string: str) else {
            try _DirectJSONRuntime.failInvalidValue(offset: offset)
        }
        self = url
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) {
        writer.writeString(absoluteString)
    }
}

extension Decimal: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let b = parser.peekNonWhitespaceByte()
        let offset = parser.currentOffset
        guard parser.remainingBytes > 0 else {
            throw .unexpectedEOF
        }
        guard b == 0x2D || (b >= 0x30 && b <= 0x39) else {
            throw .invalidNumber(offset: offset)
        }
        let (ptr, count) = try parser.readRawValueSlice()
        let str = makeStringFromValidUTF8(ptr, count: count)
        guard let value = Decimal(string: str, locale: Locale(identifier: "en_US_POSIX")),
              !value.isNaN
        else {
            try _DirectJSONRuntime.failInvalidValue(offset: offset)
        }
        self = value
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        guard !isNaN else {
            throw .nonConformingFloat
        }
        var desc = description
        desc.withUTF8 { utf8 in
            writer.writeRawUTF8(utf8)
        }
    }
}

extension DirectJSONViewDecodable where Self: RawRepresentable, RawValue: DirectJSONViewDecodable {
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let offset = parser.currentOffset
        let raw = try RawValue(from: &parser)
        guard let value = Self(rawValue: raw) else {
            try _DirectJSONRuntime.failInvalidValue(offset: offset)
        }
        self = value
    }
}

extension DirectJSONEncodable where Self: RawRepresentable, RawValue: DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try rawValue.encode(to: &writer)
    }
}

extension Optional: DirectJSONViewDecodable where Wrapped: DirectJSONViewDecodable {
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        if parser.consumeNullIfPresent() {
            self = nil
        } else {
            self = try Wrapped(from: &parser)
        }
    }
}

extension Optional: DirectJSONDecodable where Wrapped: DirectJSONDecodable {}

extension Optional: DirectJSONEncodable where Wrapped: DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { Wrapped._directJSONStaticSize }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int {
        switch self {
        case let .some(wrapped): return wrapped._directJSONEstimatedSize
        case .none: return 4
        }
    }

    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        guard let unwrapped = self else {
            writer.writeNull()
            return
        }
        try unwrapped.encode(to: &writer)
    }
}

extension Array: DirectJSONViewDecodable where Element: DirectJSONViewDecodable {
    @inlinable
    @inline(__always)
    static func _directJSONDecodeElements(
        from parser: inout _DirectJSONParser,
        capacity: Int,
        firstElement: Element?
    ) throws(DirectJSONError) -> [Element] {
        var hasMore = false
        var result = try Array<Element>(capacity: capacity) { (output: inout OutputSpan<Element>) throws(DirectJSONError) in
            if let firstElement {
                output.append(firstElement)
            }
            while output.freeCapacity > 0 {
                output.append(try Element(from: &parser))
                if parser.consumeArrayEndIfPresent() {
                    return
                }
                try parser.expectComma()
            }
            hasMore = true
        }

        if hasMore {
            while true {
                try result.append(Element(from: &parser))
                if parser.consumeArrayEndIfPresent() {
                    break
                }
                try parser.expectComma()
            }
        }
        return result
    }

    @inlinable
    @inline(__always)
    static func _directJSONDecodeAdaptive(
        from parser: inout _DirectJSONParser
    ) throws(DirectJSONError) -> [Element] {
        let elemStart = parser.currentOffset
        let first = try Element(from: &parser)
        if parser.consumeArrayEndIfPresent() {
            return [first]
        }
        try parser.expectComma()
        let firstBytes = Swift.max(2, parser.currentOffset &- elemStart)
        let hint: Int
        if parser.nestingDepth == 1 {
            let est = parser.remainingBytes / firstBytes
            hint = Swift.min(65_536, Swift.max(4, est &+ (est &>> 3) &+ 2))
        } else {
            hint = 8
        }
        return try _directJSONDecodeElements(from: &parser, capacity: hint, firstElement: first)
    }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        try parser.expectArrayStart()
        if parser.consumeArrayEndIfPresent() {
            self = []
            return
        }

        switch parser.arrayAllocationStrategy {
        case .adaptive:
            self = try Self._directJSONDecodeAdaptive(from: &parser)
        case .exactPrescan:
            if let exactCount = parser.prescanArrayCount() {
                self = try Self._directJSONDecodeElements(
                    from: &parser,
                    capacity: Swift.max(1, exactCount),
                    firstElement: nil
                )
            } else {
                self = try Self._directJSONDecodeAdaptive(from: &parser)
            }
        }
    }
}

extension Array: DirectJSONDecodable where Element: DirectJSONDecodable {}

extension Array: DirectJSONEncodable where Element: DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 256 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int {
        count &* Element._directJSONStaticSize &+ 2
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        let span = self.span
        let n = span.count
        if n == 0 {
            writer.writeStaticBytes("[]")
            return
        }
        writer.ensureCapacity(n &* Element._directJSONStaticSize &+ 2)
        writer.writeByte(0x5B) // '['
        try span[unchecked: 0].encode(to: &writer)
        var i = 1
        while i < n {
            writer.writeByte(0x2C) // ','
            try span[unchecked: i].encode(to: &writer)
            i &+= 1
        }
        writer.writeByte(0x5D) // ']'
    }
}

extension Set: DirectJSONViewDecodable where Element: DirectJSONViewDecodable & Hashable {
    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        try parser.expectArrayStart()
        var result: Set<Element> = []
        if !parser.consumeArrayEndIfPresent() {
            while true {
                try result.insert(Element(from: &parser))
                if parser.consumeArrayEndIfPresent() {
                    break
                }
                try parser.expectComma()
            }
        }
        self = result
    }
}

extension Set: DirectJSONDecodable where Element: DirectJSONDecodable & Hashable {}

extension Set: DirectJSONEncodable where Element: DirectJSONEncodable & Hashable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 128 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int {
        count &* Element._directJSONStaticSize &+ 2
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        if isEmpty {
            writer.writeStaticBytes("[]")
            return
        }
        writer.ensureCapacity(count &* Element._directJSONStaticSize &+ 2)
        writer.writeByte(0x5B) // '['
        var isFirst = true
        for element in self {
            if isFirst {
                isFirst = false
            } else {
                writer.writeByte(0x2C) // ','
            }
            try element.encode(to: &writer)
        }
        writer.writeByte(0x5D) // ']'
    }
}

extension Dictionary: DirectJSONViewDecodable where Key == String, Value: DirectJSONViewDecodable {
    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        try parser.expectObjectStart()
        var result: [String: Value] = [:]
        if !parser.consumeObjectEndIfPresent() {
            while true {
                let key = try parser.parseString()
                try parser.expectColon()
                result[key] = try Value(from: &parser)
                if parser.consumeObjectEndIfPresent() {
                    break
                }
                try parser.expectComma()
            }
        }
        self = result
    }
}

extension Dictionary: DirectJSONDecodable where Key == String, Value: DirectJSONDecodable {}

extension Dictionary: DirectJSONEncodable where Key == String, Value: DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 128 }

    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int {
        count &* (Value._directJSONStaticSize &+ 16) &+ 2
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        if isEmpty {
            writer.writeStaticBytes("{}")
            return
        }
        writer.ensureCapacity(count &* (Value._directJSONStaticSize &+ 16) &+ 2)
        writer.writeByte(0x7B) // '{'
        var isFirst = true
        for (key, value) in self {
            if isFirst {
                isFirst = false
            } else {
                writer.writeByte(0x2C) // ','
            }
            writer.writeString(key)
            writer.writeByte(0x3A) // ':'
            try value.encode(to: &writer)
        }
        writer.writeByte(0x7D) // '}'
    }
}
