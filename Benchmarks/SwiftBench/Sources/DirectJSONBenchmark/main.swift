import Darwin
import DirectJSON
import Foundation
import Serialization
import SerializationJSON

// MARK: - Models

@DirectJSON
@CommonDeserializable
@CommonSerializable
struct UserProfile: Codable, Equatable {
    let id: Int64
    let username: String
    let displayName: String
    let email: String?
    let followers: Int
    let following: Int
    let score: Double
    let isVerified: Bool
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
struct SharedPrefixMetrics: Codable, Equatable {
    let user_profile_id: Int64
    let user_profile_lv: Int
    let user_profile_xp: Int
    let user_created_at: Int64
    let user_updated_at: Int64
    let user_deleted_at: Int64
    let user_session_id: String
    let user_country_cd: String
    let metric_value_p50: Double
    let metric_value_p90: Double
    let metric_value_p95: Double
    let metric_value_p99: Double
    let metric_count_ok: Int
    let metric_count_er: Int
    let metric_count_to: Int
    let metric_count_rt: Int
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
struct OrderItem: Codable, Equatable {
    let sku: String
    let name: String
    let quantity: Int
    let unitPrice: Double
    let discount: Double?
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
struct OrderRecord: Codable, Equatable {
    @JSONKey("order_id")
    @SerializedName("order_id")
    let orderId: Int64
    let status: String
    let totalAmount: Double
    let currency: String
    let express: Bool
    let items: [OrderItem]
    let note: String?

    enum CodingKeys: String, CodingKey {
        case orderId = "order_id"
        case status
        case totalAmount
        case currency
        case express
        case items
        case note
    }
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
struct FeedResponse: Codable, Equatable {
    let requestId: String
    let timestamp: Int64
    let totalCount: Int
    let hasMore: Bool
    let orders: [OrderRecord]
}

@DirectJSON
@CommonDeserializable
@CommonSerializable
struct SparseItem: Codable, Equatable {
    let id: Int64
    let name: String
    let price: Double
    let inStock: Bool
}

// MARK: - Zero-Copy Slice Models

@DirectJSONView
struct ZeroCopyOrderItem: ~Escapable, BitwiseCopyable {
    let sku: JSONStringSlice
    let name: JSONStringSlice
    let quantity: Int
    let unitPrice: Double
    let discount: Double?
}

@DirectJSONView
struct ZeroCopyOrderRecord: ~Escapable, BitwiseCopyable {
    @JSONKey("order_id")
    let orderId: Int64
    let status: JSONStringSlice
    let totalAmount: Double
    let currency: JSONStringSlice
    let express: Bool
    let items: JSONViewArray<ZeroCopyOrderItem>
    let note: JSONStringSlice?
}

@DirectJSONView
struct ZeroCopyFeedResponse: ~Escapable, BitwiseCopyable {
    let requestId: JSONStringSlice
    let timestamp: Int64
    let totalCount: Int
    let hasMore: Bool
    let orders: JSONViewArray<ZeroCopyOrderRecord>
}

@DirectJSONView
struct ZeroCopySparseItem: ~Escapable, BitwiseCopyable {
    let id: Int64
    let name: JSONStringSlice
    let price: Double
    let inStock: Bool
}

// MARK: - Benchmark Runner

func checksum(_ u: UserProfile) -> Int {
    Int(truncatingIfNeeded: u.id) &+ u.followers &+ u.username.count
}

func checksum(_ m: SharedPrefixMetrics) -> Int {
    Int(truncatingIfNeeded: m.user_profile_id) &+ m.metric_count_ok &+ m.user_session_id.count
}

func checksum(_ f: FeedResponse) -> Int {
    f.orders.count &+ f.totalCount &+ f.requestId.count
}

func checksum(_ items: [OrderItem]) -> Int {
    items.count &+ (items.first?.quantity ?? 0) &+ (items.last?.sku.count ?? 0)
}

func checksum(_ items: [SparseItem]) -> Int {
    items.count &+ Int(truncatingIfNeeded: items.first?.id ?? 0)
}

func checksum(_ f: borrowing ZeroCopyFeedResponse) -> Int {
    f.orders.count &+ f.totalCount &+ f.requestId.count
}

func checksum(_ items: borrowing JSONViewArray<ZeroCopyOrderItem>) -> Int {
    let firstQty = items.count > 0 ? items[0].quantity : 0
    let lastSku = items.count > 0 ? items[items.count - 1].sku.count : 0
    return items.count &+ firstQty &+ lastSku
}

func checksum(_ items: borrowing JSONViewArray<ZeroCopySparseItem>) -> Int {
    let firstId = items.count > 0 ? Int(truncatingIfNeeded: items[0].id) : 0
    return items.count &+ firstId
}

func formatDouble(_ value: Double, decimals: Int = 2) -> String {
    String(format: "%.\(decimals)f", value)
}

func formatBytes(_ bytes: Int) -> String {
    if bytes < 1024 {
        return "\(bytes)B"
    } else if bytes < 1024 * 1024 {
        return "\(formatDouble(Double(bytes) / 1024.0, decimals: 1))KB"
    } else {
        return "\(formatDouble(Double(bytes) / (1024.0 * 1024.0), decimals: 2))MB"
    }
}

func pad(_ text: String, width: Int) -> String {
    if text.count >= width { return text }
    return text + String(repeating: " ", count: width - text.count)
}

func durationMs(_ d: Duration) -> Double {
    Double(d.components.seconds) * 1000.0 + Double(d.components.attoseconds) / 1e15
}

func runBenchmark<T: Decodable & CommonDeserializable & DirectJSONDecodable & Equatable>(
    name: String,
    data: Data,
    iterations: Int,
    type: T.Type,
    sum: (T) -> Int
) throws {
    let bytes = Array(data)
    let foundationDecoder = JSONDecoder()
    let swiftSerDecoder = JSONDeserializer()
    let fastDecoder = DirectJSONDecoder()

    let expected = try foundationDecoder.decode(T.self, from: data)
    let serActual = try swiftSerDecoder.deserialize(T.self, from: bytes.span.bytes)
    let fastActual = try fastDecoder.decode(T.self, from: bytes.span.bytes)
    guard expected == serActual && expected == fastActual else {
        fatalError("Parity mismatch in \(name)")
    }

    // Warmup
    let warmupCount = max(3, min(50, iterations / 20))
    for _ in 0..<warmupCount {
        _ = try foundationDecoder.decode(T.self, from: data)
        _ = try swiftSerDecoder.deserialize(T.self, from: bytes.span.bytes)
        _ = try fastDecoder.decode(T.self, from: bytes.span.bytes)
    }

    let clock = ContinuousClock()

    var foundationSink = 0
    let foundationDuration = try clock.measure {
        for _ in 0..<iterations {
            let decoded = try foundationDecoder.decode(T.self, from: data)
            foundationSink &+= sum(decoded)
        }
    }

    var serSink = 0
    let serDuration = try clock.measure {
        for _ in 0..<iterations {
            let decoded = try swiftSerDecoder.deserialize(T.self, from: bytes.span.bytes)
            serSink &+= sum(decoded)
        }
    }

    var fastSink = 0
    let fastDuration = try clock.measure {
        for _ in 0..<iterations {
            let decoded = try fastDecoder.decode(T.self, from: bytes.span.bytes)
            fastSink &+= sum(decoded)
        }
    }

    precondition(foundationSink == serSink && foundationSink == fastSink)

    let fMs = durationMs(foundationDuration)
    let serMs = durationMs(serDuration)
    let fastMs = durationMs(fastDuration)

    let totalMB = Double(data.count * iterations) / (1024.0 * 1024.0)
    let fMBs = totalMB / (fMs / 1000.0)
    let serMBs = totalMB / (serMs / 1000.0)
    let fastMBs = totalMB / (fastMs / 1000.0)

    let vsFoundation = fMs / fastMs
    let vsSwiftSer = serMs / fastMs

    let sizeKB = formatDouble(Double(data.count) / 1024.0, decimals: 2)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB) KB", width: 9),
        pad("\(iterations)", width: 7),
        pad("\(formatDouble(fMs))ms (\(formatDouble(fMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(serMs))ms (\(formatDouble(serMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(fastMs))ms (\(formatDouble(fastMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(vsFoundation))x", width: 10),
        "\(formatDouble(vsSwiftSer))x",
    ].joined(separator: " | ")
    print(row)
}

func runZeroCopyBenchmark<Std: Decodable & CommonDeserializable & DirectJSONDecodable, ZC: DirectJSONViewDecodable & ~Escapable>(
    name: String,
    data: Data,
    iterations: Int,
    stdType: Std.Type,
    zcType: ZC.Type,
    stdSum: (Std) -> Int,
    zcSum: (borrowing ZC) -> Int,
    verifyParity: (Std, borrowing ZC) throws -> Bool
) throws {
    let bytes = Array(data)
    let swiftSerDecoder = JSONDeserializer()
    let fastDecoder = DirectJSONDecoder()

    let expectedStd = try fastDecoder.decode(Std.self, from: bytes.span.bytes)
    let parityOK = try fastDecoder.withDecoded(ZC.self, from: bytes.span.bytes) { zc in
        try verifyParity(expectedStd, zc)
    }
    guard parityOK else {
        fatalError("Zero-copy parity mismatch in \(name)")
    }

    let warmupCount = max(3, min(50, iterations / 20))
    for _ in 0..<warmupCount {
        _ = try swiftSerDecoder.deserialize(Std.self, from: bytes.span.bytes)
        _ = try fastDecoder.decode(Std.self, from: bytes.span.bytes)
        _ = try fastDecoder.withDecoded(ZC.self, from: bytes.span.bytes) { zcSum($0) }
    }

    let clock = ContinuousClock()

    var serSink = 0
    let serDuration = try clock.measure {
        for _ in 0..<iterations {
            let decoded = try swiftSerDecoder.deserialize(Std.self, from: bytes.span.bytes)
            serSink &+= stdSum(decoded)
        }
    }

    var fastStdSink = 0
    let fastStdDuration = try clock.measure {
        for _ in 0..<iterations {
            let decoded = try fastDecoder.decode(Std.self, from: bytes.span.bytes)
            fastStdSink &+= stdSum(decoded)
        }
    }

    var zcSink = 0
    let zcDuration = try clock.measure {
        for _ in 0..<iterations {
            let s = try fastDecoder.withDecoded(ZC.self, from: bytes.span.bytes) { zcSum($0) }
            zcSink &+= s
        }
    }

    precondition(serSink == fastStdSink && serSink == zcSink)

    let serMs = durationMs(serDuration)
    let stdMs = durationMs(fastStdDuration)
    let zcMs = durationMs(zcDuration)

    let totalMB = Double(data.count * iterations) / (1024.0 * 1024.0)
    let serMBs = totalMB / (serMs / 1000.0)
    let stdMBs = totalMB / (stdMs / 1000.0)
    let zcMBs = totalMB / (zcMs / 1000.0)

    let sizeKB = formatDouble(Double(data.count) / 1024.0, decimals: 2)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB) KB", width: 9),
        pad("\(iterations)", width: 7),
        pad("\(formatDouble(serMs))ms (\(formatDouble(serMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(stdMs))ms (\(formatDouble(stdMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(zcMs))ms (\(formatDouble(zcMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(serMs / zcMs))x", width: 10),
        "\(formatDouble(stdMs / zcMs))x",
    ].joined(separator: " | ")
    print(row)
}

