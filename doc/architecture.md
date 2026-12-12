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

Scalar field decoding peels the first 16-byte `SIMD16<UInt8>` chunk in `scanStringBodyFromStart()` and `readKeySliceAndColon()` using a single signed-byte stop mask (`SIMD16<Int8> .< 0x20`, which simultaneously catches both `< 0x20` control characters and `>= 0x80` non-ASCII UTF-8 bytes in one NEON compare, ORed with `"` and `\`). Short `< 16 B` ASCII strings finish in a single vector load with zero accumulator tracking. Short `Int`/`Int64` fields (including `0`) use an inline scalar fast path, while `UInt64`, negative, and long integers parse 8 digits at a time via SWAR arithmetic.

Whole-container structural scanning—used by both `exactPrescan` array counting (`prescanArrayCount()`, guarded by a `4x` input-byte preallocation cap against delimiter-flood OOM) and opt-in `fastSkipUnknownValues` (`skipContainerSIMD()`)—operates in **64-byte (`4 × SIMD16`)** blocks. Vector comparisons pack into 64-bit masks via pairwise-add `simd64ToBitmask64`, resolve backslash-escaped quotes in $O(1)$ bit-parallel carry arithmetic (`simd64StringMask`), and step `64` bytes per iteration whenever braces remain balanced. On the encode side, `JSONWriter.writeQuotedUTF8` reads contiguous bytes directly via `value.utf8Span.span`, uses exact `+2 B` reserve for `< 16 B` strings (avoiding premature 1 KB stack spills), and emits speculative 16-byte stores followed by strictly in-bounds 8-byte/4-byte SWAR and scalar tail loops.

### Swift 6.4 Ownership, Native `~Escapable` Zero-Copy Views & String Interning

Parser and writer cursors (`_DirectJSONParser`, `JSONWriter`, `JSONReader`) are `~Copyable` stack structs with linear ownership and compact typed throws (`MemoryLayout<DirectJSONError>.stride <= 16`). Rich diagnostics (line numbers, columns, and tab-aware caret snippets) are computed lazily on the cold `error.diagnostic(in:)` path so hot stack frames stay small. Hot lookup tables (`pow10Table`, `floatPow10Table`, the single unified 668-entry 128-bit power-of-5 table shared by Eisel-Lemire and Ryū, and the Base64 decoding table) reside in fixed-size `InlineArray` storage indexed with `[unchecked:]`.

Decoded owned arrays are constructed in place via `Array(capacity:) { OutputSpan<Element> }` with zero intermediate copies. Zero-copy views (`@DirectJSONView`, `JSONStringSlice`, `RawJSONSlice`, and arena-backed `JSONViewArray`) are native Swift 6.4 `~Escapable, BitwiseCopyable` types bound to the input buffer via a zero-byte `_DirectJSONLifetimeWitness` (`stride == 16` for slices, `24` for `JSONViewArray`), so the compiler statically rejects escaping a slice out of `withDecoded` / `forEachElement` / `forEachLine` / `withValue` or storing it inside an escaping `@DirectJSON` model. When owned `String` values are required on repetitive catalog or log payloads (`>= 16 B` keys/tags), enabling `stringInterning: true` consults a 128-slot direct-mapped per-parse cache (probing via `utf8Span.span` with inline hash/length filters). During encoding, `@DirectJSON` synthesizes `_directJSONStaticSize` and `_directJSONEstimatedSize` so payloads `<= 1024 B` stay on a 1 KB stack buffer; larger payloads write directly into `Array<UInt8>(capacity:) { OutputSpan }` or overwrite warm caller buffers in place via `encode(_:into:)` with zero redundant zero-fill.

### Exact Zero-Allocation Floating-Point & Decimal Arithmetic

Double and Float parsing use a 128-bit **Eisel-Lemire** core backed by a single unified 668-entry `InlineArray` power-of-5 table (~10.7 KB), falling back to exact decimal parsing only on rare halfway rounding ties (avoiding double-rounding on `Float`). Double and Float serialization use **Ryū d2s** derived directly from that exact same unified power-of-5 table (plus an exact 0–4 fractional-digit `Double` fast path), guaranteeing 100% `.bitPattern` IEEE-754 round-trip fidelity with zero heap allocations. `Decimal` decoding parses `<= 19`-digit numbers directly into `Foundation.Decimal`'s 128-bit mantissa limbs with zero `String` or `Locale` allocations.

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
