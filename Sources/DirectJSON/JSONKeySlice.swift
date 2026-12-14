@inlinable
@inline(__always)
public func _djMatches2(_ ptr: UnsafePointer<UInt8>, _ offset: Int, _ b0: UInt8, _ b1: UInt8) -> Bool {
    let expected = UInt16(b0) | (UInt16(b1) &<< 8)
    return UnsafeRawPointer(ptr.advanced(by: offset)).loadUnaligned(as: UInt16.self).littleEndian
        == expected
}

@inlinable
@inline(__always)
public func _djMatches4(
    _ ptr: UnsafePointer<UInt8>,
    _ offset: Int,
    _ b0: UInt8,
    _ b1: UInt8,
    _ b2: UInt8,
    _ b3: UInt8
) -> Bool {
    let expected = UInt32(b0) | (UInt32(b1) &<< 8) | (UInt32(b2) &<< 16) | (UInt32(b3) &<< 24)
    return UnsafeRawPointer(ptr.advanced(by: offset)).loadUnaligned(as: UInt32.self).littleEndian
        == expected
}

@inlinable
@inline(__always)
public func _djMatches8(
    _ ptr: UnsafePointer<UInt8>,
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
        UInt64(b0) | (UInt64(b1) &<< 8) | (UInt64(b2) &<< 16) | (UInt64(b3) &<< 24)
        | (UInt64(b4) &<< 32) | (UInt64(b5) &<< 40) | (UInt64(b6) &<< 48) | (UInt64(b7) &<< 56)
    return UnsafeRawPointer(ptr.advanced(by: offset)).loadUnaligned(as: UInt64.self).littleEndian
        == expected
}

public struct _DirectJSONKeySlice {
    @usableFromInline
    let start: UnsafePointer<UInt8>

    public let count: Int
    public let hasEscape: Bool

    @inlinable
    @inline(__always)
    init(start: UnsafePointer<UInt8>, count: Int, hasEscape: Bool = false) {
        self.start = start
        self.count = count
        self.hasEscape = hasEscape
    }

    @inlinable
    @inline(__always)
    public func byte(at offset: Int) -> UInt8 { start.advanced(by: offset).pointee }

    @inlinable
    @inline(__always)
    public func equals(_ utf8: UnsafeBufferPointer<UInt8>) -> Bool {
        count == utf8.count && UnsafeBufferPointer(start: start, count: count).elementsEqual(utf8)
    }

    @inlinable
    @inline(__always)
    public func matches2(_ offset: Int, _ b0: UInt8, _ b1: UInt8) -> Bool {
        _djMatches2(start, offset, b0, b1)
    }

    @inlinable
    @inline(__always)
    public func matches4(_ offset: Int, _ b0: UInt8, _ b1: UInt8, _ b2: UInt8, _ b3: UInt8) -> Bool
    { _djMatches4(start, offset, b0, b1, b2, b3) }

    @inlinable
    @inline(__always)
    public func matches8(
        _ offset: Int,
        _ b0: UInt8,
        _ b1: UInt8,
        _ b2: UInt8,
        _ b3: UInt8,
        _ b4: UInt8,
        _ b5: UInt8,
        _ b6: UInt8,
        _ b7: UInt8
    ) -> Bool { _djMatches8(start, offset, b0, b1, b2, b3, b4, b5, b6, b7) }
}