func runStreamingBenchmark<Std: Decodable & CommonDeserializable & DirectJSONDecodable, ZC: DirectJSONViewDecodable & ~Escapable & BitwiseCopyable>(
    name: String,
    data: Data,
    iterations: Int,
    stdType: [Std].Type,
    elemType: ZC.Type,
    stdSum: ([Std]) -> Int,
    zcArraySum: (borrowing JSONViewArray<ZC>) -> Int,
    firstVal: (borrowing ZC) -> Int,
    lastVal: (borrowing ZC) -> Int,
    verifyParity: ([Std], borrowing JSONViewArray<ZC>) throws -> Bool
) throws {
    let bytes = Array(data)
    let swiftSerDecoder = JSONDeserializer()
    let fastDecoder = DirectJSONDecoder()

    let expectedStd = try fastDecoder.decode([Std].self, from: bytes.span.bytes)
    let parityOK = try fastDecoder.withDecoded(JSONViewArray<ZC>.self, from: bytes.span.bytes) { zcArr in
        try verifyParity(expectedStd, zcArr)
    }
    guard parityOK else {
        fatalError("Zero-copy parity mismatch in \(name)")
    }

    let warmupCount = max(3, min(50, iterations / 20))
    for _ in 0..<warmupCount {
        _ = try swiftSerDecoder.deserialize([Std].self, from: bytes.span.bytes)
        _ = try fastDecoder.withDecoded(JSONViewArray<ZC>.self, from: bytes.span.bytes) { zcArraySum($0) }
        try fastDecoder.forEachElement(of: elemType, from: bytes.span.bytes) { _ in }
    }

    let clock = ContinuousClock()

    var serSink = 0
    let serDuration = try clock.measure {
        for _ in 0..<iterations {
            let decoded = try swiftSerDecoder.deserialize([Std].self, from: bytes.span.bytes)
            serSink &+= stdSum(decoded)
        }
    }

    var zcArrSink = 0
    let zcArrDuration = try clock.measure {
        for _ in 0..<iterations {
            let s = try fastDecoder.withDecoded(JSONViewArray<ZC>.self, from: bytes.span.bytes) { zcArraySum($0) }
            zcArrSink &+= s
        }
    }

    var streamSink = 0
    let streamDuration = try clock.measure {
        for _ in 0..<iterations {
            var count = 0
            var first = 0
            var last = 0
            try fastDecoder.forEachElement(of: elemType, from: bytes.span.bytes) { elem in
                if count == 0 { first = firstVal(elem) }
                last = lastVal(elem)
                count &+= 1
            }
            streamSink &+= (count &+ first &+ last)
        }
    }

    precondition(serSink == zcArrSink && serSink == streamSink)

    let serMs = durationMs(serDuration)
    let zcArrMs = durationMs(zcArrDuration)
    let streamMs = durationMs(streamDuration)

    let totalMB = Double(data.count * iterations) / (1024.0 * 1024.0)
    let serMBs = totalMB / (serMs / 1000.0)
    let zcArrMBs = totalMB / (zcArrMs / 1000.0)
    let streamMBs = totalMB / (streamMs / 1000.0)

    let sizeKB = formatDouble(Double(data.count) / 1024.0, decimals: 2)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB) KB", width: 9),
        pad("\(iterations)", width: 7),
        pad("\(formatDouble(serMs))ms (\(formatDouble(serMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(zcArrMs))ms (\(formatDouble(zcArrMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(streamMs))ms (\(formatDouble(streamMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(serMs / zcArrMs))x", width: 10),
        "\(formatDouble(serMs / streamMs))x",
    ].joined(separator: " | ")
    print(row)
}

