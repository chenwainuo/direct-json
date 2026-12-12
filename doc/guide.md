# DirectJSON Usage Guide

[Back to README](../README.md)

## 1. Basic Model (Decode + Encode)

```swift
import DirectJSON

@DirectJSON
struct UserProfile: Equatable {
    let id: Int
    let username: String
    let score: Double
    let isVerified: Bool
}

let json = #"{"id":900123456,"username":"swift_dev","score":98.75,"isVerified":true}"#

let decoder = DirectJSONDecoder()
let profile = try decoder.decode(UserProfile.self, from: json)

let encoder = DirectJSONEncoder()
let data = try encoder.encode(profile)          // Data
let bytes = try encoder.encodeToBytes(profile)  // [UInt8]
```

## 2. Key Strategies, Aliases, Unknown-Key Rejection & Nested Types

```swift
@DirectJSON(keys: .snakeCase, unknownKeys: .reject)
struct OrderRecord: Equatable {
    @DirectJSON(keys: .snakeCase)
    struct LineItem: Equatable {
        let itemSku: String
        let unitPrice: Double
    }

    @JSONKey("order_id", aliases: ["id"])
    let orderId: Int

    @JSONDate(.iso8601)
    let createdAt: Date

    @JSONData(.base64)
    let signature: Data

    let items: [LineItem]
    var note: String? = "none"

    @JSONIgnored
    var localCache: String = ""
}
```

Supported `DirectJSONKeyStrategy` values: `.useDefaultKeys`, `.snakeCase`, `.kebabCase`, `.screamingSnakeCase`, `.pascalCase`.

## 3. Zero-Copy Views, Streaming & Lazy Path Extraction

```swift
@DirectJSONView
struct ZeroCopyItem: ~Escapable, BitwiseCopyable {
    let sku: JSONStringSlice
    let name: JSONStringSlice
    let quantity: Int
    let unitPrice: Double
}

let decoder = DirectJSONDecoder()

// 1. Scoped zero-copy array view (compile-time ~Escapable, arena-backed, zero String heap allocations)
let totalQty = try decoder.withDecoded(JSONViewArray<ZeroCopyItem>.self, from: utf8Span) { items in
    items.reduce(0) { $0 + $1.quantity }
}

// 2. Streaming iteration (no outer array allocation; saturates memory bandwidth)
try decoder.forEachElement(of: ZeroCopyItem.self, from: utf8Span) { item in
    // consume item
}

// 3. Targeted nested array streaming & NDJSON line streaming
try decoder.forEachElement(of: ZeroCopyItem.self, atKey: "items", from: data) { item in ... }
try decoder.forEachLine(of: ZeroCopyItem.self, from: ndjsonData) { item in ... }

// 4. Lazy path extraction (skips irrelevant subtrees in O(N))
let sku = try decoder.decode(String.self, at: ["orders", 1, "items", 0, "sku"], from: data)
```

## 4. High-Throughput Encoding Modes

```swift
let encoder = DirectJSONEncoder()

// 1. Standard Data / [UInt8] / String outputs
let data = try encoder.encode(profile)
let array = try encoder.encodeToBytes(profile)
let text = try encoder.encodeToString(profile)

// 2. Reusable buffer encoding (preserves caller capacity across calls)
var reusableBuffer: [UInt8] = []
try encoder.encode(profile, into: &reusableBuffer)

// 3. Stack-only zero-allocation Span<UInt8> callback (<= 1024 B)
let byteCount = try encoder.withEncodedSpan(profile) { span in
    span.count
}
```

## 5. Custom Coding, `@JSONTransform` & Dynamic JSON

```swift
// Field-level bidirectional or one-way transform
enum CentsTransform: JSONValueTransform {
    typealias Value = Int
    static func decode(from reader: inout JSONReader) throws(DirectJSONError) -> Int {
        Int((try reader.readDouble() * 100.0).rounded())
    }
    static func encode(_ value: Int, to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeDouble(Double(value) / 100.0)
    }
}

// Type-level custom reader/writer coding (DirectJSONCustomCodable)
struct PointArray: DirectJSONCustomCodable, Equatable {
    let x: Int
    let y: Int

    init(from reader: inout JSONReader) throws(DirectJSONError) {
        var coords: [Int] = []
        try reader.readArray { elem throws(DirectJSONError) in
            coords.append(try elem.readInt())
        }
        guard coords.count == 2 else { throw reader.invalidValueError() }
        self.x = coords[0]
        self.y = coords[1]
    }

    func encode(to writer: inout JSONWriter) throws(DirectJSONError) {
        try writer.writeArray { arr throws(DirectJSONError) in
            try arr.write(x)
            try arr.write(y)
        }
    }
}
```

Built-in dynamic & escape hatches in [`Sources/DirectJSON/JSONValue.swift`](../Sources/DirectJSON/JSONValue.swift): `JSONValue`, `RawJSON`, `RawJSONSlice`, and `JSONCodable<T>` for bridging legacy `Codable` submodels.

## 6. Decoder Configuration & Cold-Path Diagnostics

```swift
let config = DirectJSONDecoder.Configuration(
    maxDepth: 512,
    fastSkipUnknownValues: false,          // Set true for 64-byte NEON bitmask fast skipping on trusted sparse payloads
    arrayAllocationStrategy: .adaptive,    // .adaptive | .exactPrescan
    stringInterning: false                 // Set true to intern repeated >= 16-byte strings per parse
)
let decoder = DirectJSONDecoder(configuration: config)

do {
    _ = try decoder.decode(UserProfile.self, from: badJSON)
} catch {
    print(error.diagnostic(in: badJSON))   // Computes line, column, and caret snippet on cold error path
}
```
