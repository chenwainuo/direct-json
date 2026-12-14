#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

/// Bump-allocated slab arena owned by `_DirectJSONParserCore` for zero-ARC `JSONViewArray` storage.
@usableFromInline
struct _DirectJSONArena: ~Copyable {
    @usableFromInline
    struct Slab {
        @usableFromInline
        let ptr: UnsafeMutableRawPointer
        @usableFromInline
        let size: Int
        @usableFromInline
        var used: Int
    }

    @usableFromInline
    var slabs: UnsafeMutablePointer<Slab>? = nil
    @usableFromInline
    var slabCount: Int = 0
    @usableFromInline
    var slabCapacity: Int = 0

    @inlinable
    @inline(__always)
    init() {}

    @inlinable
    deinit {
        if let slabs {
            for i in 0..<slabCount { free(slabs[i].ptr) }
            slabs.deallocate()
        }
    }

    @usableFromInline
    @inline(never)
    mutating func allocateSlab(minBytes: Int) -> UnsafeMutableRawPointer {
        let allocSize = Swift.max(16_384, minBytes)
        guard let raw = malloc(allocSize) else {
            fatalError("Out of memory allocating DirectJSON view arena slab")
        }
        if slabCount == slabCapacity {
            let newCap = slabCapacity == 0 ? 4 : (slabCapacity &<< 1)
            let newSlabs = UnsafeMutablePointer<Slab>.allocate(capacity: newCap)
            if let slabs {
                newSlabs.initialize(from: slabs, count: slabCount)
                slabs.deallocate()
            }
            slabs = newSlabs
            slabCapacity = newCap
        }
        slabs![slabCount] = Slab(ptr: raw, size: allocSize, used: minBytes)
        slabCount &+= 1
        return raw
    }

    @inlinable
    @inline(__always)
    mutating func allocate(byteCount: Int, alignment: Int) -> UnsafeMutableRawPointer {
        let size = Swift.max(1, byteCount)
        let align = Swift.max(1, alignment)
        if slabCount > 0 {
            let idx = slabCount &- 1
            let aligned = (slabs![idx].used &+ align &- 1) & ~(align &- 1)
            if aligned &+ size <= slabs![idx].size {
                slabs![idx].used = aligned &+ size
                return slabs![idx].ptr.advanced(by: aligned)
            }
        }
        return allocateSlab(minBytes: size)
    }

    @inlinable
    @inline(__always)
    mutating func reset() {
        guard let slabs, slabCount > 0 else { return }
        if slabCount > 1 {
            for i in 1..<slabCount { free(slabs[i].ptr) }
            slabCount = 1
        }
        slabs[0].used = 0
    }
}

/// 24-byte compile-time lifetime-bound zero-copy array (`~Escapable`, `BitwiseCopyable`) for
/// `~Escapable` views, backed by the parser's bump arena with zero ARC overhead.
@frozen
public struct JSONViewArray<Element: ~Escapable & BitwiseCopyable>: ~Escapable, BitwiseCopyable {
    @usableFromInline
    let base: UnsafeRawPointer?
    public let count: Int
    public let capacity: Int
    @usableFromInline
    let _witness: _DirectJSONLifetimeWitness

    @inlinable
    @inline(__always)
    @_lifetime(copy witness)
    init(base: UnsafeRawPointer?, count: Int, capacity: Int, witness: _DirectJSONLifetimeWitness) {
        self.base = base
        self.count = count
        self.capacity = capacity
        self._witness = witness
    }

    @inlinable
    @inline(__always)
    public var isEmpty: Bool { count == 0 }

    @inlinable
    @inline(__always)
    public var first: Element? {
        @_lifetime(copy self)
        get { count > 0 ? self[0] : nil }
    }

    @inlinable
    @inline(__always)
    public var last: Element? {
        @_lifetime(copy self)
        get { count > 0 ? self[count &- 1] : nil }
    }

    @inlinable
    @inline(__always)
    public subscript(index: Int) -> Element {
        @_lifetime(copy self)
        get {
            precondition(index >= 0 && index < count, "JSONViewArray index out of bounds")
            let ptr = base!.advanced(by: index &* MemoryLayout<Element>.stride)
            return _overrideLifetime(ptr.loadUnaligned(as: Element.self), copying: self)
        }
    }

    @inlinable
    @inline(__always)
    public func forEach(_ body: (borrowing Element) throws -> Void) rethrows {
        guard let base, count > 0 else { return }
        let stride = MemoryLayout<Element>.stride
        var p = base
        let end = base.advanced(by: count &* stride)
        while p < end {
            try body(_overrideLifetime(p.loadUnaligned(as: Element.self), copying: self))
            p = p.advanced(by: stride)
        }
    }