// MARK: - Payloads

let smallPayload = Data("""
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

let sharedPrefixPayload = Data("""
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

func makeFeedPayload(orderCount: Int, itemsPerOrder: Int) -> Data {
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

func makeLargeArrayPayload(count: Int) -> Data {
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

func makeSparsePayload(count: Int) -> Data {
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

// MARK: - Isolated Subprocess Memory Benchmark (--memory / --mem-probe)

func currentVMStats() -> (phys: UInt64, peak: UInt64) {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
        MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size
    )
    let kr = withUnsafeMutablePointer(to: &info) {
        $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
            task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
        }
    }
    precondition(kr == KERN_SUCCESS)
    return (info.phys_footprint, UInt64(max(0, info.ledger_phys_footprint_peak)))
}

func currentMallocStats() -> (sizeInUse: Int, blocksInUse: Int) {
    var stats = malloc_statistics_t()
    malloc_zone_statistics(nil, &stats)
    return (Int(stats.size_in_use), Int(stats.blocks_in_use))
}

func runMemoryProbe(workload: String, engine: String, fixturePath: String) throws {
    let data = try Data(contentsOf: URL(fileURLWithPath: fixturePath))
    let bytes = Array(data)

    var beforeVM = (phys: UInt64(0), peak: UInt64(0))
    var afterVM = (phys: UInt64(0), peak: UInt64(0))
    var beforeMalloc = (sizeInUse: 0, blocksInUse: 0)
    var afterMalloc = (sizeInUse: 0, blocksInUse: 0)
    var sink = 0

    switch (workload, engine) {
    case ("decode-large", "codable"):
        let dec = JSONDecoder()
        _ = try dec.decode([OrderItem].self, from: Data(#"[{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}]"#.utf8))
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.decode([OrderItem].self, from: data)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-large", "swiftser"):
        let dec = JSONDeserializer()
        let warm = Array(#"[{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}]"#.utf8)
        _ = try dec.deserialize([OrderItem].self, from: warm.span.bytes)
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.deserialize([OrderItem].self, from: bytes.span.bytes)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-large", "directjson-owned"):
        let dec = DirectJSONDecoder()
        let warm = Array(#"[{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}]"#.utf8)
        _ = try dec.decode([OrderItem].self, from: warm.span.bytes)
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.decode([OrderItem].self, from: bytes.span.bytes)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-large", "directjson-prescan"):
        let dec = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))
        let warm = Array(#"[{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}]"#.utf8)
        _ = try dec.decode([OrderItem].self, from: warm.span.bytes)
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.decode([OrderItem].self, from: bytes.span.bytes)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-large", "directjson-zc"):
        let dec = DirectJSONDecoder()
        let warm = Array(#"[{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}]"#.utf8)
        _ = try dec.withDecoded(JSONViewArray<ZeroCopyOrderItem>.self, from: warm.span.bytes) { $0.count }
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        try dec.withDecoded(JSONViewArray<ZeroCopyOrderItem>.self, from: bytes.span.bytes) { items in
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(items)
        }
    case ("decode-large", "directjson-stream"):
        let dec = DirectJSONDecoder()
        let warm = Array(#"[{"sku":"W","name":"W","quantity":1,"unitPrice":1.0,"discount":null}]"#.utf8)
        try dec.forEachElement(of: ZeroCopyOrderItem.self, from: warm.span.bytes) { _ in }
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        var cnt = 0
        var firstQ = 0
        var lastLen = 0
        try dec.forEachElement(of: ZeroCopyOrderItem.self, from: bytes.span.bytes) { item in
            if cnt == 0 { firstQ = item.quantity }
            cnt &+= 1
            lastLen = item.sku.count
        }
        afterVM = currentVMStats()
        afterMalloc = currentMallocStats()
        sink = cnt &+ firstQ &+ lastLen

    case ("decode-sparse", "codable"):
        let dec = JSONDecoder()
        _ = try dec.decode([SparseItem].self, from: Data(#"[{"id":1,"name":"W","price":1.0,"inStock":true}]"#.utf8))
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.decode([SparseItem].self, from: data)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-sparse", "swiftser"):
        let dec = JSONDeserializer()
        let warm = Array(#"[{"id":1,"name":"W","price":1.0,"inStock":true}]"#.utf8)
        _ = try dec.deserialize([SparseItem].self, from: warm.span.bytes)
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.deserialize([SparseItem].self, from: bytes.span.bytes)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-sparse", "directjson-owned"):
        let dec = DirectJSONDecoder()
        let warm = Array(#"[{"id":1,"name":"W","price":1.0,"inStock":true}]"#.utf8)
        _ = try dec.decode([SparseItem].self, from: warm.span.bytes)
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.decode([SparseItem].self, from: bytes.span.bytes)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-sparse", "directjson-prescan"):
        let dec = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))
        let warm = Array(#"[{"id":1,"name":"W","price":1.0,"inStock":true}]"#.utf8)
        _ = try dec.decode([SparseItem].self, from: warm.span.bytes)
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let decoded = try dec.decode([SparseItem].self, from: bytes.span.bytes)
        withExtendedLifetime(decoded) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(decoded)
        }
    case ("decode-sparse", "directjson-zc"):
        let dec = DirectJSONDecoder()
        let warm = Array(#"[{"id":1,"name":"W","price":1.0,"inStock":true}]"#.utf8)
        _ = try dec.withDecoded(JSONViewArray<ZeroCopySparseItem>.self, from: warm.span.bytes) { $0.count }
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        try dec.withDecoded(JSONViewArray<ZeroCopySparseItem>.self, from: bytes.span.bytes) { items in
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = checksum(items)
        }
    case ("decode-sparse", "directjson-stream"):
        let dec = DirectJSONDecoder()
        let warm = Array(#"[{"id":1,"name":"W","price":1.0,"inStock":true}]"#.utf8)
        try dec.forEachElement(of: ZeroCopySparseItem.self, from: warm.span.bytes) { _ in }
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        var cnt = 0
        var firstId = 0
        try dec.forEachElement(of: ZeroCopySparseItem.self, from: bytes.span.bytes) { item in
            if cnt == 0 { firstId = Int(truncatingIfNeeded: item.id) }
            cnt &+= 1
        }
        afterVM = currentVMStats()
        afterMalloc = currentMallocStats()
        sink = cnt &+ firstId

    case ("encode-large", "codable"):
        let items = try DirectJSONDecoder().decode([OrderItem].self, from: bytes.span.bytes)
        let enc = JSONEncoder()
        _ = try enc.encode([items[0]])
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let out = try enc.encode(items)
        withExtendedLifetime(out) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = out.count
        }
    case ("encode-large", "swiftser"):
        let items = try DirectJSONDecoder().decode([OrderItem].self, from: bytes.span.bytes)
        let enc = JSONSerializer()
        _ = try enc.serialize([items[0]])
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let out = try enc.serialize(items)
        withExtendedLifetime(out) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = out.count
        }
    case ("encode-large", "directjson"):
        let items = try DirectJSONDecoder().decode([OrderItem].self, from: bytes.span.bytes)
        let enc = DirectJSONEncoder()
        _ = try enc.encode([items[0]])
        beforeVM = currentVMStats()
        beforeMalloc = currentMallocStats()
        let out = try enc.encode(items)
        withExtendedLifetime(out) {
            afterVM = currentVMStats()
            afterMalloc = currentMallocStats()
            sink = out.count
        }

    default:
        fatalError("Unknown mem-probe target: \(workload) / \(engine)")
    }

    let peakDelta = afterVM.peak > beforeVM.peak ? Int(afterVM.peak &- beforeVM.peak) : 0
    let retainedPhys = afterVM.phys > beforeVM.phys ? Int(afterVM.phys &- beforeVM.phys) : 0
    let retainedMalloc = max(0, afterMalloc.sizeInUse - beforeMalloc.sizeInUse)
    let blocksDelta = max(0, afterMalloc.blocksInUse - beforeMalloc.blocksInUse)
    print("\(peakDelta) \(retainedPhys) \(retainedMalloc) \(blocksDelta) \(sink)")
}

struct MemSample {
    let peakDelta: Int
    let retainedPhys: Int
    let retainedMalloc: Int
    let blocksDelta: Int
    let sink: Int
}

func runSubprocessProbe(binary: String, workload: String, engine: String, fixturePath: String) throws -> MemSample {
    var samples: [MemSample] = []
    for _ in 0..<3 {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: binary)
        proc.arguments = ["--mem-probe", workload, engine, fixturePath]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        try proc.run()
        proc.waitUntilExit()
        let raw = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard proc.terminationStatus == 0 else {
            fatalError("mem-probe failed (\(workload)/\(engine)): \(raw)")
        }
        let parts = raw.split(separator: " ")
        guard parts.count == 5,
              let peak = Int(parts[0]),
              let retP = Int(parts[1]),
              let retM = Int(parts[2]),
              let blk = Int(parts[3]),
              let sink = Int(parts[4])
        else {
            fatalError("Malformed mem-probe output (\(workload)/\(engine)): \(raw)")
        }
        samples.append(MemSample(peakDelta: peak, retainedPhys: retP, retainedMalloc: retM, blocksDelta: blk, sink: sink))
    }
    let sortedPeak = samples.map(\.peakDelta).sorted()
    let sortedPhys = samples.map(\.retainedPhys).sorted()
    let sortedMalloc = samples.map(\.retainedMalloc).sorted()
    let sortedBlocks = samples.map(\.blocksDelta).sorted()
    return MemSample(
        peakDelta: sortedPeak[1],
        retainedPhys: sortedPhys[1],
        retainedMalloc: sortedMalloc[1],
        blocksDelta: sortedBlocks[1],
        sink: samples[0].sink
    )
}

func runMemoryBenchmarkSuite() throws {
    let binary = CommandLine.arguments[0]
    let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("directjson-mem-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmpDir) }

    let large50k = makeLargeArrayPayload(count: 50_000)
    let sparse15k = makeSparsePayload(count: 15_000)
    let largePath = tmpDir.appendingPathComponent("large50k.json").path
    let sparsePath = tmpDir.appendingPathComponent("sparse15k.json").path
    try large50k.write(to: URL(fileURLWithPath: largePath))
    try sparse15k.write(to: URL(fileURLWithPath: sparsePath))

    func printSection(_ title: String, workload: String, sizeBytes: Int, path: String, rows: [(label: String, engine: String)]) throws {
        print("")
        print("\(title) (JSON Size: \(formatBytes(sizeBytes)), Median of 3 Isolated Processes)")
        print(String(repeating: "-", count: 108))
        print([
            pad("Engine", width: 32),
            pad("Peak Phys Delta", width: 17),
            pad("Retained Phys", width: 16),
            pad("Retained Malloc", width: 17),
            pad("Live Blocks", width: 14),
        ].joined(separator: " | "))
        print(String(repeating: "-", count: 108))

        var baselineSink: Int?
        for (label, engine) in rows {
            let s = try runSubprocessProbe(binary: binary, workload: workload, engine: engine, fixturePath: path)
            if let b = baselineSink {
                precondition(s.sink == b || workload == "encode-large", "Checksum mismatch on \(workload)/\(engine): \(s.sink) != \(b)")
            } else {
                baselineSink = s.sink
            }
            print([
                pad(label, width: 32),
                pad(formatBytes(s.peakDelta), width: 17),
                pad(formatBytes(s.retainedPhys), width: 16),
                pad(formatBytes(s.retainedMalloc), width: 17),
                pad("\(s.blocksDelta)", width: 14),
            ].joined(separator: " | "))
        }
        print(String(repeating: "-", count: 108))
    }

    let decodeEngines: [(String, String)] = [
        ("Codable (JSONDecoder)", "codable"),
        ("swift-serialization", "swiftser"),
        ("DirectJSON (Owned, adaptive)", "directjson-owned"),
        ("DirectJSON (Owned, exactPrescan)", "directjson-prescan"),
        ("DirectJSON (ZC View, withDecoded)", "directjson-zc"),
        ("DirectJSON (Stream, forEachElement)", "directjson-stream"),
    ]

    try printSection("Decode Memory: Large Array (50k items)", workload: "decode-large", sizeBytes: large50k.count, path: largePath, rows: decodeEngines)
    try printSection("Decode Memory: Sparse Projection (15k items)", workload: "decode-sparse", sizeBytes: sparse15k.count, path: sparsePath, rows: decodeEngines)

    try printSection(
        "Encode Memory: Large Array (50k items -> Data/[UInt8])",
        workload: "encode-large",
        sizeBytes: large50k.count,
        path: largePath,
        rows: [
            ("Codable (JSONEncoder)", "codable"),
            ("swift-serialization", "swiftser"),
            ("DirectJSON (encode -> Data)", "directjson"),
        ]
    )
}

if let probeIdx = CommandLine.arguments.firstIndex(of: "--mem-probe"),
   probeIdx + 3 < CommandLine.arguments.count
{
    try runMemoryProbe(
        workload: CommandLine.arguments[probeIdx + 1],
        engine: CommandLine.arguments[probeIdx + 2],
        fixturePath: CommandLine.arguments[probeIdx + 3]
    )
    exit(0)
}

if CommandLine.arguments.contains("--memory") {
    try runMemoryBenchmarkSuite()
    exit(0)
}

let mediumFeedPayload = makeFeedPayload(orderCount: 25, itemsPerOrder: 5)
let largeArrayPayload = makeLargeArrayPayload(count: 5_000)
let sparsePayload = makeSparsePayload(count: 1_500)

if let flagIdx = CommandLine.arguments.firstIndex(of: "--dump-fixtures"),
   flagIdx + 1 < CommandLine.arguments.count
{
    let outDir = URL(fileURLWithPath: CommandLine.arguments[flagIdx + 1])
    try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
    try smallPayload.write(to: outDir.appendingPathComponent("small.json"))
    try sharedPrefixPayload.write(to: outDir.appendingPathComponent("shared_prefix.json"))
    try mediumFeedPayload.write(to: outDir.appendingPathComponent("medium_feed.json"))
    try largeArrayPayload.write(to: outDir.appendingPathComponent("large_array.json"))
    try sparsePayload.write(to: outDir.appendingPathComponent("sparse.json"))
    print("Dumped 5 JSON fixtures to \(outDir.path)")
    exit(0)
}

print("Foundation.JSONDecoder vs swift-serialization (JSONDeserializer) vs DirectJSON (Release Mode)")
print(String(repeating: "-", count: 136))
let header = [
    pad("Benchmark", width: 24),
    pad("Size", width: 9),
    pad("Iters", width: 7),
    pad("Foundation", width: 20),
    pad("swift-serialization", width: 20),
    pad("DirectJSON", width: 20),
    pad("vs Found", width: 10),
    "vs SwiftSer",
].joined(separator: " | ")
print(header)
print(String(repeating: "-", count: 136))

try runBenchmark(name: "Small Struct", data: smallPayload, iterations: 100_000, type: UserProfile.self, sum: checksum)
try runBenchmark(name: "Shared-Prefix (16 keys)", data: sharedPrefixPayload, iterations: 50_000, type: SharedPrefixMetrics.self, sum: checksum)
try runBenchmark(name: "Medium Nested Feed", data: mediumFeedPayload, iterations: 3_000, type: FeedResponse.self, sum: checksum)
try runBenchmark(name: "Large Array (5k items)", data: largeArrayPayload, iterations: 150, type: [OrderItem].self, sum: checksum)
try runBenchmark(name: "Sparse Projection (1.5k)", data: sparsePayload, iterations: 150, type: [SparseItem].self, sum: checksum)
print(String(repeating: "-", count: 136))

print("")
print("Zero-Copy DirectJSON (JSONStringSlice + withDecoded) vs String-Backed DirectJSON & swift-serialization (Release Mode)")
print(String(repeating: "-", count: 136))
let zcHeader = [
    pad("Benchmark", width: 24),
    pad("Size", width: 9),
    pad("Iters", width: 7),
    pad("swift-serialization", width: 20),
    pad("DirectJSON (String)", width: 20),
    pad("DirectJSON (ZeroCopy)", width: 20),
    pad("vs SwiftSer", width: 10),
    "vs FastStr",
].joined(separator: " | ")
print(zcHeader)
print(String(repeating: "-", count: 136))

try runZeroCopyBenchmark(
    name: "Medium Nested Feed",
    data: mediumFeedPayload,
    iterations: 3_000,
    stdType: FeedResponse.self,
    zcType: ZeroCopyFeedResponse.self,
    stdSum: checksum,
    zcSum: checksum
) { std, zc in
    let zcFirstName = zc.orders.count > 0 && zc.orders[0].items.count > 0 ? try zc.orders[0].items[0].name.toString() : nil
    return try std.requestId == zc.requestId.toString()
        && std.orders.count == zc.orders.count
        && std.orders.first?.items.first?.name == zcFirstName
}

try runZeroCopyBenchmark(
    name: "Large Array (5k items)",
    data: largeArrayPayload,
    iterations: 150,
    stdType: [OrderItem].self,
    zcType: JSONViewArray<ZeroCopyOrderItem>.self,
    stdSum: checksum,
    zcSum: checksum
) { std, zc in
    try std.count == zc.count
        && (zc.count == 0 || std.first?.name == (try zc[0].name.toString()))
        && (zc.count == 0 || std.last?.sku == (try zc[zc.count - 1].sku.toString()))
}

try runZeroCopyBenchmark(
    name: "Sparse Projection (1.5k)",
    data: sparsePayload,
    iterations: 150,
    stdType: [SparseItem].self,
    zcType: JSONViewArray<ZeroCopySparseItem>.self,
    stdSum: checksum,
    zcSum: checksum
) { std, zc in
    try std.count == zc.count
        && (zc.count == 0 || std.first?.name == (try zc[0].name.toString()))
        && (zc.count == 0 || std.last?.id == zc[zc.count - 1].id)
}
print(String(repeating: "-", count: 136))

print("")
print("Streaming Zero-Copy (forEachElement) vs Array Zero-Copy & swift-serialization (Release Mode)")
print(String(repeating: "-", count: 136))
let streamHeader = [
    pad("Benchmark", width: 24),
    pad("Size", width: 9),
    pad("Iters", width: 7),
    pad("swift-serialization", width: 20),
    pad("DirectJSON (ZC Array)", width: 20),
    pad("DirectJSON (Stream)", width: 20),
    pad("Arr/Ser", width: 10),
    "Stream/Ser",
].joined(separator: " | ")
print(streamHeader)
print(String(repeating: "-", count: 136))

try runStreamingBenchmark(
    name: "Large Array (5k items)",
    data: largeArrayPayload,
    iterations: 150,
    stdType: [OrderItem].self,
    elemType: ZeroCopyOrderItem.self,
    stdSum: checksum,
    zcArraySum: checksum,
    firstVal: { $0.quantity },
    lastVal: { $0.sku.count }
) { std, zc in
    try std.count == zc.count
        && (zc.count == 0 || std.first?.name == (try zc[0].name.toString()))
        && (zc.count == 0 || std.last?.sku == (try zc[zc.count - 1].sku.toString()))
}

try runStreamingBenchmark(
    name: "Sparse Projection (1.5k)",
    data: sparsePayload,
    iterations: 150,
    stdType: [SparseItem].self,
    elemType: ZeroCopySparseItem.self,
    stdSum: checksum,
    zcArraySum: checksum,
    firstVal: { Int(truncatingIfNeeded: $0.id) },
    lastVal: { _ in 0 }
) { std, zc in
    try std.count == zc.count
        && (zc.count == 0 || std.first?.name == (try zc[0].name.toString()))
        && (zc.count == 0 || std.last?.id == zc[zc.count - 1].id)
}
print(String(repeating: "-", count: 136))

func runEncodeBenchmark<T: Encodable & CommonSerializable & DirectJSONEncodable & DirectJSONDecodable & Equatable>(
    name: String,
    value: T,
    iterations: Int
) throws {
    let foundationEncoder = JSONEncoder()
    let swiftSerializer = JSONSerializer()
    let fastEncoder = DirectJSONEncoder()
    let fastDecoder = DirectJSONDecoder()

    let fData = try foundationEncoder.encode(value)
    let serOut = try swiftSerializer.serialize(value)
    let serCount = serOut.count
    let fastData = try fastEncoder.encode(value)
    guard try fastDecoder.decode(T.self, from: serOut.bytes) == value,
          try fastDecoder.decode(T.self, from: fastData) == value
    else {
        fatalError("Encode parity mismatch in \(name)")
    }

    let warmupCount = max(3, min(50, iterations / 20))
    for _ in 0..<warmupCount {
        _ = try foundationEncoder.encode(value)
        _ = try swiftSerializer.serialize(value)
        _ = try fastEncoder.encode(value)
    }

    let clock = ContinuousClock()

    var fSink = 0
    let fDuration = try clock.measure {
        for _ in 0..<iterations {
            let d = try foundationEncoder.encode(value)
            fSink &+= d.count
        }
    }

    var serSink = 0
    let serDuration = try clock.measure {
        for _ in 0..<iterations {
            let b = try swiftSerializer.serialize(value)
            serSink &+= b.count
        }
    }

    var fastSink = 0
    let fastDuration = try clock.measure {
        for _ in 0..<iterations {
            let d = try fastEncoder.encode(value)
            fastSink &+= d.count
        }
    }

    precondition(fSink > 0 && serSink > 0 && fastSink > 0)

    let fMs = durationMs(fDuration)
    let serMs = durationMs(serDuration)
    let fastMs = durationMs(fastDuration)

    let fTotalMB = Double(fData.count * iterations) / (1024.0 * 1024.0)
    let serTotalMB = Double(serCount * iterations) / (1024.0 * 1024.0)
    let fastTotalMB = Double(fastData.count * iterations) / (1024.0 * 1024.0)

    let fMBs = fTotalMB / (fMs / 1000.0)
    let serMBs = serTotalMB / (serMs / 1000.0)
    let fastMBs = fastTotalMB / (fastMs / 1000.0)

    let sizeKB = formatDouble(Double(fastData.count) / 1024.0, decimals: 2)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB) KB", width: 9),
        pad("\(iterations)", width: 7),
        pad("\(formatDouble(fMs))ms (\(formatDouble(fMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(serMs))ms (\(formatDouble(serMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(fastMs))ms (\(formatDouble(fastMBs, decimals: 0))MB/s)", width: 20),
        pad("\(formatDouble(fMs / fastMs))x", width: 10),
        "\(formatDouble(serMs / fastMs))x",
    ].joined(separator: " | ")
    print(row)
}

func runDirectJSONEncodeModes<T: DirectJSONEncodable>(
    name: String,
    value: T,
    iterations: Int
) throws {
    let encoder = DirectJSONEncoder()
    let sample = try encoder.encodeToBytes(value)
    var reusable: [UInt8] = []

    let warmup = max(3, min(50, iterations / 20))
    for _ in 0..<warmup {
        _ = try encoder.encode(value)
        _ = try encoder.encodeToBytes(value)
        try encoder.encode(value, into: &reusable)
        _ = try encoder.withEncodedSpan(value) { $0.count }
    }

    let clock = ContinuousClock()

    var sData = 0
    let dData = try clock.measure {
        for _ in 0..<iterations {
            sData &+= try encoder.encode(value).count
        }
    }

    var sBytes = 0
    let dBytes = try clock.measure {
        for _ in 0..<iterations {
            sBytes &+= try encoder.encodeToBytes(value).count
        }
    }

    var sReuse = 0
    let dReuse = try clock.measure {
        for _ in 0..<iterations {
            try encoder.encode(value, into: &reusable)
            sReuse &+= reusable.count
        }
    }

    var sSpan = 0
    let dSpan = try clock.measure {
        for _ in 0..<iterations {
            sSpan &+= try encoder.withEncodedSpan(value) { $0.count }
        }
    }

    precondition(sData == sBytes && sData == sReuse && sData == sSpan)

    let totalMB = Double(sample.count * iterations) / (1024.0 * 1024.0)
    func fmt(_ d: Duration) -> String {
        let ms = durationMs(d)
        let mbs = totalMB / (ms / 1000.0)
        return pad("\(formatDouble(ms))ms (\(formatDouble(mbs, decimals: 0))MB/s)", width: 20)
    }

    let sizeKB = formatDouble(Double(sample.count) / 1024.0, decimals: 2)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB) KB", width: 9),
        pad("\(iterations)", width: 7),
        fmt(dData),
        fmt(dBytes),
        fmt(dReuse),
        fmt(dSpan),
    ].joined(separator: " | ")
    print(row)
}

print("")
print("Sparse Projection: Strict Skip vs SIMD Bitmask FastSkip (1.5k items, Release Mode)")
print(String(repeating: "-", count: 100))
do {
    let bytes = Array(sparsePayload)
    let strictDec = DirectJSONDecoder(configuration: .init(fastSkipUnknownValues: false))
    let simdDec = DirectJSONDecoder(configuration: .init(fastSkipUnknownValues: true))
    let iters = 150
    let totalMB = Double(sparsePayload.count * iters) / (1024.0 * 1024.0)
    let clock = ContinuousClock()

    var s1 = 0
    let d1 = try clock.measure {
        for _ in 0..<iters {
            var count = 0
            try strictDec.forEachElement(of: ZeroCopySparseItem.self, from: bytes.span.bytes) { elem in
                if count == 0 { s1 &+= Int(truncatingIfNeeded: elem.id) }
                count &+= 1
            }
            s1 &+= count
        }
    }

    var s2 = 0
    let d2 = try clock.measure {
        for _ in 0..<iters {
            var count = 0
            try simdDec.forEachElement(of: ZeroCopySparseItem.self, from: bytes.span.bytes) { elem in
                if count == 0 { s2 &+= Int(truncatingIfNeeded: elem.id) }
                count &+= 1
            }
            s2 &+= count
        }
    }

    precondition(s1 == s2)
    let ms1 = durationMs(d1)
    let ms2 = durationMs(d2)
    let mbs1 = totalMB / (ms1 / 1000.0)
    let mbs2 = totalMB / (ms2 / 1000.0)
    print("Strict Skip (Stream)     : \(formatDouble(ms1))ms (\(formatDouble(mbs1, decimals: 0))MB/s)")
    print("SIMD FastSkip (Stream)   : \(formatDouble(ms2))ms (\(formatDouble(mbs2, decimals: 0))MB/s) | Speedup: \(formatDouble(ms1 / ms2))x")
}
print(String(repeating: "-", count: 100))

print("")
print("Foundation.JSONEncoder vs swift-serialization (JSONSerializer) vs DirectJSONEncoder (Release Mode)")
print(String(repeating: "-", count: 136))
print(header)
print(String(repeating: "-", count: 136))

let benchDecoder = DirectJSONDecoder()
let smallObj = try benchDecoder.decode(UserProfile.self, from: smallPayload)
let sharedObj = try benchDecoder.decode(SharedPrefixMetrics.self, from: sharedPrefixPayload)
let feedObj = try benchDecoder.decode(FeedResponse.self, from: mediumFeedPayload)
let largeArrObj = try benchDecoder.decode([OrderItem].self, from: largeArrayPayload)

try runEncodeBenchmark(name: "Small Struct", value: smallObj, iterations: 100_000)
try runEncodeBenchmark(name: "Shared-Prefix (16 keys)", value: sharedObj, iterations: 50_000)
try runEncodeBenchmark(name: "Medium Nested Feed", value: feedObj, iterations: 3_000)
try runEncodeBenchmark(name: "Large Array (5k items)", value: largeArrObj, iterations: 150)
print(String(repeating: "-", count: 136))

print("")
print("DirectJSONEncoder Output Modes (Data vs [UInt8] vs Reusable [UInt8] vs Span<UInt8>, Release Mode)")
print(String(repeating: "-", count: 136))
let modeHeader = [
    pad("Benchmark", width: 24),
    pad("Size", width: 9),
    pad("Iters", width: 7),
    pad("encode -> Data", width: 20),
    pad("encodeToBytes", width: 20),
    pad("encode(into:buf)", width: 20),
    pad("withEncodedSpan", width: 20),
].joined(separator: " | ")
print(modeHeader)
print(String(repeating: "-", count: 136))
try runDirectJSONEncodeModes(name: "Small Struct", value: smallObj, iterations: 100_000)
try runDirectJSONEncodeModes(name: "Shared-Prefix (16 keys)", value: sharedObj, iterations: 50_000)
try runDirectJSONEncodeModes(name: "Medium Nested Feed", value: feedObj, iterations: 3_000)
try runDirectJSONEncodeModes(name: "Large Array (5k items)", value: largeArrObj, iterations: 150)
print(String(repeating: "-", count: 136))

// MARK: - Array Allocation Strategy A/B Comparison

func runArrayStrategyCompare<T: DirectJSONDecodable>(
    name: String,
    data: Data,
    iterations: Int,
    elementStride: Int,
    type: T.Type,
    metrics: (T) -> (checksum: Int, capacity: Int, count: Int)
) throws {
    let bytes = Array(data)
    let decA = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .adaptive))
    let decP = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))

    let sA = metrics(try decA.decode(type, from: bytes.span.bytes))
    let sP = metrics(try decP.decode(type, from: bytes.span.bytes))
    precondition(sA.checksum == sP.checksum && sA.count == sP.count)

    let warmup = max(3, min(30, iterations / 10))
    for _ in 0..<warmup {
        _ = try decA.decode(type, from: bytes.span.bytes)
        _ = try decP.decode(type, from: bytes.span.bytes)
    }

    let clock = ContinuousClock()
    var cA = 0
    let dA = try clock.measure {
        for _ in 0..<iterations { cA &+= metrics(try decA.decode(type, from: bytes.span.bytes)).checksum }
    }
    var cP = 0
    let dP = try clock.measure {
        for _ in 0..<iterations { cP &+= metrics(try decP.decode(type, from: bytes.span.bytes)).checksum }
    }
    precondition(cA == cP)

    let totalMB = Double(data.count * iterations) / (1024.0 * 1024.0)
    func fmt(_ d: Duration, _ cap: Int, _ cnt: Int) -> String {
        let ms = durationMs(d)
        let mbs = totalMB / (ms / 1000.0)
        return pad("\(formatDouble(mbs, decimals: 0))MB/s · \(formatBytes(cap * elementStride)) (\(cap)/\(cnt))", width: 34)
    }
    let sizeKB = formatDouble(Double(data.count) / 1024.0, decimals: 1)
    let minBuf = formatBytes(sP.count * elementStride)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB)KB", width: 8),
        pad(minBuf, width: 9),
        fmt(dA, sA.capacity, sA.count),
        fmt(dP, sP.capacity, sP.count),
    ].joined(separator: " | ")
    print(row)
}

