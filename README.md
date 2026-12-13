# DirectJSON

English | [简体中文](README.zh-CN.md)

> **Experimental Toy Project**: DirectJSON is a personal playground and benchmark experiment exploring how fast compile-time Swift macros and Swift 6.4 low-level primitives (`Span`, `RawSpan`, `OutputSpan`, `UTF8Span`, `~Copyable`, `~Escapable`, `InlineArray`) can push JSON parsing and serialization on Apple Silicon. It is **not** intended for production use—see [Trade-offs & Limitations](#trade-offs--limitations).

**DirectJSON** is a **performance-first** macro-driven JSON encoder and decoder for **Swift 6.4**, prioritizing peak throughput (**14x–53x over `Codable`**, **4.8x–7.8x over `swift-serialization`** across standard, pretty-printed, and out-of-order owned payloads, outperforming **C `yyjson 0.13.0`** → Swift struct across all 7 decode and 4 encode workloads, Rust's **`sonic-rs`** across every fixture, and staying ahead of or neck-and-neck with C++23 **`glaze 9.1.0`** across owned/zero-copy decode, multi-object encode, and peak physical memory) over binary size, build speed, and format generality.

Instead of building an intermediate AST or dispatching through runtime `CodingKey` dictionaries, `@DirectJSON` expands at compile time to generate dedicated, tailor-made UTF-8 parsing and serialization code for **each individual `struct` and `enum`** you annotate.

![JSON to Swift Struct: Traditional Codable vs DirectJSON](doc/assets/codable-vs-directjson.svg)

---

## Highlights

- **Zero-Boilerplate Macros**: `@DirectJSON` synthesizes both decoding and encoding (plus `@DirectJSONDecodable`, `@DirectJSONEncodable`, and `@DirectJSONView` for zero-copy views).
- **Rich Swift Modeling**: Supports `struct` (nested types included), unit/`RawRepresentable`/associated-value `enum`s, custom key aliases, defaults, `Date`/`Data`/`UUID`/`URL`, dynamic `JSONValue`/`RawJSON`, and custom codecs.
- **Streaming & Zero-Copy APIs**: Decode from `Data`, `[UInt8]`, `String`, or `RawSpan`; stream arrays (`forEachElement`) and NDJSON (`forEachLine`); encode via buffer reuse (`encode(_:into:)`) or stack-backed `withEncodedSpan`.
- **Strict RFC 8259 & Exact IEEE-754**: Full UTF-8 validation, surrogate pair handling, round-trip exact floating-point formatting, and cold-path line/column diagnostics (`error.diagnostic(in:)`).

---

## Benchmarks (Release Mode, Apple Silicon)

Measured on Apple Silicon (`arm64-apple-darwin`) against `Codable` (`JSONDecoder` / `JSONEncoder`), [`swift-serialization`](https://github.com/swiftlang/swift-serialization), C++23 [`glaze 9.1.0`](https://github.com/stephenberry/glaze) (`-std=c++23 -O3 -mcpu=native -DNDEBUG`, NEON64/NEON), and Rust `sonic-rs 0.5.12` (`-C target-cpu=native`). All multipliers are relative to **`Codable` (`1.0x`)**:

### Decoding Throughput (higher is better)

| Benchmark | Codable (`1.0x`) | swift-serialization | **DirectJSON** | glaze 9.1.0 (C++23) | sonic-rs (Rust) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 1843 MB/s<br>(30.2x) | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | 2393 MB/s<br>(29.8x) | **2578 MB/s**<br>**(32.2x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 MB/s**<br>**(31.4x)** | 1076 MB/s<br>(25.0x) | 551 MB/s<br>(12.8x) |
| **Large Array**<br>(5k items) | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 MB/s**<br>**(24.8x)** | 1322 MB/s<br>(22.4x) | 747 MB/s<br>(12.7x) |
| **Sparse Projection**<br>(1.5k) | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 MB/s**<br>**(14.3x)** | 1296 / 1776\* MB/s<br>(10.5x / 14.3x\*) | 745 MB/s<br>(6.0x) |

*\*`glaze` `1296 MB/s` enables `validate_skipped: true` (full validation matching DirectJSON's default strict skip); `1776 MB/s` uses Glaze's default structural skip (`validate_skipped: false`, vs DirectJSON `fastSkipUnknownValues: true` at `2177 MB/s` Stream).*

### Encoding Throughput (higher is better)

| Benchmark | Codable (`1.0x`) | swift-serialization | **DirectJSON (`Data`)** | glaze 9.1.0 (C++23, `std::string`) | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | 1318 MB/s<br>(25.5x) | **1705 MB/s**<br>**(32.8x)** | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | **2256 MB/s**<br>**(34.8x)** | 2185 MB/s<br>(33.6x) | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | 1478 MB/s<br>(35.2x) | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | 1894 MB/s<br>(33.8x) | 1435 MB/s<br>(25.6x) |

### Peak Physical Memory (lower is better)

| Workload | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned)** | **DirectJSON (Stream)** | glaze 9.1.0 (C++ Owned) | yyjson (C → Struct) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Decode Large Array**<br>(`50k`, `5.68 MB`) | 25.61 MB | 13.05 MB<br>*(2.0x less)* | **6.95 MB**<br>*(3.7x less)* | **16.0 KB** | 11.28 MB<br>*(2.3x less)* | 21.09 MB<br>*(1.2x less)* |
| **Decode Sparse Proj**<br>(`15k`, `7.61 MB`) | 20.91 MB | 2.34 MB<br>*(8.9x less)* | **1.55 MB**<br>*(13.5x less)* | **16.0 KB** | **1.53 MB**<br>*(13.7x less)* | 21.59 MB<br>*(1.0x)* |
| **Encode Large Array**<br>(`50k` → `5.68 MB`) | 34.30 MB | 18.33 MB<br>*(1.9x less)* | **5.72 MB**<br>*(6.0x less)* | — | 9.69 MB<br>*(3.5x less)* | 21.05 MB<br>*(1.6x less)* |

See [Benchmark Detail Explanation](#benchmark-detail-explanation) below for `glaze 9.1.0` (C++23) and `yyjson 0.13.0` (C) head-to-head results, zero-copy (`ZC Array` / `Stream`), `[UInt8]` / `Span` / reused-buffer encoding modes, retained heap & live block counts, array allocation strategies (`adaptive` vs `exactPrescan`), pretty-printed / out-of-order / `stringInterning` workloads, fairness caveats, and reproduction commands.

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
- **Fairness vs `sonic-rs` & Key-Order Sensitivity**: Peak decode speed relies on JSON key order matching Swift property order; out-of-order payloads continue without rewinding via the `_directJSONResume` / `_directJSONUnordered` direct-from-`cur` byte trie state machine. Furthermore, `sonic-rs` supports x86-64 AVX2/AVX-512, mutable lazy DOM editing, and the mature `serde` ecosystem, whereas DirectJSON focuses on Apple Silicon ARM64 NEON.

---

## Benchmark Detail Explanation

### Environment & Baselines

Measured on the same **Apple Silicon (`arm64-apple-darwin`)** machine against identical fixtures (`Benchmarks/fixtures/*.json`):

- **C++23 baseline**: [`glaze 9.1.0`](https://github.com/stephenberry/glaze) (`Benchmarks/GlazeBench`, git submodule), compiled with Apple Clang 21 (`-std=c++23 -O3 -mcpu=native -DNDEBUG`, `NEON64` UTF-8 validation & structural skip, `NEON` string escaping & float formatting) using native aggregate reflection into C++ structs (`std::string` owned and `std::string_view` zero-copy), plus matching Darwin `TASK_VM_INFO` / `malloc_zone_statistics` isolated-process memory probes
- **Rust baseline**: `sonic-rs 0.5.12` (`serde` + NEON), compiled in release mode with `-C target-cpu=native`
- **C baseline**: [`yyjson 0.13.0`](https://github.com/ibireme/yyjson) integrated directly into `Benchmarks/SwiftBench` via SwiftPM (`yyjson_read` / `yyjson_write` pure DOM, plus idiomatic `yyjson_obj_iter_getn` + Swift 6.4 `UTF8Span` owned struct mapping and `yyjson_mut_doc` struct encoding)
- **Swift baselines**: `Codable` (`JSONDecoder` / `JSONEncoder`) and [`swift-serialization`](https://github.com/swiftlang/swift-serialization) (`main`)
- **Benchmark harnesses**: `Benchmarks/SwiftBench` provides both a [`ordo-one/benchmark`](https://github.com/ordo-one/benchmark) suite (`DirectJSONBenchmarks`, with HDR percentile histograms, `malloc`/ARC counters, baseline comparison, and `--allocation-stacks`) and a throughput/memory CLI (`DirectJSONBenchmark`) sharing `BenchFixtures`

All multipliers in the throughput tables below are relative to **`Codable` (`1.0x`)** unless otherwise noted.

### Full Decoding Throughput (Owned / Zero-Copy / Stream)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned / ZC Array / Stream)** | glaze 9.1.0 (C++23, Owned / ZC) | sonic-rs (Rust, Owned / ZC) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 1843 MB/s<br>(30.2x) | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | 2393 MB/s<br>(29.8x) | **2578 MB/s**<br>**(32.2x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 13.78 KB | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 / 1760 MB/s**<br>**(31.4x / 40.9x)** | 1076 / 1098 MB/s<br>(25.0x / 25.5x) | 551 / 640 MB/s<br>(12.8x / 14.9x) |
| **Large Array**<br>(5k items) | 572 KB | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 / 3730 / 3751 MB/s**<br>**(24.8x / 63.2x / 63.6x)** | 1322 / 1744 MB/s<br>(22.4x / 29.6x) | 747 / 929 MB/s<br>(12.7x / 15.7x) |
| **Sparse Projection**<br>(1.5k) | 775 KB | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 / 1977 / 2177\* MB/s**<br>**(14.3x / 15.9x / 17.6x)** | 1776\* / 1786\* MB/s<br>(14.3x / 14.4x) | 745 / 783 MB/s<br>(6.0x / 6.3x) |

*\*`DirectJSON` `2177 MB/s` uses `fastSkipUnknownValues: true` (64-byte NEON bitmask skip) vs `1986 MB/s` strict skip (`1.10x`). `glaze` `1776 / 1786 MB/s` uses its default structural skip (`validate_skipped: false`); with `validate_skipped: true` (strict skip), `glaze` measures `1296 / 1284 MB/s`.*

### Full Encoding Throughput (`Data` / `[UInt8]` / `Span`)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | glaze 9.1.0 (C++23, Fresh / Reused) | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | 1318 MB/s<br>(25.5x) | 1444 MB/s<br>(27.8x) | **4620 MB/s**<br>**(88.8x)** | 1705 / 2289 MB/s<br>(32.8x / 44.0x) | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | 2256 MB/s<br>(34.8x) | 2524 MB/s<br>(38.8x) | **5567 MB/s**<br>**(85.6x)** | 2185 / 3420 MB/s<br>(33.6x / 52.6x) | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | **2407 MB/s**<br>**(57.3x)** | **2516 MB/s**<br>**(59.9x)** | 1478 / 1551 MB/s<br>(35.2x / 36.9x) | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 572 KB | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | **3184 MB/s**<br>**(56.9x)** | **2954 MB/s**<br>**(52.8x)** | 1894 / 1962 MB/s<br>(33.8x / 35.0x) | 1435 MB/s<br>(25.6x) |

### `glaze 9.1.0` (C++23) Head-to-Head Comparison

[`glaze`](https://github.com/stephenberry/glaze) is DirectJSON's closest conceptual peer in C++23: both use compile-time reflection/code generation to parse directly into native structs without building an intermediate DOM. Compiled via `Benchmarks/GlazeBench` with Apple Clang 21 (`-std=c++23 -O3 -mcpu=native -DNDEBUG`, `glz::simd_info`: `NEON64` UTF-8 validation & structural skip, `NEON` string escaping & `zmij` float writing) on the identical fixtures dumped from `DirectJSONBenchmark`. To keep comparisons apples-to-apples, primary decode numbers construct a fresh target struct/vector each iteration (matching DirectJSON, `yyjson`, `sonic-rs`, and `Codable`); C++ in-place target reuse (`glz::read_json(reused, json)`) and explicit-null encoding (`skip_null_members = false`) are also reported separately.

#### Decode: `glaze 9.1.0` (C++23) vs DirectJSON

| Benchmark | Size | glaze (Owned, Fresh)<br>Default / Padded 16B | glaze (ZC `string_view`)<br>Fresh / Reused Target\* | **DirectJSON**<br>**Owned** | **DirectJSON**<br>**ZC View / Stream** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 1843 / 1876 MB/s | — | **2310 MB/s**<br>*(1.25x vs glaze)* | — |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | **2578** / 2574 MB/s | — | 2393 MB/s<br>*(0.93x vs glaze)* | — |
| **Nested Feed** | 13.78 KB | 1076 / 1092 MB/s | 1098 / 1463\* MB/s | **1361 MB/s**<br>*(1.26x vs glaze)* | **1760 MB/s**<br>*(1.60x vs glaze ZC)* |
| **Large Array**<br>(5k items) | 572 KB | 1322 / 1322 MB/s | 1744 / 1879\* MB/s | **1460 MB/s**<br>*(1.10x vs glaze)* | **3730 / 3751 MB/s**<br>*(2.15x vs glaze ZC)* |
| **Sparse Projection**<br>(1.5k, strict skip) | 775 KB | 1296 / 1298 MB/s | 1284 MB/s | **1780 MB/s**<br>*(1.37x vs glaze)* | **1977 / 1994 MB/s**<br>*(1.55x vs glaze ZC)* |
| **Sparse Projection**<br>(1.5k, fastSkip) | 775 KB | 1776 / 1777 MB/s | 1786 / 1808\* MB/s | — | **2177 MB/s**<br>*(1.22x vs glaze ZC)* |
| **Pretty Feed**<br>(`"key" : `) | 24.15 KB | 1659 / 1657 MB/s | — | **1697 MB/s**<br>*(1.02x vs glaze)* | — |
| **Out-of-Order Feed** | 13.78 KB | **1095** / 1090 MB/s | — | 1058 MB/s<br>*(0.97x vs glaze)* | — |

*\*C++ in-place target reuse (`glz::read_json(reused, json)`) retains `std::vector`/`std::string` allocations across iterations (zero reallocations after iteration 1); for owned targets it reaches `1412 MB/s` (`Nested Feed`), `1926 MB/s` (`Large Array`), and `1808 MB/s` (`Sparse fastSkip`).*

#### Encode: `glaze 9.1.0` (C++23) vs DirectJSON

| Benchmark | Size | glaze (Fresh `std::string`)<br>`skip_null` / `nulls` | glaze (Reused `std::string`)<br>`skip_null` / `nulls` | **DirectJSON**<br>**`Data` / `[UInt8]`** | **DirectJSON**<br>**`into:` / `withEncodedSpan`** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | **1705 / 1967 MB/s** | 2289 / 2883 MB/s | 1318 / 1444 MB/s | **2957 / 4620 MB/s**<br>*(1.60x–2.02x Span vs Reused)* |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 2185 / 2182 MB/s | 3420 / 3445 MB/s | **2256 / 2524 MB/s** | **4126 / 5567 MB/s**<br>*(1.62x Span vs Reused)* |
| **Nested Feed** | 13.78 KB | 1478 / 1727 MB/s | 1551 / 1838 MB/s | **2395 / 2407 MB/s**<br>*(1.39x–1.62x vs Fresh)* | **2453 / 2516 MB/s**<br>*(1.37x–1.62x vs Reused)* |
| **Large Array**<br>(5k items) | 572 KB | 1894 / 2160 MB/s | 1962 / 2339 MB/s | **2939 / 3184 MB/s**<br>*(1.36x–1.68x vs Fresh)* | **2932 / 2954 MB/s**<br>*(1.26x–1.51x vs Reused)* |

> **Key architectural takeaways vs `glaze 9.1.0`:**
> - **Where DirectJSON leads**:
>   - **In-order decode & zero-copy views**: DirectJSON's canonical-order SWAR prefix matching avoids hash-table key lookup on ordered payloads (`1.25x` on `Small Struct`, `1.26x` on `Nested Feed`), and adaptive 1st-element preallocation / arena-backed `JSONViewArray` avoids `std::vector` 2x geometric reallocation spikes (`1.60x` on `Nested Feed ZC`, **`2.15x`** on `Large Array 5k ZC/Stream` — even beating Glaze's reused-target ZC by **`2.0x`**).
>   - **Strict & NEON skipping on `Sparse Projection`**: DirectJSON's default strict skip (`1780` owned / `1994 MB/s` stream) beats Glaze's `validate_skipped = true` (`1296` / `1284 MB/s`) by **`1.37x–1.55x`**, and DirectJSON's 64B NEON `fastSkip` (`2177 MB/s`) beats Glaze's structural skip (`1786 MB/s`) by **`1.22x`**.
>   - **Multi-object encoding & stack-buffered small encode**: Upfront `estimatedJSONSize` single-shot buffer sizing plus fused literal key stores push DirectJSON **`1.36x–1.68x`** ahead of Glaze fresh encode (and **`1.26x–1.62x`** ahead of Glaze reused-buffer encode) on `Nested Feed` and `Large Array`, while stack-backed `withEncodedSpan` beats Glaze reused-buffer encode by **`1.6x–2.0x`** on `Small Struct` and `Shared-Prefix`.
>   - **Peak physical memory**: On `50k` Large Array, DirectJSON uses **`1.62x` less peak memory** on owned decode (`6.95 MB` vs `11.28 MB`), **`2.32x` less** on zero-copy decode (`3.09 MB` vs `7.16 MB`), and **`1.69x–1.73x` less** on encode (`5.72 MB` vs `9.69–9.88 MB`), because it avoids `std::vector`/`std::string` geometric doubling peaks and has a smaller Swift struct stride (`64 B` vs C++ `80 B`).
> - **Where `glaze 9.1.0` leads or ties**:
>   - **Key-order-agnostic perfect hashing**: Glaze beats DirectJSON on `Shared-Prefix (16 keys)` (**`2578 MB/s`** vs `2393 MB/s`, `1.08x`, aided by libc++'s 22-byte SSO avoiding heap allocation on the 21-byte `user_session_id`) and edges out DirectJSON on `Out-of-Order Feed` (**`1095 MB/s`** vs `1058 MB/s`, `1.03x`), showing zero slowdown between in-order and scrambled keys. `Pretty Feed` is virtually tied (`1697` vs `1659 MB/s`).
>   - **Small fresh-buffer encode & C++ in-place reuse**: Returning a fresh `std::string` avoids Swift `Data` bridging overhead on `Small Struct` (`1705–1967 MB/s` vs DirectJSON `1318–1444 MB/s`), and C++ callers that reuse an existing target object across calls can eliminate per-call `std::vector`/`std::string` allocations (`1926 MB/s` on `Large Array` owned).
>   - **Ecosystem & multi-format maturity**: Glaze is a production-grade C++23 library supporting JSON, BEVE, CBOR, MessagePack, TOML, YAML, CSV, NDJSON, JSON-RPC, and x86-64 AVX2/AVX-512 + ARM64 NEON + WASM SIMD.

### `yyjson 0.13.0` (C) Head-to-Head Comparison

Measured in the same `DirectJSONBenchmark` Release binary linking [`yyjson 0.13.0`](https://github.com/ibireme/yyjson). To ensure maximum fairness to `yyjson`, typed Swift extraction uses `yyjson`'s fastest single-pass ordered object iterator (`yyjson_obj_iter_getn`) together with the exact same Swift 6.4 `String(copying: UTF8Span(unchecked:))` string constructor used by `DirectJSON`, and encoding returns `Data(bytesNoCopy:deallocator: .free)` with zero extra copies.

#### Decode: `yyjson 0.13.0` (C) vs DirectJSON

| Benchmark | Size | yyjson (C)<br>Pure DOM (`yyjson_read`) | yyjson (C)<br>→ Swift Owned Struct | **DirectJSON**<br>**Owned** | **DirectJSON**<br>**ZC View / Stream** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 1368 MB/s | 1007 MB/s | **2344 MB/s**<br>*(2.33x vs yySwift / 1.71x vs DOM)* | — |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 2327 MB/s | 1521 MB/s | **2390 MB/s**<br>*(1.57x vs yySwift / 1.03x vs DOM)* | — |
| **Nested Feed** | 13.78 KB | 1696 MB/s | 1017 MB/s | **1355 MB/s**<br>*(1.33x vs yySwift)* | **1760 MB/s**<br>*(1.04x vs DOM)* |
| **Large Array**<br>(5k items) | 572 KB | 2279 MB/s | 1033 MB/s | **1459 MB/s**<br>*(1.41x vs yySwift)* | **3751 MB/s**<br>*(1.65x vs DOM)* |
| **Sparse Projection**<br>(1.5k) | 775 KB | 1953 MB/s | 1667 MB/s | **1778 MB/s**<br>*(1.07x vs yySwift)* | **1994 / 2177\* MB/s**<br>*(1.02x / 1.11x\* vs DOM)* |
| **Pretty Feed**<br>(`"key" : `) | 24.15 KB | **2517 MB/s** | 1419 MB/s | **1697 MB/s**<br>*(1.20x vs yySwift)* | — |
| **Out-of-Order Feed** | 13.78 KB | **1677 MB/s** | 748 MB/s | **1058 MB/s**<br>*(1.41x vs yySwift)* | — |

#### Encode: `yyjson 0.13.0` (C) vs DirectJSON

| Benchmark | Size | yyjson (C)<br>Pure DOM (`yyjson_write`) | yyjson (C)<br>Swift Struct → `mut_doc` → `Data` | **DirectJSON**<br>**(`encode -> Data`)** | **DirectJSON**<br>**(`withEncodedSpan`)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 2186 MB/s | 500 MB/s | **1325 MB/s**<br>*(2.65x vs yyStruct)* | **4617 MB/s**<br>*(2.11x vs DOM Write)* |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 2585 MB/s | 957 MB/s | **2244 MB/s**<br>*(2.35x vs yyStruct)* | **5589 MB/s**<br>*(2.16x vs DOM Write)* |
| **Nested Feed** | 13.78 KB | 2230 MB/s | 1203 MB/s | **2392 MB/s**<br>*(1.99x vs yyStruct / 1.07x vs DOM)* | **2511 MB/s**<br>*(1.13x vs DOM Write)* |
| **Large Array**<br>(5k items) | 572 KB | **3180 MB/s** | 1616 MB/s | **2945 MB/s**<br>*(1.82x vs yyStruct)* | **2901 MB/s** |

> **Key architectural takeaways vs `yyjson`:**
> - **Schema-direct beats two-pass DOM-to-struct across all workloads**: Across all 7 decode workloads (including `Sparse Projection`, `Pretty Feed`, and `Out-of-Order Feed`) and all 4 struct encode workloads, `DirectJSON` outperforms `yyjson` → Swift Struct by **1.07x–2.33x** on decode and **1.82x–2.65x** on encode—eliminating intermediate DOM construction, peak DOM memory, and manual C-bridging boilerplate.
> - **Direct-from-`cur` unordered & pretty dispatch**: On `Pretty Feed` (Foundation `.prettyPrinted` with random key order, `"key" : ` spaces around colons, and 2–10 space nested indentation) and `Out-of-Order Feed`, direct-from-`cur` max-entropy byte-trie dispatch, parallel 16B indentation skipping, zero-argument `_directJSONUnordered`, nil-guarded ARC assignments, and inlined loop-free `parseDouble()` push `DirectJSON` to **1697 MB/s** (**1.20x** vs `yyjson` → Swift Struct) and **1058 MB/s** (**1.41x** vs `yyjson` → Swift Struct).
> - **Zero-copy views surpass pure C DOM parsing**: `@DirectJSONView` hits **3751 MB/s** on `Large Array` (`1.65x` faster than `yyjson_read` DOM construction alone), **1760 MB/s** on `Nested Feed` (`1.04x` vs DOM), and **1994 MB/s** strict / **2177 MB/s** `fastSkip` on `Sparse Projection` (`1.02x` / `1.11x` vs DOM).
> - **Where `yyjson` wins**: Pure schema-less dynamic tree parsing (`yyjson_read` DOM vs Swift `JSONValue`) where no typed Swift struct materialization is needed.

### Pretty-Printed, Out-of-Order & Repeated-String Workloads

| Benchmark | Size | Baseline / Mode | **DirectJSON** | Notes |
| :--- | :---: | :--- | :---: | :--- |
| **Pretty Feed** | 24.15 KB | Codable `74 MB/s (1.0x)`<br>swift-serialization `351 MB/s (4.7x)`<br>yyjson → Swift `1419 MB/s (19.2x)`<br>glaze 9.1.0 `1659 MB/s (22.4x)` | **1697 MB/s**<br>**(22.8x)** | Foundation `.prettyPrinted` (random key order + `"key" : ` + 2–10 space indent) |
| **Out-of-Order Feed** | 13.78 KB | Codable `43 MB/s (1.0x)`<br>swift-serialization `214 MB/s (5.0x)`<br>yyjson → Swift `748 MB/s (17.4x)`<br>glaze 9.1.0 **`1095 MB/s (25.5x)`** | 1072 MB/s<br>(24.6x) | Zero-arg `_directJSONUnordered` + direct-from-`cur` byte trie + fused comma/indent stepping |
| **Repeated-String Logs**<br>(5k) | 810.5 KB | `stringInterning: false` = `1018 MB/s` | **2503 MB/s**<br>*(`2.46x`)* | `stringInterning: true` on `>= 16 B` strings via `utf8Span` |
| **Sparse Stream Skip**<br>(1.5k) | 775.0 KB | Strict Skip = `1986 MB/s` | **2177 MB/s**<br>*(`1.10x`)* | `fastSkipUnknownValues: true` (64-byte NEON + register-resident unknown-field skipper) |

### Memory Footprint Comparison (`Codable` vs `swift-serialization` vs `yyjson` vs `glaze` vs `DirectJSON`)

Measured via Darwin `TASK_VM_INFO` (`ledger_phys_footprint_peak` / `phys_footprint`) and `malloc_zone_statistics` inside isolated Release child processes (median of 3 runs per engine, keeping decoded/encoded outputs alive during measurement). Multi-megabyte contiguous `Data` / array backing buffers use VM large allocations captured directly in `Peak Phys Delta` and `Retained Phys`. Note that for `yyjson`, freeing the intermediate `yyjson_doc` / `yyjson_mut_doc` immediately drops `Retained Malloc` back to the Swift output size, while Darwin's `libmalloc` retains freed arena pages in `Retained Phys` until OS memory pressure; `Peak Phys Delta` captures the true simultaneous DOM + Swift struct peak. Similarly, for `glaze`, `std::vector` / `std::string` 2x geometric doubling creates a transient peak (`shrink_to_fit` reduces final `Retained Malloc` to `6.12 MB` on `50k` items, at the cost of a higher `15.13 MB` transient reallocation peak), whereas DirectJSON's `exactPrescan` prescans before allocating.

#### Decode Memory: Large Array (`50k` items, `5.68 MB` JSON)

| Engine | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **Codable**<br>(`JSONDecoder`) | 25.61 MB | 25.61 MB | 9.86 MB | 50,925 |
| **yyjson**<br>(`C -> Swift Struct`) | 21.09 MB | 21.09 MB | 6.88 MB | 50,040 |
| **glaze 9.1.0**<br>(Owned, `shrink_to_fit`) | 15.13 MB | 15.13 MB | **6.12 MB** | 50,141 |
| **swift-serialization** | 13.05 MB | 13.05 MB | 9.82 MB | 50,040 |
| **glaze 9.1.0**<br>(Owned, default) | 11.28 MB | 11.28 MB | 7.30 MB | 50,142 |
| **glaze 9.1.0**<br>(ZeroCopy, `string_view`) | 7.16 MB | 7.16 MB | 4.00 MB | **1** |
| **DirectJSON**<br>(Owned, `adaptive`) | **6.95 MB**<br>*(3.7x vs Codable / 1.6x vs glaze)* | 6.95 MB | 7.51 MB | 50,040 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **6.95 MB**<br>*(3.7x vs Codable / 1.6x vs glaze)* | 6.95 MB | 6.88 MB | 50,040 |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **3.09 MB**<br>*(8.3x vs Codable / 2.3x vs glaze ZC)* | 3.09 MB | 3.69 MB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

#### Decode Memory: Sparse Projection (`15k` items, `7.61 MB` JSON)

| Engine | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **yyjson**<br>(`C -> Swift Struct`) | 21.59 MB | 21.59 MB | 1.49 MB | 15,001 |
| **Codable**<br>(`JSONDecoder`) | 20.91 MB | 20.91 MB | 1.67 MB | 15,001 |
| **swift-serialization** | 2.34 MB | 2.34 MB | 1.67 MB | 15,001 |
| **DirectJSON**<br>(Owned, `adaptive`) | 1.55 MB<br>*(13.5x vs Codable / 13.9x vs yyjson)* | 1.55 MB | 1.57 MB | 15,001 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **1.53 MB**<br>*(13.7x vs Codable / 14.1x vs yyjson)* | 1.53 MB | 1.49 MB | 15,001 |
| **glaze 9.1.0**<br>(Owned, default / `shrink`) | **1.53 MB**<br>*(libc++ 22B SSO)* | 1.53 MB | **768.0 / 704.0 KB** | **1** |
| **glaze 9.1.0**<br>(ZeroCopy, `string_view`) | 1.31 MB | 1.31 MB | 640.0 KB | **1** |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **624.0 KB**<br>*(34.3x vs Codable / 2.1x vs glaze ZC)* | 624.0 KB | 672.2 KB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

#### Encode Memory: Large Array (`50k` items → `5.68 MB` JSON)

| Engine | Peak Phys Delta | Retained Phys |
| :--- | :---: | :---: |
| **Codable**<br>(`JSONEncoder`) | 34.30 MB | 17.64 MB |
| **yyjson**<br>(`Struct -> mut_doc -> Data`) | 21.05 MB | 21.05 MB |
| **swift-serialization** | 18.33 MB | 18.33 MB |
| **glaze 9.1.0**<br>(`write_json`, default / `nulls`) | 9.69 / 9.88 MB | 9.69 / 9.88 MB |
| **DirectJSON**<br>(`encode -> Data`) | **5.72 MB**<br>*(6.0x vs Codable / 1.7x vs glaze)* | **5.72 MB** |

### Array Allocation Strategy Comparison (`adaptive` vs `exactPrescan`)

The table below reports decode throughput (`MB/s`), allocated backing buffer memory (`capacity * MemoryLayout<Element>.stride`), and `(capacity/length)` alongside the theoretical minimum buffer size (`length * stride`):

| Workload | JSON Size | Min Buf | `adaptive` (1st-elem sample) | `exactPrescan` (64B SIMD prescan) |
| :--- | :---: | :---: | :---: | :---: |
| **Large Array 5k**<br>(Owned) | 572.1 KB | 312.5 KB | **1464 MB/s** · 383.9 KB<br>(`6143/5000`) | 1117 MB/s · **319.9 KB**<br>(`5119/5000`) |
| **Large Array 5k**<br>(ZeroCopy) | 572.1 KB | 312.5 KB | **3710 MB/s** · 371.1 KB<br>(`5937/5000`) | 2046 MB/s · **312.5 KB**<br>(`5000/5000`) |
| **Sparse Proj 1.5k**<br>(Owned) | 775.0 KB | 58.6 KB | **1774 MB/s** · 80.0 KB<br>(`2047/1500`) | 1306 MB/s · **63.9 KB**<br>(`1637/1500`) |
| **Sparse Proj 1.5k**<br>(ZeroCopy) | 775.0 KB | 58.6 KB | **1980 MB/s** · 66.8 KB<br>(`1710/1500`) | 1414 MB/s · **58.6 KB**<br>(`1500/1500`) |
| **Nested Feed** | 13.8 KB | 2.0 KB | **1365 MB/s** · 2.4 KB<br>(`31/25`) | 1075 MB/s · **2.0 KB**<br>(`25/25`) |
| **Dense Ints**<br>(100k) | 575.1 KB | 781.2 KB | **1608 MB/s** · 1.03 MB<br>(`135164/100000`) | 1328 MB/s · **784.0 KB**<br>(`100348/100000`) |
| **Skewed**<br>`[1, 1MB string]` | 976.6 KB | 32 B | 18718 MB/s · 1.02 MB<br>(`66558/2`) | 9157 MB/s · **32 B**<br>(`2/2`) |
| **Skewed**<br>`[50KB, 5k items]` | 86.8 KB | 78.1 KB | **1634 MB/s** · 96.0 KB<br>(`6142/5001`) | 1370 MB/s · **80.0 KB**<br>(`5118/5001`) |

> **Why `exactPrescan` uses near-optimal memory:**
> - **Single exact allocation, zero reallocations**: `exactPrescan` determines the exact element count via a 64-byte NEON bracket/comma pass before creating `Array(capacity:)` or arena-backed `JSONViewArray`, reserving only the minimum buffer in one shot—completely avoiding `2x` geometric growth spikes and wasted tail capacity (`784.0 KB` vs `1.03 MB` on `Dense Ints`, `58.6 KB` exact on `Sparse Proj ZC`, `312.5 KB` exact on `Large Array 5k ZC`, and **`32 B`** vs `1.02 MB` on the skewed 2-element array).
> - **Choosing a strategy**: `.adaptive` is enabled by default for maximum single-pass throughput on uniform arrays; opt into `.exactPrescan` for memory-constrained environments, large arrays, or untrusted/highly skewed element sizes where deterministic memory footprint matters most (backed by both a strict $O(N)$ high-water-mark guard and a `4x` input-byte preallocation cap against delimiter-flood OOM).

### Benchmarking Caveats & Fairness Notes

- **Canonical Key Ordering in Fixtures**: The `Small Struct`, `Shared-Prefix`, and `Large Array` fixtures match property declaration order (`Nested Feed` places `note` before `items` on `OrderRecord`, so it exercises zero-rewind `_directJSONResume` continuation). Payloads with reordered keys or extra whitespace between keys enter `_directJSONUnordered` / `_directJSONResume` direct-from-`cur` byte trie dispatch, narrowing the gap against general-purpose parsers.
- **Zero-Copy vs Owned Strings**: `DirectJSON (ZC Array / Stream)` uses `@DirectJSONView` + `JSONStringSlice` + arena-backed `JSONViewArray` (`sonic-rs` zero-copy similarly borrows `&str`), avoiding per-string heap allocations that `Owned` decoders must pay. Both `JSONStringSlice` and `JSONViewArray` are native Swift 6.4 `~Escapable` types, so the compiler statically prevents them from escaping their callback scope.
- **Small-String Optimization (SSO) & Validation Defaults across Languages**: On 64-bit macOS, libc++ `std::string` (`glaze`, 24 B) inlines strings up to **22 bytes** (so `Shared-Prefix`'s 21-byte `user_session_id` and all 15k `Sparse Projection` `"Catalog Product N"` strings avoid heap allocation in C++), Swift `String` (16 B) inlines up to **15 bytes**, and Rust `String` (`sonic-rs`) allocates on the heap for every non-empty string. Note also that `glaze`'s default `error_on_missing_keys = false` does not enforce required-field presence (unlike DirectJSON's presence bitmask), while `glaze` v9.1.0 does enable `validate_utf8 = true` by default (matching DirectJSON). Additionally, the benchmark fixtures use unescaped ASCII strings and 0–4 fractional-digit `Double`s (hitting DirectJSON's 0–4 digit `Double` encoding fast path).
- **Stack Buffer vs Heap Allocation in Small Encode**: For small payloads (`estimatedSize <= 1024 B`), `withEncodedSpan` encodes onto a stack `withUnsafeTemporaryAllocation` buffer and exposes a scoped `Span<UInt8>`, avoiding `malloc`/`free` overhead compared to returning an owned `Data` (`Codable`), `[UInt8]` (`swift-serialization`), or `Vec<u8>` (`sonic-rs`).
- **Encode Throughput Byte-Count Basis**: Encode `MB/s` is computed from each encoder's own output byte length. Because DirectJSON emits explicit `"key":null` for `nil` optionals (whereas `JSONEncoder` omits `nil` keys), DirectJSON emits ~10% more bytes on payloads containing `nil` fields, making `MB/s` multipliers slightly higher than pure wall-clock speedups.
- **Input Buffer Representation**: `DirectJSON` and `swift-serialization` decode directly from `RawSpan` (`bytes.span.bytes`), `yyjson` decodes from `const char *` + length, and `sonic-rs` decodes from `&[u8]`, whereas `Foundation.JSONDecoder` requires `Data`. On micro payloads (`Small Struct`, 0.21 KB), `DirectJSONDecoder.decode(from: Data)` adds ~13 ns per call for `Data.withUnsafeBytes` bridging (~12–15% on 0.2 KB payloads; `< 0.1%` on multi-KB payloads).

### Running Tests & Benchmarks

```bash
# Run the Swift Testing suite
swift test

# Run the ordo-one/benchmark suite (HDR histograms, malloc/ARC counters, baseline compare)
swift package --package-path Benchmarks/SwiftBench benchmark
swift package --package-path Benchmarks/SwiftBench benchmark --filter ".*PrettyFeed.*"
swift package --package-path Benchmarks/SwiftBench benchmark --allocation-stacks --filter ".*PrettyFeed/DirectJSON.*"

# Run the Release throughput summary tables (Codable, swift-serialization, DirectJSON, yyjson)
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark

# Run the isolated-subprocess memory footprint benchmark
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --memory

# Dump shared fixtures (all 7 throughput + 2 memory payloads) for C++ glaze and Rust sonic-rs
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --dump-fixtures Benchmarks/fixtures

# Compare against C++23 glaze 9.1.0 (throughput + isolated-process peak memory)
git submodule update --init Benchmarks/GlazeBench/glaze
make -C Benchmarks/GlazeBench run FIXTURES=../fixtures
make -C Benchmarks/GlazeBench memory FIXTURES=../fixtures

# Compare against Rust sonic-rs on identical fixtures
cargo run --manifest-path Benchmarks/SonicRSBench/Cargo.toml --release -- Benchmarks/fixtures
```
