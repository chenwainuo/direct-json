import Foundation

// MARK: - Primitives

@inlinable
@inline(__always)
func _djDecodeSigned<T: FixedWidthInteger & SignedInteger>(from parser: inout _DirectJSONParser)
    throws(DirectJSONError) -> T
{
    _ = parser.peekNonWhitespaceByte()
    let offset = parser.currentOffset
    guard let v = T(exactly: try parser.parseInt64()) else {
        try _DirectJSONRuntime.failNumberOverflow(offset: offset)
    }
    return v
}

@inlinable
@inline(__always)
func _djDecodeUnsigned<T: FixedWidthInteger & UnsignedInteger>(from parser: inout _DirectJSONParser)
    throws(DirectJSONError) -> T
{
    _ = parser.peekNonWhitespaceByte()
    let offset = parser.currentOffset
    guard let v = T(exactly: try parser.parseUInt64()) else {
        try _DirectJSONRuntime.failNumberOverflow(offset: offset)
    }
    return v
}

@inlinable
@inline(__always)
func _djEstimateCollectionSize(count: Int, perElement: Int) -> Int {
    let (prod, ov) = count.multipliedReportingOverflow(by: perElement)
    return ov ? Int.max : (prod &+ 2)
}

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
    public func encode(to writer: inout JSONWriter) { writer.writeBool(self) }
}

extension String: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 24 }
    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int {
        #if (arch(x86_64) || arch(arm64)) && _endian(little)
            let (w0, w1) = unsafeBitCast(self, to: (UInt64, UInt64).self)
            let disc = UInt8(truncatingIfNeeded: w1 &>> 56)
            if (disc & 0x20) != 0 { return Int(disc & 0x0F) &+ 2 }
            if (disc & 0x7F) == 0 && (w0 & 0x1000_0000_0000_0000) != 0 {
                return Int(w0 & 0x0000_FFFF_FFFF_FFFF) &+ 2
            }
        #endif
        return utf8.count &+ 2
    }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try parser.parseString()
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeString(self) }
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
        self = try parser.parseFloat()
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
        self = try parser.parseInt()
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeInt(self) }
}

extension Int8: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _djDecodeSigned(from: &parser)
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeInt64(Int64(self)) }
}

extension Int16: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _djDecodeSigned(from: &parser)
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeInt64(Int64(self)) }
}

extension Int32: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _djDecodeSigned(from: &parser)
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeInt64(Int64(self)) }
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
    public func encode(to writer: inout JSONWriter) { writer.writeInt64(self) }
}

extension UInt: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        #if arch(arm64) || arch(x86_64)
            self = UInt(try parser.parseUInt64())
        #else
            self = try _djDecodeUnsigned(from: &parser)
        #endif
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeUInt64(UInt64(self)) }
}

extension UInt8: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _djDecodeUnsigned(from: &parser)
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeUInt64(UInt64(self)) }
}

extension UInt16: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 6 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _djDecodeUnsigned(from: &parser)
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeUInt64(UInt64(self)) }
}

extension UInt32: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 10 }
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = try _djDecodeUnsigned(from: &parser)
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) { writer.writeUInt64(UInt64(self)) }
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
    public func encode(to writer: inout JSONWriter) { writer.writeUInt64(self) }
}

// MARK: - Foundation Types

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
        _ = parser.peekNonWhitespaceByte()
        let offset = parser.currentOffset
        let str = try parser.parseString()
        guard !str.isEmpty, let url = URL(string: str) else {
            try _DirectJSONRuntime.failInvalidValue(offset: offset)
        }
        self = url
    }
    @inlinable
    public func encode(to writer: inout JSONWriter) { writer.writeString(absoluteString) }
}