func runArrayStrategyZCCompare<T: DirectJSONViewDecodable & ~Escapable & BitwiseCopyable>(
    name: String,
    data: Data,
    iterations: Int,
    type: JSONViewArray<T>.Type,
    sumElem: (borrowing T) -> Int
) throws {
    let bytes = Array(data)
    let decA = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .adaptive))
    let decP = DirectJSONDecoder(configuration: .init(arrayAllocationStrategy: .exactPrescan))

    func measureOne(_ dec: DirectJSONDecoder) throws -> (cap: Int, cnt: Int, d: Duration, sink: Int) {
        var cap = 0
        var cnt = 0
        try dec.withDecoded(type, from: bytes.span.bytes) { arr in
            cap = arr.capacity
            cnt = arr.count
        }
        let warmup = max(3, min(30, iterations / 10))
        for _ in 0..<warmup {
            _ = try dec.withDecoded(type, from: bytes.span.bytes) { $0.count }
        }
        var sink = 0
        let d = try ContinuousClock().measure {
            for _ in 0..<iterations {
                try dec.withDecoded(type, from: bytes.span.bytes) { arr in
                    sink &+= arr.count &+ (arr.count > 0 ? sumElem(arr[0]) : 0)
                }
            }
        }
        return (cap, cnt, d, sink)
    }

    let rA = try measureOne(decA)
    let rP = try measureOne(decP)
    precondition(rA.sink == rP.sink)

    let elementStride = MemoryLayout<T>.stride
    let totalMB = Double(data.count * iterations) / (1024.0 * 1024.0)
    func fmt(_ r: (cap: Int, cnt: Int, d: Duration, sink: Int)) -> String {
        let ms = durationMs(r.d)
        let mbs = totalMB / (ms / 1000.0)
        return pad("\(formatDouble(mbs, decimals: 0))MB/s · \(formatBytes(r.cap * elementStride)) (\(r.cap)/\(r.cnt))", width: 34)
    }
    let sizeKB = formatDouble(Double(data.count) / 1024.0, decimals: 1)
    let minBuf = formatBytes(rP.cnt * elementStride)
    let row = [
        pad(name, width: 24),
        pad("\(sizeKB)KB", width: 8),
        pad(minBuf, width: 9),
        fmt(rA),
        fmt(rP),
    ].joined(separator: " | ")
    print(row)
}

