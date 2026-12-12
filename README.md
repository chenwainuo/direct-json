# DirectJSON

English | [简体中文](README.zh-CN.md)

**DirectJSON** is a **performance-first** macro-driven JSON encoder and decoder for **Swift 6.4**, prioritizing peak throughput (**11x–52x over `Codable`**, **4.1x–7.9x over `swift-serialization`** on standard owned payloads and **2.8x–3.4x** on pretty/out-of-order payloads, and throughput comparable to Rust's **`sonic-rs`**) over binary size, build speed, and format generality (see [Trade-offs & Limitations](#trade-offs--limitations)).

Instead of building an intermediate AST or dispatching through runtime `CodingKey` dictionaries, `@DirectJSON` expands at compile time to generate dedicated, tailor-made UTF-8 parsing and serialization code for **each individual `struct` and `enum`** you annotate.

![JSON to Swift Struct: Traditional Codable vs DirectJSON](doc/assets/codable-vs-directjson.svg)

---

## Highlights

- **Zero-Boilerplate Macros**: `@DirectJSON` synthesizes both decoding and encoding (plus `@DirectJSONDecodable`, `@DirectJSONEncodable`, and `@DirectJSONView` for zero-copy views).
- **Rich Swift Modeling**: Supports `struct` (nested types included), unit/`RawRepresentable`/associated-value `enum`s, custom key aliases, defaults, `Date`/`Data`/`UUID`/`URL`, dynamic `JSONValue`/`RawJSON`, and custom codecs.
- **Streaming & Zero-Copy APIs**: Decode from `Data`, `[UInt8]`, `String`, or `RawSpan`; stream arrays (`forEachElement`) and NDJSON (`forEachLine`); encode via buffer reuse (`encode(_:into:)`) or stack-backed `withEncodedSpan`.
- **Strict RFC 8259 & Exact IEEE-754**: Full UTF-8 validation, surrogate pair handling, round-trip exact floating-point formatting, and cold-path line/column diagnostics (`error.diagnostic(in:)`).

---

## Requirements & Installation

- **Swift 6.4+** (`// swift-tools-version: 6.4`)
- **Platforms**: `macOS 27+` / `iOS 27+`

```swift
dependencies: [
    .package(url: "https://github.com/kemchenj/direct-json.git", from: "0.1.0"),
]
```

Link `"DirectJSON"` in your target dependencies, then run `swift test` to execute the Swift Testing suite.

---

## Quick Start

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

See the [Usage Guide](doc/guide.md) for key strategies, aliases, `@DirectJSONView` zero-copy slices, `forEachElement` / NDJSON streaming, lazy path extraction, `@JSONTransform`, custom coding, and diagnostics.

---

## Benchmarks (Release Mode, Apple Silicon)

Measured on Apple Silicon (`arm64-apple-darwin`) against `Codable` (`JSONDecoder` / `JSONEncoder`), [`swift-serialization`](https://github.com/swiftlang/swift-serialization), and Rust `sonic-rs 0.5.12` (`-C target-cpu=native`). All multipliers are relative to **`Codable` (`1.0x`)**:

### Decoding Throughput (MB/s, higher is better)

| Benchmark | Codable (`1.0x`) | swift-serialization | **DirectJSON** | sonic-rs (`Rust ref`) |
| :--- | :---: | :---: | :---: | :---: |
| **Small Struct** | 54 (1.0x) | 353 (6.5x) | **1731 (32.1x)** | 768 (14.2x) |
| **Shared-Prefix (16 keys)** | 75 (1.0x) | 306 (4.1x) | **1615 (21.5x)** | 996 (13.3x) |
| **Medium Nested Feed** | 39 (1.0x) | 211 (5.4x) | **910 (23.3x)** | 549 (14.1x) |
| **Large Array (5k items)** | 58 (1.0x) | 289 (5.0x) | **1202 (20.7x)** | 743 (12.8x) |
| **Sparse Projection (1.5k)** | 120 (1.0x) | 341 (2.8x) | **1389 (11.6x)** | 777 (6.5x) |

### Encoding Throughput (MB/s, higher is better)

| Benchmark | Codable (`1.0x`) | swift-serialization | **DirectJSON (`Data`)** | sonic-rs (`Rust ref`, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: |
| **Small Struct** | 53 (1.0x) | 219 (4.1x) | **1035 (19.5x)** | 1121 (21.2x) |
| **Shared-Prefix (16 keys)** | 64 (1.0x) | 291 (4.5x) | **2056 (32.1x)** | 1282 (20.0x) |
| **Medium Nested Feed** | 43 (1.0x) | 286 (6.7x) | **2262 (52.6x)** | 1157 (26.9x) |
| **Large Array (5k items)** | 55 (1.0x) | 390 (7.1x) | **2656 (48.3x)** | 1437 (26.1x) |

### Peak Physical Memory (lower is better)

| Workload | Codable | swift-serialization | **DirectJSON (Owned)** | **DirectJSON (Stream)** |
| :--- | :---: | :---: | :---: | :---: |
| **Decode Large Array (`50k`, `5.68 MB`)** | 25.58 MB | 13.03 MB *(2.0x less)* | **6.95 MB** *(3.7x less)* | **16.0 KB** |
| **Decode Sparse Proj (`15k`, `7.61 MB`)** | 20.91 MB | 2.34 MB *(8.9x less)* | **1.55 MB** *(13.5x less)* | **16.0 KB** |
| **Encode Large Array (`50k` → `5.68 MB`)** | 34.33 MB | 18.33 MB *(1.9x less)* | **5.72 MB** *(6.0x less)* | — |

See [Benchmarks & Memory Analysis](doc/benchmarks.md) for zero-copy (`ZC Array` / `Stream`), `[UInt8]` / `Span` encoding modes, retained heap & live block counts, array allocation strategies (`adaptive` vs `exactPrescan`), pretty-printed / out-of-order / `stringInterning` workloads, fairness caveats, and reproduction commands.

---

## Trade-offs & Limitations

DirectJSON deliberately sacrifices binary size, build speed, format generality, and broad platform support to reach peak JSON speed:

- **Much Larger Binary / Code Size**: Unlike `Codable` or `swift-serialization`, which share compact generic runtime machinery across types, every `@DirectJSON` model generates dedicated per-type machine code: an `@inline(__always)` speculative SWAR fast path, a full Radix Trie `switch` fallback state machine, and specialized key-prefix encoders. In apps with many models, binary size grows substantially and puts more pressure on the instruction cache.
- **Longer Compile Times**: Every build must build and invoke the `swift-syntax` macro plugin, and push large generated state machines (nested `switch` trees plus aggressively inlined hot paths) through Swift type-checking, SIL, and LLVM optimization—making clean and incremental builds noticeably slower than compiler-synthesized `Codable`.
- **JSON-Only (Cannot Handle Other Data Formats)**: DirectJSON handles **JSON only** and cannot serialize or deserialize other formats (PropertyList, Binary, MessagePack, CBOR, YAML, Protobuf, etc.). Unlike format-agnostic `Codable` and `swift-serialization`, JSON syntax is fused directly into the generated parser and encoder; supporting any other wire format requires a completely separate macro and runtime.
- **Compile-Time Schema & Narrower Feature Surface**:
  - Supports `struct` and `enum` only (no `class` or inheritance).
  - Key, date, data, and unknown-key policies are fixed at compile time via macro attributes rather than runtime `Decoder`/`Encoder` flags.
  - `DirectJSONEncoder` emits compact JSON only—no `.prettyPrinted`, `.sortedKeys`, or non-conforming `NaN`/`Infinity` float formatting—and always encodes `nil` `Optional` properties as explicit JSON `null` rather than omitting the key.
  - Zero-copy views (`JSONStringSlice` / `RawJSONSlice`) are prevented from escaping `@DirectJSON` models by `_directJSONCheckEscapable()`, but because they wrap raw buffer pointers rather than Swift `~Escapable` types, callers must not let them escape `withDecoded` / `forEachElement` / `forEachLine` / `withValue` closures.
  - Bridging existing third-party `Codable` types requires `JSONCodable<T>`, which falls back through `Codable`.
- **Strict Toolchain & OS Floor**: Requires **Swift 6.4+** and **`macOS 27+` / `iOS 27+`** (for `Span`, `RawSpan`, `OutputSpan`, `UTF8Span`, `InlineArray`, and typed throws), whereas `Codable` targets all Apple OS versions and Linux.
- **Fairness vs `sonic-rs` & Key-Order Sensitivity**: Peak decode speed relies on JSON key order matching Swift property order; out-of-order payloads continue without rewinding via the `_directJSONResume` Radix Trie state machine. Furthermore, `sonic-rs` supports x86-64 AVX2/AVX-512, mutable lazy DOM editing, and the mature `serde` ecosystem, whereas DirectJSON focuses on Apple Silicon ARM64 NEON.

---

## Documentation

| Document | Contents |
| :--- | :--- |
| [doc/guide.md](doc/guide.md) | Key strategies, zero-copy views, streaming, encoding modes, custom coding & diagnostics |
| [doc/benchmarks.md](doc/benchmarks.md) | Full throughput tables, array memory comparisons, fairness notes & commands |
| [doc/architecture.md](doc/architecture.md) | Why it is fast (SWAR, Radix Trie, NEON `SIMD16`, `~Copyable`/`Span`, Eisel-Lemire/Ryū) & layout |
