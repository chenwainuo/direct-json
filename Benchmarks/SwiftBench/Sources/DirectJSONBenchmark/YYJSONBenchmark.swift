import DirectJSON
import Foundation
import yyjson

// MARK: - yyjson Helpers (Fastest Idiomatic yyjson_obj_iter_getn + Swift 6.4 UTF8Span)

@inline(__always)
private func yyString(_ val: UnsafeMutablePointer<yyjson_val>?) -> String {
    guard let val else { fatalError("Missing expected string value in yyjson DOM") }
    let ptr = unsafe_yyjson_get_str(val)!
    let len = unsafe_yyjson_get_len(val)
    if len == 0 { return "" }
    return ptr.withMemoryRebound(to: UInt8.self, capacity: len) { u8 in
        String(copying: UTF8Span(unchecked: Span<UInt8>(_unsafeStart: u8, count: len)))
    }
}

@inline(__always)
private func yyOptString(_ val: UnsafeMutablePointer<yyjson_val>?) -> String? {
    guard let val, !yyjson_is_null(val) else { return nil }
    return yyString(val)
}

@inline(__always)
private func yyOptDouble(_ val: UnsafeMutablePointer<yyjson_val>?) -> Double? {
    guard let val, !yyjson_is_null(val) else { return nil }
    return yyjson_get_num(val)
}

@inline(__always)
private func yyWithReadDoc<R>(_ bytes: [UInt8], _ body: (UnsafeMutablePointer<yyjson_doc>) -> R)
    -> R
{
    bytes.withUnsafeBufferPointer { buf in
        let doc = buf.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buf.count) {
            yyjson_read($0, buf.count, 0)!
        }
        defer { yyjson_doc_free(doc) }
        return body(doc)
    }
}

// MARK: - yyjson -> Owned Swift Struct Decoders

private func yyDecodeUserProfile(_ bytes: [UInt8]) -> UserProfile {
    yyWithReadDoc(bytes) { doc in
        var it = yyjson_obj_iter_with(yyjson_doc_get_root(doc))
        return UserProfile(
            id: yyjson_get_sint(yyjson_obj_iter_getn(&it, "id", 2)),
            username: yyString(yyjson_obj_iter_getn(&it, "username", 8)),
            displayName: yyString(yyjson_obj_iter_getn(&it, "displayName", 11)),
            email: yyOptString(yyjson_obj_iter_getn(&it, "email", 5)),
            followers: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "followers", 9))),
            following: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "following", 9))),
            score: yyjson_get_num(yyjson_obj_iter_getn(&it, "score", 5)),
            isVerified: yyjson_get_bool(yyjson_obj_iter_getn(&it, "isVerified", 10))
        )
    }
}

private func yyDecodeSharedPrefix(_ bytes: [UInt8]) -> SharedPrefixMetrics {
    yyWithReadDoc(bytes) { doc in
        var it = yyjson_obj_iter_with(yyjson_doc_get_root(doc))
        return SharedPrefixMetrics(
            user_profile_id: yyjson_get_sint(yyjson_obj_iter_getn(&it, "user_profile_id", 15)),
            user_profile_lv: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "user_profile_lv", 15))),
            user_profile_xp: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "user_profile_xp", 15))),
            user_created_at: yyjson_get_sint(yyjson_obj_iter_getn(&it, "user_created_at", 15)),
            user_updated_at: yyjson_get_sint(yyjson_obj_iter_getn(&it, "user_updated_at", 15)),
            user_deleted_at: yyjson_get_sint(yyjson_obj_iter_getn(&it, "user_deleted_at", 15)),
            user_session_id: yyString(yyjson_obj_iter_getn(&it, "user_session_id", 15)),
            user_country_cd: yyString(yyjson_obj_iter_getn(&it, "user_country_cd", 15)),
            metric_value_p50: yyjson_get_num(yyjson_obj_iter_getn(&it, "metric_value_p50", 16)),
            metric_value_p90: yyjson_get_num(yyjson_obj_iter_getn(&it, "metric_value_p90", 16)),
            metric_value_p95: yyjson_get_num(yyjson_obj_iter_getn(&it, "metric_value_p95", 16)),
            metric_value_p99: yyjson_get_num(yyjson_obj_iter_getn(&it, "metric_value_p99", 16)),
            metric_count_ok: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "metric_count_ok", 15))),
            metric_count_er: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "metric_count_er", 15))),
            metric_count_to: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "metric_count_to", 15))),
            metric_count_rt: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "metric_count_rt", 15)))
        )
    }
}

