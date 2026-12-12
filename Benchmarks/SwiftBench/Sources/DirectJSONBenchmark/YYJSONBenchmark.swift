import BenchFixtures
import DirectJSON
import Foundation
import yyjson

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
