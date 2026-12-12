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
| **Small Struct** | 0.21 KB | 60 MB/s<br>(1.0x) | 347 MB/s<br>(5.8x) | **2036 MB/s**<br>**(34.1x)** | 633 MB/s<br>(10.6x) |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 78 MB/s<br>(1.0x) | 309 MB/s<br>(4.0x) | **2371 MB/s**<br>**(30.4x)** | 1005 MB/s<br>(12.9x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 208 MB/s<br>(5.0x) | **1100 / 1694 MB/s**<br>**(26.1x / 40.3x)** | 551 / 640 MB/s<br>(13.1x / 15.2x) |
| **Large Array**<br>(5k items) | 572 KB | 59 MB/s<br>(1.0x) | 287 MB/s<br>(4.9x) | **1424 / 3734 / 3578 MB/s**<br>**(24.1x / 63.3x / 60.6x)** | 747 / 929 MB/s<br>(12.7x / 15.7x) |
| **Sparse Projection**<br>(1.5k) | 775 KB | 123 MB/s<br>(1.0x) | 370 MB/s<br>(3.0x) | **1675 / 1849 / 2022\* MB/s**<br>**(13.6x / 15.0x / 16.4x)** | 745 / 783 MB/s<br>(6.1x / 6.4x) |

*\*`2022 MB/s` uses `fastSkipUnknownValues: true` (64-byte NEON bitmask skip) vs `1847 MB/s` strict skip (`1.09x`).*

---

## Encoding Throughput (higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 52 MB/s<br>(1.0x) | 224 MB/s<br>(4.3x) | **1242 MB/s**<br>**(23.9x)** | **1415 MB/s**<br>**(27.2x)** | **4092 MB/s**<br>**(78.7x)** | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 65 MB/s<br>(1.0x) | 309 MB/s<br>(4.8x) | **2189 MB/s**<br>**(33.7x)** | **2449 MB/s**<br>**(37.7x)** | **5486 MB/s**<br>**(84.4x)** | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 328 MB/s<br>(7.8x) | **2304 MB/s**<br>**(54.9x)** | **2313 MB/s**<br>**(55.1x)** | **2436 MB/s**<br>**(58.0x)** | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 572 KB | 57 MB/s<br>(1.0x) | 442 MB/s<br>(7.8x) | **3085 MB/s**<br>**(54.1x)** | **3237 MB/s**<br>**(56.8x)** | **3025 MB/s**<br>**(53.1x)** | 1435 MB/s<br>(25.2x) |

---

## `yyjson 0.13.0` (C) Head-to-Head Comparison

Measured in the same `DirectJSONBenchmark` Release binary linking [`yyjson 0.13.0`](https://github.com/ibireme/yyjson). To ensure maximum fairness to `yyjson`, typed Swift extraction uses `yyjson`'s fastest single-pass ordered object iterator (`yyjson_obj_iter_getn`) together with the exact same Swift 6.4 `String(copying: UTF8Span(unchecked:))` string constructor used by `DirectJSON`, and encoding returns `Data(bytesNoCopy:deallocator: .free)` with zero extra copies.

### Decode: `yyjson 0.13.0` (C) vs DirectJSON

| Benchmark | Size | yyjson (C)<br>Pure DOM (`yyjson_read`) | yyjson (C)<br>→ Swift Owned Struct | **DirectJSON**<br>**Owned** | **DirectJSON**<br>**ZC View / Stream** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 1352 MB/s | 987 MB/s | **2153 MB/s**<br>*(2.18x vs yySwift / 1.59x vs DOM)* | — |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 2277 MB/s | 1506 MB/s | **2376 MB/s**<br>*(1.58x vs yySwift / 1.04x vs DOM)* | — |
| **Nested Feed** | 13.78 KB | 1676 MB/s | 1006 MB/s | **1111 MB/s**<br>*(1.10x vs yySwift)* | **1694 MB/s**<br>*(1.01x vs DOM)* |
| **Large Array**<br>(5k items) | 572 KB | 2254 MB/s | 1019 MB/s | **1430 MB/s**<br>*(1.40x vs yySwift)* | **3734 MB/s**<br>*(1.66x vs DOM)* |
| **Sparse Projection**<br>(1.5k) | 775 KB | 1959 MB/s | 1656 MB/s | **1675 MB/s**<br>*(1.01x vs yySwift)* | **1849 / 2022\* MB/s**<br>*(1.03x\* vs DOM)* |
| **Pretty Feed**<br>(`"key" : `) | 24.15 KB | **2570 MB/s** | **1459 MB/s** | 947 MB/s<br>*(0.65x vs yySwift)* | — |
| **Out-of-Order Feed** | 13.78 KB | 1583 MB/s | 713 MB/s | **737 MB/s**<br>*(1.03x vs yySwift)* | — |

### Encode: `yyjson 0.13.0` (C) vs DirectJSON

| Benchmark | Size | yyjson (C)<br>Pure DOM (`yyjson_write`) | yyjson (C)<br>Swift Struct → `mut_doc` → `Data` | **DirectJSON**<br>**(`encode -> Data`)** | **DirectJSON**<br>**(`withEncodedSpan`)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 2114 MB/s | 489 MB/s | **1233 MB/s**<br>*(2.52x vs yyStruct)* | **4147 MB/s**<br>*(1.96x vs DOM Write)* |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 2543 MB/s | 950 MB/s | **2197 MB/s**<br>*(2.31x vs yyStruct)* | **5469 MB/s**<br>*(2.15x vs DOM Write)* |
| **Nested Feed** | 13.78 KB | 2201 MB/s | 1240 MB/s | **2319 MB/s**<br>*(1.87x vs yyStruct / 1.05x vs DOM)* | **2433 MB/s**<br>*(1.11x vs DOM Write)* |
| **Large Array**<br>(5k items) | 572 KB | **3140 MB/s** | 1593 MB/s | **2972 MB/s**<br>*(1.87x vs yyStruct)* | **3065 MB/s** |

> **Key architectural takeaways vs `yyjson`:**
> - **Schema-direct beats two-pass DOM-to-struct**: Across all 6 compact decode workloads (including `Sparse Projection` and `Out-of-Order Feed`) and all 4 struct encode workloads, `DirectJSON` outperforms `yyjson` → Swift Struct by **1.01x–2.18x** on decode and **1.87x–2.52x** on encode—eliminating intermediate DOM construction, peak DOM memory, and manual C-bridging boilerplate.
> - **Zero-copy views surpass pure C DOM parsing**: `@DirectJSONView` hits **3734 MB/s** on `Large Array` (`1.66x` faster than `yyjson_read` DOM construction alone) and **1694 MB/s** on `Nested Feed`, while `fastSkip` reaches **2022 MB/s** on `Sparse Projection`.
> - **Where `yyjson` wins**: Pure schema-less dynamic tree parsing (`yyjson_read` DOM vs Swift `JSONValue`) and Foundation's `JSONEncoder(.prettyPrinted)` output (`Pretty Feed`, which without `.sortedKeys` combines random per-object key shuffling, `"key" : ` spaces before colons, and 6–10 space nested indentation). On canonical 2-space pretty JSON (`jq`/`yyjson` style), `DirectJSON` stays on the speculative fast path and reaches ~1387 MB/s on `Pretty Feed` and ~1617 MB/s on `Pretty Large Array 5k`.

---

## Pretty-Printed, Out-of-Order & Repeated-String Workloads

| Benchmark | Size | Baseline / Mode | **DirectJSON** | Notes |
| :--- | :---: | :--- | :---: | :--- |
| **Pretty Feed** | 24.15 KB | Codable `74 MB/s (1.0x)`<br>swift-serialization `366 MB/s (4.9x)` | **941 MB/s**<br>**(12.7x)** | Foundation `.prettyPrinted` (random key order + `"key" : ` + 2-space indent) |
| **Out-of-Order Feed** | 13.78 KB | Codable `42 MB/s (1.0x)`<br>swift-serialization `208 MB/s (5.0x)` | **748 MB/s**<br>**(17.7x)** | Single-exit Radix Trie `switch` + inlined `readKeySliceAndColon` & `expectCommaOrObjectEnd` |
| **Repeated-String Logs**<br>(5k) | 810.5 KB | `stringInterning: false` = `1006 MB/s` | **2532 MB/s**<br>*(`2.52x`)* | `stringInterning: true` on `>= 16 B` strings via `utf8Span` |
| **Sparse Stream Skip**<br>(1.5k) | 775.0 KB | Strict Skip = `1847 MB/s` | **2022 MB/s**<br>*(`1.09x`)* | `fastSkipUnknownValues: true` (64-byte NEON) |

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
| **Large Array 5k**<br>(Owned) | 572.1 KB | 312.5 KB | **1428 MB/s** · 383.9 KB<br>(`6143/5000`) | 1095 MB/s · **319.9 KB**<br>(`5119/5000`) |
| **Large Array 5k**<br>(ZeroCopy) | 572.1 KB | 312.5 KB | **3751 MB/s** · 371.1 KB<br>(`5937/5000`) | 2081 MB/s · **312.5 KB**<br>(`5000/5000`) |
| **Sparse Proj 1.5k**<br>(Owned) | 775.0 KB | 58.6 KB | **1676 MB/s** · 80.0 KB<br>(`2047/1500`) | 1249 MB/s · **63.9 KB**<br>(`1637/1500`) |
| **Sparse Proj 1.5k**<br>(ZeroCopy) | 775.0 KB | 58.6 KB | **1849 MB/s** · 66.8 KB<br>(`1710/1500`) | 1337 MB/s · **58.6 KB**<br>(`1500/1500`) |
| **Nested Feed** | 13.8 KB | 2.0 KB | **1109 MB/s** · 3.0 KB<br>(`38/25`) | 920 MB/s · **2.0 KB**<br>(`25/25`) |
| **Dense Ints**<br>(100k) | 575.1 KB | 781.2 KB | **1631 MB/s** · 1.03 MB<br>(`135164/100000`) | 1264 MB/s · **784.0 KB**<br>(`100348/100000`) |
| **Skewed**<br>`[1, 1MB string]` | 976.6 KB | 32 B | 18527 MB/s · 1.02 MB<br>(`66558/2`) | 8966 MB/s · **32 B**<br>(`2/2`) |
| **Skewed**<br>`[50KB, 5k items]` | 86.8 KB | 78.1 KB | **1884 MB/s** · 96.0 KB<br>(`6142/5001`) | 1480 MB/s · **80.0 KB**<br>(`5118/5001`) |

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
