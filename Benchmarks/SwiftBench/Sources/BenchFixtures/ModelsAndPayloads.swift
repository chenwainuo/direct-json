import DirectJSON
import Foundation
import Serialization
import SerializationJSON

// MARK: - Owned Models

@DirectJSON
@CommonDeserializable
@CommonSerializable
public struct UserProfile: Codable, Equatable, Sendable {
    public let id: Int64
    public let username: String
    public let displayName: String
    public let email: String?
    public let followers: Int
    public let following: Int
    public let score: Double
    public let isVerified: Bool

    public init(
        id: Int64,
        username: String,
        displayName: String,
        email: String?,
        followers: Int,
        following: Int,
        score: Double,
        isVerified: Bool
    ) {
        self.id = id
        self.username = username
        self.displayName = displayName
        self.email = email
        self.followers = followers
        self.following = following
        self.score = score
        self.isVerified = isVerified
    }
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
public struct SharedPrefixMetrics: Codable, Equatable, Sendable {
    public let user_profile_id: Int64
    public let user_profile_lv: Int
    public let user_profile_xp: Int
    public let user_created_at: Int64
    public let user_updated_at: Int64
    public let user_deleted_at: Int64
    public let user_session_id: String
    public let user_country_cd: String
    public let metric_value_p50: Double
    public let metric_value_p90: Double
    public let metric_value_p95: Double
    public let metric_value_p99: Double
    public let metric_count_ok: Int
    public let metric_count_er: Int
    public let metric_count_to: Int
    public let metric_count_rt: Int

    public init(
        user_profile_id: Int64,
        user_profile_lv: Int,
        user_profile_xp: Int,
        user_created_at: Int64,
        user_updated_at: Int64,
        user_deleted_at: Int64,
        user_session_id: String,
        user_country_cd: String,
        metric_value_p50: Double,
        metric_value_p90: Double,
        metric_value_p95: Double,
        metric_value_p99: Double,
        metric_count_ok: Int,
        metric_count_er: Int,
        metric_count_to: Int,
        metric_count_rt: Int
    ) {
        self.user_profile_id = user_profile_id
        self.user_profile_lv = user_profile_lv
        self.user_profile_xp = user_profile_xp
        self.user_created_at = user_created_at
        self.user_updated_at = user_updated_at
        self.user_deleted_at = user_deleted_at
        self.user_session_id = user_session_id
        self.user_country_cd = user_country_cd
        self.metric_value_p50 = metric_value_p50
        self.metric_value_p90 = metric_value_p90
        self.metric_value_p95 = metric_value_p95
        self.metric_value_p99 = metric_value_p99
        self.metric_count_ok = metric_count_ok
        self.metric_count_er = metric_count_er
        self.metric_count_to = metric_count_to
        self.metric_count_rt = metric_count_rt
    }
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
public struct OrderItem: Codable, Equatable, Sendable {
    public let sku: String
    public let name: String
    public let quantity: Int
    public let unitPrice: Double
    public let discount: Double?

    public init(sku: String, name: String, quantity: Int, unitPrice: Double, discount: Double?) {
        self.sku = sku
        self.name = name
        self.quantity = quantity
        self.unitPrice = unitPrice
        self.discount = discount
    }
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
public struct OrderRecord: Codable, Equatable, Sendable {
    @JSONKey("order_id")
    @SerializedName("order_id")
    public let orderId: Int64
    public let status: String
    public let totalAmount: Double
    public let currency: String
    public let express: Bool
    public let items: [OrderItem]
    public let note: String?

    public enum CodingKeys: String, CodingKey {
        case orderId = "order_id"
        case status
        case totalAmount
        case currency
        case express
        case items
        case note
    }

    public init(
        orderId: Int64,
        status: String,
        totalAmount: Double,
        currency: String,
        express: Bool,
        items: [OrderItem],
        note: String?
    ) {
        self.orderId = orderId
        self.status = status
        self.totalAmount = totalAmount
        self.currency = currency
        self.express = express
        self.items = items
        self.note = note
    }
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
public struct FeedResponse: Codable, Equatable, Sendable {
    public let requestId: String
    public let timestamp: Int64
    public let totalCount: Int
    public let hasMore: Bool
    public let orders: [OrderRecord]

    public init(
        requestId: String,
        timestamp: Int64,
        totalCount: Int,
        hasMore: Bool,
        orders: [OrderRecord]
    ) {
        self.requestId = requestId
        self.timestamp = timestamp
        self.totalCount = totalCount
        self.hasMore = hasMore
        self.orders = orders
    }
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
public struct SparseItem: Codable, Equatable, Sendable {
    public let id: Int64
    public let name: String
    public let price: Double
    public let inStock: Bool

