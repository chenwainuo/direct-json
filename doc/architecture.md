# Architecture & Why It Is Fast

[Back to README](../README.md)

## Why It Is Fast

DirectJSON combines compile-time code specialization with low-level Swift 6.4 systems primitives so that neither decoding nor encoding pays for dynamic dispatch, intermediate AST trees, or unnecessary heap allocations:

```mermaid
flowchart TD
    Input["Raw UTF-8 Span / Bytes"] --> SWAR["Speculative SWAR Fast Path (8/4/2 B Key Match)"]
    SWAR -->|"In-order key match"| Parse["Inline Value Parse (NEON SIMD16 / SWAR Int / Eisel-Lemire)"]
    SWAR -->|"Out-of-order, alias, omitted field, or extra whitespace"| Resume["Hand Off Parsed Fields (_directJSONResume)"]
    Resume --> Trie["Radix Trie switch Dispatch"]
    Trie --> Parse
    Parse --> Struct["Construct Swift Struct"]
```

1. [Compile-Time Vertical Specialization & Speculative SWAR Fast Path](#compile-time-vertical-specialization--speculative-swar-fast-path)
2. [ARM64 NEON SIMD16 & 64-Byte Bitmask Scanning](#arm64-neon-simd16--64-byte-bitmask-scanning)
3. [Swift 6.4 Ownership, Zero-Copy Memory & String Interning](#swift-64-ownership-zero-copy-memory--string-interning)
4. [Exact Zero-Allocation Floating-Point Arithmetic](#exact-zero-allocation-floating-point-arithmetic)

### Compile-Time Vertical Specialization & Speculative SWAR Fast Path

Each `@DirectJSON` struct (up to 24 fields without pre-initialized `let` properties, with `@inline(__always)` on compact models up to 8 fields) expands at compile time into a speculative fast path directly inside `init(from:)`. Instead of reading generic tokens into an intermediate tree or hashing field names at runtime, the parser compares entire `"\"key\":"` byte sequences using 8-byte, 4-byte, and 2-byte SWAR (`UInt64` / `UInt32` / `UInt16`) loads and decodes each value straight into the struct's local bindings.

When keys arrive out of order, through `@JSONKey` aliases, with extra whitespace, or with omitted optional/defaulted fields, the parser hands all already-decoded local bindings directly into a single `@inline(never)` continuation (`_directJSONResume`) without rewinding or re-parsing earlier fields. That continuation runs a length-bucketed, max-entropy byte-branched **Radix Trie `switch`** state machine fed by a fused `readKeySliceAndColon()` scanner—avoiding `String` allocation and hash-table lookups during key dispatch. For pretty-printed JSON, `peekNonWhitespaceByte()` skips `\n` plus trailing space indentation inline without calling the slow SIMD whitespace loop.

### ARM64 NEON SIMD16 & 64-Byte Bitmask Scanning

Scalar field decoding peels the first 16-byte `SIMD16<UInt8>` chunk in `parseString()` and `parseStringSlice()` before entering any loop, so short `< 16 B` ASCII strings skip accumulator initialization and finish in a single vector load. Longer strings scan 16 bytes per iteration in parallel for closing quotes, backslashes, control characters, and high-bit UTF-8 bytes (`>= 0x80`), deferring UTF-8 multi-byte validation until a high bit is actually observed. Short positive `Int`/`Int64` fields use an inline scalar fast path, while `UInt64`, negative, and long integers parse 8 digits at a time via SWAR arithmetic.

Whole-container structural scanning—used by both `exactPrescan` array counting (`prescanArrayCount()`) and opt-in `fastSkipUnknownValues` (`skipContainerFastSIMD()`)—operates in **64-byte (`4 × SIMD16`)** blocks. Vector comparisons pack into 64-bit masks via pairwise-add `simd64ToBitmask64`, resolve backslash-escaped quotes in $O(1)$ bit-parallel carry arithmetic (`simd64StringMask`), and step `64` bytes per iteration whenever braces remain balanced. On the encode side, `JSONWriter.writeQuotedUTF8` reads contiguous bytes directly via `value.utf8Span.span`, reserves worst-case `+34 B` capacity up front, and emits speculative 16-byte stores followed by strictly in-bounds 8-byte/4-byte SWAR and scalar tail loops.

### Swift 6.4 Ownership, Zero-Copy Memory & String Interning

Parser and writer cursors (`_DirectJSONParser`, `JSONWriter`, `JSONReader`) are `~Copyable` stack structs with linear ownership and compact typed throws (`MemoryLayout<DirectJSONError>.stride <= 16`). Rich diagnostics (line numbers, columns, and caret-highlighted snippets) are computed lazily on the cold `error.diagnostic(in:)` error path so hot stack frames stay small. Hot lookup tables (`pow10Table`, `floatPow10Table`, Eisel-Lemire 128-bit split powers, Ryū split tables, Base64 decoding table, and the 256 B escaped-string scratch buffer) reside in fixed-size `InlineArray` storage indexed with `[unchecked:]`.

Decoded arrays are constructed in place via `Array(capacity:) { OutputSpan<Element> }` with zero intermediate array copies, while zero-copy views (`@DirectJSONView` + `JSONStringSlice` / `RawJSONSlice`) store scoped pointers directly into the caller's input buffer to avoid per-string heap allocations (guarded against escaping `@DirectJSON` models by `_directJSONCheckEscapable()`, though callers must not let view values escape the `withDecoded` / `forEachElement` / `forEachLine` closure). When owned `String` values are required on repetitive catalog or log payloads (`>= 16 B` keys/tags), enabling `stringInterning: true` consults a 128-slot direct-mapped per-parse cache to reuse matching `String` instances. During encoding, `@DirectJSON` synthesizes `_directJSONStaticSize` and `_directJSONEstimatedSize` so payloads `<= 1024 B` stay on a 1 KB stack buffer (`withUnsafeTemporaryAllocation`) for `withEncodedSpan` (scoped via `JSONWriter.withSpan`) and small `Data`/`[UInt8]` outputs; larger payloads write directly into `Array<UInt8>(capacity:) { OutputSpan }` in `encodeToBytes` or reuse a warm caller buffer in place via `encode(_:into:)` with zero secondary copies.

### Exact Zero-Allocation Floating-Point Arithmetic

Double and Float parsing use a 128-bit **Eisel-Lemire** implementation backed by static `InlineArray` power-of-10 tables, falling back to exact decimal parsing only on rare halfway rounding ties (avoiding double-rounding on `Float`). Double and Float serialization use **Ryū d2s** (plus an exact 0–4 fractional-digit `Double` fast path), guaranteeing 100% `.bitPattern` IEEE-754 round-trip fidelity with zero heap allocations and no calls to `strtod` or `snprintf`.

---

## Architectural Trade-offs

Because DirectJSON fuses JSON grammar directly into per-type specialized functions rather than routing through a format-agnostic `Encoder`/`Decoder` protocol, it intentionally trades three fundamental properties for peak JSON speed:

- **Substantially larger binary / code size**: each `@DirectJSON` model emits its own SWAR fast path, Radix Trie `switch` state machine, and serializer rather than sharing a generic runtime codec.
- **Longer compile times**: builds pay for `swift-syntax` macro expansion plus SIL/LLVM optimization of large generated state machines and aggressively inlined hot paths.
- **Strict JSON-only coupling**: the parser and writer cannot be reused for other data formats (PropertyList, Binary, MessagePack, Protobuf, etc.).

See [Trade-offs & Limitations](../README.md#trade-offs--limitations) for the full comparison against `Codable`, `swift-serialization`, and `sonic-rs`.

---

## Project Layout

```text
Sources/
  DirectJSON/                  # Runtime: NEON SIMD parser/writer, Eisel-Lemire/Ryū, protocols & conformances
  DirectJSONMacros/            # SwiftSyntax macros: Radix Trie dispatch, SWAR matchers, size estimation
Benchmarks/
  SwiftBench/                  # Release benchmark harness vs Codable and swift-serialization
  SonicRSBench/                # Same-machine Rust sonic-rs benchmark companion
Tests/
  DirectJSONTests/             # Swift Testing suite & RFC 8259 conformance tests
doc/
  assets/
    codable-vs-directjson.svg  # Codable vs DirectJSON visual decode comparison diagram
  guide.md                     # Detailed usage guide & API examples
  benchmarks.md                # Full throughput/memory benchmarks & fairness notes
  architecture.md              # Low-level parser/encoder internals & project layout
```