@inline(__always)
private func yyDecodeOrderItem(_ obj: UnsafeMutablePointer<yyjson_val>) -> OrderItem {
    var it = yyjson_obj_iter_with(obj)
    return OrderItem(
        sku: yyString(yyjson_obj_iter_getn(&it, "sku", 3)),
        name: yyString(yyjson_obj_iter_getn(&it, "name", 4)),
        quantity: Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "quantity", 8))),
        unitPrice: yyjson_get_num(yyjson_obj_iter_getn(&it, "unitPrice", 9)),
        discount: yyOptDouble(yyjson_obj_iter_getn(&it, "discount", 8))
    )
}

private func yyDecodeFeedResponse(_ bytes: [UInt8]) -> FeedResponse {
    yyWithReadDoc(bytes) { doc in
        var it = yyjson_obj_iter_with(yyjson_doc_get_root(doc))
        let requestId = yyString(yyjson_obj_iter_getn(&it, "requestId", 9))
        let timestamp = yyjson_get_sint(yyjson_obj_iter_getn(&it, "timestamp", 9))
        let totalCount = Int(yyjson_get_sint(yyjson_obj_iter_getn(&it, "totalCount", 10)))
        let hasMore = yyjson_get_bool(yyjson_obj_iter_getn(&it, "hasMore", 7))
        let ordersVal = yyjson_obj_iter_getn(&it, "orders", 6)!
        var orders: [OrderRecord] = []
        orders.reserveCapacity(yyjson_arr_size(ordersVal))
        var ait = yyjson_arr_iter_with(ordersVal)
        while let ord = yyjson_arr_iter_next(&ait) {
            var oit = yyjson_obj_iter_with(ord)
            let orderId = yyjson_get_sint(yyjson_obj_iter_getn(&oit, "order_id", 8))
            let status = yyString(yyjson_obj_iter_getn(&oit, "status", 6))
            let totalAmount = yyjson_get_num(yyjson_obj_iter_getn(&oit, "totalAmount", 11))
            let currency = yyString(yyjson_obj_iter_getn(&oit, "currency", 8))
            let express = yyjson_get_bool(yyjson_obj_iter_getn(&oit, "express", 7))
            let note = yyOptString(yyjson_obj_iter_getn(&oit, "note", 4))
            let itemsVal = yyjson_obj_iter_getn(&oit, "items", 5)!
            var items: [OrderItem] = []
            items.reserveCapacity(yyjson_arr_size(itemsVal))
            var iit = yyjson_arr_iter_with(itemsVal)
            while let item = yyjson_arr_iter_next(&iit) {
                items.append(yyDecodeOrderItem(item))
            }
            orders.append(
                OrderRecord(
                    orderId: orderId,
                    status: status,
                    totalAmount: totalAmount,
                    currency: currency,
                    express: express,
                    items: items,
                    note: note
                )
            )
        }
        return FeedResponse(
            requestId: requestId,
            timestamp: timestamp,
            totalCount: totalCount,
            hasMore: hasMore,
            orders: orders
        )
    }
}

private func yyDecodeOrderItems(_ bytes: [UInt8]) -> [OrderItem] {
    yyWithReadDoc(bytes) { doc in
        let root = yyjson_doc_get_root(doc)!
        var result: [OrderItem] = []
        result.reserveCapacity(yyjson_arr_size(root))
        var ait = yyjson_arr_iter_with(root)
        while let item = yyjson_arr_iter_next(&ait) {
            result.append(yyDecodeOrderItem(item))
        }
        return result
    }
}

private func yyDecodeSparseItems(_ bytes: [UInt8]) -> [SparseItem] {
    yyWithReadDoc(bytes) { doc in
        let root = yyjson_doc_get_root(doc)!
        var result: [SparseItem] = []
        result.reserveCapacity(yyjson_arr_size(root))
        var ait = yyjson_arr_iter_with(root)
        while let obj = yyjson_arr_iter_next(&ait) {
            var it = yyjson_obj_iter_with(obj)
            result.append(
                SparseItem(
                    id: yyjson_get_sint(yyjson_obj_iter_getn(&it, "id", 2)),
                    name: yyString(yyjson_obj_iter_getn(&it, "name", 4)),
                    price: yyjson_get_num(yyjson_obj_iter_getn(&it, "price", 5)),
                    inStock: yyjson_get_bool(yyjson_obj_iter_getn(&it, "inStock", 7))
                )
            )
        }
        return result
    }
}

