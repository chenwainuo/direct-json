import Foundation

public struct DirectJSONEncoder: Sendable {
    public struct Configuration: Sendable {
        public var initialBufferCapacity: Int

        @inlinable
        public init(initialBufferCapacity: Int = 512) {
            self.initialBufferCapacity = initialBufferCapacity
        }
    }

    public var configuration: Configuration

    @inlinable
    public init(configuration: Configuration = .init()) { self.configuration = configuration }

    @inlinable
    @inline(__always)
    func estimatedCapacity<T: DirectJSONEncodable & ~Escapable>(for value: T) -> Int {
        let base = Swift.max(
            0,
            Swift.max(configuration.initialBufferCapacity, value._directJSONEstimatedSize)
        )
        if base <= 1024 { return base }
        return base <= (Int.max - (Int.max >> 3)) ? (base &+ (base &>> 3)) : Int.max
    }

    @inlinable
    @inline(__always)
    func withWriter<T: DirectJSONEncodable & ~Escapable, R>(
        _ value: T,
        _ consume: (consuming JSONWriter) throws(DirectJSONError) -> R
    ) throws(DirectJSONError) -> R {
        let cap = estimatedCapacity(for: value)
        if cap <= 1024 {
            return try withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 1024) {
                stackBuf throws(DirectJSONError) in
                var writer = JSONWriter(stackBuffer: stackBuf)
                try value.encode(to: &writer)
                return try consume(writer)
            }
        }
        var writer = JSONWriter(initialCapacity: cap)
        try value.encode(to: &writer)
        return try consume(writer)
    }

    @inlinable
    public func encode<T: DirectJSONEncodable & ~Escapable>(_ value: T) throws(DirectJSONError)
        -> Data
    { try withWriter(value) { $0.takeData() } }

    @inlinable
    public func encodeToString<T: DirectJSONEncodable & ~Escapable>(_ value: T)
        throws(DirectJSONError) -> String
    { try withWriter(value) { $0.takeString() } }

    @inlinable
    public func encodeToBytes<T: DirectJSONEncodable & ~Escapable>(_ value: T)
        throws(DirectJSONError) -> [UInt8]
    {
        let cap = estimatedCapacity(for: value)
        if cap <= 1024 { return try withWriter(value) { $0.takeBytes() } }
        var spilled: (UnsafeMutablePointer<UInt8>, Int)? = nil
        let result = try [UInt8](capacity: cap) {
            (out: inout OutputSpan<UInt8>) throws(DirectJSONError) in
            try encodeIntoOutputSpan(value, out: &out, spilled: &spilled)
        }
        if let (ptr, len) = spilled {
            defer { JSONWriter.freeBuffer(ptr) }
            return [UInt8](capacity: len) { out in
                out.withUnsafeMutableBufferPointer { dst, initCount in
                    if len > 0 {
                        dst.baseAddress!.initialize(from: UnsafePointer(ptr), count: len)
                        initCount = len
                    }
                }
            }
        }
        return result
    }

    @usableFromInline
    @inline(__always)
    func encodeIntoOutputSpan<T: DirectJSONEncodable & ~Escapable>(
        _ value: T,
        out: inout OutputSpan<UInt8>,
        spilled: inout (UnsafeMutablePointer<UInt8>, Int)?
    ) throws(DirectJSONError) {
        try out.withUnsafeMutableBufferPointer { dst, initCount throws(DirectJSONError) in
            var writer = JSONWriter(stackBuffer: dst)
            try value.encode(to: &writer)
            if !writer.isHeapAllocated {
                initCount = writer.count
            } else {
                spilled = writer.detachHeapBuffer()
                initCount = 0
            }
        }
    }

    @inlinable
    public func encode<T: DirectJSONEncodable & ~Escapable>(_ value: T, into buffer: inout [UInt8])
        throws(DirectJSONError)
    {
        let cap = estimatedCapacity(for: value)
        if cap <= 1024 {
            try withWriter(value) { $0.copyBytes(into: &buffer) }
            return
        }
        if buffer.count >= 64 {
            var written = 0
            var spilled: (UnsafeMutablePointer<UInt8>, Int)? = nil
            var caught: DirectJSONError?
            buffer.withUnsafeMutableBufferPointer { dst in
                var writer = JSONWriter(stackBuffer: dst)
                do throws(DirectJSONError) {
                    try value.encode(to: &writer)
                    if !writer.isHeapAllocated {
                        written = writer.count
                    } else {
                        spilled = writer.detachHeapBuffer()
                    }
                } catch { caught = error }
            }
            if let caught {
                buffer.removeAll(keepingCapacity: true)
                throw caught
            }
            if let (ptr, len) = spilled {
                defer { JSONWriter.freeBuffer(ptr) }
                buffer.removeAll(keepingCapacity: true)
                if len > 0 {
                    buffer.reserveCapacity(len)
                    buffer.append(
                        contentsOf: UnsafeBufferPointer(start: UnsafePointer(ptr), count: len)
                    )
                }
            } else {
                let excess = buffer.count &- written
                if excess > 0 { buffer.removeLast(excess) }
            }
            return
        }
        if buffer.capacity >= cap {
            try withWriter(value) { $0.copyBytes(into: &buffer) }
        } else {
            buffer = try encodeToBytes(value)
        }
    }

    @inlinable
    public func withEncodedSpan<T: DirectJSONEncodable & ~Escapable, R>(
        _ value: T,
        _ body: (Span<UInt8>) throws -> R
    ) throws -> R {
        let cap = estimatedCapacity(for: value)
        if cap <= 1024 {
            return try withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 1024) { stackBuf in
                var writer = JSONWriter(stackBuffer: stackBuf)
                try value.encode(to: &writer)
                return try writer.withSpan(body)
            }
        }
        var writer = JSONWriter(initialCapacity: cap)
        try value.encode(to: &writer)
        return try writer.withSpan(body)
    }

    @inlinable
    @inline(__always)
    public func withEncodedBytes<T: DirectJSONEncodable & ~Escapable, R>(
        _ value: T,
        _ body: (UnsafeBufferPointer<UInt8>) throws -> R
    ) throws -> R {
        try withEncodedSpan(value) { span in
            try span.withUnsafeBytes { raw in try body(raw.bindMemory(to: UInt8.self)) }
        }
    }
}