extension Decimal: DirectJSONDecodable, DirectJSONEncodable {
    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        let dec = try parser.core.parseDecimalSlow()
        if dec.mantissa == 0 {
            self = Decimal(0)
            return
        }
        if !dec.needsFallback && dec.totalExp10 >= -128 && dec.totalExp10 <= 127 {
            var m = dec.mantissa
            var e = dec.totalExp10
            while e < 127 && (m % 10) == 0 {
                m /= 10
                e &+= 1
            }
            #if canImport(Darwin)
            let m0 = UInt16(truncatingIfNeeded: m)
            let m1 = UInt16(truncatingIfNeeded: m &>> 16)
            let m2 = UInt16(truncatingIfNeeded: m &>> 32)
            let m3 = UInt16(truncatingIfNeeded: m &>> 48)
            let len: UInt32 = m3 != 0 ? 4 : (m2 != 0 ? 3 : (m1 != 0 ? 2 : 1))
            self = Decimal(
                _exponent: Int32(e),
                _length: len,
                _isNegative: dec.isNegative ? 1 : 0,
                _isCompact: 1,
                _reserved: 0,
                _mantissa: (m0, m1, m2, m3, 0, 0, 0, 0)
            )
            #else
            self = Decimal(sign: dec.isNegative ? .minus : .plus, exponent: e, significand: Decimal(m))
            #endif
            return
        }
        let str = makeStringFromValidUTF8(
            dec.numStart,
            count: dec.numStart.distance(to: dec.numEnd)
        )
        guard let value = Decimal(string: str, locale: _DirectJSONRuntime.posixLocale), !value.isNaN
        else { try _DirectJSONRuntime.failInvalidValue(offset: dec.startOffset) }
        self = value
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        guard !isNaN else { throw .nonConformingFloat }
        description.utf8Span.span.withUnsafeBytes {
            writer.writeRawUTF8($0.bindMemory(to: UInt8.self))
        }
    }
}

// MARK: - RawRepresentable & Optional (~Escapable aware)

extension DirectJSONViewDecodable where Self: RawRepresentable, RawValue: DirectJSONViewDecodable {
    @inlinable
    @inline(__always)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        _ = parser.peekNonWhitespaceByte()
        let offset = parser.currentOffset
        guard let value = Self(rawValue: try RawValue(from: &parser)) else {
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

extension Optional: DirectJSONViewDecodable where Wrapped: DirectJSONViewDecodable & ~Escapable {
    @inlinable
    @inline(__always)
    @_lifetime(copy parser)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        self = parser.consumeNullIfPresent() ? nil : try Wrapped(from: &parser)
    }
}

extension Optional: DirectJSONDecodable where Wrapped: DirectJSONDecodable {}

extension Optional: DirectJSONEncodable where Wrapped: DirectJSONEncodable & ~Escapable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { Wrapped._directJSONStaticSize }
    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int {
        switch self {
        case .some(let w): w._directJSONEstimatedSize
        case .none: 4
        }
    }
    @inlinable
    @inline(__always)
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        switch self {
        case .some(let w): try w.encode(to: &writer)
        case .none: writer.writeNull()
        }
    }
}

// MARK: - Containers

extension Array: DirectJSONViewDecodable where Element: DirectJSONViewDecodable {
    @inlinable
    @inline(__always)
    static func _directJSONDecodeElements(
        from parser: inout _DirectJSONParser,
        capacity: Int,
        firstElement: Element?
    ) throws(DirectJSONError) -> [Element] {
        var hasMore = false
        var caught: DirectJSONError?
        var result = [Element](unsafeUninitializedCapacity: capacity) { buf, initializedCount in
            guard let base = buf.baseAddress else {
                hasMore = true
                return
            }
            var dst = base
            let dstEnd = base.advanced(by: capacity)
            var count = 0
            do throws(DirectJSONError) {
                if let firstElement {
                    dst.initialize(to: firstElement)
                    dst = dst.advanced(by: 1)
                    count = 1
                }
                while dst < dstEnd {
                    dst.initialize(to: try Element(from: &parser))
                    dst = dst.advanced(by: 1)
                    count &+= 1
                    if !(try parser.expectCommaOrArrayEnd()) {
                        initializedCount = count
                        return
                    }
                }
                initializedCount = count
                hasMore = true
            } catch {
                initializedCount = count
                caught = error
            }
        }
        if let caught { throw caught }
        if hasMore {
            while true {
                try result.append(Element(from: &parser))
                if !(try parser.expectCommaOrArrayEnd()) { break }
            }
        }
        return result
    }