// MARK: - Swift Struct -> yyjson_mut_doc -> Data Encoders

@inline(__always)
private func yyAddStr(
    _ doc: UnsafeMutablePointer<yyjson_mut_doc>,
    _ obj: UnsafeMutablePointer<yyjson_mut_val>,
    _ key: UnsafePointer<CChar>,
    _ string: String
) {
    var copy = string
    copy.withUTF8 { buf in
        if let base = buf.baseAddress {
            _ = base.withMemoryRebound(to: CChar.self, capacity: buf.count) {
                yyjson_mut_obj_add_strncpy(doc, obj, key, $0, buf.count)
            }
        } else {
            _ = yyjson_mut_obj_add_strn(doc, obj, key, "", 0)
        }
    }
}

private func yyEncodeUserProfile(_ u: UserProfile) -> Data {
    let doc = yyjson_mut_doc_new(nil)!
    defer { yyjson_mut_doc_free(doc) }
    let root = yyjson_mut_obj(doc)!
    yyjson_mut_doc_set_root(doc, root)
    yyjson_mut_obj_add_sint(doc, root, "id", u.id)
    yyAddStr(doc, root, "username", u.username)
    yyAddStr(doc, root, "displayName", u.displayName)
    if let email = u.email {
        yyAddStr(doc, root, "email", email)
    } else {
        yyjson_mut_obj_add_null(doc, root, "email")
    }
    yyjson_mut_obj_add_sint(doc, root, "followers", Int64(u.followers))
    yyjson_mut_obj_add_sint(doc, root, "following", Int64(u.following))
    yyjson_mut_obj_add_real(doc, root, "score", u.score)
    yyjson_mut_obj_add_bool(doc, root, "isVerified", u.isVerified)
    var len = 0
    let ptr = yyjson_mut_write(doc, 0, &len)!
    return Data(bytesNoCopy: ptr, count: len, deallocator: .free)
}

private func yyEncodeSharedPrefix(_ m: SharedPrefixMetrics) -> Data {
    let doc = yyjson_mut_doc_new(nil)!
    defer { yyjson_mut_doc_free(doc) }
    let root = yyjson_mut_obj(doc)!
    yyjson_mut_doc_set_root(doc, root)
    yyjson_mut_obj_add_sint(doc, root, "user_profile_id", m.user_profile_id)
    yyjson_mut_obj_add_sint(doc, root, "user_profile_lv", Int64(m.user_profile_lv))
    yyjson_mut_obj_add_sint(doc, root, "user_profile_xp", Int64(m.user_profile_xp))
    yyjson_mut_obj_add_sint(doc, root, "user_created_at", m.user_created_at)
    yyjson_mut_obj_add_sint(doc, root, "user_updated_at", m.user_updated_at)
    yyjson_mut_obj_add_sint(doc, root, "user_deleted_at", m.user_deleted_at)
    yyAddStr(doc, root, "user_session_id", m.user_session_id)
    yyAddStr(doc, root, "user_country_cd", m.user_country_cd)
    yyjson_mut_obj_add_real(doc, root, "metric_value_p50", m.metric_value_p50)
    yyjson_mut_obj_add_real(doc, root, "metric_value_p90", m.metric_value_p90)
    yyjson_mut_obj_add_real(doc, root, "metric_value_p95", m.metric_value_p95)
    yyjson_mut_obj_add_real(doc, root, "metric_value_p99", m.metric_value_p99)
    yyjson_mut_obj_add_sint(doc, root, "metric_count_ok", Int64(m.metric_count_ok))
    yyjson_mut_obj_add_sint(doc, root, "metric_count_er", Int64(m.metric_count_er))
    yyjson_mut_obj_add_sint(doc, root, "metric_count_to", Int64(m.metric_count_to))
    yyjson_mut_obj_add_sint(doc, root, "metric_count_rt", Int64(m.metric_count_rt))
    var len = 0
    let ptr = yyjson_mut_write(doc, 0, &len)!
    return Data(bytesNoCopy: ptr, count: len, deallocator: .free)
}