    public init(id: Int64, name: String, price: Double, inStock: Bool) {
        self.id = id
        self.name = name
        self.price = price
        self.inStock = inStock
    }
}

@DirectJSON
@CommonDeserializable
public struct InternedLogItem: Codable, Equatable, Sendable {
    public let eventId: Int64
    public let serviceName: String
    public let regionEndpoint: String
    public let statusMessage: String

    public init(eventId: Int64, serviceName: String, regionEndpoint: String, statusMessage: String)
    {
        self.eventId = eventId
        self.serviceName = serviceName
        self.regionEndpoint = regionEndpoint
        self.statusMessage = statusMessage
    }
}

@frozen
@DirectJSONView
public struct ZeroCopyUserProfile: ~Escapable, BitwiseCopyable {
    public let id: Int64
    public let username: JSONStringSlice
    public let displayName: JSONStringSlice
    public let email: JSONStringSlice?
    public let followers: Int
    public let following: Int
    public let score: Double
    public let isVerified: Bool
}

@frozen
@DirectJSONView
public struct ZeroCopySharedPrefixMetrics: ~Escapable, BitwiseCopyable {
    public let user_profile_id: Int64
    public let user_profile_lv: Int
    public let user_profile_xp: Int
    public let user_created_at: Int64
    public let user_updated_at: Int64
    public let user_deleted_at: Int64
    public let user_session_id: JSONStringSlice
    public let user_country_cd: JSONStringSlice
    public let metric_value_p50: Double
    public let metric_value_p90: Double
    public let metric_value_p95: Double
    public let metric_value_p99: Double
    public let metric_count_ok: Int
    public let metric_count_er: Int
    public let metric_count_to: Int
    public let metric_count_rt: Int
}

// MARK: - SSO DirectStr Owned Models (23-Byte Inline SSO)

@frozen
@DirectJSON
public struct DirectStrUserProfile: Equatable, Sendable {
    public let id: Int64
    public let username: DirectStr
    public let displayName: DirectStr
    public let email: DirectStr?
    public let followers: Int
    public let following: Int
    public let score: Double
    public let isVerified: Bool
}

@frozen
@DirectJSON
public struct DirectStrSharedPrefixMetrics: Equatable, Sendable {
    public let user_profile_id: Int64
    public let user_profile_lv: Int
    public let user_profile_xp: Int
    public let user_created_at: Int64
    public let user_updated_at: Int64
    public let user_deleted_at: Int64
    public let user_session_id: DirectStr
    public let user_country_cd: DirectStr
    public let metric_value_p50: Double
    public let metric_value_p90: Double
    public let metric_value_p95: Double
    public let metric_value_p99: Double
    public let metric_count_ok: Int
    public let metric_count_er: Int
    public let metric_count_to: Int
    public let metric_count_rt: Int
}

@frozen
@DirectJSON
public struct DirectStrOrderItem: Equatable, Sendable {
    public let sku: DirectStr
    public let name: DirectStr
    public let quantity: Int
    public let unitPrice: Double
    public let discount: Double?
}

@frozen
@DirectJSON
public struct DirectStrOrderRecord: Equatable, Sendable {
    @JSONKey("order_id")
    public let orderId: Int64
    public let status: DirectStr
    public let totalAmount: Double
    public let currency: DirectStr
    public let express: Bool
    public let items: [DirectStrOrderItem]
    public let note: DirectStr?
}

@frozen
@DirectJSON
public struct DirectStrFeedResponse: Equatable, Sendable {
    public let requestId: DirectStr
    public let timestamp: Int64
    public let totalCount: Int
    public let hasMore: Bool
    public let orders: [DirectStrOrderRecord]
}

// MARK: - Zero-Copy Slice Models

@frozen
@DirectJSONView
public struct ZeroCopyOrderItem: ~Escapable, BitwiseCopyable {
    public let sku: JSONStringSlice
    public let name: JSONStringSlice
    public let quantity: Int
    public let unitPrice: Double
    public let discount: Double?
}

@frozen
@DirectJSONView
public struct ZeroCopyOrderRecord: ~Escapable, BitwiseCopyable {
    @JSONKey("order_id")
    public let orderId: Int64
    public let status: JSONStringSlice
    public let totalAmount: Double
    public let currency: JSONStringSlice
    public let express: Bool
    public let items: JSONViewArray<ZeroCopyOrderItem>
    public let note: JSONStringSlice?
}

@frozen
@DirectJSONView
public struct ZeroCopyFeedResponse: ~Escapable, BitwiseCopyable {
    public let requestId: JSONStringSlice
    public let timestamp: Int64
    public let totalCount: Int
    public let hasMore: Bool
    public let orders: JSONViewArray<ZeroCopyOrderRecord>
}

@frozen
@DirectJSONView
public struct ZeroCopySparseItem: ~Escapable, BitwiseCopyable {
    public let id: Int64
    public let name: JSONStringSlice
    public let price: Double
    public let inStock: Bool
}

// MARK: - Checksums

@inlinable
public func checksum(_ u: UserProfile) -> Int {
    Int(truncatingIfNeeded: u.id) &+ u.followers &+ u.username.count
}

@inlinable
public func checksum(_ m: SharedPrefixMetrics) -> Int {
    Int(truncatingIfNeeded: m.user_profile_id) &+ m.metric_count_ok &+ m.user_session_id.count
}

@inlinable
public func checksum(_ f: FeedResponse) -> Int {
    f.orders.count &+ f.totalCount &+ f.requestId.count
}

@inlinable
public func checksum(_ items: [OrderItem]) -> Int {
    items.count &+ (items.first?.quantity ?? 0) &+ (items.last?.sku.count ?? 0)
}

@inlinable
public func checksum(_ items: [SparseItem]) -> Int {
    items.count &+ Int(truncatingIfNeeded: items.first?.id ?? 0)
}

@inlinable
public func checksum(_ f: borrowing ZeroCopyFeedResponse) -> Int {
    f.orders.count &+ f.totalCount &+ f.requestId.count
}

@inlinable
public func checksum(_ items: borrowing JSONViewArray<ZeroCopyOrderItem>) -> Int {
    let firstQty = items.count > 0 ? items[0].quantity : 0
    let lastSku = items.count > 0 ? items[items.count - 1].sku.count : 0
    return items.count &+ firstQty &+ lastSku
}

@inlinable
public func checksum(_ u: borrowing ZeroCopyUserProfile) -> Int {
    Int(truncatingIfNeeded: u.id) &+ u.followers &+ u.username.count
}

@inlinable
public func checksum(_ m: borrowing ZeroCopySharedPrefixMetrics) -> Int {
    Int(truncatingIfNeeded: m.user_profile_id) &+ m.metric_count_ok &+ m.user_session_id.count
}

@inlinable
public func checksum(_ u: DirectStrUserProfile) -> Int {
    Int(truncatingIfNeeded: u.id) &+ u.followers &+ u.username.count
}

@inlinable
public func checksum(_ m: DirectStrSharedPrefixMetrics) -> Int {
    Int(truncatingIfNeeded: m.user_profile_id) &+ m.metric_count_ok &+ m.user_session_id.count
}

@inlinable
public func checksum(_ f: DirectStrFeedResponse) -> Int {
    f.orders.count &+ f.totalCount &+ f.requestId.count
}

@inlinable
public func checksum(_ items: borrowing JSONViewArray<ZeroCopySparseItem>) -> Int {
    let firstId = items.count > 0 ? Int(truncatingIfNeeded: items[0].id) : 0
    return items.count &+ firstId
}

// MARK: - Payloads

public enum BenchPayloads {
    public static let small = Data("""
    {
        "id": 900123456,
        "username": "swift_macro_dev",
        "displayName": "Swift Developer",
        "email": "dev@example.com",
        "followers": 4210,
        "following": 180,
        "score": 98.75,
        "isVerified": true
    }
    """.utf8)

