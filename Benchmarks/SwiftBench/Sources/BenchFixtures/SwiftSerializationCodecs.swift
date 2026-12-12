import Foundation
import Serialization
import SerializationJSON

// Same-module wrappers so swift-serialization's @CommonDeserializable / @CommonSerializable
// specializations run in the same module as the model definitions without cross-module overhead.

@inlinable
public func swiftSerDecodeUserProfile(_ bytes: [UInt8]) throws -> UserProfile {
    try _swiftSerDecodeUserProfile(bytes)
}

@usableFromInline
func _swiftSerDecodeUserProfile(_ bytes: [UInt8]) throws -> UserProfile {
    let d = JSONDeserializer()
    return try d.deserialize(UserProfile.self, from: bytes.span.bytes)
}

public func swiftSerDecodeSharedPrefix(_ bytes: [UInt8]) throws -> SharedPrefixMetrics {
    let d = JSONDeserializer()
    return try d.deserialize(SharedPrefixMetrics.self, from: bytes.span.bytes)
}

public func swiftSerDecodeFeedResponse(_ bytes: [UInt8]) throws -> FeedResponse {
    let d = JSONDeserializer()
    return try d.deserialize(FeedResponse.self, from: bytes.span.bytes)
}

public func swiftSerDecodeOrderItems(_ bytes: [UInt8]) throws -> [OrderItem] {
    let d = JSONDeserializer()
    return try d.deserialize([OrderItem].self, from: bytes.span.bytes)
}

public func swiftSerDecodeSparseItems(_ bytes: [UInt8]) throws -> [SparseItem] {
    let d = JSONDeserializer()
    return try d.deserialize([SparseItem].self, from: bytes.span.bytes)
}

public func swiftSerDeserialize<T: CommonDeserializable>(
    _ type: T.Type,
    from bytes: [UInt8]
) throws -> T {
    let d = JSONDeserializer()
    if type == UserProfile.self {
        return try d.deserialize(UserProfile.self, from: bytes.span.bytes) as! T
    } else if type == SharedPrefixMetrics.self {
        return try d.deserialize(SharedPrefixMetrics.self, from: bytes.span.bytes) as! T
    } else if type == FeedResponse.self {
        return try d.deserialize(FeedResponse.self, from: bytes.span.bytes) as! T
    } else if type == [OrderItem].self {
        return try d.deserialize([OrderItem].self, from: bytes.span.bytes) as! T
    } else if type == [SparseItem].self {
        return try d.deserialize([SparseItem].self, from: bytes.span.bytes) as! T
    }
    return try d.deserialize(type, from: bytes.span.bytes)
}

public func swiftSerSerializeCount<T: CommonSerializable>(_ value: T) throws -> Int {
    let s = JSONSerializer()
    if let v = value as? UserProfile {
        return try s.serialize(v).count
    } else if let v = value as? SharedPrefixMetrics {
        return try s.serialize(v).count
    } else if let v = value as? FeedResponse {
        return try s.serialize(v).count
    } else if let v = value as? [OrderItem] {
        return try s.serialize(v).count
    }
    return try s.serialize(value).count
}