private func yyEncodeFeedResponse(_ f: FeedResponse) -> Data {
    let doc = yyjson_mut_doc_new(nil)!
    defer { yyjson_mut_doc_free(doc) }
    let root = yyjson_mut_obj(doc)!
    yyjson_mut_doc_set_root(doc, root)
    yyAddStr(doc, root, "requestId", f.requestId)
    yyjson_mut_obj_add_sint(doc, root, "timestamp", f.timestamp)
    yyjson_mut_obj_add_sint(doc, root, "totalCount", Int64(f.totalCount))
    yyjson_mut_obj_add_bool(doc, root, "hasMore", f.hasMore)
    let ords = yyjson_mut_arr(doc)!
    yyjson_mut_obj_add_val(doc, root, "orders", ords)
    for r in f.orders {
        let o = yyjson_mut_arr_add_obj(doc, ords)!
        yyjson_mut_obj_add_sint(doc, o, "order_id", r.orderId)
        yyAddStr(doc, o, "status", r.status)
        yyjson_mut_obj_add_real(doc, o, "totalAmount", r.totalAmount)
        yyAddStr(doc, o, "currency", r.currency)
        yyjson_mut_obj_add_bool(doc, o, "express", r.express)
        let items = yyjson_mut_arr(doc)!
        yyjson_mut_obj_add_val(doc, o, "items", items)
        for it in r.items {
            let io = yyjson_mut_arr_add_obj(doc, items)!
            yyAddStr(doc, io, "sku", it.sku)
            yyAddStr(doc, io, "name", it.name)
            yyjson_mut_obj_add_sint(doc, io, "quantity", Int64(it.quantity))
            yyjson_mut_obj_add_real(doc, io, "unitPrice", it.unitPrice)
            if let d = it.discount {
                yyjson_mut_obj_add_real(doc, io, "discount", d)
            } else {
                yyjson_mut_obj_add_null(doc, io, "discount")
            }
        }
        if let n = r.note {
            yyAddStr(doc, o, "note", n)
        } else {
            yyjson_mut_obj_add_null(doc, o, "note")
        }
    }
    var len = 0
    let ptr = yyjson_mut_write(doc, 0, &len)!
    return Data(bytesNoCopy: ptr, count: len, deallocator: .free)
}

private func yyEncodeOrderItems(_ arr: [OrderItem]) -> Data {
    let doc = yyjson_mut_doc_new(nil)!
    defer { yyjson_mut_doc_free(doc) }
    let root = yyjson_mut_arr(doc)!
    yyjson_mut_doc_set_root(doc, root)
    for it in arr {
        let io = yyjson_mut_arr_add_obj(doc, root)!
        yyAddStr(doc, io, "sku", it.sku)
        yyAddStr(doc, io, "name", it.name)
        yyjson_mut_obj_add_sint(doc, io, "quantity", Int64(it.quantity))
        yyjson_mut_obj_add_real(doc, io, "unitPrice", it.unitPrice)
        if let d = it.discount {
            yyjson_mut_obj_add_real(doc, io, "discount", d)
        } else {
            yyjson_mut_obj_add_null(doc, io, "discount")
        }
    }
    var len = 0
    let ptr = yyjson_mut_write(doc, 0, &len)!
    return Data(bytesNoCopy: ptr, count: len, deallocator: .free)
}

// MARK: - Benchmark Runner

