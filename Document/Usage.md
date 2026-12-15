# 使用指南

JSONCodable 是一个基于 Swift 宏的容错 JSON 编解码库。它生成的 `init(from:)` / `encode(to:)`
是**标准 Codable**，与 `JSONDecoder` / `JSONEncoder` 完全兼容。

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
    .package(url: "https://github.com/gmi91dev/JSONCodable.git", from: "0.1.0"),
]
```

- Swift 6.1+（Xcode 16.3+）
- iOS 13+ / macOS 10.15+
- 首次构建会编译 swift-syntax（宏的依赖），之后走缓存

---

## 快速开始

```swift
import JSONCodable

@JCCodable
struct Person: Codable {
    var name: String = ""
    var age: Int = 0
    var gender: Gender = .unknown

    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    // 无初始值 = 必填
    var id: String

    enum Gender: String, Codable {
        case male, female, unknown
    }
}

let person = try JSONDecoder().decode(Person.self, from: data)
```

`@JCCodable` 生成：

- `enum CodingKeys`（没自己写的话）
- `init(from:)` —— 容错解码
- `encode(to:)` —— 仅当有 `@JCFormat` 时才生成，否则交给编译器合成

**宏本身不添加协议遵循** —— 类型仍需要自己声明 `Decodable` / `Codable`。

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
| 类型不符 | 自动强转（见下节） |
| 非法枚举值 | 用属性初始值 |
| 子模型整体类型不符 | 子模型降级，父模型不丢 |
| 目标数组、实际是单个值 | 包成 1 元素数组 |
| 目标对象、实际是数组 | 取第一个元素 |
| 值是「字符串化的 JSON」 | 二次解析 |

---

## 类型强转

| 源 → 目标 | 支持 |
|---|---|
| `String` → `Int` / `Double` / `Bool` | ✅ |
| `Int` ↔ `Double` | ✅ |
| `Bool` → `Int` | ✅ |
| 数字 → `String` | ✅ |
| 枚举原始值的类型不匹配 | ✅（`"1"` → `Int` 枚举，`1` → `String` 枚举） |

强转失败 → 用属性初始值。

---

## 枚举

零配置，不需要遵循任何协议：

```swift
enum Gender: String, Codable { case male, female, unknown }

@JCCodable
struct Person: Codable {
    var gender: Gender = .unknown
}
```

| JSON | 结果 |
|---|---|
| `"male"` | `.male` |
| `"nope"` | `.unknown`（初始值） |
| `2`（类型不匹配） | 转成 `"2"` → 无此 case → `.unknown` |
| 缺失 / null | `.unknown` |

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

`@JCFormat` 加在字段上即可 —— **必须配合 `@JCCodable`**（它本身是空宏，只负责标记）。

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
6. **别名同样走强转** —— `"42"` → `Int` 42、`1` → `Bool` true、枚举原始值类型不匹配也会转换

> ⚠️ 如果设置了 `JSONDecoder.keyDecodingStrategy = .convertFromSnakeCase`，别名要写成
> **转换后**的形态（`"userId"` 而不是 `"user_id"`）。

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
let user = User.decode(atPath: "data.user", from: data)

// 或
let decoder = JSONDecoder()
let user = try decoder.decode(User.self, from: data, atPath: "data.user")
```

- 单次解析（`superDecoder` 逐层下钻），不重新序列化
- 保留 decoder 配置（`keyDecodingStrategy` 等）
- 目标模型的容错照常生效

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

**为什么不用 `Any`**：Foundation 的 `Any` 会被 `NSNumber` 污染 —— 后端发 `true`，`value as? Int`
拿到的是 `1`。`JCAny` 内部用 `JCValue` 精确区分 `int` / `double` / `bool`。

`JCAny` 字段的性能是最贵的（每个字段约 3.7 µs）—— **能不用就不用**。

---

## 解码报告

一次解码之后，拿到「每个字段拿到了什么值、是怎么拿到的」。

**不传收集器时行为完全不变**（容错兜底、不记录、不中断）—— 报告是**按次**的，不是全局开关。

```swift
let report = ReportCollector(level: .info)
let person = try JSONDecoder().decode(Person.self, from: data, collector: report)
print(report.summary)
```

输出：

```
[JSONCodable] Person — 3 个字段，2 处降级
  ✅ name    = "Tom"       ← 原样取到
  🔧 age     = 18          ← 从 String 强转
  ⚠️ email   = ""          ← key 缺失，用默认值兜底
```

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
| `.coerced(from:)` | 类型不符但强转成功 | 强转后的值 |
| `.fallback(.missingKey)` | key 不存在 | 初始值 |
| `.fallback(.nullValue)` | 值为 `null` | 初始值 |
| `.fallback(.invalidEnum)` | 枚举原始值非法 | 初始值 |
| `.fallback(.typeMismatch)` | 类型不对且转不了 | 初始值 |

### 结构化数据

除了排版好的文本，收集器里还有结构化的数据（给统计、上报、测试断言用）：

```swift
report.fields            // 每个字段的报告（有序）
report.issues            // 其中"没拿到原值"的那些
report.fields["age"]     // 按字段路径索引
```

> ⚠️ `FieldReport.value` 是 `Any?`（模型里的值可能是任意类型）—— 只适合给人看，
> 直接 JSON 序列化时 `true` 会被 `NSNumber` 变成 `1`。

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

---

## 编码便捷方法

编码失败**直接抛错**，原因交给调用方处理：

```swift
let text = try person.toJSONString()
let data = try person.toJSONData(options: [.prettyPrinted])
let dict = try person.toDictionary()
```

---

## 注意事项

| 限制 | 说明 |
|---|---|
| **模型必须在文件作用域** | `@JCCodable` 不能在函数内的局部类型上用（依附宏生成 extension） |
| **只支持 struct / enum** | class 的 `init(from:)` 不能在 extension 里声明 —— 用 `@JCCodable` 会给出编译期警告 |
| **必须声明协议** | 类型要写 `: Codable` / `: Decodable` / `: Encodable`，否则宏只生成 `CodingKeys` 并给出警告 |
| `let` 属性不参与编解码 | 它是常量（已有初始值就是初始化完成），要参与就写 `var` |
| `@JCFormat` / `@JCIgnored` / `@JCAlias` 必须配合 `@JCCodable` | 它们是空宏，单独写不生效也不报错 |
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

数据来源与完整基准见 [Design.md](Design.md) 附录 A。
