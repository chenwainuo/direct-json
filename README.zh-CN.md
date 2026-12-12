# DirectJSON

[English](README.md) | 简体中文

**DirectJSON** 是一个**性能优先**、基于 **Swift 6.4** 宏驱动的 JSON 编解码库，为了极致吞吐量（标准与美化/乱序 Owned 负载下均达到 **14x–53x 对比 `Codable`**、**4.8x–7.8x 对比 `swift-serialization`**，在全部 7 项解码与 4 项编码基准上超越 **C `yyjson 0.13.0`** → Swift Struct，并在全部基准项上超越 Rust **`sonic-rs`**），刻意在二进制体积、编译速度与格式通用性上做出了取舍（详见[权衡与局限](#权衡与局限)）。

不同于先构造中间 AST 树或通过运行时 `CodingKey` 字典分发的传统做法，`@DirectJSON` 会在编译期为**每一个**标注的 `struct` 和 `enum` 单独生成量身定制的 UTF-8 解析与序列化代码。

![JSON 到 Swift Struct：传统 Codable 与 DirectJSON 对比](doc/assets/codable-vs-directjson.svg)

---

## 核心特性

- **零样板宏生成**：`@DirectJSON` 同时合成解码与编码实现（另提供 `@DirectJSONDecodable`、`@DirectJSONEncodable`，以及用于零拷贝视图的 `@DirectJSONView`）。
- **丰富的 Swift 模型支持**：支持 `struct`（含嵌套类型）、无关联值 / `RawRepresentable` / 关联值 `enum`、自定义键名与别名、默认值、`Date`/`Data`/`UUID`/`URL`、动态 `JSONValue`/`RawJSON` 与自定义编解码器。
- **流式与零拷贝 API**：支持从 `Data`、`[UInt8]`、`String` 或 `RawSpan` 解码；支持大数组流式遍历（`forEachElement`）与 NDJSON（`forEachLine`）；支持复用缓冲编码（`encode(_:into:)`）以及栈缓冲支持的 `withEncodedSpan`。
- **严格 RFC 8259 与精确 IEEE-754**：完整 UTF-8 校验、UTF-16 代理对处理、往返无损精确浮点格式化，以及冷路径行号/列号诊断信息（`error.diagnostic(in:)`）。

---

## 环境要求与安装

- **Swift 6.4+**（`// swift-tools-version: 6.4`）· **支持平台**：`macOS 27+` / `iOS 27+`

```swift
dependencies: [
    .package(url: "https://github.com/kemchenj/direct-json.git", from: "0.1.0"),
]
```

在你的 target 依赖中添加 `"DirectJSON"`，随后可通过 `swift test` 运行 Swift Testing 测试套件。

---

## 快速开始

```swift
import DirectJSON

@DirectJSON
struct UserProfile: Equatable {
    let id: Int
    let username: String
    let score: Double
    let isVerified: Bool
}

let json = #"{"id":900123456,"username":"swift_dev","score":98.75,"isVerified":true}"#

let decoder = DirectJSONDecoder()
let profile = try decoder.decode(UserProfile.self, from: json)

let encoder = DirectJSONEncoder()
let data = try encoder.encode(profile)          // Data
let bytes = try encoder.encodeToBytes(profile)  // [UInt8]
```

键映射策略、别名、`@DirectJSONView` 零拷贝切片、`forEachElement` / NDJSON 流式迭代、按路径懒提取、`@JSONTransform`、自定义编解码及诊断配置请参见 [使用指南](doc/guide.md)（英文）。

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

与 `yyjson 0.13.0` (C) 同机实测对比、零拷贝视图（`ZC Array` / `Stream`）、`[UInt8]` / `Span` 编码模式、堆分配与活跃块数详情、数组预分配策略对比（`adaptive` vs `exactPrescan`）、美化/乱序/`stringInterning` 负载、公平性说明与复现命令请参见 [性能基准与内存分析](doc/benchmarks.md)（英文）。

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
- **对比 `sonic-rs` 的公平性与键序敏感度**：解码峰值吞吐前提是 JSON 字段顺序与 Swift 属性声明顺序一致；字段乱序时会零回溯接力进入 `_directJSONResume` Radix Trie 状态机。此外，`sonic-rs` 还具备 x86-64 AVX2/AVX-512 后端、可变懒加载 DOM 与成熟的 `serde` 生态，而 DirectJSON 目前的 SIMD 优化主要聚焦于 Apple Silicon ARM64 NEON。

---

## 更多文档

| 文档 | 内容说明（英文） |
| :--- | :--- |
| [doc/guide.md](doc/guide.md) | 键命名策略、零拷贝视图、流式迭代、多模式编码、自定义编解码与冷路径诊断 |
| [doc/benchmarks.md](doc/benchmarks.md) | 完整吞吐表、零拷贝与数组内存占用对比、公平性说明及复现命令 |
| [doc/architecture.md](doc/architecture.md) | 底层加速原理（SWAR、Radix Trie、NEON `SIMD16`/64B、`~Copyable`/`Span`、Eisel-Lemire/Ryū）与仓库结构 |