    public static let sharedPrefix = Data("""
    {
        "user_profile_id": 88421001,
        "user_profile_lv": 42,
        "user_profile_xp": 912340,
        "user_created_at": 1700000000,
        "user_updated_at": 1700123456,
        "user_deleted_at": 0,
        "user_session_id": "sess_01HZX9A2B3C4D5E6",
        "user_country_cd": "CN",
        "metric_value_p50": 1.25,
        "metric_value_p90": 4.82,
        "metric_value_p95": 7.19,
        "metric_value_p99": 18.45,
        "metric_count_ok": 120450,
        "metric_count_er": 14,
        "metric_count_to": 3,
        "metric_count_rt": 27
    }
    """.utf8)

    public static func makeFeedPayload(orderCount: Int, itemsPerOrder: Int) -> Data {
        var json = """
        {"requestId":"req_abc123def456","timestamp":1733920000,"totalCount":\(orderCount),"hasMore":true,"orders":[
        """
        for i in 0..<orderCount {
            if i > 0 { json += "," }
            json += """
            {"order_id":\(100_000 + i),"status":"paid","totalAmount":\(Double(i) * 12.5 + 9.99),"currency":"USD","express":\(i % 2 == 0 ? "true" : "false"),"note":\(i % 3 == 0 ? "\"leave at door\"" : "null"),"items":[
            """
            for j in 0..<itemsPerOrder {
                if j > 0 { json += "," }
                json += """
                {"sku":"SKU-\(i)-\(j)","name":"Product Item \(j)","quantity":\(j + 1),"unitPrice":\(19.99 + Double(j)),"discount":\(j % 2 == 0 ? "2.5" : "null")}
                """
            }
            json += "]}"
        }
        json += "]}"
        return Data(json.utf8)
    }