let denseIntsPayload: Data = {
    let arr = (0..<100_000).map { $0 }
    return try! DirectJSONEncoder().encode(arr)
}()
let skewed1MBPayload = Data(#"["ok","\#(String(repeating: "x", count: 1_000_000))"]"#.utf8)
let skewed50KBPayload: Data = {
    var items = [String(repeating: "B", count: 50_000)]
    for i in 0..<5_000 { items.append("s\(i)") }
    return try! DirectJSONEncoder().encode(items)
}()

print("")
print("Array Allocation Strategy Comparison: adaptive vs exactPrescan [MB/s · BufMem (cap/len)]")
print(String(repeating: "-", count: 125))
let arrHeader = [
    pad("Workload", width: 24),
    pad("Size", width: 8),
    pad("MinBuf", width: 9),
    pad("adaptive (1st-elem)", width: 34),
    pad("exactPrescan (SIMD)", width: 34),
].joined(separator: " | ")
print(arrHeader)
print(String(repeating: "-", count: 125))

try runArrayStrategyCompare(name: "Large Array 5k (Owned)", data: largeArrayPayload, iterations: 150, elementStride: MemoryLayout<OrderItem>.stride, type: [OrderItem].self) {
    ($0.count &+ $0[0].quantity, $0.capacity, $0.count)
}
try runArrayStrategyZCCompare(name: "Large Array 5k (ZC)", data: largeArrayPayload, iterations: 150, type: JSONViewArray<ZeroCopyOrderItem>.self) {
    $0.quantity
}
try runArrayStrategyCompare(name: "Sparse Proj 1.5k (Owned)", data: sparsePayload, iterations: 150, elementStride: MemoryLayout<SparseItem>.stride, type: [SparseItem].self) {
    ($0.count &+ Int(truncatingIfNeeded: $0[0].id), $0.capacity, $0.count)
}
try runArrayStrategyZCCompare(name: "Sparse Proj 1.5k (ZC)", data: sparsePayload, iterations: 150, type: JSONViewArray<ZeroCopySparseItem>.self) {
    Int(truncatingIfNeeded: $0.id)
}
try runArrayStrategyCompare(name: "Medium Feed (Nested)", data: mediumFeedPayload, iterations: 3_000, elementStride: MemoryLayout<OrderRecord>.stride, type: FeedResponse.self) {
    ($0.orders.count, $0.orders.capacity, $0.orders.count)
}
try runArrayStrategyCompare(name: "Dense Ints (100k)", data: denseIntsPayload, iterations: 150, elementStride: MemoryLayout<Int>.stride, type: [Int].self) {
    ($0.count &+ $0[0], $0.capacity, $0.count)
}
try runArrayStrategyCompare(name: "Adversarial [1, 1MB]", data: skewed1MBPayload, iterations: 300, elementStride: MemoryLayout<String>.stride, type: [String].self) {
    ($0.count, $0.capacity, $0.count)
}
try runArrayStrategyCompare(name: "Adversarial [50KB, 5k]", data: skewed50KBPayload, iterations: 500, elementStride: MemoryLayout<String>.stride, type: [String].self) {
    ($0.count, $0.capacity, $0.count)
}
print(String(repeating: "-", count: 125))

// MARK: - Pretty-Printed, Out-of-Order & String Interning Benchmarks

@DirectJSON
@CommonDeserializable
struct InternedLogItem: Codable, Equatable {
    let eventId: Int64
    let serviceName: String
    let regionEndpoint: String
    let statusMessage: String
}

let prettyMediumFeedPayload: Data = {
    let fEnc = JSONEncoder()
    fEnc.outputFormatting = [.prettyPrinted]
    let obj = try! DirectJSONDecoder().decode(FeedResponse.self, from: mediumFeedPayload)
    return try! fEnc.encode(obj)
}()

let reversedMediumFeedPayload: Data = {
    var json = #"{"orders":["#
    let parsed = try! DirectJSONDecoder().decode(FeedResponse.self, from: mediumFeedPayload)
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

let repeatedStringsPayload: Data = {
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

print("")
print("Pretty-Printed & Out-of-Order Decode (Release Mode)")
print(String(repeating: "-", count: 136))
print(header)
print(String(repeating: "-", count: 136))
try runBenchmark(name: "Pretty Medium Feed", data: prettyMediumFeedPayload, iterations: 1_500, type: FeedResponse.self, sum: checksum)
try runBenchmark(name: "Out-of-Order Feed", data: reversedMediumFeedPayload, iterations: 3_000, type: FeedResponse.self, sum: checksum)
print(String(repeating: "-", count: 136))

do {
    let bytes = Array(repeatedStringsPayload)
    let decNoIntern = DirectJSONDecoder(configuration: .init(stringInterning: false))
    let decIntern = DirectJSONDecoder(configuration: .init(stringInterning: true))
    let expected = try decNoIntern.decode([InternedLogItem].self, from: bytes.span.bytes)
    let actualIntern = try decIntern.decode([InternedLogItem].self, from: bytes.span.bytes)
    precondition(actualIntern == expected)

    for _ in 0..<10 {
        _ = try decNoIntern.decode([InternedLogItem].self, from: bytes.span.bytes)
        _ = try decIntern.decode([InternedLogItem].self, from: bytes.span.bytes)
    }

    let iters = 150
    let clock = ContinuousClock()
    var s0 = 0
    let d0 = try clock.measure {
        for _ in 0..<iters {
            let items = try decNoIntern.decode([InternedLogItem].self, from: bytes.span.bytes)
            s0 &+= items.count &+ items[0].serviceName.count
        }
    }
    var s1 = 0
    let d1 = try clock.measure {
        for _ in 0..<iters {
            let items = try decIntern.decode([InternedLogItem].self, from: bytes.span.bytes)
            s1 &+= items.count &+ items[0].serviceName.count
        }
    }
    precondition(s0 == s1)

    let totalMB = Double(repeatedStringsPayload.count * iters) / (1024.0 * 1024.0)
    let m0 = durationMs(d0)
    let m1 = durationMs(d1)
    let mb0 = totalMB / (m0 / 1000.0)
    let mb1 = totalMB / (m1 / 1000.0)
    print("")
    print("Repeated-String Decode (5k logs, \(formatDouble(Double(repeatedStringsPayload.count) / 1024.0, decimals: 1)) KB, Release Mode)")
    print(String(repeating: "-", count: 100))
    print("stringInterning = false  : \(formatDouble(m0))ms (\(formatDouble(mb0, decimals: 0))MB/s)")
    print("stringInterning = true   : \(formatDouble(m1))ms (\(formatDouble(mb1, decimals: 0))MB/s) | Speedup: \(formatDouble(m0 / m1))x")
    print(String(repeating: "-", count: 100))
}

try runYYJSONBenchmarkSuite(
    smallData: smallPayload,
    sharedData: sharedPrefixPayload,
    feedData: mediumFeedPayload,
    largeData: largeArrayPayload,
    sparseData: sparsePayload,
    prettyFeedData: prettyMediumFeedPayload,
    reversedFeedData: reversedMediumFeedPayload
)
