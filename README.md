# DirectJSON (High-Throughput Optimization Branch)

Performance-focused optimization branch of [`kemchenj/direct-json`](https://github.com/kemchenj/direct-json) pushing Swift 6.4 JSON-to-struct decoding up to **11.8 GB/s** (`4.4×–14.6×` faster than Rust `sonic-rs 0.5.12`, `5.0×–12.0×` faster than `serde_json`, `1.01×–4.74×` faster than C `yyjson 0.13.0` Pure DOM, and `1.14×–4.59×` faster than upstream `direct-json` with zero regressions) and encoding up to **7.0 GB/s** (`1.41×–2.82×` faster than `yyjson` Pure C DOM Write).

All default paths remain **100% RFC 8259 & IEEE-754 bit-exact**, verified by **87/87 unit tests** (including `RFC8259ConformanceTests`, `JSONTestSuiteConformanceTests`, `FastFloatAndSIMDSkipTests`, `MacroExpansionTests`, and `DirectStrAndSkipRestTests`).

---

## Benchmarks

Measured on the same **AMD EPYC 9254 (Linux x86_64)** machine in Release mode with parity verification enabled:
- **Swift**: `Swift 6.4.3`, `DirectJSON` (`-c release`)
- **Rust**: `sonic-rs 0.5.12`, `serde_json 1.0.157` (`RUSTFLAGS="-C target-cpu=native" --release`)
- **C**: `yyjson 0.13.0` (`-O3`)

### Decode Throughput (vs Upstream `direct-json`, `sonic-rs`, `serde_json`, and `yyjson` C DOM)

| Workload | Payload | Swift `direct-json` | vs Upstream | vs `sonic-rs` | vs `serde_json` | vs `yyjson` C DOM |
|---|---:|---:|---:|---:|---:|---:|
| **Sparse Proj 1.5k (`skip_rest`)** | 775 KB | **11,811 MB/s** | **4.59×** | **14.58×** | **12.02×** | **4.74×** |
| **Sparse Proj 1.5k (`fast_skip`)** | 775 KB | **7,616 MB/s** | **2.96×** | **9.40×** | **7.75×** | **3.05×** |
| **Shared-Prefix 16k (ZeroCopy)** | 0.49 KB | **6,454 MB/s (73.6 ns)** | **2.67×** | **7.89×** | **7.68×** | **2.37×** |
| **Shared-Prefix 16k (SSO `DirectStr`)** | 0.49 KB | **6,068 MB/s (78.3 ns)** | **2.51×** | **7.42×** | **7.54×** | **2.23×** |
| **Large Array 5k (Stream ZC)** | 572 KB | **5,500 MB/s** | **1.41×** | **7.57×** | **8.14×** | **2.07×** |
| **Small Struct (ZeroCopy)** | 0.21 KB | **5,276 MB/s (39.2 ns)** | **2.74×** | **8.14×** | **7.79×** | **3.11×** |
| **Large Array 5k (Vec ZeroCopy)** | 572 KB | **4,689 MB/s** | **1.14×** | **6.45×** | **6.94×** | **1.76×** |
| **Small Struct (SSO `DirectStr`)** | 0.21 KB | **4,497 MB/s (46.0 ns)** | **2.34×** | **7.60×** | **6.83×** | **2.65×** |
| **Pretty Feed (ZeroCopy)** | 24.2 KB | **3,322 MB/s** | **1.63×** | **5.21×** | **5.00×** | **1.13×** |
| **Nested Feed (ZeroCopy)** | 13.8 KB | **3,002 MB/s** | **1.21×** | **5.87×** | **6.73×** | **1.28×** |
| **Out-of-Order Feed (ZeroCopy)** | 13.8 KB | **2,250 MB/s** | **1.73×** | **4.44×** | **5.17×** | **1.01×** |
| **Nested Feed (SSO `DirectStr`)** | 13.8 KB | **1,778 MB/s** | **1.22×** | **4.61×** | **5.24×** | — |

### Owned Decode & Encode vs Upstream `direct-json` and `yyjson 0.13.0`

| Workload | Upstream `direct-json` | **This Branch** | vs Upstream | vs `yyjson -> Struct` | vs `yyjson` Pure C |
|---|---:|---:|---:|---:|---:|
| **Decode — Small Struct (Owned)** | 1,923 MB/s | **2,885 MB/s** | **1.50×** | **2.91×** | **3.31×** *(DOM)* |
| **Decode — Shared-Prefix 16k (Owned)** | 2,418 MB/s | **3,623 MB/s** | **1.50×** | **2.07×** | **1.33×** *(DOM)* |
| **Decode — Nested Feed (Owned)** | 1,458 MB/s | **1,834 MB/s** | **1.26×** | **1.53×** | 0.78× *(DOM)* |
| **Decode — Large Array 5k (Owned)** | 1,460 MB/s | **1,714 MB/s** | **1.17×** | **1.43×** | 0.64× *(DOM)* |
| **Decode — Sparse Proj 1.5k (Owned)** | 2,007 MB/s | **2,342 MB/s** | **1.17×** | **1.17×** | 0.94× *(DOM)* |
| **Decode — Pretty Feed (Owned)** | 1,680 MB/s | **2,292 MB/s** | **1.36×** | **1.53×** | 0.78× *(DOM)* |
| **Decode — Out-of-Order Feed (Owned)** | 1,103 MB/s | **1,505 MB/s** | **1.36×** | **1.93×** | 0.68× *(DOM)* |
| **Encode — Small Struct (`Span` / `Data`)** | 4,631 / 2,340 MB/s | **5,916 / 2,994 MB/s** | **1.28× / 1.28×** | **7.11× / 3.60×** | **2.55× / 1.29×** |
| **Encode — Shared-Prefix (`Span` / `Data`)** | 4,884 / 3,411 MB/s | **7,001 / 4,408 MB/s** | **1.43× / 1.29×** | **5.29× / 3.33×** | **2.82× / 1.77×** |
| **Encode — Nested Feed (`Span` / `Data`)** | 2,272 / 2,248 MB/s | **3,105 / 3,063 MB/s** | **1.37× / 1.36×** | **2.99× / 2.95×** | **1.61× / 1.59×** |
| **Encode — Large Array 5k (`Span` / `Data`)** | 3,128 / 3,111 MB/s | **4,153 / 4,147 MB/s** | **1.33× / 1.33×** | **2.97× / 2.97×** | **1.41× / 1.41×** |

---

## What Changed

### 1. `CDirectJSONSIMD` C Target (`Sources/CDirectJSONSIMD/`)
- **Runtime-dispatched x86-64 SIMD skip kernels** (`__builtin_cpu_supports` AVX-512BW + VPCLMULQDQ and AVX2 + VPCLMULQDQ, with portable fallback):
  - `dj_skip_container_simd_fast`: 64-byte/iter container skipper with a zero-PCLMUL quote-parity fast path and balanced single-container fast path (used by `skipRestOfObject: true`).
  - `dj_skip_unknown_fields_simd`: 64-byte/iter streaming unknown-field skipper with parallel quote-parity masking, depth-1 balanced container bypass, and exact known-key / escape detection (used by `fastSkipUnknownValues: true`).
- **SIMD string stop-mask scanners**: Pure AVX2 (`dj_string_fast_stop_mask32`), SSE2 (`dj_string_fast_stop_mask16`), and NEON inline helpers (avoiding Zen 4 AVX-512VL `k`-mask stalls).
- **Static `.rodata` constant tables**: `dj_pow10_u64`, 23-entry IEEE-754 exact `dj_pow10_f64` (`1e0`..`1e22`), and 24-entry `dj_mask24_w0/w1/w2` SSO masks (eliminating `swift_once` addressor calls).

### 2. Zero-ARC 23-Byte Inline SSO `DirectStr` (`Sources/DirectJSON/DirectStr.swift`)
- `@frozen public struct DirectStr` stores UTF-8 strings up to **23 bytes** completely inline (`inline(UInt64, UInt64, UInt64)`) with zero heap allocation and zero ARC overhead, falling back to `.heap(String)` at 24+ bytes.
- Constructed branchlessly from 32-byte SIMD scans via `dj_mask24_w0/w1/w2` and encoded directly via unchecked 8-byte stores.

```swift
@DirectJSON
struct Metrics {
    let user_session_id: DirectStr   // 21 bytes -> stored inline, 0 heap allocs
    let user_country_cd: DirectStr   // 2 bytes  -> stored inline, 0 heap allocs
    let metric_value_p99: Double
}
```

### 3. Opt-In `skipRestOfObject` (`Sources/DirectJSON/DirectJSONDecodable.swift`)
- Added `skipRestOfObject: Bool = false` to `DirectJSONDecoder.Configuration`.
- When enabled, once all known fields of a struct are parsed, the decoder skips directly to the object's closing `}` using `dj_skip_container_simd_fast` instead of tokenizing every remaining key/value pair.

```swift
let decoder = DirectJSONDecoder(
    configuration: .init(fastSkipUnknownValues: true, skipRestOfObject: true)
)
```

### 4. Register-Resident Parser & Macro Codegen (`DirectJSONMacro.swift`, `JSONParser.swift`, `JSONViewArray.swift`)
- **Register-resident speculative decoding**: Keeps `cur` and `end` pointers in local registers across consecutive fields, elides `depth` mutations on leaf structs, removes closure thunk overhead on `decode(from:)`, and exits `expectEOF()` immediately when `cur == end`.
- **Single-dispatch radix trie & `@DirectJSONView` unordered init**: Eliminates double-dispatch `switch __dj_field` in unordered/pretty loops and adds `init(_directJSONUnordered:)` to `@DirectJSONView` structs (`<= 8` fields).
- **Compact scalar number fast paths**:
  - 1-digit (`1...9`) and 2-digit (`10...99`) scalar fast paths in `_djParseInt64` / `parseInt64` before 8B/16B SWAR.
  - Compact IEEE-754-exact scalar decimal loop (`<= 15` total digits, `Double(Int64(bitPattern: m)) / dj_pow10_f64(fracLen)`) in `_djParseDouble` / `parseDouble`, shrinking generated code by ~70% per `Double` field and eliminating register spills in `JSONViewArray`.
- **`JSONViewArray` single-inline decode & depth-2 preallocation**: Outlined the one-time first-element decode (`_djDecodeFirstViewElement`) to prevent double-inlining `Element.init(from:)`, and tuned depth-2 arena capacity estimation to eliminate `FeedResponse.orders` reallocations.
- **Cross-module inlining**: Eligible `public struct`s (`<= 16` properties) emit `@inlinable` + `@inline(__always)` with `@usableFromInline` helpers and `@frozen` view/SSO types.

### 5. Unchecked SWAR & Quarter / 2-Decimal / Schubfach Writer (`FastFloat.swift`, `JSONWriter.swift`)
- Pre-sized unchecked buffer writes (`_djBeginUnchecked` / `_djCommitUnchecked`) with fused 8-byte literal key stores (`_djStore8`).
- `_djWriteDoubleUnchecked` layers three exact paths:
  1. **Zero-FP binary-quarter check** (`.0`, `.25`, `.5`, `.75`) in 3 integer instructions.
  2. **Exact 2-decimal-digit fast path** for `[0.01, 1e11)` using hardware `.rounded(.toNearestOrEven)` (`ulp <= 2^-16 << 0.005`, guaranteed unique shortest IEEE-754 decimal).
  3. **Exact Schubfach** fallback for all remaining IEEE-754 doubles.

---

## Trade-offs & Caveats

- **Compile times & binary size**: Emitting `@inlinable` + `@inline(__always)` on `<= 16`-field structs increases release build time and code size in apps with many models.
- **C target**: No longer pure Swift—adds the small dependency-free `CDirectJSONSIMD` C target.
- **ARM64 SIMD parity**: String scanning uses NEON and all Swift/macro/number/`DirectStr`/writer speedups apply on ARM64, but the 64-byte `skip_rest`/`fast_skip` kernels currently use x86-64 VPCLMULQDQ with a portable fallback on ARM64 (a NEON `vmull_p64` port is straightforward follow-up work).
- **`skipRestOfObject: true` validation semantics**: Opt-in only (`default: false`). Skipped trailing fields after all known fields are matched enforce balanced `{}`/`[]`, string termination, EOF, and `maxDepth`, but do not validate token syntax inside ignored values or catch late duplicate keys.
- **Data-shape edge cases**: Negative floats and scientific notation fall back to `parseDoubleSlow()` (exact, non-inlined). `DirectStr` has a 32-byte stride (vs 16 bytes for Swift `String`), so it is best suited for fields whose strings are typically `<= 23` UTF-8 bytes.
- **Public SPI surface**: Uses `@frozen` on `DirectStr`/`JSONStringSlice`/`JSONViewArray` and exposes `public` `_dj*` helpers for cross-module macro inlining (not designed for binary ABI-stable XCFrameworks).

---

## Running Tests & Benchmarks

```bash
# Run the full Swift Testing suite (87 tests across 10 suites)
swift test

# Run the extended zero-copy, DirectStr SSO, and skip_rest benchmark suite
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --extended

# Run head-to-head decode & encode benchmarks against C yyjson 0.13.0
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --yyjson

# Run the full benchmark suite (Foundation, swift-serialization, DirectJSON, yyjson)
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark
```
