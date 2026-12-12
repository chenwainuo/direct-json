import BenchFixtures
import Benchmark
import DirectJSON
import Foundation
import Serialization
import SerializationJSON
import yyjson

let benchmarks: @Sendable () -> Void = {
    let decoder = DirectJSONDecoder()
    let fastSkipDecoder = DirectJSONDecoder(configuration: .init(fastSkipUnknownValues: true))
    let internDecoder = DirectJSONDecoder(configuration: .init(stringInterning: true))
    let encoder = DirectJSONEncoder()

    let smallBytes = Array(BenchPayloads.small)
    let sharedBytes = Array(BenchPayloads.sharedPrefix)
    let feedBytes = Array(BenchPayloads.mediumFeed)
    let largeBytes = Array(BenchPayloads.largeArray)
    let sparseBytes = Array(BenchPayloads.sparse)
    let prettyFeedBytes = Array(BenchPayloads.prettyMediumFeed)
    let reversedFeedBytes = Array(BenchPayloads.reversedMediumFeed)
    let repeatedStringsBytes = Array(BenchPayloads.repeatedStrings)

    let smallVal = try! decoder.decode(UserProfile.self, from: smallBytes.span.bytes)
    let sharedVal = try! decoder.decode(SharedPrefixMetrics.self, from: sharedBytes.span.bytes)
    let feedVal = try! decoder.decode(FeedResponse.self, from: feedBytes.span.bytes)
    let largeVal = try! decoder.decode([OrderItem].self, from: largeBytes.span.bytes)

    let defaultMetrics: [BenchmarkMetric] = [
        .wallClock,
        .mallocCountTotal,
        .retainCount,
        .releaseCount,
    ]

    Benchmark.defaultConfiguration = .init(
        metrics: defaultMetrics,
        warmupIterations: 5,
        scalingFactor: .one,
        maxDuration: .seconds(2),
        maxIterations: 10_000
    )

    let microConfig = Benchmark.Configuration(
        metrics: defaultMetrics,
        warmupIterations: 5,
        scalingFactor: .kilo,
        maxDuration: .seconds(2),
        maxIterations: 10_000
    )

    let mediumConfig = Benchmark.Configuration(
        metrics: defaultMetrics,
        warmupIterations: 5,
        scalingFactor: .one,
        maxDuration: .seconds(2),
        maxIterations: 10_000
    )

    // MARK: - Decode: Small Struct

    Benchmark("Decode/SmallStruct/DirectJSON", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode(UserProfile.self, from: smallBytes.span.bytes))
        }
    }

    Benchmark("Decode/SmallStruct/yyjson", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeUserProfile(smallBytes))
        }
    }

    Benchmark("Decode/SmallStruct/SwiftSerialization", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeUserProfile(smallBytes))
        }
    }

    Benchmark("Decode/SmallStruct/Codable", configuration: mediumConfig) { benchmark in
        let jsonDecoder = JSONDecoder()
        let data = BenchPayloads.small
        for _ in benchmark.scaledIterations {
            blackHole(try jsonDecoder.decode(UserProfile.self, from: data))
        }
    }

    // MARK: - Decode: Shared-Prefix (16 keys)

    Benchmark("Decode/SharedPrefix/DirectJSON", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode(SharedPrefixMetrics.self, from: sharedBytes.span.bytes))
        }
    }

    Benchmark("Decode/SharedPrefix/yyjson", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeSharedPrefix(sharedBytes))
        }
    }

    Benchmark("Decode/SharedPrefix/SwiftSerialization", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeSharedPrefix(sharedBytes))
        }
    }

    // MARK: - Decode: Nested Feed

    Benchmark("Decode/NestedFeed/DirectJSON", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode(FeedResponse.self, from: feedBytes.span.bytes))
        }
    }

    Benchmark("Decode/NestedFeed/DirectJSON-ZC", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(
                try decoder.withDecoded(ZeroCopyFeedResponse.self, from: feedBytes.span.bytes) {
                    checksum($0)
                }
            )
        }
    }

    Benchmark("Decode/NestedFeed/yyjson", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeFeedResponse(feedBytes))
        }
    }

    Benchmark("Decode/NestedFeed/SwiftSerialization", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeFeedResponse(feedBytes))
        }
    }

    // MARK: - Decode: Pretty Feed (Foundation .prettyPrinted)

    Benchmark("Decode/PrettyFeed/DirectJSON", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode(FeedResponse.self, from: prettyFeedBytes.span.bytes))
        }
    }

    Benchmark("Decode/PrettyFeed/yyjson", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeFeedResponse(prettyFeedBytes))
        }
    }

    Benchmark("Decode/PrettyFeed/SwiftSerialization", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeFeedResponse(prettyFeedBytes))
        }
    }

    // MARK: - Decode: Out-of-Order Feed

    Benchmark("Decode/OutOfOrderFeed/DirectJSON", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode(FeedResponse.self, from: reversedFeedBytes.span.bytes))
        }
    }

    Benchmark("Decode/OutOfOrderFeed/yyjson", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeFeedResponse(reversedFeedBytes))
        }
    }

    Benchmark("Decode/OutOfOrderFeed/SwiftSerialization", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeFeedResponse(reversedFeedBytes))
        }
    }

    // MARK: - Decode: Large Array (5k items)

    Benchmark("Decode/LargeArray5k/DirectJSON") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode([OrderItem].self, from: largeBytes.span.bytes))
        }
    }

    Benchmark("Decode/LargeArray5k/DirectJSON-ZC") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(
                try decoder.withDecoded(
                    JSONViewArray<ZeroCopyOrderItem>.self,
                    from: largeBytes.span.bytes
                ) { checksum($0) }
            )
        }
    }

    Benchmark("Decode/LargeArray5k/DirectJSON-Stream") { benchmark in
        for _ in benchmark.scaledIterations {
            var count = 0
            try decoder.forEachElement(of: ZeroCopyOrderItem.self, from: largeBytes.span.bytes) {
                count &+= $0.quantity
            }
            blackHole(count)
        }
    }

    Benchmark("Decode/LargeArray5k/yyjson") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeOrderItems(largeBytes))
        }
    }

    Benchmark("Decode/LargeArray5k/SwiftSerialization") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeOrderItems(largeBytes))
        }
    }

    // MARK: - Decode: Sparse Projection (1.5k items)

    Benchmark("Decode/Sparse1_5k/DirectJSON") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try decoder.decode([SparseItem].self, from: sparseBytes.span.bytes))
        }
    }

    Benchmark("Decode/Sparse1_5k/DirectJSON-ZC") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(
                try decoder.withDecoded(
                    JSONViewArray<ZeroCopySparseItem>.self,
                    from: sparseBytes.span.bytes
                ) { checksum($0) }
            )
        }
    }

    Benchmark("Decode/Sparse1_5k/DirectJSON-FastSkip") { benchmark in
        for _ in benchmark.scaledIterations {
            var acc = 0
            try fastSkipDecoder.forEachElement(
                of: ZeroCopySparseItem.self,
                from: sparseBytes.span.bytes
            ) {
                acc &+= Int(truncatingIfNeeded: $0.id)
            }
            blackHole(acc)
        }
    }

    Benchmark("Decode/Sparse1_5k/yyjson") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyDecodeSparseItems(sparseBytes))
        }
    }

    Benchmark("Decode/Sparse1_5k/SwiftSerialization") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try swiftSerDecodeSparseItems(sparseBytes))
        }
    }

    // MARK: - Decode: Repeated Strings (String Interning)

    Benchmark("Decode/RepeatedStrings/DirectJSON") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(
                try decoder.decode([InternedLogItem].self, from: repeatedStringsBytes.span.bytes)
            )
        }
    }

    Benchmark("Decode/RepeatedStrings/DirectJSON-Interned") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(
                try internDecoder.decode(
                    [InternedLogItem].self,
                    from: repeatedStringsBytes.span.bytes
                )
            )
        }
    }

    // MARK: - Encode: Small Struct, Shared-Prefix, Nested Feed, Large Array

    Benchmark("Encode/SmallStruct/DirectJSON-Data", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.encode(smallVal))
        }
    }

    Benchmark("Encode/SmallStruct/DirectJSON-Span", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.withEncodedSpan(smallVal) { $0.count })
        }
    }

    Benchmark("Encode/SmallStruct/yyjson", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyEncodeUserProfile(smallVal))
        }
    }

    Benchmark("Encode/SharedPrefix/DirectJSON-Data", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.encode(sharedVal))
        }
    }

    Benchmark("Encode/SharedPrefix/DirectJSON-Span", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.withEncodedSpan(sharedVal) { $0.count })
        }
    }

    Benchmark("Encode/SharedPrefix/yyjson", configuration: microConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyEncodeSharedPrefix(sharedVal))
        }
    }

    Benchmark("Encode/NestedFeed/DirectJSON-Data", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.encode(feedVal))
        }
    }

    Benchmark("Encode/NestedFeed/DirectJSON-Span", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.withEncodedSpan(feedVal) { $0.count })
        }
    }

    Benchmark("Encode/NestedFeed/yyjson", configuration: mediumConfig) { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyEncodeFeedResponse(feedVal))
        }
    }

    Benchmark("Encode/LargeArray5k/DirectJSON-Data") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.encode(largeVal))
        }
    }

    Benchmark("Encode/LargeArray5k/DirectJSON-Span") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(try encoder.withEncodedSpan(largeVal) { $0.count })
        }
    }

    Benchmark("Encode/LargeArray5k/yyjson") { benchmark in
        for _ in benchmark.scaledIterations {
            blackHole(yyEncodeOrderItems(largeVal))
        }
    }
}
