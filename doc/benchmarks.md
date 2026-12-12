# Benchmarks & Memory Analysis

[Back to README](../README.md)

## Environment & Baselines

Measured on the same **Apple Silicon (`arm64-apple-darwin`)** machine against identical fixtures (`Benchmarks/fixtures/*.json`):

- **Rust baseline**: `sonic-rs 0.5.12` (`serde` + NEON), compiled in release mode with `-C target-cpu=native`
- **C baseline**: [`yyjson 0.13.0`](https://github.com/ibireme/yyjson) integrated directly into `Benchmarks/SwiftBench` via SwiftPM (`yyjson_read` / `yyjson_write` pure DOM, plus idiomatic `yyjson_obj_iter_getn` + Swift 6.4 `UTF8Span` owned struct mapping and `yyjson_mut_doc` struct encoding)
- **Swift baselines**: `Codable` (`JSONDecoder` / `JSONEncoder`) and [`swift-serialization`](https://github.com/swiftlang/swift-serialization) (`main`)

All multipliers in the throughput tables below are relative to **`Codable` (`1.0x`)** unless otherwise noted.

---

## Decoding Throughput (higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned / ZC Array / Stream)** | sonic-rs (Rust, Owned / ZC) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 59 MB/s<br>(1.0x) | 345 MB/s<br>(5.8x) | **1907 MB/s**<br>**(32.3x)** | 633 MB/s<br>(10.7x) |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 79 MB/s<br>(1.0x) | 306 MB/s<br>(3.9x) | **2388 MB/s**<br>**(30.4x)** | 1005 MB/s<br>(12.7x) |
| **Nested Feed** | 13.78 KB | 43 MB/s<br>(1.0x) | 209 MB/s<br>(4.9x) | **1105 / 1705 MB/s**<br>**(25.7x / 39.7x)** | 551 / 640 MB/s<br>(12.8x / 14.9x) |
| **Large Array**<br>(5k items) | 572 KB | 58 MB/s<br>(1.0x) | 286 MB/s<br>(4.9x) | **1411 / 3723 / 3599 MB/s**<br>**(24.3x / 64.2x / 62.1x)** | 747 / 929 MB/s<br>(12.9x / 16.0x) |
| **Sparse Projection**<br>(1.5k) | 775 KB | 122 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1675 / 1847 / 2019\* MB/s**<br>**(13.7x / 15.1x / 16.5x)** | 745 / 783 MB/s<br>(6.1x / 6.4x) |

*\*`2019 MB/s` uses `fastSkipUnknownValues: true` (64-byte NEON bitmask skip) vs `1847 MB/s` strict skip (`1.09x`).*

---

## Encoding Throughput (higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 51 MB/s<br>(1.0x) | 227 MB/s<br>(4.5x) | **1252 MB/s**<br>**(24.5x)** | **1355 MB/s**<br>**(26.6x)** | **4081 MB/s**<br>**(80.0x)** | 1142 MB/s<br>(22.4x) |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 65 MB/s<br>(1.0x) | 314 MB/s<br>(4.8x) | **2187 MB/s**<br>**(33.6x)** | **2469 MB/s**<br>**(38.0x)** | **5464 MB/s**<br>**(84.1x)** | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 332 MB/s<br>(7.9x) | **2279 MB/s**<br>**(54.3x)** | **2290 MB/s**<br>**(54.5x)** | **2395 MB/s**<br>**(57.0x)** | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 572 KB | 56 MB/s<br>(1.0x) | 447 MB/s<br>(8.0x) | **3037 MB/s**<br>**(54.2x)** | **3163 MB/s**<br>**(56.5x)** | **3037 MB/s**<br>**(54.2x)** | 1435 MB/s<br>(25.6x) |

---

## `yyjson 0.13.0` (C) Head-to-Head Comparison

Measured in the same `DirectJSONBenchmark` Release binary linking [`yyjson 0.13.0`](https://github.com/ibireme/yyjson). To ensure maximum fairness to `yyjson`, typed Swift extraction uses `yyjson`'s fastest single-pass ordered object iterator (`yyjson_obj_iter_getn`) together with the exact same Swift 6.4 `String(copying: UTF8Span(unchecked:))` string constructor used by `DirectJSON`, and encoding returns `Data(bytesNoCopy:deallocator: .free)` with zero extra copies.

### Decode: `yyjson 0.13.0` (C) vs DirectJSON

| Benchmark | Size | yyjson (C)<br>Pure DOM (`yyjson_read`) | yyjson (C)<br>→ Swift Owned Struct | **DirectJSON**<br>**Owned** | **DirectJSON**<br>**ZC View / Stream** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 1379 MB/s | 996 MB/s | **1899 MB/s**<br>*(1.91x vs yySwift / 1.38x vs DOM)* | — |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 2287 MB/s | 1500 MB/s | **2410 MB/s**<br>*(1.61x vs yySwift / 1.05x vs DOM)* | — |
| **Nested Feed** | 13.78 KB | 1675 MB/s | 998 MB/s | **1118 MB/s**<br>*(1.12x vs yySwift)* | **1705 MB/s**<br>*(1.02x vs DOM)* |
| **Large Array**<br>(5k items) | 572 KB | 2257 MB/s | 1026 MB/s | **1410 MB/s**<br>*(1.37x vs yySwift)* | **3723 MB/s**<br>*(1.65x vs DOM)* |
| **Sparse Projection**<br>(1.5k) | 775 KB | 1905 MB/s | 1641 MB/s | **1677 MB/s**<br>*(1.02x vs yySwift)* | **1847 / 2019\* MB/s**<br>*(1.06x\* vs DOM)* |
| **Pretty Feed**<br>(`"key" : `) | 24.15 KB | **2491 MB/s** | **1385 MB/s** | 958 MB/s<br>*(0.69x vs yySwift)* | — |
| **Out-of-Order Feed** | 13.78 KB | 1662 MB/s | 736 MB/s | **771 MB/s**<br>*(1.05x vs yySwift)* | — |

### Encode: `yyjson 0.13.0` (C) vs DirectJSON

| Benchmark | Size | yyjson (C)<br>Pure DOM (`yyjson_write`) | yyjson (C)<br>Swift Struct → `mut_doc` → `Data` | **DirectJSON**<br>**(`encode -> Data`)** | **DirectJSON**<br>**(`withEncodedSpan`)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 2069 MB/s | 486 MB/s | **1264 MB/s**<br>*(2.60x vs yyStruct)* | **4144 MB/s**<br>*(2.00x vs DOM Write)* |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 2531 MB/s | 935 MB/s | **2220 MB/s**<br>*(2.37x vs yyStruct)* | **5460 MB/s**<br>*(2.16x vs DOM Write)* |
| **Nested Feed** | 13.78 KB | 2146 MB/s | 1229 MB/s | **2308 MB/s**<br>*(1.88x vs yyStruct / 1.08x vs DOM)* | **2399 MB/s**<br>*(1.12x vs DOM Write)* |
| **Large Array**<br>(5k items) | 572 KB | **3101 MB/s** | 1590 MB/s | **2965 MB/s**<br>*(1.86x vs yyStruct)* | **2979 MB/s** |

> **Key architectural takeaways vs `yyjson`:**
> - **Schema-direct beats two-pass DOM-to-struct**: Across all 6 compact decode workloads (including `Sparse Projection` and `Out-of-Order Feed`) and all 4 struct encode workloads, `DirectJSON` outperforms `yyjson` → Swift Struct by **1.02x–1.91x** on decode and **1.86x–2.60x** on encode—eliminating intermediate DOM construction, peak DOM memory, and manual C-bridging boilerplate.
> - **Zero-copy views surpass pure C DOM parsing**: `@DirectJSONView` hits **3723 MB/s** on `Large Array` (`1.65x` faster than `yyjson_read` DOM construction alone) and **1705 MB/s** on `Nested Feed`, while `fastSkip` reaches **2019 MB/s** on `Sparse Projection`.
> - **Where `yyjson` wins**: Pure schema-less dynamic tree parsing (`yyjson_read` DOM vs Swift `JSONValue`) and Foundation-style `"key" : ` heavily indented pretty JSON (`Pretty Feed`, where space-before-colon exits speculative key matching and 8–10 space indentation hits the whitespace slow path).

---

## Pretty-Printed, Out-of-Order & Repeated-String Workloads

| Benchmark | Size | Baseline / Mode | **DirectJSON** | Notes |
| :--- | :---: | :--- | :---: | :--- |
| **Pretty Feed** | 24.15 KB | Codable `75 MB/s (1.0x)`<br>swift-serialization `364 MB/s (4.9x)` | **950 MB/s**<br>**(12.7x)** | SWAR 8-byte space indentation skipping + `"key" : ` slow-path fusion |
| **Out-of-Order Feed** | 13.78 KB | Codable `43 MB/s (1.0x)`<br>swift-serialization `206 MB/s (4.8x)` | **770 MB/s**<br>**(17.8x)** | Single-exit Radix Trie `switch` + inlined `readKeySliceAndColon` & `expectCommaOrObjectEnd` |
| **Repeated-String Logs**<br>(5k) | 810.5 KB | `stringInterning: false` = `1027 MB/s` | **2667 MB/s**<br>*(`2.60x`)* | `stringInterning: true` on `>= 16 B` strings via `utf8Span` |
| **Sparse Stream Skip**<br>(1.5k) | 775.0 KB | Strict Skip = `1847 MB/s` | **2019 MB/s**<br>*(`1.09x`)* | `fastSkipUnknownValues: true` (64-byte NEON) |

---

## Memory Footprint Comparison (`Codable` vs `swift-serialization` vs `DirectJSON`)

Measured via Darwin `TASK_VM_INFO` (`ledger_phys_footprint_peak` / `phys_footprint`) and `malloc_zone_statistics` inside isolated Release child processes (median of 3 runs per engine, keeping decoded/encoded outputs alive during measurement). Multi-megabyte contiguous `Data` / array backing buffers use VM large allocations captured directly in `Peak Phys Delta` and `Retained Phys`.

### Decode Memory: Large Array (`50k` items, `5.68 MB` JSON)

| Engine | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **Codable**<br>(`JSONDecoder`) | 25.59 MB | 25.59 MB | 9.85 MB | 50,588 |
| **swift-serialization** | 13.05 MB | 13.05 MB | 9.82 MB | 50,043 |
| **DirectJSON**<br>(Owned, `adaptive`) | **6.95 MB**<br>*(3.7x less)* | 6.95 MB | 7.51 MB | 50,043 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **6.95 MB**<br>*(3.7x less)* | 6.95 MB | **6.88 MB** | 50,043 |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **3.09 MB**<br>*(8.3x less)* | 3.09 MB | 3.69 MB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

### Decode Memory: Sparse Projection (`15k` items, `7.61 MB` JSON)

| Engine | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **Codable**<br>(`JSONDecoder`) | 20.91 MB | 20.91 MB | 1.68 MB | 15,342 |
| **swift-serialization** | 2.34 MB | 2.34 MB | 1.67 MB | 15,001 |
| **DirectJSON**<br>(Owned, `adaptive`) | **1.55 MB**<br>*(13.5x less)* | 1.55 MB | 1.57 MB | 15,001 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **1.55 MB**<br>*(13.5x less)* | 1.55 MB | **1.49 MB** | 15,001 |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **624.0 KB**<br>*(34.3x less)* | 624.0 KB | 672.2 KB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

### Encode Memory: Large Array (`50k` items → `5.68 MB` JSON)

| Engine | Peak Phys Delta | Retained Phys |
| :--- | :---: | :---: |
| **Codable**<br>(`JSONEncoder`) | 34.30 MB | 17.64 MB |
| **swift-serialization** | 18.33 MB | 18.33 MB |
| **DirectJSON**<br>(`encode -> Data`) | **5.72 MB**<br>*(6.0x less)* | **5.72 MB** |

---

## Array Allocation Strategy Comparison (`adaptive` vs `exactPrescan`)

The table below reports decode throughput (`MB/s`), allocated backing buffer memory (`capacity * MemoryLayout<Element>.stride`), and `(capacity/length)` alongside the theoretical minimum buffer size (`length * stride`):

| Workload | JSON Size | Min Buf | `adaptive` (1st-elem sample) | `exactPrescan` (64B SIMD prescan) |
| :--- | :---: | :---: | :---: | :---: |
| **Large Array 5k**<br>(Owned) | 572.1 KB | 312.5 KB | **1416 MB/s** · 383.9 KB<br>(`6143/5000`) | 1087 MB/s · **319.9 KB**<br>(`5119/5000`) |
| **Large Array 5k**<br>(ZeroCopy) | 572.1 KB | 312.5 KB | **3746 MB/s** · 371.1 KB<br>(`5937/5000`) | 2068 MB/s · **312.5 KB**<br>(`5000/5000`) |
| **Sparse Proj 1.5k**<br>(Owned) | 775.0 KB | 58.6 KB | **1681 MB/s** · 80.0 KB<br>(`2047/1500`) | 1246 MB/s · **63.9 KB**<br>(`1637/1500`) |
| **Sparse Proj 1.5k**<br>(ZeroCopy) | 775.0 KB | 58.6 KB | **1846 MB/s** · 66.8 KB<br>(`1710/1500`) | 1337 MB/s · **58.6 KB**<br>(`1500/1500`) |
| **Nested Feed** | 13.8 KB | 2.0 KB | **1091 MB/s** · 3.0 KB<br>(`38/25`) | 918 MB/s · **2.0 KB**<br>(`25/25`) |
| **Dense Ints**<br>(100k) | 575.1 KB | 781.2 KB | **1639 MB/s** · 1.03 MB<br>(`135164/100000`) | 1283 MB/s · **784.0 KB**<br>(`100348/100000`) |
| **Skewed**<br>`[1, 1MB string]` | 976.6 KB | 32 B | 15154 MB/s · 1.02 MB<br>(`66558/2`) | 8156 MB/s · **32 B**<br>(`2/2`) |
| **Skewed**<br>`[50KB, 5k items]` | 86.8 KB | 78.1 KB | **1793 MB/s** · 96.0 KB<br>(`6142/5001`) | 1479 MB/s · **80.0 KB**<br>(`5118/5001`) |

> **Why `exactPrescan` uses near-optimal memory:**
> - **Single exact allocation, zero reallocations**: `exactPrescan` determines the exact element count via a 64-byte NEON bracket/comma pass before creating `Array(capacity:)` or arena-backed `JSONViewArray`, reserving only the minimum buffer in one shot—completely avoiding `2x` geometric growth spikes and wasted tail capacity (`784.0 KB` vs `1.03 MB` on `Dense Ints`, `58.6 KB` exact on `Sparse Proj ZC`, `312.5 KB` exact on `Large Array 5k ZC`, and **`32 B`** vs `1.02 MB` on the skewed 2-element array).
> - **Choosing a strategy**: `.adaptive` is enabled by default for maximum single-pass throughput on uniform arrays; opt into `.exactPrescan` for memory-constrained environments, large arrays, or untrusted/highly skewed element sizes where deterministic memory footprint matters most (backed by both a strict $O(N)$ high-water-mark guard and a `4x` input-byte preallocation cap against delimiter-flood OOM).

---

## Benchmarking Caveats & Fairness Notes

- **Canonical Key Ordering in Fixtures**: The `Small Struct`, `Shared-Prefix`, and `Large Array` fixtures match property declaration order (`Nested Feed` places `note` before `items` on `OrderRecord`, so it exercises zero-rewind `_directJSONResume` continuation). Payloads with reordered keys or extra whitespace between keys enter `_directJSONResume` Radix Trie `switch` dispatch, narrowing the gap against general-purpose parsers.
- **Zero-Copy vs Owned Strings**: `DirectJSON (ZC Array / Stream)` uses `@DirectJSONView` + `JSONStringSlice` + arena-backed `JSONViewArray` (`sonic-rs` zero-copy similarly borrows `&str`), avoiding per-string heap allocations that `Owned` decoders must pay. Both `JSONStringSlice` and `JSONViewArray` are native Swift 6.4 `~Escapable` types, so the compiler statically prevents them from escaping their callback scope.
- **Swift Small-String Optimization (SSO) & Fixture Profile vs `sonic-rs`**: Swift's 64-bit `String` stores `<= 15`-byte ASCII strings inline without `malloc`, whereas Rust `String` allocates on the heap for every non-empty string field. Additionally, the benchmark fixtures use unescaped ASCII strings and 0–4 fractional-digit `Double`s (hitting the 0–4 digit `Double` encoding fast path).
- **Stack Buffer vs Heap Allocation in Small Encode**: For small payloads (`estimatedSize <= 1024 B`), `withEncodedSpan` encodes onto a stack `withUnsafeTemporaryAllocation` buffer and exposes a scoped `Span<UInt8>`, avoiding `malloc`/`free` overhead compared to returning an owned `Data` (`Codable`), `[UInt8]` (`swift-serialization`), or `Vec<u8>` (`sonic-rs`).
- **Encode Throughput Byte-Count Basis**: Encode `MB/s` is computed from each encoder's own output byte length. Because DirectJSON emits explicit `"key":null` for `nil` optionals (whereas `JSONEncoder` omits `nil` keys), DirectJSON emits ~10% more bytes on payloads containing `nil` fields, making `MB/s` multipliers slightly higher than pure wall-clock speedups.
- **Input Buffer Representation**: `DirectJSON` and `swift-serialization` decode directly from `RawSpan` (`bytes.span.bytes`), `yyjson` decodes from `const char *` + length, and `sonic-rs` decodes from `&[u8]`, whereas `Foundation.JSONDecoder` requires `Data`. On micro payloads (`Small Struct`, 0.21 KB), `DirectJSONDecoder.decode(from: Data)` adds ~13 ns per call for `Data.withUnsafeBytes` bridging (~12–15% on 0.2 KB payloads; `< 0.1%` on multi-KB payloads).

---

## Running Tests & Benchmarks

```bash
# Run the Swift Testing suite
swift test

# Run the Release Swift benchmark
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark

# Run the isolated-subprocess memory footprint benchmark
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --memory

# Compare against Rust sonic-rs on identical fixtures
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --dump-fixtures Benchmarks/fixtures
cargo run --manifest-path Benchmarks/SonicRSBench/Cargo.toml --release -- Benchmarks/fixtures
```
