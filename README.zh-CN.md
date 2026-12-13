# DirectJSON

[English](README.md) | 简体中文

> **实验性玩具项目（Toy Project）**：DirectJSON 是一个个人实验与性能探索项目，用于验证 Swift 宏编译期代码特化配合 Swift 6.4 底层系统原语（`Span`、`RawSpan`、`OutputSpan`、`UTF8Span`、`~Copyable`、`~Escapable`、`InlineArray`）在 Apple Silicon 上能将 JSON 编解码推到怎样的极限。该项目**并非面向生产环境**，详见[权衡与局限](#权衡与局限)。

**DirectJSON** 是一个**性能优先**、基于 **Swift 6.4** 宏驱动的 JSON 编解码库，为了极致吞吐量（标准与美化/乱序 Owned 负载下均达到 **14x–53x 对比 `Codable`**、**4.8x–7.8x 对比 `swift-serialization`**，在全部 7 项解码与 4 项编码基准上超越 **C `yyjson 0.13.0`** → Swift Struct，在全部基准项上超越 Rust **`sonic-rs`**，并在 Owned/零拷贝解码、多对象编码与峰值物理内存上与 C++23 **`glaze 9.1.0`** 分庭抗礼乃至全面领先），刻意在二进制体积、编译速度与格式通用性上做出了取舍。

不同于先构造中间 AST 树或通过运行时 `CodingKey` 字典分发的传统做法，`@DirectJSON` 会在编译期为**每一个**标注的 `struct` 和 `enum` 单独生成量身定制的 UTF-8 解析与序列化代码。

![JSON 到 Swift Struct：传统 Codable 与 DirectJSON 对比](doc/assets/codable-vs-directjson.svg)

---

## 核心特性

- **零样板宏生成**：`@DirectJSON` 同时合成解码与编码实现（另提供 `@DirectJSONDecodable`、`@DirectJSONEncodable`，以及用于零拷贝视图的 `@DirectJSONView`）。
- **丰富的 Swift 模型支持**：支持 `struct`（含嵌套类型）、无关联值 / `RawRepresentable` / 关联值 `enum`、自定义键名与别名、默认值、`Date`/`Data`/`UUID`/`URL`、动态 `JSONValue`/`RawJSON` 与自定义编解码器。
- **流式与零拷贝 API**：支持从 `Data`、`[UInt8]`、`String` 或 `RawSpan` 解码；支持大数组流式遍历（`forEachElement`）与 NDJSON（`forEachLine`）；支持复用缓冲编码（`encode(_:into:)`）以及栈缓冲支持的 `withEncodedSpan`。
- **严格 RFC 8259 与精确 IEEE-754**：完整 UTF-8 校验、UTF-16 代理对处理、往返无损精确浮点格式化，以及冷路径行号/列号诊断信息（`error.diagnostic(in:)`）。

---

## 性能基准（Release 模式，Apple Silicon）

以下数据均在 Apple Silicon（`arm64-apple-darwin`）实测，对比 `Codable`（`JSONDecoder` / `JSONEncoder`）、[`swift-serialization`](https://github.com/swiftlang/swift-serialization)、C++23 [`glaze 9.1.0`](https://github.com/stephenberry/glaze)（`-std=c++23 -O3 -mcpu=native -DNDEBUG`，NEON64/NEON）与 Rust `sonic-rs 0.5.12`（`-C target-cpu=native`）。表中所有倍率均以 **`Codable`（`1.0x`）** 为基准：

### 解码吞吐（越高越好）

| 基准项 | Codable (`1.0x`) | swift-serialization | **DirectJSON** | glaze 9.1.0 (C++23) | sonic-rs (Rust) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 1843 MB/s<br>(30.2x) | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | 2393 MB/s<br>(29.8x) | **2578 MB/s**<br>**(32.2x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 MB/s**<br>**(31.4x)** | 1076 MB/s<br>(25.0x) | 551 MB/s<br>(12.8x) |
| **Large Array**<br>(5k items) | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 MB/s**<br>**(24.8x)** | 1322 MB/s<br>(22.4x) | 747 MB/s<br>(12.7x) |
| **Sparse Projection**<br>(1.5k) | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 MB/s**<br>**(14.3x)** | 1296 / 1776\* MB/s<br>(10.5x / 14.3x\*) | 745 MB/s<br>(6.0x) |

*\*`glaze` `1296 MB/s` 开启了 `validate_skipped: true`（完整校验，对应 DirectJSON 默认严格跳过）；`1776 MB/s` 为 Glaze 默认结构化跳过（`validate_skipped: false`，对应 DirectJSON `fastSkipUnknownValues: true` 流式 `2177 MB/s`）。*

### 编码吞吐（越高越好）

| 基准项 | Codable (`1.0x`) | swift-serialization | **DirectJSON (`Data`)** | glaze 9.1.0 (C++23, `std::string`) | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | 1318 MB/s<br>(25.5x) | **1705 MB/s**<br>**(32.8x)** | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | **2256 MB/s**<br>**(34.8x)** | 2185 MB/s<br>(33.6x) | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | 1478 MB/s<br>(35.2x) | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | 1894 MB/s<br>(33.8x) | 1435 MB/s<br>(25.6x) |

### 峰值物理内存占用（越低越好）

| 测试负载 | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned)** | **DirectJSON (Stream)** | glaze 9.1.0 (C++ Owned) | yyjson (C → Struct) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **解码大数组**<br>（`50k` 项，`5.68 MB`） | 25.61 MB | 13.05 MB<br>*(省 2.0x)* | **6.95 MB**<br>*(省 3.7x)* | **16.0 KB** | 11.28 MB<br>*(省 2.3x)* | 21.09 MB<br>*(省 1.2x)* |
| **解码稀疏投影**<br>（`15k` 项，`7.61 MB`） | 20.91 MB | 2.34 MB<br>*(省 8.9x)* | **1.55 MB**<br>*(省 13.5x)* | **16.0 KB** | **1.53 MB**<br>*(省 13.7x)* | 21.59 MB<br>*(1.0x)* |
| **编码大数组**<br>（`50k` 项 → `5.68 MB`） | 34.30 MB | 18.33 MB<br>*(省 1.9x)* | **5.72 MB**<br>*(省 6.0x)* | — | 9.69 MB<br>*(省 3.5x)* | 21.05 MB<br>*(省 1.6x)* |

与 `glaze 9.1.0` (C++23) 和 `yyjson 0.13.0` (C) 同机实测正面对决、零拷贝视图（`ZC Array` / `Stream`）、`[UInt8]` / `Span` / 复用缓冲编码模式、堆分配与活跃块数详情、数组预分配策略对比（`adaptive` vs `exactPrescan`）、美化/乱序/`stringInterning` 负载、公平性说明与复现命令请参见下方[基准详情说明](#基准详情说明)。

---

## 权衡与局限

为了换取极限 JSON 性能，DirectJSON 刻意在代码体积、编译速度、格式通用性与平台兼容性上做出取舍：

- **二进制 / 代码体积显著增大**：`Codable` 与 `swift-serialization` 能在不同类型间共享通用运行时代码；而 DirectJSON 会为**每一个** `@DirectJSON` 模型单独生成专用机器码（包括 `@inline(__always)` SWAR 投机快路径、完整的 Radix Trie `switch` 状态机与专用键前缀编码器）。当项目中模型数量达到数百个时，二进制体积会明显大于 `Codable`，对指令缓存（I-Cache）的压力也更大。
- **编译时间更长**：每次构建都需要编译并运行 `swift-syntax` 宏插件，还要把展开后的大型嵌套 `switch` 状态机与强内联热路径送入 Swift 类型检查、SIL 和 LLVM 优化管线，全量与增量编译速度均明显慢于编译器原生合成的 `Codable`。
- **仅支持 JSON（无法处理其他数据格式）**：DirectJSON **只能处理 JSON**，无法用于 PropertyList、Binary、MessagePack、CBOR、YAML、Protobuf 等其他序列化格式。不同于格式无关的 `Codable` 和 `swift-serialization`，JSON 语法已直接写死在宏生成的解析器与编码器中，支持任何新格式都需要一套独立的宏与运行时。
- **编译期固定 Schema 与较窄的功能面**：
  - 仅支持 `struct` 与 `enum`（不支持 `class` 或继承）。
  - 键策略、日期策略、二进制策略与未知键处理均在编译期通过宏参数固定，不支持运行时在 `Decoder`/`Encoder` 上动态切换。
  - `DirectJSONEncoder` 仅输出紧凑格式 JSON（不支持 `.prettyPrinted`、`.sortedKeys` 以及 `NaN`/`Infinity` 非标准浮点输出），且值为 `nil` 的 `Optional` 属性总是序列化为显式 `null`（不会像 `Codable` 那样省略键）。
  - 零拷贝视图（`JSONStringSlice` / `RawJSONSlice` / `JSONViewArray` 与 `@DirectJSONView`）已采用 Swift 6.4 原生 `~Escapable` 生命周期约束（零字节 `_DirectJSONLifetimeWitness`，切片仍保持 16 字节零开销布局），由编译器在编译期静态禁止逃逸出 `withDecoded` / `forEachElement` / `forEachLine` / `withValue` 闭包或存入 `@DirectJSON` 模型。声明自定义 `: ~Escapable` 视图类型的 target 需启用 `.enableExperimentalFeature("Lifetimes")`。
  - 桥接已有第三方 `Codable` 类型需使用 `JSONCodable<T>`（底层仍走 `Codable`）。
- **严格的工具链与系统版本门槛**：必须使用 **Swift 6.4+** 且要求 **`macOS 27+` / `iOS 27+`**（依赖 `Span`、`RawSpan`、`OutputSpan`、`UTF8Span`、`InlineArray` 与 typed throws）；而 `Codable` 可直接覆盖全版本 Apple 平台与 Linux。
- **对比 `sonic-rs` 的公平性与键序敏感度**：解码峰值吞吐前提是 JSON 字段顺序与 Swift 属性声明顺序一致；字段乱序时会零回溯接力进入 `_directJSONUnordered` / `_directJSONResume` 直读 `cur` 字节 Trie 状态机。此外，`sonic-rs` 还具备 x86-64 AVX2/AVX-512 后端、可变懒加载 DOM 与成熟的 `serde` 生态，而 DirectJSON 目前的 SIMD 优化主要聚焦于 Apple Silicon ARM64 NEON。

---

## 基准详情说明

### 测试环境与基线

以下全部数据在同一台 **Apple Silicon（`arm64-apple-darwin`）** 机器上基于完全一致的测试集（`Benchmarks/fixtures/*.json`）实测：

- **C++23 基线**：[`glaze 9.1.0`](https://github.com/stephenberry/glaze)（`Benchmarks/GlazeBench`，git submodule），Apple Clang 21 以 `-std=c++23 -O3 -mcpu=native -DNDEBUG` 编译（启用 `NEON64` UTF-8 校验与结构跳过、`NEON` 字符串转义与浮点输出），使用原生编译期聚合反射直出 C++ 结构体（`std::string` Owned 与 `std::string_view` Zero-Copy），并内置同口径的 Darwin `TASK_VM_INFO` / `malloc_zone_statistics` 隔离进程内存探针
- **Rust 基线**：`sonic-rs 0.5.12`（`serde` + NEON），Release 模式 `-C target-cpu=native` 编译
- **C 基线**：[`yyjson 0.13.0`](https://github.com/ibireme/yyjson) 通过 SwiftPM 直接集成在 `Benchmarks/SwiftBench` 中（含纯 DOM 的 `yyjson_read` / `yyjson_write`，以及使用最快有序迭代器 `yyjson_obj_iter_getn` + 同款 Swift 6.4 `UTF8Span` 构造的 Swift 结构体映射与 `yyjson_mut_doc` 编码）
- **Swift 基线**：`Codable`（`JSONDecoder` / `JSONEncoder`）与 [`swift-serialization`](https://github.com/swiftlang/swift-serialization)（`main`）
- **基准框架**：`Benchmarks/SwiftBench` 同时提供 [`ordo-one/benchmark`](https://github.com/ordo-one/benchmark) 套件（`DirectJSONBenchmarks`，支持 HDR 分位数直方图、`malloc`/ARC 计数、baseline 对比及 `--allocation-stacks`）和跨引擎吞吐/内存 CLI（`DirectJSONBenchmark`），两者共享 `BenchFixtures`

除特别标注外，下表倍率均以 **`Codable`（`1.0x`）** 为基准。

### 完整解码吞吐（Owned / Zero-Copy / Stream）

| 基准项 | 体积 | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned / ZC Array / Stream)** | glaze 9.1.0 (C++23, Owned / ZC) | sonic-rs (Rust, Owned / ZC) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 1843 MB/s<br>(30.2x) | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | 2393 MB/s<br>(29.8x) | **2578 MB/s**<br>**(32.2x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 13.78 KB | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 / 1760 MB/s**<br>**(31.4x / 40.9x)** | 1076 / 1098 MB/s<br>(25.0x / 25.5x) | 551 / 640 MB/s<br>(12.8x / 14.9x) |
| **Large Array**<br>(5k items) | 572 KB | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 / 3730 / 3751 MB/s**<br>**(24.8x / 63.2x / 63.6x)** | 1322 / 1744 MB/s<br>(22.4x / 29.6x) | 747 / 929 MB/s<br>(12.7x / 15.7x) |
| **Sparse Projection**<br>(1.5k) | 775 KB | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 / 1977 / 2177\* MB/s**<br>**(14.3x / 15.9x / 17.6x)** | 1776\* / 1786\* MB/s<br>(14.3x / 14.4x) | 745 / 783 MB/s<br>(6.0x / 6.3x) |

*\*`DirectJSON` `2177 MB/s` 开启了 `fastSkipUnknownValues: true`（64 字节 NEON bitmask 跳过），对比严格跳过 `1986 MB/s`（`1.10x`）。`glaze` `1776 / 1786 MB/s` 为其默认结构化跳过（`validate_skipped: false`）；开启 `validate_skipped: true` 严格跳过后为 `1296 / 1284 MB/s`。*

### 完整编码吞吐（`Data` / `[UInt8]` / `Span`）

| 基准项 | 体积 | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | glaze 9.1.0 (C++23, Fresh / Reused) | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | 1318 MB/s<br>(25.5x) | 1444 MB/s<br>(27.8x) | **4620 MB/s**<br>**(88.8x)** | 1705 / 2289 MB/s<br>(32.8x / 44.0x) | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | 2256 MB/s<br>(34.8x) | 2524 MB/s<br>(38.8x) | **5567 MB/s**<br>**(85.6x)** | 2185 / 3420 MB/s<br>(33.6x / 52.6x) | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | **2407 MB/s**<br>**(57.3x)** | **2516 MB/s**<br>**(59.9x)** | 1478 / 1551 MB/s<br>(35.2x / 36.9x) | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 572 KB | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | **3184 MB/s**<br>**(56.9x)** | **2954 MB/s**<br>**(52.8x)** | 1894 / 1962 MB/s<br>(33.8x / 35.0x) | 1435 MB/s<br>(25.6x) |

### `glaze 9.1.0` (C++23) 正面对决

[`glaze`](https://github.com/stephenberry/glaze) 是 DirectJSON 在 C++23 中理念最接近的对手：两者都通过编译期反射/代码生成直接解析到原生结构体，不构造中间 DOM。通过 `Benchmarks/GlazeBench` 以 Apple Clang 21（`-std=c++23 -O3 -mcpu=native -DNDEBUG`，`glz::simd_info`：`NEON64` UTF-8 校验与结构跳过、`NEON` 字符串转义与 `zmij` 浮点写入）在 `DirectJSONBenchmark` 导出的同一套测试集上实测。为保证同类口径对比，主表解码每次迭代都构造全新目标结构体/容器（与 DirectJSON、`yyjson`、`sonic-rs`、`Codable` 一致）；同时另行汇报 C++ 原地复用目标对象（`glz::read_json(reused, json)`）与显式输出 `null`（`skip_null_members = false`）编码模式。

#### 解码：`glaze 9.1.0` (C++23) vs DirectJSON

| 基准项 | 体积 | glaze (Owned, Fresh)<br>Default / Padded 16B | glaze (ZC `string_view`)<br>Fresh / 复用目标\* | **DirectJSON**<br>**Owned** | **DirectJSON**<br>**ZC View / Stream** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 1843 / 1876 MB/s | — | **2310 MB/s**<br>*(1.25x vs glaze)* | — |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | **2578** / 2574 MB/s | — | 2393 MB/s<br>*(0.93x vs glaze)* | — |
| **Nested Feed** | 13.78 KB | 1076 / 1092 MB/s | 1098 / 1463\* MB/s | **1361 MB/s**<br>*(1.26x vs glaze)* | **1760 MB/s**<br>*(1.60x vs glaze ZC)* |
| **Large Array**<br>(5k items) | 572 KB | 1322 / 1322 MB/s | 1744 / 1879\* MB/s | **1460 MB/s**<br>*(1.10x vs glaze)* | **3730 / 3751 MB/s**<br>*(2.15x vs glaze ZC)* |
| **Sparse Projection**<br>(1.5k, 严格跳过) | 775 KB | 1296 / 1298 MB/s | 1284 MB/s | **1780 MB/s**<br>*(1.37x vs glaze)* | **1977 / 1994 MB/s**<br>*(1.55x vs glaze ZC)* |
| **Sparse Projection**<br>(1.5k, fastSkip) | 775 KB | 1776 / 1777 MB/s | 1786 / 1808\* MB/s | — | **2177 MB/s**<br>*(1.22x vs glaze ZC)* |
| **Pretty Feed**<br>(`"key" : `) | 24.15 KB | 1659 / 1657 MB/s | — | **1697 MB/s**<br>*(1.02x vs glaze)* | — |
| **Out-of-Order Feed** | 13.78 KB | **1095** / 1090 MB/s | — | 1058 MB/s<br>*(0.97x vs glaze)* | — |

*\*C++ 原地复用目标对象（`glz::read_json(reused, json)`）跨迭代保留 `std::vector`/`std::string` 容量（第 1 次之后零扩容）；对 Owned 目标可达到 `1412 MB/s`（`Nested Feed`）、`1926 MB/s`（`Large Array`）与 `1808 MB/s`（`Sparse fastSkip`）。*

#### 编码：`glaze 9.1.0` (C++23) vs DirectJSON

| 基准项 | 体积 | glaze (Fresh `std::string`)<br>`skip_null` / `nulls` | glaze (Reused `std::string`)<br>`skip_null` / `nulls` | **DirectJSON**<br>**`Data` / `[UInt8]`** | **DirectJSON**<br>**`into:` / `withEncodedSpan`** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | **1705 / 1967 MB/s** | 2289 / 2883 MB/s | 1318 / 1444 MB/s | **2957 / 4620 MB/s**<br>*(Span 1.60x–2.02x vs Reused)* |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 2185 / 2182 MB/s | 3420 / 3445 MB/s | **2256 / 2524 MB/s** | **4126 / 5567 MB/s**<br>*(Span 1.62x vs Reused)* |
| **Nested Feed** | 13.78 KB | 1478 / 1727 MB/s | 1551 / 1838 MB/s | **2395 / 2407 MB/s**<br>*(1.39x–1.62x vs Fresh)* | **2453 / 2516 MB/s**<br>*(1.37x–1.62x vs Reused)* |
| **Large Array**<br>(5k items) | 572 KB | 1894 / 2160 MB/s | 1962 / 2339 MB/s | **2939 / 3184 MB/s**<br>*(1.36x–1.68x vs Fresh)* | **2932 / 2954 MB/s**<br>*(1.26x–1.51x vs Reused)* |

> **与 `glaze 9.1.0` 对比的核心结论：**
> - **DirectJSON 占优的场景**：
>   - **标准键序解码与零拷贝视图**：DirectJSON 的标准顺序 SWAR 投机前缀匹配在有序负载上免去了哈希表查找（`Small Struct` `1.25x`、`Nested Feed` `1.26x`），同时首元素自适应预分配与 arena 支撑的 `JSONViewArray` 避开了 `std::vector` 2x 几何扩容抖动（`Nested Feed ZC` `1.60x`、`Large Array 5k ZC/Stream` **`2.15x`**，即便对比 Glaze 复用目标 ZC 仍领先 **`2.0x`**）。
>   - **`Sparse Projection` 严格跳过与 NEON 快速跳过**：DirectJSON 默认严格跳过（`1780` Owned / `1994 MB/s` Stream）领先 Glaze `validate_skipped = true`（`1296` / `1284 MB/s`）达 **`1.37x–1.55x`**；开启 64B NEON `fastSkip` 后（`2177 MB/s`）也领先 Glaze 默认结构化跳过（`1786 MB/s`）达 **`1.22x`**。
>   - **多对象编码与小对象栈缓冲编码**：前置 `estimatedJSONSize` 单次缓冲预算与融合键字面量存储，使 DirectJSON 在 `Nested Feed` 与 `Large Array` 上领先 Glaze 新分配编码 **`1.36x–1.68x`**（即便对比 Glaze 复用缓冲编码仍领先 **`1.26x–1.62x`**）；小对象上栈缓冲 `withEncodedSpan` 领先 Glaze 复用缓冲 **`1.6x–2.0x`**。
>   - **峰值物理内存**：在 `50k` 大数组上，DirectJSON Owned 解码省 **`1.62x`** 峰值内存（`6.95 MB` vs `11.28 MB`）、零拷贝解码省 **`2.32x`**（`3.09 MB` vs `7.16 MB`）、编码省 **`1.69x–1.73x`**（`5.72 MB` vs `9.69–9.88 MB`），受益于免除 `std::vector`/`std::string` 2x 扩容峰值以及更紧凑的 Swift 结构体步长（`64 B` vs C++ `80 B`）。
> - **`glaze 9.1.0` 占优或持平的场景**：
>   - **键序无关的编译期完美哈希**：Glaze 在 `Shared-Prefix (16 keys)` 上领先（**`2578 MB/s`** vs `2393 MB/s`，`1.08x`，同时受益于 libc++ 22 字节 SSO 令 21 字节 `user_session_id` 免堆分配），并在 `Out-of-Order Feed` 上小幅领先（**`1095 MB/s`** vs `1058 MB/s`，`1.03x`），乱序输入对比有序输入几乎零衰减；`Pretty Feed` 两者基本持平（`1697` vs `1659 MB/s`）。
>   - **小对象新分配编码与 C++ 原地复用**：返回新 `std::string` 在极小 `Small Struct` 上免去了 Swift `Data` 桥接开销（`1705–1967 MB/s` vs DirectJSON `1318–1444 MB/s`）；此外 C++ 调用方跨次原地复用目标对象时可消除每次 `std::vector`/`std::string` 堆分配（`Large Array` Owned 达 `1926 MB/s`）。
>   - **生态与多格式成熟度**：Glaze 是面向生产的成熟 C++23 库，支持 JSON、BEVE、CBOR、MessagePack、TOML、YAML、CSV、NDJSON、JSON-RPC，并覆盖 x86-64 AVX2/AVX-512、ARM64 NEON 与 WASM SIMD。

### `yyjson 0.13.0` (C) 同进程正面对决

在同一 `DirectJSONBenchmark` Release 可执行文件中直接链接 [`yyjson 0.13.0`](https://github.com/ibireme/yyjson)。为对 `yyjson` 保持最大公平，Swift 结构体提取使用 `yyjson` 最快的单趟有序对象迭代器（`yyjson_obj_iter_getn`）并复用与 `DirectJSON` 完全相同的 Swift 6.4 `String(copying: UTF8Span(unchecked:))` 字符串构造路径，编码路径通过 `Data(bytesNoCopy:deallocator: .free)` 零额外拷贝返回。

#### 解码：`yyjson 0.13.0` (C) vs DirectJSON

| 基准项 | 体积 | yyjson (C)<br>纯 DOM (`yyjson_read`) | yyjson (C)<br>→ Swift Owned Struct | **DirectJSON**<br>**Owned** | **DirectJSON**<br>**ZC View / Stream** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 1368 MB/s | 1007 MB/s | **2344 MB/s**<br>*(2.33x vs yySwift / 1.71x vs DOM)* | — |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 2327 MB/s | 1521 MB/s | **2390 MB/s**<br>*(1.57x vs yySwift / 1.03x vs DOM)* | — |
| **Nested Feed** | 13.78 KB | 1696 MB/s | 1017 MB/s | **1355 MB/s**<br>*(1.33x vs yySwift)* | **1760 MB/s**<br>*(1.04x vs DOM)* |
| **Large Array**<br>(5k items) | 572 KB | 2279 MB/s | 1033 MB/s | **1459 MB/s**<br>*(1.41x vs yySwift)* | **3751 MB/s**<br>*(1.65x vs DOM)* |
| **Sparse Projection**<br>(1.5k) | 775 KB | 1953 MB/s | 1667 MB/s | **1778 MB/s**<br>*(1.07x vs yySwift)* | **1994 / 2177\* MB/s**<br>*(1.02x / 1.11x\* vs DOM)* |
| **Pretty Feed**<br>(`"key" : `) | 24.15 KB | **2517 MB/s** | 1419 MB/s | **1697 MB/s**<br>*(1.20x vs yySwift)* | — |
| **Out-of-Order Feed** | 13.78 KB | **1677 MB/s** | 748 MB/s | **1058 MB/s**<br>*(1.41x vs yySwift)* | — |

#### 编码：`yyjson 0.13.0` (C) vs DirectJSON

| 基准项 | 体积 | yyjson (C)<br>纯 DOM (`yyjson_write`) | yyjson (C)<br>Swift Struct → `mut_doc` → `Data` | **DirectJSON**<br>**(`encode -> Data`)** | **DirectJSON**<br>**(`withEncodedSpan`)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 2186 MB/s | 500 MB/s | **1325 MB/s**<br>*(2.65x vs yyStruct)* | **4617 MB/s**<br>*(2.11x vs DOM Write)* |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 2585 MB/s | 957 MB/s | **2244 MB/s**<br>*(2.35x vs yyStruct)* | **5589 MB/s**<br>*(2.16x vs DOM Write)* |
| **Nested Feed** | 13.78 KB | 2230 MB/s | 1203 MB/s | **2392 MB/s**<br>*(1.99x vs yyStruct / 1.07x vs DOM)* | **2511 MB/s**<br>*(1.13x vs DOM Write)* |
| **Large Array**<br>(5k items) | 572 KB | **3180 MB/s** | 1616 MB/s | **2945 MB/s**<br>*(1.82x vs yyStruct)* | **2901 MB/s** |

> **与 `yyjson` 对比的核心结论：**
> - **Schema 直出全面领先两阶段 DOM 映射**：在全部 7 项解码负载（含 `Sparse Projection`、`Pretty Feed` 与 `Out-of-Order Feed`）及全部 4 项结构体编码负载上，`DirectJSON` 相比 `yyjson` → Swift Struct 领先 **1.07x–2.33x**（解码）与 **1.82x–2.65x**（编码），同时免去中间 DOM 构造、峰值内存翻倍与手写 C 桥接样板代码。
> - **直读 `cur` 乱序与美化分发**：针对 `Pretty Feed`（Foundation `.prettyPrinted` 含随机键序、`"key" : ` 冒号前后空格及 2–10 空格缩进）与 `Out-of-Order Feed`，通过直读 `cur` max-entropy 字节 Trie、并行 16B 缩进跳过、无参 `_directJSONUnordered`、nil 守卫 ARC 赋值以及无循环内联 `parseDouble()`，分别达到 **1697 MB/s（1.20x vs yySwift）** 与 **1058 MB/s（1.41x vs yySwift）**。
> - **零拷贝视图超越纯 C DOM 解析**：`@DirectJSONView` 在 `Large Array` 上达 **3751 MB/s**（`1.65x` 于 `yyjson_read` 纯 DOM）、`Nested Feed` 达 **1760 MB/s**（`1.04x`）、`Sparse Projection` 严格跳过 **1994 MB/s** / `fastSkip` **2177 MB/s**（`1.02x` / `1.11x`）。
> - **`yyjson` 占优的场景**：无需物化为强类型 Swift 结构体的纯无模式动态树解析（`yyjson_read` DOM vs Swift `JSONValue`）。

### 美化格式、乱序键与重复字符串负载

| 基准项 | 体积 | 对比基线 / 模式 | **DirectJSON** | 说明 |
| :--- | :---: | :--- | :---: | :--- |
| **Pretty Feed** | 24.15 KB | Codable `74 MB/s (1.0x)`<br>swift-serialization `351 MB/s (4.7x)`<br>yyjson → Swift `1419 MB/s (19.2x)`<br>glaze 9.1.0 `1659 MB/s (22.4x)` | **1697 MB/s**<br>**(22.8x)** | Foundation `.prettyPrinted`（随机键序 + `"key" : ` + 2–10 空格缩进） |
| **Out-of-Order Feed** | 13.78 KB | Codable `43 MB/s (1.0x)`<br>swift-serialization `214 MB/s (5.0x)`<br>yyjson → Swift `748 MB/s (17.4x)`<br>glaze 9.1.0 **`1095 MB/s (25.5x)`** | 1072 MB/s<br>(24.6x) | 无参 `_directJSONUnordered` + 直读 `cur` 字节 Trie + 融合逗号/缩进步进 |
| **Repeated-String Logs**<br>(5k) | 810.5 KB | `stringInterning: false` = `1018 MB/s` | **2503 MB/s**<br>*(`2.46x`)* | `stringInterning: true` 对 `>= 16 B` 字符串复用缓存 |
| **Sparse Stream Skip**<br>(1.5k) | 775.0 KB | 严格跳过 = `1986 MB/s` | **2177 MB/s**<br>*(`1.10x`)* | `fastSkipUnknownValues: true`（64 字节 NEON + 寄存器驻留未知字段跳过） |

### 内存占用详情（`Codable` vs `swift-serialization` vs `yyjson` vs `glaze` vs `DirectJSON`）

在隔离的 Release 子进程内通过 Darwin `TASK_VM_INFO`（`ledger_phys_footprint_peak` / `phys_footprint`）与 `malloc_zone_statistics` 实测（每引擎 3 次独立进程取中位数，测量期间保持解码/编码输出存活）。注意对于 `yyjson`，释放中间 `yyjson_doc` / `yyjson_mut_doc` 后 `Retained Malloc` 会立刻回落至最终 Swift 对象大小，而 Darwin `libmalloc` 在无内存压力前会暂存空闲页导致 `Retained Phys` 维持高位；`Peak Phys Delta` 反映 DOM 与 Swift 结构体同时存活时的真实瞬时峰值。同样地，对于 `glaze`，`std::vector` / `std::string` 的 2x 几何扩容会产生瞬时双缓冲峰值（开启 `shrink_to_fit` 可将 `50k` 项最终 `Retained Malloc` 降至 `6.12 MB`，但会带来更高的 `15.13 MB` 重分配瞬时峰值），而 DirectJSON 的 `exactPrescan` 在分配前先完成精确预扫。

#### 解码内存：大数组（`50k` 项，`5.68 MB` JSON）

| 引擎 | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **Codable**<br>(`JSONDecoder`) | 25.61 MB | 25.61 MB | 9.86 MB | 50,925 |
| **yyjson**<br>(`C -> Swift Struct`) | 21.09 MB | 21.09 MB | 6.88 MB | 50,040 |
| **glaze 9.1.0**<br>(Owned, `shrink_to_fit`) | 15.13 MB | 15.13 MB | **6.12 MB** | 50,141 |
| **swift-serialization** | 13.05 MB | 13.05 MB | 9.82 MB | 50,040 |
| **glaze 9.1.0**<br>(Owned, default) | 11.28 MB | 11.28 MB | 7.30 MB | 50,142 |
| **glaze 9.1.0**<br>(ZeroCopy, `string_view`) | 7.16 MB | 7.16 MB | 4.00 MB | **1** |
| **DirectJSON**<br>(Owned, `adaptive`) | **6.95 MB**<br>*(省 3.7x vs Codable / 1.6x vs glaze)* | 6.95 MB | 7.51 MB | 50,040 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **6.95 MB**<br>*(省 3.7x vs Codable / 1.6x vs glaze)* | 6.95 MB | 6.88 MB | 50,040 |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **3.09 MB**<br>*(省 8.3x vs Codable / 2.3x vs glaze ZC)* | 3.09 MB | 3.69 MB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

#### 解码内存：稀疏投影（`15k` 项，`7.61 MB` JSON）

| 引擎 | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **yyjson**<br>(`C -> Swift Struct`) | 21.59 MB | 21.59 MB | 1.49 MB | 15,001 |
| **Codable**<br>(`JSONDecoder`) | 20.91 MB | 20.91 MB | 1.67 MB | 15,001 |
| **swift-serialization** | 2.34 MB | 2.34 MB | 1.67 MB | 15,001 |
| **DirectJSON**<br>(Owned, `adaptive`) | 1.55 MB<br>*(省 13.5x vs Codable / 13.9x vs yyjson)* | 1.55 MB | 1.57 MB | 15,001 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **1.53 MB**<br>*(省 13.7x vs Codable / 14.1x vs yyjson)* | 1.53 MB | 1.49 MB | 15,001 |
| **glaze 9.1.0**<br>(Owned, default / `shrink`) | **1.53 MB**<br>*(libc++ 22B SSO)* | 1.53 MB | **768.0 / 704.0 KB** | **1** |
| **glaze 9.1.0**<br>(ZeroCopy, `string_view`) | 1.31 MB | 1.31 MB | 640.0 KB | **1** |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **624.0 KB**<br>*(省 34.3x vs Codable / 2.1x vs glaze ZC)* | 624.0 KB | 672.2 KB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

#### 编码内存：大数组（`50k` 项 → `5.68 MB` JSON）

| 引擎 | Peak Phys Delta | Retained Phys |
| :--- | :---: | :---: |
| **Codable**<br>(`JSONEncoder`) | 34.30 MB | 17.64 MB |
| **yyjson**<br>(`Struct -> mut_doc -> Data`) | 21.05 MB | 21.05 MB |
| **swift-serialization** | 18.33 MB | 18.33 MB |
| **glaze 9.1.0**<br>(`write_json`, default / `nulls`) | 9.69 / 9.88 MB | 9.69 / 9.88 MB |
| **DirectJSON**<br>(`encode -> Data`) | **5.72 MB**<br>*(省 6.0x vs Codable / 1.7x vs glaze)* | **5.72 MB** |

### 数组预分配策略对比（`adaptive` vs `exactPrescan`）

下表展示解码吞吐（`MB/s`）、实际分配缓冲内存（`capacity * MemoryLayout<Element>.stride`）与 `(capacity/length)`，并对照理论最小缓冲大小（`length * stride`）：

| 测试负载 | JSON 体积 | 理论最小 | `adaptive`（首元素采样） | `exactPrescan`（64B SIMD 预扫） |
| :--- | :---: | :---: | :---: | :---: |
| **Large Array 5k**<br>(Owned) | 572.1 KB | 312.5 KB | **1464 MB/s** · 383.9 KB<br>(`6143/5000`) | 1117 MB/s · **319.9 KB**<br>(`5119/5000`) |
| **Large Array 5k**<br>(ZeroCopy) | 572.1 KB | 312.5 KB | **3710 MB/s** · 371.1 KB<br>(`5937/5000`) | 2046 MB/s · **312.5 KB**<br>(`5000/5000`) |
| **Sparse Proj 1.5k**<br>(Owned) | 775.0 KB | 58.6 KB | **1774 MB/s** · 80.0 KB<br>(`2047/1500`) | 1306 MB/s · **63.9 KB**<br>(`1637/1500`) |
| **Sparse Proj 1.5k**<br>(ZeroCopy) | 775.0 KB | 58.6 KB | **1980 MB/s** · 66.8 KB<br>(`1710/1500`) | 1414 MB/s · **58.6 KB**<br>(`1500/1500`) |
| **Nested Feed** | 13.8 KB | 2.0 KB | **1365 MB/s** · 2.4 KB<br>(`31/25`) | 1075 MB/s · **2.0 KB**<br>(`25/25`) |
| **Dense Ints**<br>(100k) | 575.1 KB | 781.2 KB | **1608 MB/s** · 1.03 MB<br>(`135164/100000`) | 1328 MB/s · **784.0 KB**<br>(`100348/100000`) |
| **偏斜数组**<br>`[1, 1MB string]` | 976.6 KB | 32 B | 18718 MB/s · 1.02 MB<br>(`66558/2`) | 9157 MB/s · **32 B**<br>(`2/2`) |
| **偏斜数组**<br>`[50KB, 5k items]` | 86.8 KB | 78.1 KB | **1634 MB/s** · 96.0 KB<br>(`6142/5001`) | 1370 MB/s · **80.0 KB**<br>(`5118/5001`) |

> **为什么 `exactPrescan` 接近理论最小内存：**
> - **单次精确分配，零扩容拷贝**：`exactPrescan` 通过 64 字节 NEON 括号/逗号扫描先求出精确元素个数，再一次性分配 `Array(capacity:)` 或 arena 缓冲，彻底避免 `2x` 几何扩容抖动与尾部空间浪费（且带有 $O(N)$ 高水位保护与 `4x` 输入字节预分配上限防止分隔符洪水 OOM）。
> - **策略选择**：默认 `.adaptive` 提供均匀数组最高单趟吞吐；内存受限、超大数组或元素体积高度偏斜的场景可切换 `.exactPrescan`。

### 基准说明与公平性提示

- **测试集中的标准键序**：`Small Struct`、`Shared-Prefix` 与 `Large Array` 测试集的键顺序与属性声明一致（`Nested Feed` 的 `OrderRecord` 将 `note` 置于 `items` 之前，触发零回溯 `_directJSONResume` 接力）。乱序或带额外空白的输入会走 `_directJSONUnordered` / `_directJSONResume` 直读 `cur` 字节 Trie 状态机。
- **零拷贝 vs Owned 字符串**：`DirectJSON (ZC Array / Stream)` 使用 `@DirectJSONView` + `JSONStringSlice` + arena 支撑的 `JSONViewArray`（类似 `sonic-rs` 零拷贝借用 `&str`），省去每个字符串的堆分配，并通过 Swift 6.4 原生 `~Escapable` 静态防止切片逃逸。
- **跨语言小字符串优化（SSO）与默认校验口径**：在 64 位 macOS 上，libc++ `std::string`（`glaze`，24 B）内联存储最高 **22 字节**（因此 `Shared-Prefix` 的 21 字节 `user_session_id` 以及 `Sparse Projection` 全部 15k 条 `"Catalog Product N"` 字符串在 C++ 下均零堆分配），Swift `String`（16 B）内联最高 **15 字节**，而 Rust `String`（`sonic-rs`）对所有非空字符串均需堆分配。此外，`glaze` 默认 `error_on_missing_keys = false` 不强制校验必填字段缺失（DirectJSON 默认通过存在位掩码强校验），而 `glaze` v9.1.0 默认开启 `validate_utf8 = true`（与 DirectJSON 一致）。测试集使用无转义 ASCII 字符串和 0–4 位小数 `Double`。
- **小对象编码的栈缓冲**：`estimatedSize <= 1024 B` 时，`withEncodedSpan` 直接在栈上 `withUnsafeTemporaryAllocation` 编码并暴露作用域 `Span<UInt8>`，避免堆 `malloc`/`free`。
- **编码吞吐字节口径**：编码 `MB/s` 按各编码器自身输出字节数计算；DirectJSON 会为 `nil` 可选值输出显式 `"key":null`（`JSONEncoder` 省略 `nil` 键），因此在含 `nil` 字段的负载上 DirectJSON 输出略多约 10% 字节。
- **输入缓冲形态**：`DirectJSON` 与 `swift-serialization` 直接从 `RawSpan`（`bytes.span.bytes`）解码，`yyjson` 从 `const char *` + 长度解码，`sonic-rs` 从 `&[u8]` 解码，而 `Foundation.JSONDecoder` 仅接受 `Data`。在极小负载（`Small Struct` 0.21 KB）上，`DirectJSONDecoder.decode(from: Data)` 因 `Data.withUnsafeBytes` 桥接会多约 13 ns（在 KB 级以上负载 `< 0.1%`）。

### 运行测试与基准

```bash
# 运行 Swift Testing 测试套件
swift test

# 运行 ordo-one/benchmark 套件（HDR 直方图、malloc/ARC 计数、baseline 对比）
swift package --package-path Benchmarks/SwiftBench benchmark
swift package --package-path Benchmarks/SwiftBench benchmark --filter ".*PrettyFeed.*"
swift package --package-path Benchmarks/SwiftBench benchmark --allocation-stacks --filter ".*PrettyFeed/DirectJSON.*"

# 运行跨引擎吞吐汇总表（Codable、swift-serialization、DirectJSON、yyjson）
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark

# 运行隔离进程峰值物理内存基准
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --memory

# 导出共享测试集（7 项吞吐 + 2 项内存负载），供 C++ glaze 与 Rust sonic-rs 复用
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --dump-fixtures Benchmarks/fixtures

# 在相同测试集上对比 C++23 glaze 9.1.0（吞吐 + 隔离进程峰值内存）
git submodule update --init Benchmarks/GlazeBench/glaze
make -C Benchmarks/GlazeBench run FIXTURES=../fixtures
make -C Benchmarks/GlazeBench memory FIXTURES=../fixtures

# 在相同测试集上对比 Rust sonic-rs
cargo run --manifest-path Benchmarks/SonicRSBench/Cargo.toml --release -- Benchmarks/fixtures
```
