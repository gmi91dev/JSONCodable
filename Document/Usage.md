# 使用指南

JSONCodable 是一个基于 Swift 宏的容错 JSON 编解码库。它生成的 `init(from:)` / `encode(to:)`
遵循标准 `Codable`；底层仍然使用 Foundation 的 `JSONDecoder` / `JSONEncoder`，并提供 `JCDecoder` / `JCEncoder` 作为统一入口。

- [安装](#安装)
- [快速开始](#快速开始)
- [属性语义：初始值 = 默认值，无初始值 = 必填](#属性语义初始值--默认值无初始值--必填)
- [容错行为](#容错行为)
- [类型强转](#类型强转)
- [枚举](#枚举)
- [`@JCFormat` 格式化](#jcformat-格式化)
- [`@JCIgnored` 字段排除](#jcignored-字段排除)
- [`@JCAlias` Key 别名](#jcalias-key-别名)
- [`didFinishMapping()` 解码后回调](#didfinishmapping-解码后回调)
- [`designatedPath` 嵌套路径](#designatedpath-嵌套路径)
- [`JCAny` 任意 JSON](#jcany-任意-json)
- [解码报告](#解码报告)
- [自定义转换器](#自定义转换器)
- [编码便捷方法](#编码便捷方法)
- [注意事项](#注意事项)

---

## 安装

### Swift Package Manager

```swift
dependencies: [
    .package(url: "https://github.com/gmi91dev/JSONCodable.git", from: "0.2.1"),
]
```

- Swift 6.1+（Xcode 16.3+）
- iOS 13+ / macOS 10.15+
- 首次构建会编译 swift-syntax（宏的依赖），之后走缓存

---

## 快速开始

```swift
import Foundation
import JSONCodable

enum Gender: String, JCCodable { case male, female, unknown }

@JCCodable
struct Person {
    var name: String = ""
    var age: Int = 0
    var gender: Gender = .unknown

    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    // 无初始值 = 必填
    var id: String
}

let person = try JCDecoder().decode(Person.self, from: data)
```

`@JCCodable` 生成：

- `enum CodingKeys`（没自己写的话）
- `init(from:)` —— 容错解码
- `encode(to:)` —— 宏自己生成（可选字段写 null）
- 类型自动遵循 `JCCodable` —— **不用再写 `: Codable`**（写了也兼容）

### 三个宏 / 三个协议

| 宏 | 生成 | 类型自动遵循 |
|---|---|---|
| `@JCCodable` | `init(from:)` + `encode(to:)` + `CodingKeys` | `JCCodable`（解码 + 编码） |
| `@JCDecodable` | `init(from:)` + `CodingKeys` | `JCDecodable`（只解码） |
| `@JCEncodable` | `encode(to:)` + `CodingKeys` | `JCEncodable`（只编码） |

一致性是**宏自己加的** —— 不用管你写没写 `: Codable`、写的是哪个协议
（通过协议间接遵循 `Codable` 也能正常获得容错解码）。

---

## 入口

库只有一个入口：**`JCDecoder`** —— 把 decoder（策略）、收集器、路径收在一处。

```swift
let decoder = JSONDecoder()
decoder.keyDecodingStrategy = .convertFromSnakeCase

let reader = JCDecoder(decoder: decoder, collector: ReportCollector(level: .debug))

try reader.decode(Page.self, from: data)                        // Data
try reader.decode(Page.self, from: jsonString)                  // String

// 一次性默认配置
try JCDecoder.decode(Page.self, from: data)
try JCDecoder.decode(Page.self, from: jsonString)
try reader.decode(Page.self, atPath: "data", from: data)        // 取子树（Data）
try reader.decode(Page.self, atPath: "data", from: jsonString)  // 取子树（String）
```

- `atPath` 不给就是整棵文档（空串 = 整棵）
- 顶层是 JSON 字符串时自动展开一层；目标类型是 `String` 时不展开
- 报告：`collector` 传进去就有
- 库内部仍然用 Foundation 的 `JSONDecoder` 解码，没有自研 decoder
- 不对 `JSONDecoder` / `Decodable` 加任何扩展方法 —— 用户想自己加扩展不会冲突

### 标准 `JSONDecoder().decode(_:from:)` 也能用

容错解码全部生效，但做不到这几件事（要哪件就换 `JCDecoder`）：

| 做不到的事 | 说明 |
|---|---|
| 逐字段解码报告 | 没有地方传 `ReportCollector` |
| 按路径取子树 | `atPath:` 用不了 |
| 顶层是字符串的响应 | 响应体是 `"{\"orders\":[...]}"` 这种时解不了，报类型不对 |
| 字段里包着的 JSON | 标了 `@JCCoerce(.stringifiedJSON)` 的字段，里面的日期、下划线转驼峰等**不会**按你在 decoder 上配的来，可能拿到默认值 |

除了这几件，其它都照常：类型不符用初始值、必填字段抛错、集合里有内容坏掉就整体降级、`@JCAlias`、`@JCFormat`、`@JCCoerce(.scalar)` 都正常。

---

## 属性语义：初始值 = 默认值，无初始值 = 必填

| 写法 | 缺失 / null / 类型不符时 |
|---|---|
| `var x: Int = 0` | 用 `0` |
| `var x: Int?` | 用 `nil` |
| `var x: Int? = 5` | 用 `5` |
| `var x: Int` | **抛错**（`keyNotFound`） |

Swift 自带的 Codable 合成会忽略属性初始值；`@JCCodable` 把初始值当作默认值。

### 自定义 CodingKeys

自己声明 `enum CodingKeys` 时，宏**直接用你的**，并按下面的规则把属性对上 case：

| 情况 | 结果 |
|---|---|
| 属性名与 case 名一致 | 用这个 case |
| case 的 rawValue 等于属性名 | 用这个 case |
| 都对不上 | 该属性**不参与编解码**（保持初始值） |

> 最后一条与 Swift 原生行为一致：没有对应 case 的属性本来就不会被编码。

---

## 容错行为

| 情况 | 行为 |
|---|---|
| key 存在、类型匹配 | 正常取值 |
| key 缺失 | 用属性初始值（无初始值 → 抛错） |
| 值为 `null` | 用属性初始值 |
| 类型不符 | **默认不强转**：用属性初始值（无初始值 → 抛错）；要强转就标 `@JCCoerce(.scalar)` |
| 非法枚举值 | 用属性初始值 |
| 子模型整体类型不符 | 子模型降级，父模型不丢 |
| 值是「字符串化的 JSON」 | 标了 `@JCCoerce(.stringifiedJSON)` 才二次解析 |

### 字符串化 JSON 的二次解析

值是「字符串化的 JSON」时（`{"address": "{\"city\": \"上海\"}"}`），标了 `@JCCoerce(.stringifiedJSON)` 的属性会二次解析后再解：

```swift
@JCCodable
struct Person: Codable {
    @JCCoerce(.stringifiedJSON)
    var address: Address = Address()
}
// {"address": "{\"city\": \"上海\", \"zip\": \"200000\"}"} -> address.city == "上海"
```

- 只对**字符串化 JSON** 生效
- 其它形状不符（目标是对象、实际是数组；目标是数组、实际是单个值）**不强转** ——
  按类型不符处理：用属性初始值，必填字段抛错
- 只在标准解码**失败之后**才触发，正常数据一点开销都没有
- 报告里记成 `.coerced(from: "String")`

| 场景 | 字符串化 JSON |
|---|---|
| `JCAny` 字段 | ✅ |
| 模型类型属性（`var address: Address`） | ✅ |
| 集合类型属性（`var addresses: [Address]`） | ✅ |
| 必填的属性 | ✅ |
| 别名指向模型 / 集合类型 | ✅ |

### 集合里有内容坏掉

Foundation 的数组解码是**全有全无**的 —— 一个元素解不出来，整个数组报废。
JSONCodable 不会悄悄丢掉一部分：**有内容坏掉，整个集合就降级**，并在报告里记明原因。

```json
{"houses": [{"city": "上海"}, ["乱码"]]}
```

```swift
// -> houses == []（有默认值用默认值，没有默认值就用空集合）
```

| 元素解不出来时 | 兜底 |
|---|---|
| 元素是模型 | 模型自己的容错（字段缺失用初始值）—— 元素本身算解出来了 |
| 元素类型漂移（`5` -> `"5"`） | **不做强转**，这个元素算坏 |
| 元素是枚举且原始值类型不对（`"1"` -> `.alipay`） | **不做强转**，这个元素算坏 |
| 都不行 | 这个元素算坏 |

> 兜底值：属性**有默认值**就用默认值，**没有默认值**就用空集合（`[]`）。
> 可选集合 `[T]?` 兜底为 `nil`。
> **字段缺失 / 为 null** 是另一回事（那是「没有这个字段」）：有默认值用默认值，没有默认值抛错。

报告里会记明是哪个元素、为什么：

```
❌ tags = []    ← 有内容解不出来，用默认值兜底
     ↳ 第 2 个元素：类型不对，期望 String
```

集合元素同样能拿到调用方的解码策略 —— 元素是用用户那个 decoder 实例解的，
`keyDecodingStrategy`、`dateDecodingStrategy` 都在。

### 字典里有内容坏掉

`[String: T]` 是同一个道理：

```json
{"map": {"a": 1, "b": "2", "c": "xx"}}
// -> [:] —— "b" 解不成 Int（字典不做强转），整个字典降级
```

| 情况 | 行为 |
|---|---|
| 值类型漂移（`"2"` -> `2`） | **不做强转**，这一项算坏 |
| 值是枚举、原始值类型不对（`"1"` -> `.alipay`） | **不做强转**，这一项算坏 |
| 单个值解不出来 | 这一项算坏 |
| 有任何一项算坏 | 整个字典降级（有默认值用默认值，没有用空字典） |
| 整个值是字符串化的 JSON（标 `@JCCoerce(.stringifiedJSON)`） | 二次解析 |

可选字典 `[String: T]?` 一样；key 缺失或值为 `null` 仍是 `nil`。

### Int key 的字典

Swift 原生的字典只有 `String` 和 `Int` 两种 key 能开箱即用 —— 其它 key 类型
（`Double`、`UInt`、自定义 `CodingKey`）合成 conformance 根本不成立，运行时直接报类型不对。

`[Int: T]` 也一样。JSON 里的 key 本来就是字符串，转不成数字就说明这一项有问题：

```json
{"map": {"1": 10, "2": "xx", "x": 30}}
// -> [:] —— "2" 的值解不成 Int，"x" 转不成 Int，整个字典降级
```

| 情况 | 行为 |
|---|---|
| key 转不成 Int（`"x"`） | 这一项算坏 |
| 值解不出来 | 这一项算坏 |
| 有任何一项算坏 | 整个字典降级（有默认值用默认值，没有用空字典） |

必填、可选、别名、字符串化 JSON 的行为都跟 `[String: T]` 一样。

### 字符串化 JSON

后端有时把 JSON 塞进字符串字段，甚至把整个响应体做成字符串。

**字段级**（`{"orders": "[...]"}`）：标了 `@JCCoerce(.stringifiedJSON)` 的属性会二次解析
（见「类型强转」一节的适用范围）。不标就是普通字符串，不会转。

**顶层**（整个响应体是 `"{\"orders\":[...]}"`）：库的入口会自己判断 ——
顶层是字符串就展开一层再解，不是就按普通 JSON 解：

```swift
let page = try reader.decode(Page.self, from: data)
let page = try reader.decode(Page.self, from: data)
let page = try reader.decode(Page.self, from: data)
```

> 目标类型是 `String` 时不展开 —— 顶层字符串本身就是值。

日期、key 等设置照旧生效：

```swift
let decoder = JSONDecoder()
decoder.keyDecodingStrategy = .convertFromSnakeCase
decoder.dateDecodingStrategy = .iso8601

let page = try reader.decode(Page.self, from: data)
```

> ⚠️ 日期字段如果是字符串，**推荐用 `@JCFormat`**（比如 `@JCFormat(.iso8601)`）：
> 它从原始值出发，跟 decoder 的策略完全无关，任何路径都对。

---

## 类型强转

**默认不强转。** 类型不符就是类型不符：用属性初始值，必填字段抛错。
要在某个属性上强转，标 `@JCCoerce`，**规则必传**：

```swift
@JCCodable
struct Person: Codable {
    @JCCoerce(.scalar)
    var age: Int = 0        // "18" -> 18
}
```

库预写的规则：

| 规则 | 做什么 |
|---|---|
| `.scalar` | 标量互转（见下表） |
| `.stringifiedJSON` | 值是「字符串化的 JSON」时二次解析 |
| `.scalarAndStringifiedJSON` | 两样都要 |

`.scalar` 能转的：

| 源 → 目标 | 支持 |
|---|---|
| `String` → `Int` / `Double` / `Bool` | ✅ |
| `Int` ↔ `Double` | ✅ |
| `Bool` → `Int` | ✅ |
| 数字 → `String` | ✅ |
| `Bool` → `String` | ✅ |
| `String` → `Int8` / `Int16` / `Int32` / `Int64` / `UInt` / `UInt8` / `UInt16` / `UInt32` / `UInt64` | ✅（越界按类型不符处理，不截断） |
| 枚举原始值的类型不匹配 | ✅（`"1"` → `Int` 枚举，`1` → `String` 枚举，`"2.0"` → `Double` / `Float` 枚举，`"2"` → `Int64` 枚举） |

强转失败 → 用属性初始值。

### 自己定规则

`@JCCoerce(.custom(规则))` 用自己的规则 —— 怎么转由你决定：

```swift
/// 去掉 "#" 再按数字解析
struct StripHashRule: JCCoercionRule {
    func coerce(_ value: JCAny, to type: Any.Type) -> Any? {
        guard let s = value.stringValue else { return nil }
        let cleaned = s.replacingOccurrences(of: "#", with: "")
        return Int(cleaned) ?? Double(cleaned)
    }
}

@JCCodable
struct Order: Codable {
    @JCCoerce(.custom(StripHashRule()))
    var code: Int = 0        // "1#8" -> 18
}
```

规则只在这个属性上生效；转不了（返回 `nil`）→ 用属性初始值。

> 集合**不做**强转：元素类型对不上就算这个元素坏掉，整个集合降级（见下节）。

### 适用范围

| 情况 | `@JCCoerce` 的效果 |
|---|---|
| 标量属性（`Int` / `String` / `Bool` / `Double` …） | ✅ 按规则转 |
| 枚举属性 | ✅ 规则把原始值转成 `RawValue`，库再重建 |
| 模型 / 集合属性 | ✅ `.stringifiedJSON` 二次解析；`.custom(规则)` 由规则给出整个值 |
| 可选属性（`Int?` …） | ✅ 按规则转（取 `Optional` 里的类型） |
| `JCAny` 属性 | ❌ **不生效** —— `JCAny` 本来就是「任意 JSON」，字符串化 JSON 始终会再解析 |
| 带 `@JCFormat` 的属性 | ❌ **不生效** —— 格式优先，`@JCFormat` 决定怎么转 |

> `.scalar` 认 `Int` / `Double` / `Float` / `CGFloat` / `Bool` / `String`，
> 外加所有整型（`Int8` … `Int64`、`UInt` … `UInt64`，越界按类型不符处理）；
> 枚举的 `RawValue` 只要是这些类型之一就能重建。

---

## 枚举

属性上零标注 —— 枚举类型自己声明 `String` / `Int` 等原始值，并遵循 `Codable`（或 `JCCodable` / `JCDecodable`）即可：

```swift
enum Gender: String, JCCodable { case male, female, unknown }

@JCCodable
struct Person {
    var gender: Gender = .unknown
}
```

| JSON | 结果 |
|---|---|
| `"male"` | `.male` |
| `"nope"` | `.unknown`（初始值） |
| `2`（类型不匹配） | 默认不强转 → 类型不符 → `.unknown`（初始值） |
| 缺失 / null | `.unknown` |

原始值类型不匹配、但仍想按原始值重建枚举（例如 `"1"` → `Int` 枚举）时，给属性标 `@JCCoerce(.scalar)`。
`struct X: RawRepresentable, Codable` 同样支持。

---

## `@JCFormat` 格式化

### 内置格式

| 格式 | 例子 |
|---|---|
| `.iso8601` | `2023-11-14T22:13:20Z` |
| `.iso8601WithMillis` | `2023-11-14T22:13:20.123Z` |
| `.dateOnly` | `2023-11-14` |
| `.dateTime` | `2023-11-14 22:13:20` |
| `.date("yyyy-MM-dd")` | 任意 `DateFormatter` 格式 |
| `.timestampSeconds` | `1700000000` |
| `.timestampMillis` | `1700000000123` |
| `.number(digits: 2)` | 保留 2 位小数 |
| `.base64` | `Data` ↔ base64 字符串 |

```swift
@JCCodable
struct Order: Codable {
    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    @JCFormat(.date("yyyy-MM-dd"))
    var birthday: Date = .init()

    @JCFormat(.base64)
    var avatar: Data = .init()
}
```

读、写两个方向都生效。日期解析是手写的固定布局实现，比 `ISO8601DateFormatter` 快两个数量级；
不认识的格式会回退到 `DateFormatter`。

### 自定义转换器

```swift
struct FenToYuan: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        guard let fen = value.intValue else { return nil }
        return Decimal(fen) / 100
    }

    func transformToJSON(_ value: Any) -> JCAny? {
        guard let yuan = value as? Decimal else { return nil }
        return JCAny(Int(yuan * 100))
    }
}

@JCCodable
struct Order: Codable {
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}
```

`@JCFormat` 加在字段上即可 —— **必须配合主宏**（`@JCCodable` / `@JCDecodable` / `@JCEncodable`；`@JCFormat` 本身是空宏，只负责标记）。

---

## `@JCIgnored` 字段排除

```swift
@JCCodable
struct Model: Codable {
    var name: String = ""

    // Any 不是 Codable，但被忽略所以没问题
    @JCIgnored
    var cache: [String: Any] = [:]

    @JCIgnored
    var lock: NSLock? = nil
}
```

以下属性自动跳过，**不需要**加注解：

| 属性形态 | 处理 |
|---|---|
| `lazy var` | 跳过 |
| 计算属性 | 跳过 |
| `static` / `class` | 跳过 |
| 带其它属性包装器的属性 | 跳过 |
| 显式 `CodingKeys` 中不存在的属性 | 跳过 |

---

## `@JCAlias` Key 别名

后端字段名不统一时：

```swift
@JCCodable
struct User: Codable {
    @JCAlias("user_id", "userId")
    var id: String = ""

    // 嵌套路径
    @JCAlias("data.user.name")
    var name: String = ""
}
```

**语义**：

1. 先试标准名（属性名，或显式 `CodingKeys` 映射后的名字）
2. 取不到 → 依次试别名，**首个非 null 命中**
3. 别名支持 `a.b.c` 嵌套路径
4. 全都不中 → 走默认值
5. **编码只写标准名** —— 天然对称
6. **别名命中后同样遵守 `@JCCoerce`** —— 标了 `.scalar` 的别名值也能转（`"42"` → `Int` 42、`1` → `Bool` true、枚举原始值类型不匹配也会转换）；没标就按类型不符兜底

> ⚠️ 如果设置了 `JSONDecoder.keyDecodingStrategy = .convertFromSnakeCase`，别名要写成
> **转换后**的形态（`"userId"` 而不是 `"user_id"`）。

### key 匹配是精确的

除了 `@JCAlias`，库**不做任何隐式多 key 匹配** —— 不自动转 snake_case、不做大小写不敏感。
命名风格转换交给 Foundation 的 `keyDecodingStrategy`（你自己配），需要多个候选 key 就用 `@JCAlias` 显式声明。

```swift
@JCCodable
struct User: Codable {
    var createdAt: String = ""
}

// 默认 decoder：created_at 匹配不上 createdAt（精确匹配）
try JSONDecoder().decode(User.self, from: #"{"created_at":"x"}"#.data(using: .utf8)!)
// -> createdAt == ""

// 配了 keyDecodingStrategy 就按它的来
let decoder = JSONDecoder()
decoder.keyDecodingStrategy = .convertFromSnakeCase
try decoder.decode(User.self, from: #"{"created_at":"x"}"#.data(using: .utf8)!)
// -> createdAt == "x"

// 或者显式声明候选 key
@JCCodable
struct AliasedUser: Codable {
    @JCAlias("created_at")
    var createdAt: String = ""
}
```

---

## `didFinishMapping()` 解码后回调

```swift
@JCCodable
struct Person: Codable {
    var first: String = ""
    var last: String = ""
    var full: String = ""

    mutating func didFinishMapping() {
        full = "\(first) \(last)"
    }
}
```

在所有字段兜底完成之后调用，看到的是最终值。没有声明 → 不调用，零开销。

---

## `designatedPath` 嵌套路径

后端套了一层包装时：

```json
{"code": 0, "message": "ok", "data": {"user": {"name": "Tom"}}}
```

```swift
// → User?
let reader = JCDecoder()
let user = try reader.decode(User.self, atPath: "data.user", from: data)

// 也要解码报告的话，传收集器
let report = ReportCollector(level: .info)
let user = try JCDecoder(collector: report).decode(User.self, atPath: "data.user", from: data)
```

> `atPath` 有默认值（空串 = 整棵文档），所以不带路径的解码和带路径的解码是**同一个方法**。

- 单次解析（`superDecoder` 逐层下钻），不重新序列化
- 保留 decoder 配置（`keyDecodingStrategy` 等）
- 目标模型的容错照常生效
- 传 `collector` 一样能拿到逐字段报告

---

## `JCAny` 任意 JSON

结构不确定的字段：

```swift
@JCCodable
struct Response: Decodable {
    var code: Int = 0
    var data: JCAny = .null
    var extra: [String: JCAny] = [:]
    var list: [JCAny] = []
}
```

访问器：

```swift
data.isNull
// String?
data.stringValue
// Int?
data.intValue
// Double?
data.doubleValue
// Bool?
data.boolValue
// [JCAny]?
data.arrayValue
// [String: JCAny]?
data.objectValue
// Any（逃生舱）
data.rawValue
```

> ⚠️ `intValue`：`Double` 会被**截断**（19.9 -> 19）。不能丢精度的场景用 `doubleValue`。
> `arrayValue` / `objectValue`：**严格匹配** —— 不是数组 / 对象就返回 `nil`（不做形状转换）。
> 值是「字符串化的 JSON」时会二次解析后再判断。

**为什么不用 `Any`**：Foundation 的 `Any` 会被 `NSNumber` 污染 —— 后端发 `true`，`value as? Int`
拿到的是 `1`。`JCAny` 内部用 `JCValue` 精确区分 `int` / `double` / `bool`。

`JCAny` 字段的性能是最贵的（每个字段约 3.7 µs）—— **能不用就不用**。

---

## 解码报告

一次解码之后，拿到「每个字段拿到了什么值、是怎么拿到的」。

**不传收集器时行为完全不变**（容错兜底、不记录、不中断）—— 报告是**按次**的，不是全局开关。

```swift
let report = ReportCollector(level: .info)
let person = try JCDecoder(collector: report).decode(Person.self, from: data)
print(report.summary)
```

带 `atPath` 也支持同一个收集器：

```swift
let report = ReportCollector(level: .info)
let person = try JCDecoder(collector: report).decode(Person.self, atPath: "data.person", from: data)
```

输出：

```
[JSONCodable] Person — 4 个字段，3 处降级
  ✅ name    = Tom        ← 原样取到
  ❌ age     = 0          ← 类型不对，无法转换，用默认值兜底
       ↳ 原值 "18"（String）
  ⚠️ email   =            ← key 缺失，用默认值兜底
  ❌ tags    = []         ← 有内容解不出来，用默认值兜底
       ↳ 第 2 个元素：类型不对，期望 String
```

字段路径是**JSON 里的实际路径**（不是模型名），集合元素带下标：

| 数据 | 路径 |
|---|---|
| 顶层字段 | `name` |
| 嵌套模型 | `customer.address.city` |
| 集合元素 | `houses[0].city` |
| 字典条目 | `map.a` |
| 别名命中 | `user_id` —— 命中的是哪个 key 就显示哪个（不是标准 key `id`） |
| 嵌套别名 | `address_info.city` |
| `atPath` 解子树 | `data.order.id` |

降级时会带上**错误明细**（`FieldReport.detail`）：

| 降级原因 | 明细 |
|---|---|
| 字段类型不对 | `原值 "18"（String）` —— 原始值是什么、什么类型 |
| 枚举原始值非法 | `原值 "nope"（String）` |
| 集合里有元素坏 | `第 2 个元素：类型不对，期望 String` |
| 字典里有条目坏 | `key 2：类型不对，期望 Int` |
| 字典 key 转不成目标类型 | `key "x"：转不成 Int` |
| 嵌套容器里内层坏 | `key a → 第 2 个元素：类型不对，期望 Int`（内层位置也说清） |
| key 缺失 / 值为 null | 没有明细（本来就没有原始值） |

### 报告级别

`ReportLevel` 决定**记录哪些字段**：

| level | 记录什么 |
|---|---|
| `.info` | **全部**字段（原样取到的 + 各种降级的）—— 想看完整的解析结果 |
| `.debug` | **只记录有问题的**字段 —— 只看异常，噪声小 |

### 处理方式

| `FieldReport.type` | 何时产生 | 最终取值 |
|---|---|---|
| `.origin` | 直接从 JSON 取到 | 原值 |
| `.alias` | 标准 key 取不到，从 `@JCAlias` 的候选 key 取到 | 别名上的值 |
| `.coerced(from:)` | 类型不符但强转成功 | 强转后的值 |
| `.fallback(.missingKey)` | key 不存在 | 初始值 |
| `.fallback(.nullValue)` | 值为 `null` | 初始值 |
| `.fallback(.invalidEnum)` | 枚举原始值非法 | 初始值 |
| `.fallback(.typeMismatch)` | 类型不对且转不了 | 初始值 |
| `.fallback(.invalidItems)` | 集合 / 字典里有内容解不出来 | 初始值（或空集合 / 空字典） |

### 结构化数据

除了排版好的文本，收集器里还有结构化的数据（给统计、上报、测试断言用）：

```swift
report.fields            // 每个字段的报告（有序）
report.issues            // 其中"没拿到原值"的那些
report.fields.first { $0.propertyName == "age" }   // 按字段名 / codingPath 自己筛选
```

> ⚠️ `FieldReport.value` 是 `Any?`（模型里的值可能是任意类型）—— 只适合给人看，
> 直接 JSON 序列化时 `true` 会被 `NSNumber` 变成 `1`。
> `FieldReport` **不是 `Sendable`**，不要跨并发域传递。
> 取值的文本用 `displayValue`。它内部是 `String(describing: value)` —— 可选属性目前仍可能显示成 `Optional("...")`，这是已知的展示问题（不影响取值本身）。
> `codingPath` 是 JSON 路径（数组元素带下标，如 `houses[0].city`）；
> `modelName` 是归属的模型名。

---

## 自定义转换器

```swift
public protocol JCValueTransformer: Sendable {
    func transformFromJSON(_ value: JCAny) -> Any?
    func transformToJSON(_ value: Any) -> JCAny?
}
```

内置：

| 转换器 | 说明 |
|---|---|
| `JCURLTransformer(prefix:)` | 字符串 ↔ `URL`，可选补前缀 |
| `JCDataTransformer()` | base64 字符串 ↔ `Data` |
| `JCClosureTransformer(fromJSON:toJSON:)` | 闭包对 |

用法：`@JCFormat(.custom(MyTransformer()))`。

转换器必须 `Sendable`（宏会把它提升为 `static let`）。
**框架不承诺转换后的值与原值相等** —— 转换器做什么由它自己定义，只要两个方向都能转。
编码方向转换器返回 `nil` 时抛错（编码结果不能静默丢字段）。

- `JCURLTransformer(prefix:)`：读时可补前缀，写时原样输出。

---

## 编码

### 编码行为

- **可选字段为 `nil` 时写 `null`**（不是省略）—— 编译器合成的 `encode(to:)` 会省略，
  所以有可选属性的模型由宏自己生成 `encode(to:)`
- `@JCFormat` 的可选字段为 `nil` 时同样写 `null`，不会去调转换器
- 转换器返回 `nil` → 抛 `EncodingError`
- `@JCIgnored` 的属性不参与编码
- `@JCAlias` 只在解码生效，编码写标准名
- **你自己写了 `init(from:)` 或 `encode(to:)`** —— 宏不再生成那一份（避免重复定义），
  并给出警告：容错解码 / 统一编码语义对你自己的那个方法不生效。
  ⚠️ 宏只能看**类型体**：写在别的 `extension` 里的声明它看不到，仍会重复定义。

### 编码入口 JCEncoder

解码侧是 `JCDecoder`，编码侧对应 `JCEncoder` —— 策略在 `encoder` 上配，输出格式用 `outputFormatting`：

```swift
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601

let data = try JCEncoder(encoder: encoder).encode(order)
let text = try JCEncoder(encoder: encoder).encodeToString(order)
let pretty = try JCEncoder(outputFormatting: [.prettyPrinted]).encodeToString(order)
```

> `outputFormatting` 不传就沿用 `encoder` 上的设置。

### 编码便捷方法

编码失败**直接抛错**，原因交给调用方处理（内部走 `JCEncoder`）：

```swift
let text = try person.toJSONString()
let data = try person.toJSONData(options: [.prettyPrinted])
let dict = try person.toDictionary()
let array = try people.toArray()
```

**要配日期 / key 等编码策略**，就把配好的 `JSONEncoder` 传进去（`options` 不传就沿用 encoder 上的格式）：

```swift
let encoder = JSONEncoder()
encoder.dateEncodingStrategy = .iso8601
let text = try person.toJSONString(encoder: encoder)
let data = try person.toJSONData(encoder: encoder)
let dict = try person.toDictionary(encoder: encoder)
let array = try people.toArray(encoder: encoder)
```

> ⚠️ `toDictionary()` / `toArray()` 会经过 JSON 中转，数值会变成 `NSNumber`。
> 需要精确类型时用 `toJSONData` + `JSONSerialization` 自己处理。

---

## 注意事项

| 限制 | 说明 |
|---|---|
| **模型必须在文件作用域** | 主宏不能在函数内的局部类型上用（依附宏生成 extension） |
| **只支持 struct** | 主宏（`@JCCodable` / `@JCDecodable` / `@JCEncodable`）用在 class / enum 上是**编译错误**（不生成代码）。class 的 `init(from:)` 不能在 extension 里声明；**枚举不用宏** —— 直接写 `enum E: String, JCDecodable`（raw-value 枚举的 Codable 由 `RawRepresentable` 合成提供） |
| **协议由宏加** | 宏会加 `JCCodable` / `JCDecodable` / `JCEncodable` 一致性 —— 不用写 `: Codable`；写了也兼容。自己显式写了我们的协议时，宏不会再加一遍（避免 redundant conformance） |
| `let` 属性不参与编解码 | 它是常量（已有初始值就是初始化完成），要参与就写 `var` |
| `@JCFormat` / `@JCIgnored` / `@JCAlias` / `@JCCoerce` 必须配合主宏 | 它们是空宏，单独写不生效也不报错 |
| 属性注解必须写在**类型体内** | 写在 extension 里宏看不到 |
| `didFinishMapping()` 必须在类型体内声明 | 同上 |
| 转换器必须 `Sendable` | 宏把它提升为 `static let` |

---

## 性能

| 场景 | 原生 Codable | 本库 |
|---|---|---|
| 4 个标量（干净数据） | 1.13 µs | 1.14 µs |
| 枚举 + 标量 | 1.42 µs | 1.46 µs |
| 含 `JCAny` 字段 | — | 约 12 µs（最贵） |
| 嵌套模型 + 数组 + 字典（2026-12-18 release） | 4.9 µs | 7.8 µs（约 1.6×） |
| 大数组（100 条嵌套模型，2026-12-18 release） | 401 µs | 624 µs（约 1.56×） |
| 编码（嵌套模型，2026-12-18 release） | 3.8–4.5 µs | 4.5–5.0 µs（≈原生） |

数据来源与完整基准见 [Design.md](Design.md) 附录 A。
