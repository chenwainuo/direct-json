# Benchmarks & Memory Analysis

[Back to README](../README.md)

## Environment & Baselines

Measured on the same **Apple Silicon (`arm64-apple-darwin`)** machine against identical fixtures (`Benchmarks/fixtures/*.json`):

- **Rust baseline**: `sonic-rs 0.5.12` (`serde` + NEON), compiled in release mode with `-C target-cpu=native`
- **Swift baselines**: `Codable` (`JSONDecoder` / `JSONEncoder`) and [`swift-serialization`](https://github.com/swiftlang/swift-serialization) (`main`)

All multipliers in the throughput tables below are relative to **`Codable` (`1.0x`)**.

---

## Decoding Throughput (MB/s, higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned / ZC Array / Stream)** | sonic-rs (`Rust ref`, Owned / ZC) |
| :--- | :---: | :---: | :---: | :--- | :---: |
| **Small Struct** | 0.21 KB | 54 (1.0x) | 353 (6.5x) | **1731 (32.1x)** | 768 (14.2x) |
| **Shared-Prefix (16 keys)** | 0.49 KB | 75 (1.0x) | 306 (4.1x) | **1615 (21.5x)** | 996 (13.3x) |
| **Medium Nested Feed** | 13.78 KB | 39 (1.0x) | 211 (5.4x) | **871 (22.3x)** / **1142 (29.3x)** | 549 (14.1x) / 636 (16.3x) |
| **Large Array (5k items)** | 572 KB | 58 (1.0x) | 289 (5.0x) | **1202 (20.7x)** / **3689 (63.6x)** / **3581 (61.7x)** | 743 (12.8x) / 976 (16.8x) |
| **Sparse Projection (1.5k)** | 775 KB | 120 (1.0x) | 341 (2.8x) | **1389 (11.6x)** / **1548 (12.9x)** / **1914\* (16.0x)** | 777 (6.5x) / 790 (6.6x) |

*\*`1914 MB/s` uses `fastSkipUnknownValues: true` (64-byte NEON bitmask skip) vs `1558 MB/s` strict skip (`1.23x`).*

---

## Encoding Throughput (MB/s, higher is better)

| Benchmark | Size | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | sonic-rs (`Rust ref`, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 53 (1.0x) | 219 (4.1x) | **1035 (19.5x)** | **1349 (25.5x)** | **4355 (82.2x)** | 1121 (21.2x) |
| **Shared-Prefix (16 keys)** | 0.39 KB | 64 (1.0x) | 291 (4.5x) | **2056 (32.1x)** | **2166 (33.8x)** | **4590 (71.7x)** | 1282 (20.0x) |
| **Medium Nested Feed** | 13.78 KB | 43 (1.0x) | 286 (6.7x) | **2262 (52.6x)** | **2239 (52.1x)** | **2345 (54.5x)** | 1157 (26.9x) |
| **Large Array (5k items)** | 572 KB | 55 (1.0x) | 390 (7.1x) | **2656 (48.3x)** | **2676 (48.7x)** | **2687 (48.9x)** | 1437 (26.1x) |

---

## Pretty-Printed, Out-of-Order & Repeated-String Workloads

| Benchmark | Size | Baseline / Mode | **DirectJSON** | Notes |
| :--- | :---: | :--- | :--- | :--- |
| **Pretty Medium Feed** | 24.15 KB | Codable `75 MB/s (1.0x)` · swift-serialization `364 MB/s (4.9x)` | **974 MB/s (13.0x)** | Inline `\n` + space indentation skipping |
| **Out-of-Order Feed** | 13.78 KB | Codable `42 MB/s (1.0x)` · swift-serialization `212 MB/s (5.0x)` | **723 MB/s (17.2x)** | Radix Trie `switch` + fused `readKeySliceAndColon` |
| **Repeated-String Logs (5k)** | 810.5 KB | `stringInterning: false` = `928 MB/s` | **2500 MB/s** *(`2.70x`)* | `stringInterning: true` on `>= 16 B` strings |
| **Sparse Stream Skip (1.5k)** | 775.0 KB | Strict Skip = `1558 MB/s` | **1914 MB/s** *(`1.23x`)* | `fastSkipUnknownValues: true` (64-byte NEON) |

---

## Array Allocation Strategy Comparison (`adaptive` vs `exactPrescan`)

The table below reports decode throughput (`MB/s`), allocated Swift `ContiguousArrayBuffer` memory (`capacity * MemoryLayout<Element>.stride`), and `(capacity/length)` alongside the theoretical minimum buffer size (`length * stride`):

| Workload | JSON Size | Min Buf | `adaptive` (1st-elem sample) | `exactPrescan` (64B SIMD prescan) |
| :--- | :---: | :---: | :--- | :--- |
| **Large Array 5k (Owned)** | 572.1 KB | 312.5 KB | **1199 MB/s** · 383.9 KB (`6143/5000`) | 950 MB/s · **319.9 KB** (`5119/5000`) |
| **Large Array 5k (ZeroCopy)** | 572.1 KB | 312.5 KB | **3638 MB/s** · 383.9 KB (`6143/5000`) | 2089 MB/s · **319.9 KB** (`5119/5000`) |
| **Sparse Proj 1.5k (Owned)** | 775.0 KB | 58.6 KB | **1413 MB/s** · 80.0 KB (`2047/1500`) | 1074 MB/s · **63.9 KB** (`1637/1500`) |
| **Sparse Proj 1.5k (ZeroCopy)** | 775.0 KB | 58.6 KB | **1517 MB/s** · 80.0 KB (`2047/1500`) | 1163 MB/s · **63.9 KB** (`1637/1500`) |
| **Medium Feed (Nested)** | 13.8 KB | 2.0 KB | **873 MB/s** · 3.0 KB (`38/25`) | 751 MB/s · **2.0 KB** (`25/25`) |
| **Dense Ints (100k)** | 575.1 KB | 781.2 KB | **1248 MB/s** · 1.03 MB (`135164/100000`) | 993 MB/s · **784.0 KB** (`100348/100000`) |
| **Skewed `[1, 1MB string]`** | 976.6 KB | 32 B | 14222 MB/s · 1.02 MB (`66558/2`) | 7705 MB/s · **32 B** (`2/2`) |
| **Skewed `[50KB, 5k items]`** | 86.8 KB | 78.1 KB | **995 MB/s** · 96.0 KB (`6142/5001`) | 912 MB/s · **80.0 KB** (`5118/5001`) |

> **Why `exactPrescan` uses near-optimal memory:**
> - **Single exact allocation, zero reallocations**: `exactPrescan` determines the exact element count via a 64-byte NEON bracket/comma pass before creating `Array(capacity:)`, reserving only the allocator-rounded (`malloc_good_size`) minimum buffer in one shot—completely avoiding `2x` geometric growth spikes and wasted tail capacity (`784.0 KB` vs `1.03 MB` on `Dense Ints`, `63.9 KB` vs `80.0 KB` on `Sparse Proj`, `319.9 KB` vs `383.9 KB` on `Large Array 5k`, and **`32 B`** vs `1.02 MB` on the skewed 2-element array).
> - **Choosing a strategy**: `.adaptive` is enabled by default for maximum single-pass throughput on uniform arrays; opt into `.exactPrescan` for memory-constrained environments, large arrays, or untrusted/highly skewed element sizes where deterministic memory footprint matters most (backed by a strict high-water-mark guard preserving $O(N)$ worst-case complexity).

---

## Benchmarking Caveats & Fairness Notes

- **Canonical Key Ordering in Fixtures**: The `Small Struct`, `Shared-Prefix`, `Medium Nested Feed`, and `Large Array` fixtures match property declaration order. That exercises DirectJSON's speculative SWAR fast path; payloads with reordered keys or extra whitespace between keys drop into the Radix Trie `switch` fallback, narrowing the gap against general-purpose parsers.
- **Zero-Copy vs Owned Strings**: `DirectJSON (ZC Array / Stream)` uses `@DirectJSONView` + `JSONStringSlice` (`sonic-rs` zero-copy similarly borrows `&str`), avoiding per-string heap allocations that `Owned` decoders must pay.
- **Stack Buffer vs Heap Allocation in Small Encode**: For small payloads (`estimatedSize <= 1024 B`), `withEncodedSpan` encodes onto a stack `withUnsafeTemporaryAllocation` buffer and exposes a scoped `Span<UInt8>`, avoiding `malloc`/`free` overhead compared to returning an owned `Data` (`Codable`), `[UInt8]` (`swift-serialization`), or `Vec<u8>` (`sonic-rs`).

---

## Running Tests & Benchmarks

```bash
# Run the Swift Testing suite
swift test

# Run the Release Swift benchmark
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark

# Compare against Rust sonic-rs on identical fixtures
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --dump-fixtures Benchmarks/fixtures
cargo run --manifest-path Benchmarks/SonicRSBench/Cargo.toml --release -- Benchmarks/fixtures
```
