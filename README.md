# DirectJSON

English | [简体中文](README.zh-CN.md)

**DirectJSON** is a **performance-first** macro-driven JSON encoder and decoder for **Swift 6.4**, prioritizing peak throughput (**14x–53x over `Codable`**, **4.8x–7.8x over `swift-serialization`** across standard, pretty-printed, and out-of-order owned payloads, outperforming **C `yyjson 0.13.0`** → Swift struct across all 7 decode and 4 encode workloads and Rust's **`sonic-rs`** across every fixture) over binary size, build speed, and format generality (see [Trade-offs & Limitations](#trade-offs--limitations)).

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

### Decoding Throughput (higher is better)

| Benchmark | Codable (`1.0x`) | swift-serialization | **DirectJSON** | sonic-rs (Rust) |
| :--- | :---: | :---: | :---: | :---: |
| **Small Struct** | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | **2393 MB/s**<br>**(29.8x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 MB/s**<br>**(31.4x)** | 551 MB/s<br>(12.8x) |
| **Large Array**<br>(5k items) | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 MB/s**<br>**(24.8x)** | 747 MB/s<br>(12.7x) |
| **Sparse Projection**<br>(1.5k) | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 MB/s**<br>**(14.3x)** | 745 MB/s<br>(6.0x) |

### Encoding Throughput (higher is better)

| Benchmark | Codable (`1.0x`) | swift-serialization | **DirectJSON (`Data`)** | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: |
| **Small Struct** | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | **1318 MB/s**<br>**(25.5x)** | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | **2256 MB/s**<br>**(34.8x)** | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | 1435 MB/s<br>(25.6x) |

### Peak Physical Memory (lower is better)

| Workload | Codable | yyjson (C → Struct) | swift-serialization | **DirectJSON (Owned)** | **DirectJSON (Stream)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Decode Large Array**<br>(`50k`, `5.68 MB`) | 25.61 MB | 21.09 MB | 13.05 MB<br>*(2.0x less)* | **6.95 MB**<br>*(3.7x / 3.0x less)* | **16.0 KB** |
| **Decode Sparse Proj**<br>(`15k`, `7.61 MB`) | 20.91 MB | 21.59 MB | 2.34 MB<br>*(8.9x less)* | **1.55 MB**<br>*(13.5x / 13.9x less)* | **16.0 KB** |
| **Encode Large Array**<br>(`50k` → `5.68 MB`) | 34.30 MB | 21.05 MB | 18.33 MB<br>*(1.9x less)* | **5.72 MB**<br>*(6.0x / 3.7x less)* | — |

See [Benchmarks & Memory Analysis](doc/benchmarks.md) for `yyjson 0.13.0` (C) head-to-head results, zero-copy (`ZC Array` / `Stream`), `[UInt8]` / `Span` encoding modes, retained heap & live block counts, array allocation strategies (`adaptive` vs `exactPrescan`), pretty-printed / out-of-order / `stringInterning` workloads, fairness caveats, and reproduction commands.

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
  - Zero-copy views (`JSONStringSlice`, `RawJSONSlice`, `JSONViewArray`, and `@DirectJSONView` structs) use Swift 6.4 `~Escapable` lifetime dependencies backed by a zero-byte `_DirectJSONLifetimeWitness` (`MemoryLayout.stride == 16` for slices, zero runtime overhead). Targets declaring custom `@DirectJSONView` `: ~Escapable` models enable `.enableExperimentalFeature("Lifetimes")`.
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
