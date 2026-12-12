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
    public init(configuration: Configuration = .init()) {
        self.configuration = configuration
    }

    @inlinable
    @inline(__always)
    func withWriter<T: DirectJSONEncodable, R>(
        _ value: T,
        _ consume: (consuming JSONWriter) throws(DirectJSONError) -> R
    ) throws(DirectJSONError) -> R {
        let est = Swift.max(configuration.initialBufferCapacity, value._directJSONEstimatedSize)
        if est <= 1024 {
            return try withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 1024) { stackBuf throws(DirectJSONError) in
                var writer = JSONWriter(stackBuffer: stackBuf)
                try value.encode(to: &writer)
                return try consume(writer)
            }
        } else {
            var writer = JSONWriter(initialCapacity: est &+ (est &>> 3))
            try value.encode(to: &writer)
            return try consume(writer)
        }
    }

    @inlinable
    public func encode<T: DirectJSONEncodable>(_ value: T) throws(DirectJSONError) -> Data {
        try withWriter(value) { writer in
            writer.takeData()
        }
    }

    @inlinable
    public func encodeToBytes<T: DirectJSONEncodable>(_ value: T) throws(DirectJSONError) -> [UInt8] {
        let est = Swift.max(configuration.initialBufferCapacity, value._directJSONEstimatedSize)
        if est <= 1024 {
            return try withWriter(value) { writer in
                writer.takeBytes()
            }
        }
        let cap = est &+ (est &>> 3)
        var spilled: (UnsafeMutablePointer<UInt8>, Int)? = nil
        let result = try Array<UInt8>(capacity: cap) { (out: inout OutputSpan<UInt8>) throws(DirectJSONError) in
            try out.withUnsafeMutableBufferPointer { dst, initializedCount throws(DirectJSONError) in
                var writer = JSONWriter(stackBuffer: dst)
                try value.encode(to: &writer)
                if !writer.isHeapAllocated {
                    initializedCount = writer.count
                } else {
                    spilled = writer.detachHeapBuffer()
                    initializedCount = 0
                }
            }
        }
        if let (ptr, len) = spilled {
            defer { JSONWriter.freeBuffer(ptr) }
            return Array<UInt8>(capacity: len) { out in
                out.withUnsafeMutableBufferPointer { dst, initializedCount in
                    if len > 0 {
                        dst.baseAddress!.initialize(from: UnsafePointer(ptr), count: len)
                        initializedCount = len
                    }
                }
            }
        }
        return result
    }

    @inlinable
    public func encode<T: DirectJSONEncodable>(
        _ value: T,
        into buffer: inout [UInt8]
    ) throws(DirectJSONError) {
        let est = Swift.max(configuration.initialBufferCapacity, value._directJSONEstimatedSize)
        if est <= 1024 {
            try withWriter(value) { writer in
                writer.copyBytes(into: &buffer)
            }
            return
        }
        if buffer.count < 1024 {
            buffer = try encodeToBytes(value)
            return
        }

        // Grow warm buffer slightly above its previous size so trailing string +34B reserves stay in-place.
        buffer.append(contentsOf: repeatElement(0, count: 64))
        var written = 0
        var spilled: (UnsafeMutablePointer<UInt8>, Int)? = nil
        do {
            try buffer.withUnsafeMutableBufferPointer { dst in
                var writer = JSONWriter(stackBuffer: dst)
                try value.encode(to: &writer)
                if !writer.isHeapAllocated {
                    written = writer.count
                } else {
                    spilled = writer.detachHeapBuffer()
                }
            }
        } catch let error as DirectJSONError {
            buffer.removeAll(keepingCapacity: true)
            throw error
        } catch {
            fatalError("Unexpected error: \(error)")
        }
        if let (ptr, len) = spilled {
            defer { JSONWriter.freeBuffer(ptr) }
            buffer.removeAll(keepingCapacity: true)
            if len > 0 {
                buffer.reserveCapacity(len)
                buffer.append(contentsOf: UnsafeBufferPointer(start: UnsafePointer(ptr), count: len))
            }
        } else {
            let excess = buffer.count &- written
            if excess > 0 {
                buffer.removeLast(excess)
            }
        }
    }

    @inlinable
    public func encodeToString<T: DirectJSONEncodable>(_ value: T) throws(DirectJSONError) -> String {
        try withWriter(value) { writer in
            writer.takeString()
        }
    }

    @inlinable
    public func withEncodedSpan<T: DirectJSONEncodable, R>(
        _ value: T,
        _ body: (Span<UInt8>) throws -> R
    ) throws -> R {
        let est = Swift.max(configuration.initialBufferCapacity, value._directJSONEstimatedSize)
        if est <= 1024 {
            return try withUnsafeTemporaryAllocation(of: UInt8.self, capacity: 1024) { stackBuf in
                var writer = JSONWriter(stackBuffer: stackBuf)
                try value.encode(to: &writer)
                let span = Span<UInt8>(
                    _unsafeElements: UnsafeBufferPointer(start: UnsafePointer(writer.buffer), count: writer.count)
                )
                return try body(span)
            }
        } else {
            var writer = JSONWriter(initialCapacity: est &+ (est &>> 3))
            try value.encode(to: &writer)
            let span = Span<UInt8>(
                _unsafeElements: UnsafeBufferPointer(start: UnsafePointer(writer.buffer), count: writer.count)
            )
            return try body(span)
        }
    }

    @inlinable
    @inline(__always)
    public func withEncodedBytes<T: DirectJSONEncodable, R>(
        _ value: T,
        _ body: (UnsafeBufferPointer<UInt8>) throws -> R
    ) throws -> R {
        try withEncodedSpan(value) { span in
            try span.withUnsafeBytes { raw in
                try body(raw.bindMemory(to: UInt8.self))
            }
        }
    }
}
