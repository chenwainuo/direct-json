# DirectJSON

[English](README.md) | 简体中文

> **实验性玩具项目（Toy Project）**：DirectJSON 是一个个人实验与性能探索项目，用于验证 Swift 宏编译期代码特化配合 Swift 6.4 底层系统原语（`Span`、`RawSpan`、`OutputSpan`、`UTF8Span`、`~Copyable`、`~Escapable`、`InlineArray`）在 Apple Silicon 上能将 JSON 编解码推到怎样的极限。该项目**并非面向生产环境**，详见[权衡与局限](#权衡与局限)。

**DirectJSON** 是一个**性能优先**、基于 **Swift 6.4** 宏驱动的 JSON 编解码库，为了极致吞吐量（标准与美化/乱序 Owned 负载下均达到 **14x–53x 对比 `Codable`**、**4.8x–7.8x 对比 `swift-serialization`**，在全部 7 项解码与 4 项编码基准上超越 **C `yyjson 0.13.0`** → Swift Struct，并在全部基准项上超越 Rust **`sonic-rs`**），刻意在二进制体积、编译速度与格式通用性上做出了取舍。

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

以下数据均在 Apple Silicon（`arm64-apple-darwin`）实测，对比 `Codable`（`JSONDecoder` / `JSONEncoder`）、[`swift-serialization`](https://github.com/swiftlang/swift-serialization) 与 Rust `sonic-rs 0.5.12`（`-C target-cpu=native`）。表中所有倍率均以 **`Codable`（`1.0x`）** 为基准：

### 解码吞吐（越高越好）

| 基准项 | Codable (`1.0x`) | swift-serialization | **DirectJSON** | sonic-rs (Rust) |
| :--- | :---: | :---: | :---: | :---: |
| **Small Struct** | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | **2393 MB/s**<br>**(29.8x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 MB/s**<br>**(31.4x)** | 551 MB/s<br>(12.8x) |
| **Large Array**<br>(5k items) | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 MB/s**<br>**(24.8x)** | 747 MB/s<br>(12.7x) |
| **Sparse Projection**<br>(1.5k) | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 MB/s**<br>**(14.3x)** | 745 MB/s<br>(6.0x) |

### 编码吞吐（越高越好）

| 基准项 | Codable (`1.0x`) | swift-serialization | **DirectJSON (`Data`)** | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: |
| **Small Struct** | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | **1318 MB/s**<br>**(25.5x)** | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | **2256 MB/s**<br>**(34.8x)** | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | 1435 MB/s<br>(25.6x) |

### 峰值物理内存占用（越低越好）

| 测试负载 | Codable | yyjson (C → Struct) | swift-serialization | **DirectJSON (Owned)** | **DirectJSON (Stream)** |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **解码大数组**<br>（`50k` 项，`5.68 MB`） | 25.61 MB | 21.09 MB | 13.05 MB<br>*(省 2.0x)* | **6.95 MB**<br>*(省 3.7x / 3.0x)* | **16.0 KB** |
| **解码稀疏投影**<br>（`15k` 项，`7.61 MB`） | 20.91 MB | 21.59 MB | 2.34 MB<br>*(省 8.9x)* | **1.55 MB**<br>*(省 13.5x / 13.9x)* | **16.0 KB** |
| **编码大数组**<br>（`50k` 项 → `5.68 MB`） | 34.30 MB | 21.05 MB | 18.33 MB<br>*(省 1.9x)* | **5.72 MB**<br>*(省 6.0x / 3.7x)* | — |

与 `yyjson 0.13.0` (C) 同机实测对比、零拷贝视图（`ZC Array` / `Stream`）、`[UInt8]` / `Span` 编码模式、堆分配与活跃块数详情、数组预分配策略对比（`adaptive` vs `exactPrescan`）、美化/乱序/`stringInterning` 负载、公平性说明与复现命令请参见下方[基准详情说明](#基准详情说明)。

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

- **Rust 基线**：`sonic-rs 0.5.12`（`serde` + NEON），Release 模式 `-C target-cpu=native` 编译
- **C 基线**：[`yyjson 0.13.0`](https://github.com/ibireme/yyjson) 通过 SwiftPM 直接集成在 `Benchmarks/SwiftBench` 中（含纯 DOM 的 `yyjson_read` / `yyjson_write`，以及使用最快有序迭代器 `yyjson_obj_iter_getn` + 同款 Swift 6.4 `UTF8Span` 构造的 Swift 结构体映射与 `yyjson_mut_doc` 编码）
- **Swift 基线**：`Codable`（`JSONDecoder` / `JSONEncoder`）与 [`swift-serialization`](https://github.com/swiftlang/swift-serialization)（`main`）
- **基准框架**：`Benchmarks/SwiftBench` 同时提供 [`ordo-one/benchmark`](https://github.com/ordo-one/benchmark) 套件（`DirectJSONBenchmarks`，支持 HDR 分位数直方图、`malloc`/ARC 计数、baseline 对比及 `--allocation-stacks`）和跨引擎吞吐/内存 CLI（`DirectJSONBenchmark`），两者共享 `BenchFixtures`

除特别标注外，下表倍率均以 **`Codable`（`1.0x`）** 为基准。

### 完整解码吞吐（Owned / Zero-Copy / Stream）

| 基准项 | 体积 | Codable (`1.0x`) | swift-serialization | **DirectJSON (Owned / ZC Array / Stream)** | sonic-rs (Rust, Owned / ZC) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.21 KB | 61 MB/s<br>(1.0x) | 348 MB/s<br>(5.7x) | **2310 MB/s**<br>**(37.7x)** | 633 MB/s<br>(10.4x) |
| **Shared-Prefix**<br>(16 keys) | 0.49 KB | 80 MB/s<br>(1.0x) | 309 MB/s<br>(3.8x) | **2393 MB/s**<br>**(29.8x)** | 1005 MB/s<br>(12.6x) |
| **Nested Feed** | 13.78 KB | 43 MB/s<br>(1.0x) | 215 MB/s<br>(4.9x) | **1361 / 1760 MB/s**<br>**(31.4x / 40.9x)** | 551 / 640 MB/s<br>(12.8x / 14.9x) |
| **Large Array**<br>(5k items) | 572 KB | 59 MB/s<br>(1.0x) | 292 MB/s<br>(5.0x) | **1460 / 3730 / 3751 MB/s**<br>**(24.8x / 63.2x / 63.6x)** | 747 / 929 MB/s<br>(12.7x / 15.7x) |
| **Sparse Projection**<br>(1.5k) | 775 KB | 124 MB/s<br>(1.0x) | 369 MB/s<br>(3.0x) | **1780 / 1977 / 2177\* MB/s**<br>**(14.3x / 15.9x / 17.6x)** | 745 / 783 MB/s<br>(6.0x / 6.3x) |

*\*`2177 MB/s` 开启了 `fastSkipUnknownValues: true`（64 字节 NEON bitmask 跳过），对比严格跳过 `1986 MB/s`（`1.10x`）。*

### 完整编码吞吐（`Data` / `[UInt8]` / `Span`）

| 基准项 | 体积 | Codable (`1.0x`) | swift-serialization | **DirectJSON (`encode -> Data`)** | **DirectJSON (`encodeToBytes`)** | **DirectJSON (`withEncodedSpan`)** | sonic-rs (Rust, `to_vec`) |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **Small Struct** | 0.16 KB | 52 MB/s<br>(1.0x) | 223 MB/s<br>(4.3x) | **1318 MB/s**<br>**(25.5x)** | **1444 MB/s**<br>**(27.8x)** | **4620 MB/s**<br>**(88.8x)** | 1142 MB/s<br>(22.0x) |
| **Shared-Prefix**<br>(16 keys) | 0.39 KB | 65 MB/s<br>(1.0x) | 304 MB/s<br>(4.7x) | **2256 MB/s**<br>**(34.8x)** | **2524 MB/s**<br>**(38.8x)** | **5567 MB/s**<br>**(85.6x)** | 1302 MB/s<br>(20.0x) |
| **Nested Feed** | 13.78 KB | 42 MB/s<br>(1.0x) | 336 MB/s<br>(8.0x) | **2395 MB/s**<br>**(52.9x)** | **2407 MB/s**<br>**(57.3x)** | **2516 MB/s**<br>**(59.9x)** | 1160 MB/s<br>(27.6x) |
| **Large Array**<br>(5k items) | 572 KB | 56 MB/s<br>(1.0x) | 455 MB/s<br>(8.1x) | **2939 MB/s**<br>**(46.5x)** | **3184 MB/s**<br>**(56.9x)** | **2954 MB/s**<br>**(52.8x)** | 1435 MB/s<br>(25.6x) |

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
| **Pretty Feed** | 24.15 KB | Codable `74 MB/s (1.0x)`<br>swift-serialization `351 MB/s (4.7x)`<br>yyjson → Swift `1419 MB/s (19.2x)` | **1697 MB/s**<br>**(22.8x)** | Foundation `.prettyPrinted`（随机键序 + `"key" : ` + 2–10 空格缩进） |
| **Out-of-Order Feed** | 13.78 KB | Codable `43 MB/s (1.0x)`<br>swift-serialization `214 MB/s (5.0x)`<br>yyjson → Swift `748 MB/s (17.4x)` | **1072 MB/s**<br>**(24.6x)** | 无参 `_directJSONUnordered` + 直读 `cur` 字节 Trie + 融合逗号/缩进步进 |
| **Repeated-String Logs**<br>(5k) | 810.5 KB | `stringInterning: false` = `1018 MB/s` | **2503 MB/s**<br>*(`2.46x`)* | `stringInterning: true` 对 `>= 16 B` 字符串复用缓存 |
| **Sparse Stream Skip**<br>(1.5k) | 775.0 KB | 严格跳过 = `1986 MB/s` | **2177 MB/s**<br>*(`1.10x`)* | `fastSkipUnknownValues: true`（64 字节 NEON + 寄存器驻留未知字段跳过） |

### 内存占用详情（`Codable` vs `swift-serialization` vs `yyjson` vs `DirectJSON`）

在隔离的 Release 子进程内通过 Darwin `TASK_VM_INFO`（`ledger_phys_footprint_peak` / `phys_footprint`）与 `malloc_zone_statistics` 实测（每引擎 3 次独立进程取中位数，测量期间保持解码/编码输出存活）。注意对于 `yyjson`，释放中间 `yyjson_doc` / `yyjson_mut_doc` 后 `Retained Malloc` 会立刻回落至最终 Swift 对象大小，而 Darwin `libmalloc` 在无内存压力前会暂存空闲页导致 `Retained Phys` 维持高位；`Peak Phys Delta` 反映 DOM 与 Swift 结构体同时存活时的真实瞬时峰值。

#### 解码内存：大数组（`50k` 项，`5.68 MB` JSON）

| 引擎 | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **Codable**<br>(`JSONDecoder`) | 25.61 MB | 25.61 MB | 9.86 MB | 50,925 |
| **yyjson**<br>(`C -> Swift Struct`) | 21.09 MB | 21.09 MB | **6.88 MB** | 50,040 |
| **swift-serialization** | 13.05 MB | 13.05 MB | 9.82 MB | 50,040 |
| **DirectJSON**<br>(Owned, `adaptive`) | **6.95 MB**<br>*(省 3.7x vs Codable / 3.0x vs yyjson)* | 6.95 MB | 7.51 MB | 50,040 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **6.95 MB**<br>*(省 3.7x vs Codable / 3.0x vs yyjson)* | 6.95 MB | **6.88 MB** | 50,040 |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **3.09 MB**<br>*(省 8.3x vs Codable / 6.8x vs yyjson)* | 3.09 MB | 3.69 MB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

#### 解码内存：稀疏投影（`15k` 项，`7.61 MB` JSON）

| 引擎 | Peak Phys Delta | Retained Phys | Retained Malloc | Live Heap Blocks |
| :--- | :---: | :---: | :---: | :---: |
| **yyjson**<br>(`C -> Swift Struct`) | 21.59 MB | 21.59 MB | **1.49 MB** | 15,001 |
| **Codable**<br>(`JSONDecoder`) | 20.91 MB | 20.91 MB | 1.67 MB | 15,001 |
| **swift-serialization** | 2.34 MB | 2.34 MB | 1.67 MB | 15,001 |
| **DirectJSON**<br>(Owned, `adaptive`) | **1.55 MB**<br>*(省 13.5x vs Codable / 13.9x vs yyjson)* | 1.55 MB | 1.57 MB | 15,001 |
| **DirectJSON**<br>(Owned, `exactPrescan`) | **1.55 MB**<br>*(省 13.5x vs Codable / 13.9x vs yyjson)* | 1.55 MB | **1.49 MB** | 15,001 |
| **DirectJSON**<br>(ZC View, `withDecoded`) | **624.0 KB**<br>*(省 34.3x vs Codable / 35.4x vs yyjson)* | 624.0 KB | 672.2 KB | **3** |
| **DirectJSON**<br>(Stream, `forEachElement`) | **16.0 KB** | **16.0 KB** | **0 B** | **0** |

#### 编码内存：大数组（`50k` 项 → `5.68 MB` JSON）

| 引擎 | Peak Phys Delta | Retained Phys |
| :--- | :---: | :---: |
| **Codable**<br>(`JSONEncoder`) | 34.30 MB | 17.64 MB |
| **yyjson**<br>(`Struct -> mut_doc -> Data`) | 21.05 MB | 21.05 MB |
| **swift-serialization** | 18.33 MB | 18.33 MB |
| **DirectJSON**<br>(`encode -> Data`) | **5.72 MB**<br>*(省 6.0x vs Codable / 3.7x vs yyjson)* | **5.72 MB** |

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
- **Swift 小字符串优化（SSO）与测试集特征**：64 位 Swift `String` 将 `<= 15` 字节 ASCII 字符串内联存放，无需 `malloc`，而 Rust `String` 对所有非空字符串均需堆分配。此外测试集使用无转义 ASCII 字符串和 0–4 位小数 `Double`。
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

# 在相同测试集上对比 Rust sonic-rs
swift run --package-path Benchmarks/SwiftBench -c release DirectJSONBenchmark --dump-fixtures Benchmarks/fixtures
cargo run --manifest-path Benchmarks/SonicRSBench/Cargo.toml --release -- Benchmarks/fixtures
```