    @inlinable
    @inline(__always)
    public func reduce<Result>(
        _ initialResult: Result,
        _ updateAccumulatingResult: (Result, borrowing Element) throws -> Result
    ) rethrows -> Result {
        var acc = initialResult
        try forEach { acc = try updateAccumulatingResult(acc, $0) }
        return acc
    }
}

@usableFromInline
@inline(never)
@_lifetime(copy parser)
func _djDecodeFirstViewElement<Element: DirectJSONViewDecodable & ~Escapable>(
    from parser: inout _DirectJSONParser
) throws(DirectJSONError) -> Element {
    try Element(from: &parser)
}

extension JSONViewArray: DirectJSONViewDecodable
where Element: DirectJSONViewDecodable & ~Escapable {
    @inlinable
    @_lifetime(copy parser)
    public init(from parser: inout _DirectJSONParser) throws(DirectJSONError) {
        try parser.expectArrayStart()
        if parser.consumeArrayEndIfPresent() {
            self.init(base: nil, count: 0, capacity: 0, witness: parser._witness)
            return
        }

        let stride = Swift.max(1, MemoryLayout<Element>.stride)
        let align = MemoryLayout<Element>.alignment
        let maxPreallocCount = _directJSONMaxPreallocCount(
            remainingBytes: parser.remainingBytes,
            stride: stride
        )

        var cap: Int
        var ptr: UnsafeMutableRawPointer
        var count = 0

        if parser.arrayAllocationStrategy == .exactPrescan, let exact = parser.prescanArrayCount() {
            cap = Swift.min(maxPreallocCount, Swift.max(1, exact))
            ptr = parser.core.arenaAllocate(byteCount: cap &* stride, alignment: align)
        } else {
            let elemStart = parser.currentOffset
            let first: Element = try _djDecodeFirstViewElement(from: &parser)
            if !(try parser.expectCommaOrArrayEnd()) {
                ptr = parser.core.arenaAllocate(byteCount: stride, alignment: align)
                ptr.storeBytes(of: first, as: Element.self)
                self.init(
                    base: UnsafeRawPointer(ptr),
                    count: 1,
                    capacity: 1,
                    witness: parser._witness
                )
                return
            }
            let firstBytes = Swift.max(2, parser.currentOffset &- elemStart)
            if parser.nestingDepth == 1 {
                let est = parser.remainingBytes / firstBytes
                cap = Swift.min(maxPreallocCount, Swift.max(4, est &+ (est &>> 3) &+ 2))
            } else if parser.nestingDepth == 2 {
                let est = parser.remainingBytes / firstBytes
                cap = Swift.min(maxPreallocCount, Swift.max(8, Swift.min(64, est &+ 2)))
            } else {
                cap = 8
            }
            ptr = parser.core.arenaAllocate(byteCount: cap &* stride, alignment: align)
            ptr.storeBytes(of: first, as: Element.self)
            count = 1
        }

        var dst = ptr.advanced(by: count &* stride)
        var dstEnd = ptr.advanced(by: cap &* stride)
        while true {
            if dst == dstEnd {
                let newCap = cap &<< 1
                let newPtr = parser.core.arenaAllocate(
                    byteCount: newCap &* stride,
                    alignment: align
                )
                newPtr.copyMemory(from: ptr, byteCount: count &* stride)
                ptr = newPtr
                cap = newCap
                dst = ptr.advanced(by: count &* stride)
                dstEnd = ptr.advanced(by: cap &* stride)
            }
            dst.storeBytes(of: try Element(from: &parser), as: Element.self)
            dst = dst.advanced(by: stride)
            count &+= 1
            if !(try parser.expectCommaOrArrayEnd()) { break }
        }

        self.init(
            base: UnsafeRawPointer(ptr),
            count: count,
            capacity: cap,
            witness: parser._witness
        )
    }
}

extension JSONViewArray: DirectJSONEncodable where Element: DirectJSONEncodable & ~Escapable {
    @inlinable
    @inline(__always)
    public static var _directJSONStaticSize: Int { 256 }
    @inlinable
    @inline(__always)
    public var _directJSONEstimatedSize: Int { count &* Element._directJSONStaticSize &+ 2 }

    @inlinable
    public func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        if count == 0 {
            writer.writeStaticBytes("[]")
            return
        }
        let est = count.multipliedReportingOverflow(by: Element._directJSONStaticSize)
        if !est.overflow && est.partialValue <= 16_777_216 {
            writer.ensureCapacity(est.partialValue &+ 2)
        }
        writer.writeByte(0x5B)
        try self[0].encode(to: &writer)
        var i = 1
        while i < count {
            writer.writeByte(0x2C)
            try self[i].encode(to: &writer)
            i &+= 1
        }
        writer.writeByte(0x5D)
    }
}
