# Benchmarks & Memory Analysis

[Back to README](../README.md)

## Environment & Baselines

Measured on the same **Apple Silicon (`arm64-apple-darwin`)** machine against identical fixtures (`Benchmarks/fixtures/*.json`):

- **Rust baseline**: `sonic-rs 0.5.12` (`serde` + NEON), compiled in release mode with `-C target-cpu=native`
- **Swift baselines**: `Codable` (`JSONDecoder` / `JSONEncoder`) and [`swift-serialization`](https://github.com/swiftlang/swift-serialization) (`main`)

All multipliers in the throughput tables below are relative to **`Codable` (`1.0x`)**.

---

## Decoding Throughput (higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned / ZC Array / Stream)** | sonic-rs (Rust, Owned / ZC) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 60 MB/s<br>(1.0x) | 344 MB/s<br>(5.7x) | **1827 MB/s**<br>**(30.5x)** | 633 MB/s<br>(10.6x) |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 78 MB/s<br>(1.0x) | 308 MB/s<br>(3.9x) | **2356 MB/s**<br>**(30.2x)** | 1005 MB/s<br>(12.9x) |
| **Nested Feed** | 13.78 KB | 43 MB/s<br>(1.0x) | 209 MB/s<br>(4.9x) | **1020 / 1578 MB/s**<br>**(23.7x / 36.7x)** | 551 / 640 MB/s<br>(12.8x / 14.9x) |
| **Large Array**<br>(5k items) | 572 KB | 58 MB/s<br>(1.0x) | 288 MB/s<br>(5.0x) | **1233 / 3782 / 3497 MB/s**<br>**(21.3x / 65.2x / 60.3x)** | 747 / 929 MB/s<br>(12.9x / 16.0x) |
| **Sparse Projection**<br>(1.5k) | 775 KB | 123 MB/s<br>(1.0x) | 375 MB/s<br>(3.0x) | **1392 / 1486 / 1702\* MB/s**<br>**(11.3x / 12.1x / 13.8x)** | 745 / 783 MB/s<br>(6.1x / 6.4x) |

*\*`1702 MB/s` uses `fastSkipUnknownValues: true` (64-byte NEON bitmask skip) vs `1498 MB/s` strict skip (`1.14x`).*

---

## Encoding Throughput (higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 53 MB/s<br>(1.0x) | 236 MB/s<br>(4.5x) | **1214 MB/s**<br>**(22.9x)** | **1363 MB/s**<br>**(25.7x)** | **4046 MB/s**<br>**(76.3x)** | 1142 MB/s<br>(21.5x) |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 63 MB/s<br>(1.0x) | 316 MB/s<br>(5.0x) | **2000 MB/s**<br>**(31.7x)** | **2376 MB/s**<br>**(37.7x)** | **5427 MB/s**<br>**(86.1x)** | 1302 MB/s<br>(20.7x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 331 MB/s<br>(7.9x) | **2245 MB/s**<br>**(53.5x)** | **2222 MB/s**<br>**(52.9x)** | **2359 MB/s**<br>**(56.2x)** | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 572 KB | 55 MB/s<br>(1.0x) | 438 MB/s<br>(8.0x) | **3005 MB/s**<br>**(54.6x)** | **3036 MB/s**<br>**(55.2x)** | **2855 MB/s**<br>**(51.9x)** | 1435 MB/s<br>(26.1x) |

---

## Pretty-Printed, Out-of-Order & Repeated-String Workloads

| Benchmark | Size | Baseline / Mode | **DirectJSON** | Notes |
| :--- | :---: | :--- | :---: | :--- |
| **Pretty Feed** | 24.15 KB | Codable `73 MB/s (1.0x)`<br>swift-serialization `353 MB/s (4.8x)` | **827 MB/s**<br>**(11.3x)** | SWAR 8-byte space indentation skipping |
| **Out-of-Order Feed** | 13.78 KB | Codable `42 MB/s (1.0x)`<br>swift-serialization `209 MB/s (5.0x)` | **704 MB/s**<br>**(16.8x)** | Single-exit Radix Trie `switch` + zero-call `SIMD2<UInt64>` key scan |
| **Repeated-String Logs**<br>(5k) | 810.5 KB | `stringInterning: false` = `932 MB/s` | **2583 MB/s**<br>*(`2.77x`)* | `stringInterning: true` on `>= 16 B` strings via `utf8Span` |
| **Sparse Stream Skip**<br>(1.5k) | 775.0 KB | Strict Skip = `1498 MB/s` | **1702 MB/s**<br>*(`1.14x`)* | `fastSkipUnknownValues: true` (64-byte NEON) |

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
| **Large Array 5k**<br>(Owned) | 572.1 KB | 312.5 KB | **1202 MB/s** · 383.9 KB<br>(`6143/5000`) | 959 MB/s · **319.9 KB**<br>(`5119/5000`) |
| **Large Array 5k**<br>(ZeroCopy) | 572.1 KB | 312.5 KB | **3693 MB/s** · 371.1 KB<br>(`5937/5000`) | 2076 MB/s · **312.5 KB**<br>(`5000/5000`) |
| **Sparse Proj 1.5k**<br>(Owned) | 775.0 KB | 58.6 KB | **1388 MB/s** · 80.0 KB<br>(`2047/1500`) | 1066 MB/s · **63.9 KB**<br>(`1637/1500`) |
| **Sparse Proj 1.5k**<br>(ZeroCopy) | 775.0 KB | 58.6 KB | **1482 MB/s** · 66.8 KB<br>(`1710/1500`) | 1135 MB/s · **58.6 KB**<br>(`1500/1500`) |
| **Nested Feed** | 13.8 KB | 2.0 KB | **1018 MB/s** · 3.0 KB<br>(`38/25`) | 853 MB/s · **2.0 KB**<br>(`25/25`) |
| **Dense Ints**<br>(100k) | 575.1 KB | 781.2 KB | **1610 MB/s** · 1.03 MB<br>(`135164/100000`) | 1264 MB/s · **784.0 KB**<br>(`100348/100000`) |
| **Skewed**<br>`[1, 1MB string]` | 976.6 KB | 32 B | 15021 MB/s · 1.02 MB<br>(`66558/2`) | 8012 MB/s · **32 B**<br>(`2/2`) |
| **Skewed**<br>`[50KB, 5k items]` | 86.8 KB | 78.1 KB | **1052 MB/s** · 96.0 KB<br>(`6142/5001`) | 968 MB/s · **80.0 KB**<br>(`5118/5001`) |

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