func runYYJSONBenchmarkSuite(
    smallData: Data,
    sharedData: Data,
    feedData: Data,
    largeData: Data,
    sparseData: Data,
    prettyFeedData: Data,
    reversedFeedData: Data
) throws {
    let decoder = DirectJSONDecoder()
    let encoder = DirectJSONEncoder()
    let clock = ContinuousClock()

    func runDecodeRow<T: DirectJSONDecodable & Equatable>(
        name: String,
        data: Data,
        iterations: Int,
        type: T.Type,
        yyDecode: ([UInt8]) -> T,
        sum: (T) -> Int
    ) throws {
        let bytes = Array(data)
        let djExpected = try decoder.decode(T.self, from: bytes.span.bytes)
        let yyActual = yyDecode(bytes)
        guard djExpected == yyActual else {
            fatalError("yyjson decode parity mismatch in \(name)")
        }

        let warmup = max(5, min(200, iterations / 20))
        for _ in 0..<warmup {
            _ = yyWithReadDoc(bytes) { yyjson_doc_get_val_count($0) }
            _ = yyDecode(bytes)
            _ = try decoder.decode(T.self, from: bytes.span.bytes)
        }

        var domSink = 0
        let domDuration = clock.measure {
            for _ in 0..<iterations {
                domSink &+= yyWithReadDoc(bytes) { yyjson_doc_get_val_count($0) }
            }
        }

        var yySink = 0
        let yyDuration = clock.measure {
            for _ in 0..<iterations {
                yySink &+= sum(yyDecode(bytes))
            }
        }

        var djSink = 0
        let djDuration = try clock.measure {
            for _ in 0..<iterations {
                djSink &+= sum(try decoder.decode(T.self, from: bytes.span.bytes))
            }
        }

        precondition(domSink > 0 && yySink == djSink)

        let totalMB = Double(data.count * iterations) / (1024.0 * 1024.0)
        let domMs = durationMs(domDuration)
        let yyMs = durationMs(yyDuration)
        let djMs = durationMs(djDuration)
        let domMBs = totalMB / (domMs / 1000.0)
        let yyMBs = totalMB / (yyMs / 1000.0)
        let djMBs = totalMB / (djMs / 1000.0)

        let sizeKB = formatDouble(Double(data.count) / 1024.0, decimals: 2)
        print(
            [
                pad(name, width: 24),
                pad("\(sizeKB) KB", width: 9),
                pad(
                    "\(formatDouble(domMs))ms (\(formatDouble(domMBs, decimals: 0))MB/s)", width: 22
                ),
                pad("\(formatDouble(yyMs))ms (\(formatDouble(yyMBs, decimals: 0))MB/s)", width: 22),
                pad("\(formatDouble(djMs))ms (\(formatDouble(djMBs, decimals: 0))MB/s)", width: 22),
                pad("\(formatDouble(yyMs / djMs))x", width: 10),
                "\(formatDouble(domMs / djMs))x",
            ].joined(separator: " | ")
        )
    }

    func runEncodeRow<T: DirectJSONEncodable & DirectJSONDecodable & Equatable>(
        name: String,
        value: T,
        sourceData: Data,
        iterations: Int,
        yyEncode: (T) -> Data
    ) throws {
        let yyData = yyEncode(value)
        let djData = try encoder.encode(value)
        guard
            try decoder.decode(T.self, from: yyData) == value,
            try decoder.decode(T.self, from: djData) == value
        else {
            fatalError("yyjson encode parity mismatch in \(name)")
        }

        let srcBytes = Array(sourceData)
        let preDoc = srcBytes.withUnsafeBufferPointer { buf in
            buf.baseAddress!.withMemoryRebound(to: CChar.self, capacity: buf.count) {
                yyjson_read($0, buf.count, 0)!
            }
        }
        defer { yyjson_doc_free(preDoc) }

        let warmup = max(5, min(200, iterations / 20))
        for _ in 0..<warmup {
            var n = 0
            let p = yyjson_write(preDoc, 0, &n)!
            free(p)
            _ = yyEncode(value)
            _ = try encoder.encode(value)
            _ = try encoder.withEncodedSpan(value) { $0.count }
        }

        var wDomSink = 0
        var wDomBytes = 0
        let wDomDuration = clock.measure {
            for _ in 0..<iterations {
                var n = 0
                let p = yyjson_write(preDoc, 0, &n)!
                wDomBytes = n
                wDomSink &+= n
                free(p)
            }
        }

        var yySink = 0
        let yyDuration = clock.measure {
            for _ in 0..<iterations {
                yySink &+= yyEncode(value).count
            }
        }

        var djSink = 0
        let djDuration = try clock.measure {
            for _ in 0..<iterations {
                djSink &+= try encoder.encode(value).count
            }
        }

        var spanSink = 0
        let spanDuration = try clock.measure {
            for _ in 0..<iterations {
                spanSink &+= try encoder.withEncodedSpan(value) { $0.count }
            }
        }

        precondition(wDomSink > 0 && yySink > 0 && djSink > 0 && spanSink == djSink)

        let wDomMB = Double(wDomBytes * iterations) / (1024.0 * 1024.0)
        let outMB = Double(djData.count * iterations) / (1024.0 * 1024.0)
        let wDomMs = durationMs(wDomDuration)
        let yyMs = durationMs(yyDuration)
        let djMs = durationMs(djDuration)
        let spanMs = durationMs(spanDuration)

        let sizeKB = formatDouble(Double(djData.count) / 1024.0, decimals: 2)
        print(
            [
                pad(name, width: 24),
                pad("\(sizeKB) KB", width: 9),
                pad(
                    "\(formatDouble(wDomMs))ms (\(formatDouble(wDomMB / (wDomMs / 1000.0), decimals: 0))MB/s)",
                    width: 22),
                pad(
                    "\(formatDouble(yyMs))ms (\(formatDouble(outMB / (yyMs / 1000.0), decimals: 0))MB/s)",
                    width: 22),
                pad(
                    "\(formatDouble(djMs))ms (\(formatDouble(outMB / (djMs / 1000.0), decimals: 0))MB/s)",
                    width: 22),
                pad(
                    "\(formatDouble(spanMs))ms (\(formatDouble(outMB / (spanMs / 1000.0), decimals: 0))MB/s)",
                    width: 22),
                "\(formatDouble(yyMs / djMs))x",
            ].joined(separator: " | ")
        )
    }

    print("")
    print("yyjson \(YYJSON_VERSION_STRING) (C) vs DirectJSON Decode (Release Mode)")
    print(String(repeating: "-", count: 136))
    print(
        [
            pad("Benchmark", width: 24),
            pad("Size", width: 9),
            pad("yyjson (Pure DOM)", width: 22),
            pad("yyjson -> Swift Struct", width: 22),
            pad("DirectJSON (Owned)", width: 22),
            pad("vs yySwift", width: 10),
            "vs yyDOM",
        ].joined(separator: " | ")
    )
    print(String(repeating: "-", count: 136))
    try runDecodeRow(
        name: "Small Struct", data: smallData, iterations: 100_000, type: UserProfile.self,
        yyDecode: yyDecodeUserProfile, sum: checksum)
    try runDecodeRow(
        name: "Shared-Prefix (16 keys)", data: sharedData, iterations: 50_000,
        type: SharedPrefixMetrics.self, yyDecode: yyDecodeSharedPrefix, sum: checksum)
    try runDecodeRow(
        name: "Nested Feed", data: feedData, iterations: 3_000, type: FeedResponse.self,
        yyDecode: yyDecodeFeedResponse, sum: checksum)
    try runDecodeRow(
        name: "Large Array (5k items)", data: largeData, iterations: 150, type: [OrderItem].self,
        yyDecode: yyDecodeOrderItems, sum: checksum)
    try runDecodeRow(
        name: "Sparse Projection (1.5k)", data: sparseData, iterations: 150,
        type: [SparseItem].self, yyDecode: yyDecodeSparseItems, sum: checksum)
    try runDecodeRow(
        name: "Pretty Feed", data: prettyFeedData, iterations: 1_500, type: FeedResponse.self,
        yyDecode: yyDecodeFeedResponse, sum: checksum)
    try runDecodeRow(
        name: "Out-of-Order Feed", data: reversedFeedData, iterations: 3_000,
        type: FeedResponse.self, yyDecode: yyDecodeFeedResponse, sum: checksum)
    print(String(repeating: "-", count: 136))

    let smallVal = try decoder.decode(UserProfile.self, from: smallData)
    let sharedVal = try decoder.decode(SharedPrefixMetrics.self, from: sharedData)
    let feedVal = try decoder.decode(FeedResponse.self, from: feedData)
    let largeVal = try decoder.decode([OrderItem].self, from: largeData)

    print("")
    print("yyjson \(YYJSON_VERSION_STRING) (C) vs DirectJSON Encode (Release Mode)")
    print(String(repeating: "-", count: 146))
    print(
        [
            pad("Benchmark", width: 24),
            pad("Size", width: 9),
            pad("yyjson (DOM Write)", width: 22),
            pad("yyjson (Struct->Data)", width: 22),
            pad("DirectJSON (Data)", width: 22),
            pad("DirectJSON (Span)", width: 22),
            "Data/yy",
        ].joined(separator: " | ")
    )
    print(String(repeating: "-", count: 146))
    try runEncodeRow(
        name: "Small Struct", value: smallVal, sourceData: smallData, iterations: 100_000,
        yyEncode: yyEncodeUserProfile)
    try runEncodeRow(
        name: "Shared-Prefix (16 keys)", value: sharedVal, sourceData: sharedData,
        iterations: 50_000, yyEncode: yyEncodeSharedPrefix)
    try runEncodeRow(
        name: "Nested Feed", value: feedVal, sourceData: feedData, iterations: 3_000,
        yyEncode: yyEncodeFeedResponse)
    try runEncodeRow(
        name: "Large Array (5k items)", value: largeVal, sourceData: largeData, iterations: 150,
        yyEncode: yyEncodeOrderItems)
    print(String(repeating: "-", count: 146))
}