    public static func makeLargeArrayPayload(count: Int) -> Data {
        var json = "["
        for i in 0..<count {
            if i > 0 { json += "," }
            json += """
            {"sku":"ITEM-\(i)-XYZ","name":"Mechanical Keyboard Switch Pack #\(i)","quantity":\((i % 10) + 1),"unitPrice":\(24.5 + Double(i % 50) * 0.25),"discount":\(i % 4 == 0 ? "1.25" : "null")}
            """
        }
        json += "]"
        return Data(json.utf8)
    }

    public static func makeSparsePayload(count: Int) -> Data {
        var json = "["
        for i in 0..<count {
            if i > 0 { json += "," }
            json += """
            {"id":\(i + 1),"name":"Catalog Product \(i)","price":\(99.95 + Double(i % 20)),"inStock":\(i % 3 != 0 ? "true" : "false"),"category":"electronics","brand":"AcmeCorp","sku":"AC-\(i)","weightGrams":340,"rating":4.8,"reviewCount":129,"createdAt":"2026-01-01T00:00:00Z","updatedAt":"2026-06-15T12:00:00Z","tags":["popular","featured","sale"],"dimensions":{"width":12.5,"height":4.2,"depth":8.0},"warehouse":{"code":"SZ-01","aisle":7,"bin":42},"flags":{"hazardous":false,"fragile":true},"description":"Detailed multi-word product description used to exercise zero-allocation skipping."}
            """
        }
        json += "]"
        return Data(json.utf8)
    }

    public static let mediumFeed = makeFeedPayload(orderCount: 25, itemsPerOrder: 5)
    public static let largeArray = makeLargeArrayPayload(count: 5_000)
    public static let sparse = makeSparsePayload(count: 1_500)

    public static let prettyMediumFeed: Data = {
        let fEnc = JSONEncoder()
        fEnc.outputFormatting = [.prettyPrinted]
        let obj = try! DirectJSONDecoder().decode(FeedResponse.self, from: mediumFeed)
        return try! fEnc.encode(obj)
    }()

    public static let reversedMediumFeed: Data = {
        var json = #"{"orders":["#
        let parsed = try! DirectJSONDecoder().decode(FeedResponse.self, from: mediumFeed)
        for (oIdx, order) in parsed.orders.enumerated() {
            if oIdx > 0 { json += "," }
            json += #"{"note":\#(order.note.map { "\"\($0)\"" } ?? "null"),"items":["#
            for (iIdx, item) in order.items.enumerated() {
                if iIdx > 0 { json += "," }
                json += #"{"discount":\#(item.discount.map { String($0) } ?? "null"),"unitPrice":\#(item.unitPrice),"quantity":\#(item.quantity),"name":"\#(item.name)","sku":"\#(item.sku)"}"#
            }
            json += #"],"express":\#(order.express),"currency":"\#(order.currency)","totalAmount":\#(order.totalAmount),"status":"\#(order.status)","order_id":\#(order.orderId)}"#
        }
        json += #"],"hasMore":\#(parsed.hasMore),"totalCount":\#(parsed.totalCount),"timestamp":\#(parsed.timestamp),"requestId":"\#(parsed.requestId)"}"#
        return Data(json.utf8)
    }()

    public static let repeatedStrings: Data = {
        let services = [
            "auth-gateway-production-v2",
            "payments-settlement-core-v4",
            "inventory-allocator-primary",
            "notifications-dispatcher-eu",
        ]
        let regions = [
            "us-east-1.internal.cluster.local",
            "eu-central-1.internal.cluster.local",
            "ap-northeast-1.internal.cluster.local",
            "us-west-2.internal.cluster.local",
        ]
        let statuses = [
            "COMPLETED_WITHIN_SLA_THRESHOLD",
            "COMPLETED_WITH_RETRY_RECOVERY",
            "PENDING_DOWNSTREAM_CONFIRMATION",
            "RATE_LIMITED_BACKOFF_QUEUED",
        ]
        let items = (0..<5_000).map { i in
            InternedLogItem(
                eventId: Int64(1_000_000 + i),
                serviceName: services[i & 3],
                regionEndpoint: regions[(i >> 2) & 3],
                statusMessage: statuses[(i >> 4) & 3]
            )
        }
        return try! DirectJSONEncoder().encode(items)
    }()

    public static let denseInts: Data = {
        let arr = (0..<100_000).map { $0 }
        return try! DirectJSONEncoder().encode(arr)
    }()

    public static let skewed1MB = Data(#"["ok","\#(String(repeating: "x", count: 1_000_000))"]"#.utf8)

    public static let skewed50KB: Data = {
        var items = [String(repeating: "B", count: 50_000)]
        for i in 0..<5_000 { items.append("s\(i)") }
        return try! DirectJSONEncoder().encode(items)
    }()
}