    @inlinable
    @inline(__always)
    static func _directJSONDecodeAdaptive(from parser: inout _DirectJSONParser)
        throws(DirectJSONError) -> [Element]
    {
        if parser.nestingDepth > 2 {
            return try _directJSONDecodeElements(from: &parser, capacity: 8, firstElement: nil)
        }
        let elemStart = parser.currentOffset
        let first = try Element(from: &parser)
        if !(try parser.expectCommaOrArrayEnd()) { return [first] }
        let firstBytes = Swift.max(2, parser.currentOffset &- elemStart)
        let est = parser.remainingBytes / firstBytes
        let maxCap = _directJSONMaxPreallocCount(
            remainingBytes: parser.remainingBytes,
            stride: MemoryLayout<Element>.stride
        )
        let capLimit = parser.nestingDepth == 1 ? 65_536 : 64
        let hint = Swift.min(Swift.min(capLimit, maxCap), Swift.max(4, est &+ (est &>> 3) &+ 2))
        return try _directJSONDecodeElements(from: &parser, capacity: hint, firstElement: first)
    }

    @inlinable
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        try parser.expectArrayStart()
        if parser.consumeArrayEndIfPresent() {
            self = []
            return
        }
        if parser.arrayAllocationStrategy == .exactPrescan,
            let exactCount = parser.prescanArrayCount()
        {
            let maxCap = _directJSONMaxPreallocCount(
                remainingBytes: parser.remainingBytes,
                stride: MemoryLayout<Element>.stride
            )
            self = try Self._directJSONDecodeElements(
                from: &parser,
                capacity: Swift.min(maxCap, Swift.max(1, exactCount)),
                firstElement: nil
            )
        } else {
            self = try Self._directJSONDecodeAdaptive(from: &parser)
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
        _djEstimateCollectionSize(count: count, perElement: Element._directJSONStaticSize)
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        let n = count
        if n == 0 {
            writer.writeStaticBytes("[]")
            return
        }
        let est = _directJSONEstimatedSize
        if est <= 16_777_218 { writer.ensureCapacity(est) }
        writer.writeByte(0x5B)
        var caught: DirectJSONError?
        withUnsafeBufferPointer { buf in
            let base = buf.baseAddress!
            do throws(DirectJSONError) {
                try base.pointee.encode(to: &writer)
                var i = 1
                while i < n {
                    writer.writeByte(0x2C)
                    try base.advanced(by: i).pointee.encode(to: &writer)
                    i &+= 1
                }
            } catch { caught = error }
        }
        if let caught { throw caught }
        writer.writeByte(0x5D)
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
                if parser.consumeArrayEndIfPresent() { break }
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
        _djEstimateCollectionSize(count: count, perElement: Element._directJSONStaticSize)
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        if isEmpty {
            writer.writeStaticBytes("[]")
            return
        }
        let est = _directJSONEstimatedSize
        if est <= 16_777_218 { writer.ensureCapacity(est) }
        writer.writeByte(0x5B)
        var first = true
        for element in self {
            if first { first = false } else { writer.writeByte(0x2C) }
            try element.encode(to: &writer)
        }
        writer.writeByte(0x5D)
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
                if parser.consumeObjectEndIfPresent() { break }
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
        _djEstimateCollectionSize(count: count, perElement: Value._directJSONStaticSize &+ 16)
    }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        if isEmpty {
            writer.writeStaticBytes("{}")
            return
        }
        let est = _directJSONEstimatedSize
        if est <= 16_777_218 { writer.ensureCapacity(est) }
        writer.writeByte(0x7B)
        var first = true
        for (key, value) in self {
            if first { first = false } else { writer.writeByte(0x2C) }
            writer.writeString(key)
            writer.writeByte(0x3A)
            try value.encode(to: &writer)
        }
        writer.writeByte(0x7D)
    }
}
