# JSONCodable

[![Swift 6.1+](https://img.shields.io/badge/Swift-6.1%2B-orange)](https://www.swift.org)
[![Platforms](https://img.shields.io/badge/Platforms-iOS%2013%2B%20%7C%20macOS%2010.15%2B-blue)](https://www.swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-green)](LICENSE)

基于 Swift 宏的容错 JSON 编解码库。

原生 `Codable` 遇到字段缺失或类型不匹配就会抛错，整个模型解析失败。`@JCCodable` 会在编译期生成容错的
`init(from:)` / `encode(to:)`，并让类型自动遵循 `JCCodable`：缺失 / null / 类型不符时用属性初始值兜底，
默认不强转；集合 / 字典里只要有内容坏掉就整体降级。底层仍然是 Foundation 的 `JSONDecoder` / `JSONEncoder`。

```swift
@JCCodable                      // 类型自动遵循 JCCodable，不用写 : Codable
struct Person {
    var name: String = ""
    var age: Int = 0
    // 无初始值 = 必填
    var id: String
}

let person = try JCDecoder().decode(Person.self, from: data)
```

---

## 特性

| | |
|---|---|
| **容错解码** | 缺 key / null / 类型不符 / 非法枚举 → 属性初始值 |
| **强转是扩展功能** | 默认**不**强转（类型不符按类型不符处理）；`@JCCoerce(.scalar)` 逐属性开启，规则可自定义 |
| **集合容错** | 集合 / 字典里有内容坏掉 → 整体降级（默认值，没有就用空值），不悄悄丢掉一部分 |
| **宏与协议** | `@JCCodable` / `@JCDecodable` / `@JCEncodable` 三个宏，对应 `JCCodable` / `JCDecodable` / `JCEncodable` 协议；一致性由宏自动添加 |
| **字典 key** | `String` 与 `Int` 两种 key 都支持（原生只支持这两种） |
| **必填字段** | 无初始值的属性 → 按原因抛 `keyNotFound` / `valueNotFound` / `typeMismatch` |
| **枚举零配置** | String / Int 枚举、`RawRepresentable` 结构体，按原始值编解码；原始值类型不匹配时用 `@JCCoerce(.scalar)` |
| **格式化** | `@JCFormat` 9 个内置格式 + `.custom(转换器)`；日期手写解析（快两个数量级） |
| **Key 别名** | `@JCAlias("user_id", "userId")`，支持嵌套路径 |
| **Key 匹配** | 除 `@JCAlias` 外精确匹配 —— 不自动转 snake_case、不做大小写不敏感 |
| **字段排除** | `@JCIgnored`，被排除的属性不需要是 `Codable` |
| **解码回调** | `didFinishMapping()` |
| **任意 JSON** | `JCAny` —— 精确区分 int / double / bool，避开 `NSNumber` 污染 |
| **解码报告** | 一次解码后拿到「每个字段拿到了什么值、怎么处理的」，降级时带错误明细（原始值 / 哪个元素坏了），提供排版好的 `summary` 文本 |
| **编码** | 可选字段 `nil` 写 `null`（不是省略）；编码失败直接抛错；`JCEncoder` / `toJSONString` / `toJSONData` / `toDictionary` / `toArray` |
| **双向转换** | 解码与编码对称，格式化与转换器两个方向都生效 |
| **嵌套路径提取** | `JCDecoder().decode(User.self, atPath: "data.user", from: data)` |
| **统一入口** | `JCDecoder`（decoder + 收集器 + 路径） / `JCEncoder`（encoder + 输出格式）；不对 `JSONDecoder` / `JSONEncoder` / `Decodable` 加扩展（有 `Encodable` 便捷方法和供宏使用的容器 helper） |
| **字符串化 JSON** | 顶层是字符串时自动展开一层；字段级二次解析需 `@JCCoerce(.stringifiedJSON)` |
| **性能** | 干净数据约为原生 `Codable` 的 1.6×；编码与原生基本持平 |

---

## 要求

- Swift 6.1+（Xcode 16.3+）
- iOS 13+ / macOS 10.15+
- 宏插件依赖 swift-syntax，由 SwiftPM 自动构建（首次约十几秒，之后走缓存）

---

## 安装

### Swift Package Manager

```swift
dependencies: [
    .package(url: "https://github.com/gmi91dev/JSONCodable.git", from: "0.2.1"),
]
```

```swift
import JSONCodable
```

---

## 快速开始

```swift
import Foundation
import JSONCodable

enum Gender: String, JCCodable { case male, female, unknown }

@JCCodable
struct Person {
    // 只有标了 @JCCoerce(.scalar) 的属性才强转（默认不强转）
    @JCCoerce(.scalar)
    var name: String = ""

    @JCCoerce(.scalar)
    var age: Int = 0

    var gender: Gender = .unknown

    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    @JCIgnored
    var cache: [String: Any] = [:]

    @JCAlias("user_id", "userId")
    var id: String = ""

    // 无初始值 = 必填
    var required: String
}
```

```json
{"name": 123, "age": "18", "gender": "nope", "user_id": "A1", "required": "R"}
```

```swift
let p = try JCDecoder().decode(Person.self, from: data)
// p.name == "123"   （Int → String，标了 @JCCoerce(.scalar)）
// p.age == 18       （"18" → 18，标了 @JCCoerce(.scalar)）
// p.gender == .unknown  （非法枚举 → 初始值）
// p.id == "A1"      （别名命中）
// p.createdAt 缺失 → 用初始值
```

---

## 核心用法

### 宏与协议

| 宏 | 生成的代码 | 类型自动遵循 |
|---|---|---|
| `@JCCodable` | `init(from:)` + `encode(to:)` + `CodingKeys` | `JCCodable`（`JCDecodable & JCEncodable`） |
| `@JCDecodable` | `init(from:)` + `CodingKeys` | `JCDecodable` |
| `@JCEncodable` | `encode(to:)` + `CodingKeys` | `JCEncodable` |

- 一致性由宏添加，不用再写 `: Codable`
- 主宏只用于 `struct`；`class` / `enum` 上用 `@JCCodable` 是编译错误
- 枚举直接遵循协议：`enum Status: String, JCCodable { ... }`
- `@JCFormat` / `@JCIgnored` / `@JCAlias` / `@JCCoerce` 是空宏，必须配合主宏使用

### 属性语义

| 写法 | 缺失 / null / 类型不符时 |
|---|---|
| `var x: Int = 0` | 用 `0` |
| `var x: Int?` | 用 `nil` |
| `var x: Int` | **抛错**（按原因：`keyNotFound` / `valueNotFound` / `typeMismatch`） |

### 格式化

```swift
@JCCodable
struct Order {
    @JCFormat(.iso8601)                    
    var createdAt: Date = .init()
    @JCFormat(.date("yyyy-MM-dd"))         
    var birthday:  Date = .init()
    @JCFormat(.timestampMillis)            
    var updatedAt: Date = .init()
    @JCFormat(.base64)                     
    var avatar:    Data = .init()
    @JCFormat(.number(digits: 2))          
    var price: Double = 0
}
```

自定义转换器：

```swift
struct FenToYuan: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        value.intValue.map { Decimal($0) / 100 }
    }
    func transformToJSON(_ value: Any) -> JCAny? {
        (value as? Decimal).map { JCAny(NSDecimalNumber(decimal: $0 * 100).intValue) }
    }
}

@JCCodable
struct Order {
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}
```

### 任意 JSON

```swift
@JCCodable
struct Response {
    var code: Int = 0
    var data: JCAny = .null
    var list: [JCAny] = []
}

data.isNull / data.stringValue / data.intValue / data.doubleValue / data.boolValue / data.arrayValue / data.objectValue / data.rawValue
```

### 嵌套路径

```swift
let user = try JCDecoder().decode(User.self, atPath: "data.user", from: data)
```

### 解码报告

```swift
let report = ReportCollector(level: .info)
let person = try JCDecoder(collector: report).decode(Person.self, from: data)
print(report.summary)
```

```
[JSONCodable] Person — 4 个字段，3 处降级
  ✅ name    = Tom        ← 原样取到
  ❌ age     = 0          ← 类型不对，无法转换，用默认值兜底
       ↳ 原值 "18"（String）
  ⚠️ email   =            ← key 缺失，用默认值兜底
  ❌ tags    = []         ← 有内容解不出来，用默认值兜底
       ↳ 第 2 个元素：类型不对，期望 String
```

字段路径是 JSON 里的实际路径，集合元素带下标（`houses[0].city`）。

### 编码

可选字段为 `nil` 时写 `null`（不是省略）；`@JCAlias` 只影响解码，编码写属性名；`@JCIgnored` 不参与编码；
编码失败直接抛错。

```swift
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601

let data = try JCEncoder(encoder: encoder).encode(order)
let text = try JCEncoder(outputFormatting: [.prettyPrinted]).encodeToString(order)

// 便捷方法（内部走 JCEncoder）
let text = try order.toJSONString()
let data = try order.toJSONData(options: [.prettyPrinted])
let dict = try order.toDictionary()
let array = try orders.toArray()
```

要把日期 / key 等编码策略传给便捷方法，传 `encoder:` 即可：

```swift
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601
let text = try order.toJSONString(encoder: encoder)
```

---

## 文档

| 文档 | 内容 |
|---|---|
| [使用指南](Document/Usage.md) | 全部能力、语义与注意事项 |
| [设计文档](Document/Design.md) | 架构、机制与实测数据 |

---

## 许可

[MIT](LICENSE)
