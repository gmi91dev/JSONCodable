# JSONCodable 设计文档

> 状态：已实现，代码在 `Sources/`
> 实测数据：见附录 A

---

## 目录

| # | 章节 | 内容 |
|---|---|---|
| 一 | [背景与问题](#一背景与问题) | 为什么需要这个库 |
| 二 | [目标与非目标](#二目标与非目标) | 边界 + **代码卫生** |
| 三 | [技术选型与实测依据](#三技术选型与实测依据) | 为什么选宏 |
| 四 | [目标 API 设计](#四目标-api-设计) | 用户看到什么 |
| 五 | [宏展开规则](#五宏展开规则详细) | 生成什么代码 |
| 6 | [能力一：解码报告](#六能力一解码报告) | 一次解码的字段级观测 |
| 6.5 | [能力四：`Any` 支持](#六五any-类型支持能力四) | `JCAny` + 7 条容错规则 |
| 6.6 | [编码侧与双向转换](#六六编码侧与双向转换) | JSON ↔ 对象 |
| 7 | [能力二：Key 映射](#七能力二key-映射) | `CodingKeys` / 全局策略 / 别名 |
| 8 | [能力三：值转换器](#八能力三值转换器) | 自定义转换 |
| 8.5 | [枚举支持](#八五枚举支持) | 零配置 |
| 8.6 | [格式化支持](#八六格式化支持日期--数值) | `@JCFormat` + 快速日期解析 |
| 8.7 | [字段排除](#八七字段排除) | `@JCIgnored` / lazy / 计算属性 |
| 8.8 | [解码后回调](#八八解码后回调-didfinishmapping) | `didFinishMapping()` |
| 8.9 | [`designatedPath`](#八九designatedpath嵌套路径提取) | 嵌套路径提取 |
| 9 | [工程结构与依赖策略](#九工程结构与依赖策略) | 拆分与体积 |
| 10 | [风险与取舍](#十风险与取舍) | — |
| A | [实测数据](#附录-a实测数据) | 性能 / 体积 / 宏能力 |
| B | [踩坑记录](#附录-b实现踩坑记录) | 实现级陷阱 |

---

## 一、背景与问题

### 1.1 原生 Codable 的严格性

Swift 的 `Codable` 合成是严格的 —— 任何一项不符合预期，整个模型的解码都会失败：

| 情况 | 原生行为 |
|---|---|
| 字段缺失 | 抛 `keyNotFound` |
| 字段为 `null` | 非可选属性抛 `valueNotFound` |
| 类型不符（`"18"` 对 `Int`） | 抛 `typeMismatch` |
| 枚举原始值不合法 | 抛 `dataCorrupted` |
| 属性初始值 | **被完全忽略**（`var x: Int = 5` 缺 key 仍抛错） |

真实后端数据经常不干净：字段缺失、类型漂移（数字发成字符串）、可选字段时有时无、
枚举新增值……一个字段出问题就让整个模型解析失败，客户端通常无法接受。

### 1.2 现有方案的不足

| 方案 | 问题 |
|---|---|
| 手写 `init(from:)` | 每个属性 `decodeIfPresent` + `??` 的样板代码 |
| 属性包装器 | 每个属性都要标注；同一语义多种拼写 |
| 运行时自研 Decoder | 慢（实测 6.84 µs vs 原生 1.5 µs），体积大 |
| 运行时反射 | 依赖 Swift metadata，ABI 不稳定 |

### 1.3 本库的做法

`@JCCodable` 宏在**编译期**生成容错的 `init(from:)` / `encode(to:)`：

- 字段缺失 / null / 类型漂移 / 非法枚举 → 用**属性初始值**兜底
- 属性初始值就是默认值；没有初始值 = 必填（缺失抛错）
- 生成的是标准 `Codable` —— `JSONDecoder` / `JSONEncoder` 直接可用
- 干净数据下性能接近原生

---

## 二、目标与非目标

### 2.1 目标

1. **零标注**：模型上写一个类型级注解，属性上什么都不用写
2. **属性初始值即默认值**：`var age: Int = 0` 就是"缺失时用 0"
3. **有初始值 = 可选字段，无初始值 = 必填字段**，语义自然、显式
4. **永不丢模型**：缺 key / null / 类型漂移 / 非法枚举值，全部降级为默认值
5. **标准 `JSONDecoder` 就能用**，不引入第二套 API
6. **性能接近原生**：干净数据下与原生 Codable 持平
7. **覆盖日常绝大部分场景**：诊断 + Key 映射 + 值转换器
8. **保持零运行时依赖**：不引入第三方运行时库

### 2.2 非目标（明确不做）

- 不做运行时反射黑魔法
- **不支持裸 `Any` / `[String: Any]`**（统一用 `JCAny`，见 §6.5.4）
- 不追求大而全的功能完备度

### 2.3 定位声明

> **JSONCodable 是"轻量但够用"的 Codable 增强**：比原生 Codable 抗脏数据，
> 干净数据性能与原生持平，App 二进制增量约 25 KB。

---

### 2.5 代码卫生（硬性要求）

**库源码里只允许有库代码。** 具体禁止项：

| 禁止 | 原因 | 替代 |
|---|---|---|
| `print(...)` / `DebugPrint(...)` | 库不该往 stdout 写东西；用户无法关闭、会污染日志 | 返回 `nil` / `throw`，或交给用户自己打印 |
| `#if DEBUG` 包裹的调试分支 | 库不知道宿主的构建配置；会随宿主 DEBUG 打开 | 诊断系统（默认关闭） |
| 测试用的公开 API | 为了测试而加的 `public` 是 API 污染 | 用 `@testable` 或 internal |
| 示例 / Demo 代码 | 不属于库 | 放 `Tests/` 或 `Documentation/` |
| 全局可变状态（如 `DebugFlag`） | 线程不安全、无法复位 | 明确的 API + 原子开关 |

**错误处理约定**：

```swift
// ❌ 吞掉错误并打印
do { ... } catch { print(error) }
return nil

// ✅ 静默降级（调用方拿到 nil 自己决定）
do { ... } catch { return nil }

// ✅ 或者真的抛出去
try ...
```

**这条已落实到实现**：`Sources/` 里 0 处 `print`、0 处 `DebugPrint`。

---

## 三、技术选型与实测依据

### 3.1 三方案实测对比

同一二进制、同一优化配置（`swift build -c release`）、4 字段 × 5 万次：

| 实现 | 干净数据 | 脏数据 | App 二进制 | 代码量 | 编译期依赖 |
|---|---|---|---|---|---|
| 原生 Codable | 1.50 µs | 1.75 µs（抛错） | 72,448 B | — | 无 |
| **宏方案（本方案）** | **1.48 µs** | **3.78 µs** | **97,744 B** | ~240 行 | swift-syntax |
| 运行时自研 Decoder | 6.84 µs | 8.19 µs | — | ~510 行 | 无 |

### 3.2 结论

- **宏方案 vs 原生**：干净数据 0.99×（持平），脏数据 2.2×（容错的固有成本）

### 3.3 为什么必须用宏

要实现"属性初始值即默认值"，需要能控制 `Codable` 合成代码里 `try container.decode(...)` 的取值行为。三条路实测：

| 路径 | 可行 | 问题 |
|---|---|---|
| 预注入 JSON（Mirror 取默认值 → 补进输入 → 标准 Decoder） | ✅ | **只能解决"缺 key"**；解决不了类型漂移和 null；性能 12.5 µs（解析+序列化各两次） |
| 遮蔽 `KeyedDecodingContainer.decode` 标准库重载 | ✅ | **污染全局**（模块内所有 Codable 解码行为被改）；拿不到用户写的初始值；只有类型默认值 |
| **自研 Decoder** | ✅ | 慢 4.6×；代码量 510 行；无法区分"用户想填"和"用户没写" |
| **宏改写合成的 `init(from:)`** | ✅ | 需 swift-syntax 编译期依赖 |

宏方案在"性能 + 能力 + 无副作用"三者上唯一同时成立。

### 3.4 宏的独有能力

宏知道属性的**静态类型**，可生成专用调用，省掉泛型版里的 `as? T` 动态转换：

```swift
// 泛型版（宏不知道类型时的写法）
self.age = try container.jcDecode(Int.self, forKey: .age) ?? 0

// 类型特化版（宏生成的）
self.age = try container.jcDecodeInt(forKey: .age) ?? 0
```

实测快 26%（干净）/ 19%（脏）。这是遮蔽方案做不到的。

---

## 四、目标 API 设计

### 4.1 核心用法

```swift
import JSONCodable

@JCCodable
struct Person: Decodable {
    var name: String = ""
    var age: Int = 0
    var gender: Gender = .unknown
    var isLocal: Bool = false
    // ← 无初始值 = 必填字段
    var id: String
}

// 标准 JSONDecoder 直接可用
let person = try JSONDecoder().decode(Person.self, from: data)

// 编码侧
let json = try person.toJSONString()
let dict = person.toDictionary()

// 类型未知的字段用 JCAny
@JCCodable
struct Response: Decodable {
    var code: Int = 0
    var data: JCAny = .null
    var extra: [String: JCAny] = [:]
}
```

### 4.2 行为矩阵

| 情况 | 行为 |
|---|---|
| key 存在、类型匹配 | 正常取值 |
| key 缺失 | 用属性初始值（无初始值 → 抛 `keyNotFound`） |
| 值为 `null` | 用属性初始值 |
| 类型不符（`"15"` → Int） | 自动强转：String→Int/Double/Bool、Int↔Double、Bool→Int、Number→String |
| 非法枚举值 | 用属性初始值（不丢模型） |
| 子模型整体类型不符 | 子模型降级为默认值（不丢父模型） |
| 数组元素类型不符 | 该元素用默认值，不影响其他元素 |
| 无初始值的属性缺失 | **抛错**（必填字段语义） |
| 无初始值的属性为 null | **抛错** `valueNotFound` |
| 无初始值的属性类型转不了 | **抛错** `typeMismatch` |
| `JCAny` 属性收到任意结构 | 原样接收（不丢模型） |
| `JCAny` 属性的结构不符 | 按容错规则降级（见 §6.5.7） |
| 编码时值无法被 JSON 表达（如 `Double.nan`） | `toJSONString()` **抛错**，原因交给调用方 |

### 4.2.1 必填字段的错误语义

必填字段（无初始值）解不到时，**按原因区分**抛不同的错误：

| 情况 | 抛出的错误 |
|---|---|
| key 不存在 | `DecodingError.keyNotFound` |
| 值为 null | `DecodingError.valueNotFound` |
| 值在但类型转不了 | `DecodingError.typeMismatch` |

> ⚠️ 之前一律抛 `keyNotFound` —— 后端把字段类型改掉时，用户看到的是
>    "key 不存在"，排查方向会被直接带偏（去查后端是不是没发这个字段）。

> 注：类型漂移**能强转**时不算错（`"18"` → `Int 18`），必填只管「在不在」。

### 4.3 完整 API 表面

```swift
// ===== 四个宏 =====
@attached(extension, names: named(CodingKeys), named(init(from:)), named(encode(to:)))
public macro JCCodable() = #externalMacro(module: "JSONCodableMacros", type: "JCCodableMacro")

// 空展开，真正的处理在 @JCCodable 里
@attached(peer)
public macro JCFormat(_ format: JCFormat) = #externalMacro(module: "JSONCodableMacros", type: "JCFormatMacro")

// 空展开
@attached(peer)
public macro JCIgnored() = #externalMacro(module: "JSONCodableMacros", type: "JCIgnoredMacro")

// 空展开
@attached(peer)
public macro JCAlias(_ aliases: String...) = #externalMacro(module: "JSONCodableMacros", type: "JCAliasMacro")

// ===== 解码入口（宏生成的代码调用，用户不直接写）=====
// 每个入口都**返回最终值**（解不到就用默认值兜底），并把处理方式记进报告。
extension KeyedDecodingContainer {
    // 类型特化（热路径）
    func jcDecodeInt(forKey key: Key, default def: @autoclosure () -> Int,
                     alias: (() -> Int?)? = nil) -> Int
    func jcDecodeString(forKey key: Key, default def: @autoclosure () -> String,
                         alias: (() -> String?)? = nil) -> String
    func jcDecodeDouble(forKey key: Key, default def: @autoclosure () -> Double,
                         alias: (() -> Double?)? = nil) -> Double
    func jcDecodeFloat(forKey key: Key, default def: @autoclosure () -> Float,
                       alias: (() -> Float?)? = nil) -> Float
    func jcDecodeBool(forKey key: Key, default def: @autoclosure () -> Bool,
                       alias: (() -> Bool?)? = nil) -> Bool
    // 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    func jcDecodeInteger<T: BinaryInteger>(forKey key: Key, default def: @autoclosure () -> T,
                                           alias: (() -> T?)? = nil) -> T

    // 带格式（@JCFormat 装饰的字段）
    func jcDecodeFormatted<T: Decodable>(_ type: T.Type, forKey key: Key,
                                         default def: @autoclosure () -> T, format: JCFormat,
                                         alias: (() -> T?)? = nil) -> T

    // 统一入口：泛型 + RawRepresentable 特化（靠重载解析）
    func jcDecodeValue<T: Decodable>(_ type: T.Type, forKey key: Key,
                                      default def: @autoclosure () -> T,
                                      alias: (() -> T?)? = nil) -> T
    func jcDecodeValue<T>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T,
                          alias: (() -> T?)? = nil) -> T
        where T: RawRepresentable & Decodable, T.RawValue: Codable

    // 任意 JSON 值
    func jcDecodeAny(forKey key: Key, default def: @autoclosure () -> JCAny,
                     alias: (() -> JCAny?)? = nil) -> JCAny
    func jcDecodeAnyObject(forKey key: Key, default def: @autoclosure () -> [String: JCAny],
                           alias: (() -> [String: JCAny]?)? = nil) -> [String: JCAny]
    func jcDecodeAnyArray(forKey key: Key, default def: @autoclosure () -> [JCAny],
                          alias: (() -> [JCAny]?)? = nil) -> [JCAny]

    // 必填版本（解不到抛错）
    func jcDecodeRequired<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T
    func jcDecodeRequiredString(forKey key: Key) throws -> String
    func jcDecodeRequiredInt(forKey key: Key) throws -> Int
    func jcDecodeRequiredDouble(forKey key: Key) throws -> Double
    func jcDecodeRequiredBool(forKey key: Key) throws -> Bool
    func jcDecodeRequiredInteger<T: BinaryInteger>(forKey key: Key) throws -> T
    func jcDecodeRequiredFormatted<T: Decodable>(_ type: T.Type, forKey key: Key,
                                                 format: JCFormat) throws -> T
}

// ===== 解码报告（按次，不传收集器就没有）=====
public enum ReportLevel: Int, Sendable {
    case info = 1     // 记录全部字段
    case debug = 2    // 只记录有问题的字段
}

public struct FieldReport: CustomStringConvertible {
    public let propertyName: String
    public let value: Any?
    public let type: HandlingType
    public let modelName: String
    public let codingPath: [String]
    public var isProblem: Bool { type != .origin }
}

public final class ReportCollector {
    public init(level: ReportLevel = .info)
    public let level: ReportLevel
    public private(set) var fields: [FieldReport]
    public var issues: [FieldReport]
    public var summary: String
    public var issuesSummary: String
}

// ===== 编码侧（挂在 Encodable 上，失败抛错）=====
extension Encodable {
    func toJSONString(options: JSONEncoder.OutputFormatting? = nil,
                      encoder: JSONEncoder = JSONEncoder()) throws -> String
    func toJSONData(options: JSONEncoder.OutputFormatting? = nil,
                    encoder: JSONEncoder = JSONEncoder()) throws -> Data
    func toDictionary(encoder: JSONEncoder = JSONEncoder()) throws -> [String: Any]
}
extension Array where Element: Encodable {
    func toArray(encoder: JSONEncoder = JSONEncoder()) throws -> [Any]
}

// ===== 任意 JSON 值的类型安全表示 =====
public struct JCAny: Decodable, Encodable, Equatable, Hashable, Sendable {
    public var isNull: Bool
    public var stringValue: String?
    public var intValue: Int?
    public var doubleValue: Double?
    public var boolValue: Bool?
    public var arrayValue: [JCAny]?
    public var objectValue: [String: JCAny]?
    // 逃生舱：需要 Foundation 类型时
    public var rawValue: Any
}

// ===== 输入侧：唯一入口 JCDecoder =====
public struct JCDecoder {
    public var decoder: JSONDecoder
    public var collector: ReportCollector?
    public init(decoder: JSONDecoder = JSONDecoder(), collector: ReportCollector? = nil)

    /// 从 JSON 文本 / JSON 字符串解码；atPath 空串 = 整棵文档
    public func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from data: Data) throws -> T
    public func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from jsonString: String) throws -> T

    /// 一次性默认配置
    public static func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from data: Data) throws -> T
    public static func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from jsonString: String) throws -> T
}
```

### 4.4 不提供 `JCOptions`

**结论：没有 `JCOptions`。**

理由见 **§7.6**。简言之：

| 相关配置 | 归属 |
|---|---|
| `dateDecodingStrategy` | 用 `@JCFormat` 逐字段声明（字段级比全局准） |
| `keyDecodingStrategy` | 用 `JSONDecoder` 自带的（对宏生成的代码完全生效，实测见 §7.2） |

需要配置解码器时，把自己的 `JSONDecoder` 交给 `JCDecoder`：

```swift
let decoder = JSONDecoder()
decoder.keyDecodingStrategy = .convertFromSnakeCase
let reader = JCDecoder(decoder: decoder)
let user = try reader.decode(User.self, from: data)
```

**不发明配置对象，不对 `JSONDecoder` / `Decodable` 加扩展方法。**

## 五、宏展开规则（详细）

### 5.1 输入

```swift
@JCCodable
struct Person: Decodable {
    var name: String = ""
    var age: Int = 0
    var gender: Gender = .unknown
    var id: String
    static let version = 1
    var computed: Int { age * 2 }
}
```

### 5.2 输出

```swift
extension Person {
    enum CodingKeys: String, CodingKey {
        case name
        case age
        case gender
        case id
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.name   = try container.jcDecodeString(forKey: .name) ?? ""
        self.age    = try container.jcDecodeInt(forKey: .age) ?? 0
        self.gender = try container.jcDecode(Gender.self, forKey: .gender) ?? .unknown
        self.id     = try container.decode(String.self, forKey: .id)
    }
}
```

### 5.3 属性分类处理表

| 属性形态 | 处理 |
|---|---|
| `var x: T = 默认值` | 容错取值，缺失/null/不匹配 → 用初始值 |
| `var x: T`（无初始值） | 严格 `try container.decode(T.self, forKey:)`，缺失则抛错 |
| `let x: T = 默认值` | **跳过**（常量：已有初始值就是初始化完成，init 里不能再赋值） |
| `var x: T? = nil` | 容错取值；缺失 → nil；`?? 初始值` |
| `static` / `class` 属性 | 跳过 |
| **`@JCIgnored` 标注** | **跳过**（编解码都不参与，且**不要求类型是 Codable**） |
| **`@JCAlias` 标注** | 参与；标准名取不到再试别名（编码只用标准名） |
| **`@JCCoerce` 标注** | 参与；**默认不强转**，标了才转（规则必传，可自定义） |
| **`lazy var`** | **跳过**（无法在 `init` 赋值；读取需 mutating 访问） |
| 计算属性 | 跳过 |
| `let x: T`（无初始值） | 跳过（不可赋值） |
| 带属性包装器 | 跳过（语义不同，交给用户自己处理） |
| 显式 `enum CodingKeys` 中不存在的属性 | 跳过（见 §8.10.4 的取舍） |

### 5.4 CodingKeys 生成规则

- 用户**未**声明 `enum CodingKeys` → 宏生成（case 名 = 属性名）
- 用户**已**声明 → 不生成，直接用用户的
  - 属性名与 case 名匹配 → 用该 case
  - case 的 rawValue 等于属性名 → 用该 case
  - 都匹配不上 → 跳过该属性（用户显式排除了）

> 跳过的属性保持初始值、不参与编解码 —— 与 Swift 原生行为一致
> （没有对应 case 的属性本来就不会被编码）。

### 5.5 类型特化映射

| 属性类型 | 生成调用 |
|---|---|
| `Int` | `jcDecodeInt(forKey:)` |
| `Int8`~`Int64` / `UInt`~`UInt64` | `jcDecodeInteger(forKey:)`（走 `Int` 快路径再精确转换，**越界按类型不符处理**，不截断） |
| `String` | `jcDecodeString(forKey:)` |
| `Double` / `Float` / `CGFloat` | `jcDecodeDouble(forKey:)` / `jcDecodeFloat(forKey:)` |
| `Bool` | `jcDecodeBool(forKey:)` |
| `Date` | `jcDecodeDate(forKey:)`（无 `@JCFormat` 时走标准解码） |
| `JCAny` | `jcDecodeAny(forKey:)` |
| `[String: JCAny]` | `jcDecodeAnyObject(forKey:)` |
| `[JCAny]` | `jcDecodeAnyArray(forKey:)` |
| 其它（枚举、自定义模型、集合） | `jcDecode(T.self, forKey:)` |

> **不支持裸 `Any`** —— `Any` 不是 `Codable`，会打断 `Encodable` 合成，
> 且会引入 `NSNumber` 桥接污染（`1` 与 `true` 混淆）。统一用 `JCAny`。

---

## 六、能力一：解码报告

### 6.1 定位

诊断 = **一次解码的观测**：解码结束后，告诉调用方「每个字段拿到了什么值、是怎么拿到的」。

> 库只提供**事实**，不做处置 —— 打印 / 断言 / 抛错 / 上报都由调用方决定。

### 6.2 设计取舍

| 决策 | 原因 |
|---|---|
| **按次**（per-call），不做全局开关 | 没有全局可变状态 -> 并发安全、测试互不干扰、多消费者可共存 |
| 结果用**值**返回，不用回调 | 调用方什么时候看、怎么看、存不存，自己决定 |
| 库**不打印** | 呈现归用户；库只给排版好的文本 |
| **不中断**解码流程 | 诊断是观测，不是失败；必填字段的失败照旧抛 `DecodingError` |
| 记录**每个字段的结果**，不只是问题字段 | 才能回答"每个字段的解析结果"；问题列表从中派生 |

### 6.3 数据模型

```swift
/// 报告级别：决定记录哪些字段
public enum ReportLevel: Int, Sendable {
    case info = 1     // 全部字段（原样 + 各种降级）
    case debug = 2    // 只记录有问题的字段
}

/// 一个字段的报告
public struct FieldReport: CustomStringConvertible {
    public let propertyName: String
    public let value: Any?              // 解码后的实际取值
    public let type: HandlingType        // 处理方式
    public let detail: String?           // 错误明细（原始值 / 哪个元素坏了）
    public let modelName: String         // 归属模型（最内层）
    public let codingPath: [String]      // JSON 路径（数组元素带下标）

    public enum HandlingType: Sendable, Equatable {
        case origin                          // 原样取到
        case alias                           // 别名命中
        case coerced(from: String)            // 强转来的
        case fallback(FallbackType)           // 用默认值兜底
        public enum FallbackType: String {
            case missingKey, nullValue, invalidEnum, typeMismatch, invalidItems
        }
    }
    public var isProblem: Bool { type != .origin }

    /// 值的文本表示（可选值不带 Optional(...) 外壳）
    public var displayValue: String
}

/// 一次解码的报告收集器
public final class ReportCollector {
    public init(level: ReportLevel = .info)
    public let level: ReportLevel
    public private(set) var fields: [FieldReport]
    public var issues: [FieldReport]        // 其中"没拿到原值"的
    public var fields: [String: FieldReport]  // 按路径索引（另一处同名属性见下）
    public var summary: String              // 排版好的全量文本
    public var issuesSummary: String        // 排版好的问题清单
}
```

> ⚠️ `value` 是 `Any?`（模型里的值可能是任意类型），所以 `FieldReport` **不是 `Sendable`**，
> 也不适合直接 JSON 序列化（`true` 会被 `NSNumber` 变成 `1`）。它只适合给人看。

### 6.4 入口

```swift
extension JSONDecoder {
    /// collector 为 nil 时行为与没有报告功能时完全一致
    public func decode<T: Decodable>(_ type: T.Type, from data: Data,
                                      collector: ReportCollector? = nil) throws -> T

    /// 包装层场景同样有报告
    public func decode<T: Decodable>(_ type: T.Type, from data: Data, atPath path: String,
                                      collector: ReportCollector? = nil) throws -> T
}
```

### 6.5 作用域与并发

收集器可能被长驻复用（多次解码共用），但**模型栈必须按解码隔离** —— 所以栈在作用域上下文里，不在收集器里：

```swift
// 宏生成的代码
init(from decoder: Decoder) throws {
    JCDecodeScope.pushModel("Person")
    defer { JCDecodeScope.popModel() }
    ...
}
```

- 上下文是**线程局部 + 作用域化**（进入 push、退出 pop）-> 不会泄漏到下一次解码。
- 同步解码全程在同一线程 -> 线程局部足够。

### 6.6 排版

```
[JSONCodable] Person — 4 个字段，3 处降级
  ✅ name    = Tom        ← 原样取到
  ❌ age     = 0          ← 类型不对，无法转换，用默认值兜底
       ↳ 原值 "18"（String）
  ⚠️ email   =            ← key 缺失，用默认值兜底
  ❌ tags    = []         ← 有内容解不出来，用默认值兜底
       ↳ 第 2 个元素：类型不对，期望 String
```

- 列宽按内容动态对齐；值超长截断到 40 字符。
- 嵌套字段显示完整路径（**JSON 路径** + 字段名，数组元素带下标：`houses[1].zip`）。
- 降级时带错误明细（`↳` 开头）：原始值、哪个元素 / 哪个 key 坏了。

### 6.7 实测

```
=== 报告（level = .info）===
[JSONCodable] Person — 3 个字段，2 处降级
  ✅ name    = "Tom"       ← 原样取到
  🔧 age     = 18          ← 从 String 强转
  ⚠️ email   = ""          ← key 缺失，用默认值兜底

=== 报告（level = .debug）===
[JSONCodable] Person — 2 处降级
  🔧 age     = 18          ← 从 String 强转
  ⚠️ email   = ""          ← key 缺失，用默认值兜底
```

## 六·五、`Any` 类型支持（能力四）

### 6.5.1 结论先行

| 问题 | 答案 |
|---|---|
| 用户侧用什么类型 | **`JCAny`**（public，struct，内部存储用 `JCValue`） |
| 内部用什么 | **`JCValue`**（internal enum，捕获 + 容错） |
| 支不支持裸 `Any` | **不支持**（已决策） |
| 需要自研 Decoder 吗 | **不需要** —— `JCValue` 自身实现 `Decodable` |
| 性能代价 | 每个 Any 字段 ~3.7 µs + 每个嵌套值 ~1 µs |

### 6.5.2 两个类型的分工

```swift
// ── internal：库内部，用户看不见 ──────────────────────────────
internal enum JCValue: Decodable, Equatable, Hashable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JCValue])
    case object([String: JCValue])

    // 捕获任意 JSON 值
    init(from decoder: Decoder) throws
    // 严格：不是数组 -> []
    var asArray: [JCValue] { get }
    // 严格：不是对象 -> [:]
    var asObject: [String: JCValue] { get }
    // 字符串化的 JSON -> 二次解析
    var unwrapped: JCValue { get }
}

// ── public：用户侧 ────────────────────────────────────────────
public struct JCAny: Decodable, Encodable, Equatable, Hashable, Sendable {
    // ← 内部存储，框架内可直接访问
    internal var storage: JCValue

    public init(from decoder: Decoder) throws
    public init(_ any: Any)

    // 便利访问器
    public var isNull: Bool
    public var stringValue: String?
    public var intValue: Int?
    public var doubleValue: Double?
    public var boolValue: Bool?
    public var arrayValue: [JCAny]?
    public var objectValue: [String: JCAny]?
    // 逃生舱
    public var rawValue: Any
}
```

**为什么分两个类型**：
- `JCValue` 承担**精确的类型区分**（int / double / bool / string / null 不会串味）—— 这需要 case 可见、内部可控
- `JCAny` 是**用户的门面** —— 对外只暴露访问器；`storage` 是 `internal`，框架内部可直接取用

### 6.5.3 关键结论：不需要自研 Decoder

`JCValue` 自身实现 `Decodable`，用"单值 → keyed → unkeyed"三层容器试探，
就能用 **Apple 原生的 `JSONDecoder`** 捕获任意 JSON 值 —— 保住"干净数据 ≈ 原生"的性能优势。

### 6.5.4 为什么取消裸 `Any`

**决策：只支持 `JCAny`，不支持 `Any` / `[String: Any]` / `[Any]`。**

| | 保留裸 `Any` | **只支持 `JCAny`（已决策）** |
|---|---|---|
| 宏要不要生成 `encode(to:)` | **要**（`Any` 不是 `Codable`） | **不要**（`JCAny` 是 `Codable`） |
| 宏复杂度 | 高 | **低** |
| API 一致性 | 两种表示并存 | **统一** |
| 数字/布尔的类型污染 | 有（`NSNumber(1) as? Bool == true`） | **无**（内部精确区分后再投影） |
| `null` 与"缺失" | 分不清 | **可区分**（`isNull` vs 属性不存在） |
| 与第三方 `[String: Any]` 互操作 | 直接 | `mapValues(\.rawValue)` 一行 |

### 6.5.5 三种用户写法

```swift
@JCCodable
struct Response: Decodable {
    var code: Int = 0
    // "类型我也不知道，我要自己判断"
    var data: JCAny = .null
    // "我只想当字典用，按 key 取"
    var extra: [String: JCAny] = [:]
    // "我只想当数组用"
    var list: [JCAny] = []
}
```

```swift
// 3
response.data.objectValue?["count"]?.intValue
// "Mccc"
response.extra["name"]?.stringValue
// 3
response.list[2].objectValue?["three"]?.intValue
// ["name": "Mccc"]  ← 需要 Foundation 类型时
response.extra.mapValues(\.rawValue)
```

### 6.5.6 宏要做的事

用户**零标注**，宏根据属性类型自动路由：

| 属性类型 | 宏生成的调用 |
|---|---|
| `JCAny` | `container.jcDecodeAny(forKey: .x) ?? .null` |
| `[String: JCAny]` | `container.jcDecodeAnyObject(forKey: .x) ?? [:]` |
| `[JCAny]` | `container.jcDecodeAnyArray(forKey: .x) ?? []` |

因为 `JCAny` 本身是 `Codable`，**编译器仍能正常合成 `Encodable`** —— 宏不需要生成 `encode(to:)`。

### 6.5.7 容错规则

这是"后台数据不确定"场景的核心价值：

| # | 场景 | 行为 | 实现在 | 适用范围 |
|---|---|---|---|---|
| 1 | key 缺失 | 用属性默认值 | helper | 全部属性 |
| 2 | 值为 `null` | 用属性默认值 | helper | 全部属性 |
| 3 | 目标是对象，实际是数组 | **不强转** —— 用属性默认值 | — | 全部属性 |
| 4 | 目标是数组，实际是单个值 | **不强转** —— 用属性默认值 | — | 全部属性 |
| 5 | **值是"字符串化的 JSON"** | **二次解析**（需 `@JCCoerce(.stringifiedJSON)`） | `JCValue.unwrapped` / `JCString` | 标了 `@JCCoerce(.stringifiedJSON)` 的属性 |
| 6 | 目标是 `JCAny` | 原样接收任何类型 | — | `JCAny` 字段 |
| 7 | 数字的 Int/Double 区分 | 内部精确区分；`rawValue` 优先给 `Int` | `JCValue` | `JCAny` 字段 |

**规则 5 对模型、集合类型属性怎么落地**（`Sources/JSONCodable/Decoding/JCString.swift`）：

值是字符串化的 JSON 时，`JCString` 把它取出来、用调用方那个 decoder（通过解码作用域）二次解析后再解。

| 场景 | 做法 |
|---|---|
| 值是字符串化的 JSON | `singleValueContainer()` 取出字符串 -> 二次解析 -> 再解 |

**规则 3 / 4 不转换**（用户定，内层 `JCAny` 与外层一致）：目标是对象、实际是数组；
目标是数组、实际是单个值 —— 按类型不符处理：用属性初始值，必填字段抛 `DecodingError`。
初值是用户选择的兜底行为，也就是库最终的选择。
`JCAny.arrayValue` / `objectValue` 也严格匹配：不是数组 / 对象就返回 `nil`。

**类型强转默认关闭**（用户定）：类型不符就是类型不符 —— 用属性初始值，必填字段抛错。
要在某个属性上强转，标 `@JCCoerce`，**规则必传**：
`.scalar`（标量互转，含所有整型 —— `Int8` … `UInt64`，越界按类型不符处理）/
`.stringifiedJSON`（字符串化二次解析）/ `.custom(规则)`（自己的规则）。

适用范围：`JCAny` 字段和带 `@JCFormat` 的字段**不吃** `@JCCoerce` ——
前者本来就是「任意 JSON」，后者的转换由格式决定。
**集合不做强转**：元素类型对不上就算这个元素坏掉，整个集合降级（见 6.5.7.2）。

### 6.5.7.1 字符串化 JSON 的策略保真

字符串化 JSON 的二次解析必须**沿用调用方的 decoder 策略** —— 否则：

| 调用方配置 | 丢策略后的表现 |
|---|---|
| `dateDecodingStrategy = .iso8601` | 默认 `.deferredToDate`（期待数字）→ ISO 字符串解不出来 → 日期**静默**退回默认值 |
| `keyDecodingStrategy = .convertFromSnakeCase` | 默认 `.useDefaultKeys` → snake_case 的 key 找不到 → 字段**静默**用默认值 |

**解码作用域** —— `JCDecodeScope`
库自己的入口 `JCDecoder`（唯一入口）把源 `JSONDecoder` 实例记进线程局部作用域，
二次解析用的 decoder 按它的策略配出来 —— 精确、无反射开销。
复制的设置：`dateDecodingStrategy` / `keyDecodingStrategy` / `dataDecodingStrategy` /
`nonConformingFloatDecodingStrategy` / `userInfo` / `allowsJSON5`。

**聚合入口** —— `JCDecoder`：把 decoder（策略）、收集器、路径收在一处；
库的入口只此一个（不对 `JSONDecoder` / `Decodable` 加扩展）；内部仍然是 Foundation 的 `JSONDecoder`。

**标准 `JSONDecoder().decode(_:from:)` 进不了作用域**（支持，但有限制：无收集器、无路径、
字段级字符串化的二次解析不会用调用方的 decoder 配置）。
这时字符串化字段的二次解析只能用默认 decoder —— **日期 / snake_case 会退回默认行为**。
这是已知限制：**不做运行时反射**（见 §2.2 非目标）。需要策略保真就走库的入口点。

**顶层就是字符串**（整个响应体被做成 `"{\"orders\":[...]}"`）—— 库的入口自动判断：
顶层是字符串就展开一层，再解；不是就按普通 JSON 解（目标类型是 `String` 时不展开）。

```swift
let page = try decoder.decode(Page.self, from: data, collector: nil)
let page = Page.decode(from: data, using: decoder)
let page = try JCDecoder(decoder: decoder).decode(Page.self, from: data)
```

- 展开后用**同一个 decoder** 解 —— 配置照旧生效

**日期字段是字符串时推荐用 `@JCFormat`**（如 `@JCFormat(.iso8601)`）：
它从原始值出发，跟 decoder 的策略完全无关，任何路径都对。

### 6.5.7.2 集合里有内容坏掉

Foundation 的数组解码是**全有全无**的 —— 一个元素解不出来，整个数组报废，
连完全没问题的元素也一起丢。

但**跳过坏元素**同样有问题：一个 key 有问题就说明这条数据有问题，
悄悄丢掉一部分等于把坏数据洗成半条好数据。所以本库的做法是：

**有内容坏掉 → 整个集合降级，并在报告里记明是哪个元素、为什么**
（`Sources/JSONCodable/Decoding/JCElements.swift`）。

| 元素解不出来时 | 兜底 |
|---|---|
| 元素是模型 | 模型自己的容错（字段缺失用初始值）—— 元素本身算解出来了 |
| 元素类型漂移（`5` -> `"5"`） | **不做强转**，这个元素算坏 |
| 元素是枚举且原始值类型不对（`"1"` -> `.alipay`） | **不做强转**，这个元素算坏 |
| 都不行 | 这个元素算坏 |

**集合不做强转**（默认规则）：元素直接用 `Element(from:)` 解，解不出来就算坏。
元素类型是泛型参数、编译期拿不到具体类型，所以强转在集合里也不做 ——
要转换的元素得由元素自己的模型声明。

**流程顺序**（`jcDecodeArrayValue`）：

1. 快路径 —— 整个数组一次解完（干净数据走这里，不逐个开容器）
2. 逐元素查错 —— 只为找出坏元素（解出来的值不用，坏就是坏）
3. 字符串化 JSON —— 最后再试这个

**兜底值**：属性有默认值用默认值；没有默认值用空集合（`[]`）；
可选集合 `[T]?` 兜底为 `nil`。**字段缺失 / 为 null** 是另一回事（那是「没有这个字段」）：
有默认值用默认值，没有默认值抛错。

**覆盖的入口**：标准路径（`jcDecodeValue`）、别名路径（`jcDecodeAlias`）、必填路径（`jcDecodeRequired`），
三者都有「集合特化」的重载版本。

**脏记录回滚**：快路径整组解失败时，它可能已经解出了一部分元素并记进了报告 ——
那些记录不算数（最后采用的是别的路径的结果），要回滚掉，
否则同一个字段会在报告里出现两次。

验证结果（`Tests/JSONCodableTests/JCStringTests.swift`）：

```
值是字符串化的 JSON     -> address.city == "X"
目标对象收到数组        -> address.city == ""     （不强转，用默认值）
目标数组收到单个对象    -> houses.isEmpty          （不强转，用默认值）
必填字段收到数组        -> 抛 DecodingError
别名指向字符串化 JSON   -> 生效
```

集合的容错（`Tests/JSONCodableTests/JCElementTests.swift`）：

```
一个元素坏掉       -> 整个集合降级为默认值（houses.isEmpty）
数字不强转         -> names.isEmpty（"5" 解不成 String）
字符串不强转       -> numbers.isEmpty（"18" 解不成 Int）
枚举不强转         -> channels.isEmpty（"1" 解不成 Int 枚举）
枚举收到单个值     -> channels.isEmpty（单个值不包成 1 元素数组）
必填集合元素全坏   -> 空集合（不抛错；字段缺失才抛）
快路径失败         -> 不留脏记录（city 不会重复出现）
```

### 6.5.7.3 字典里有内容坏掉

字典和集合是同一个毛病、同一套做法。

```json
{"map": {"a": 1, "b": "2", "c": "xx"}}
// -> [:] —— "b" 解不成 Int（字典不做强转），整个字典降级
```

**key 的类型**：Swift 原生的字典只有 `String` 和 `Int` 两种 key 能开箱即用 ——
其它 key 类型（`Double`、`UInt`、自定义 `CodingKey`）合成 conformance 根本不成立，
运行时直接报类型不对。所以支持这两种：

| key 类型 | key 怎么来 |
|---|---|
| `String` | JSON 里的 key 原样用 |
| `Int` | JSON 里的 key 字符串转数字；转不了就说明这一项有问题 |

**流程顺序**（`jcDecodeDictionaryValue`）：

1. 快路径 —— 整个字典一次解完（干净数据走这里，不逐个开容器）
2. 逐项查错 —— 只为找出坏条目（值解不出来、key 转不成）
3. 字符串化 JSON —— 最后再试这个

**覆盖的入口**：标准路径（`jcDecodeValue`）、别名路径（`jcDecodeAlias`）、必填路径（`jcDecodeRequired`），
三者都有「字典特化」的重载版本；`String` 与 `Int` 两种 key 各一套。

字典的容错（`Tests/JSONCodableTests/JCElementTests.swift`、`JCDictKeyTests.swift`）：

```
一个值坏掉         -> 整个字典降级为默认值（map.isEmpty）
值全是坏的         -> 降级为空字典
Int key 转不成数字 -> 这一项算坏 -> 整个字典降级
可选字典缺失       -> nil
别名指向字典       -> 生效
```

### 6.5.7.4 报告里的错误明细

坏内容不能只说一句「降级」就完事 —— 得说得清是哪个元素、哪个 key、为什么。
所以 `FieldReport` 多了一个 `detail`：

```
❌ age   = 0      ← 类型不对，无法转换，用默认值兜底
     ↳ 原值 "18"（String）
❌ tags  = []     ← 有内容解不出来，用默认值兜底
     ↳ 第 2 个元素：类型不对，期望 String
❌ map   = [:]    ← 有内容解不出来，用默认值兜底
     ↳ key 2：类型不对，期望 Int
     ↳ key "x"：转不成 Int
```

两类明细：

| 明细 | 从哪来 |
|---|---|
| `原值 "18"（String）` | 字段降级 —— 原始值是什么、什么类型（`jcProbe` 已经在手，不额外花钱） |
| `第 2 个元素：类型不对，期望 String` | 集合降级 —— 哪个元素、为什么（逐个查错时收集） |
| `key 2：类型不对，期望 Int` | 字典降级 —— 哪个条目、为什么 |
| `key a → 第 2 个元素：类型不对，期望 Int` | 嵌套容器 —— 外层 key + **内层位置** |

嵌套的明细怎么来的：`DecodingError` 自带 `codingPath`（Foundation 维护的），
减去元素自身那一段，剩下的就是内层的位置（数组下标 / 对象 key）。

原因的类型是 `HandlingType.fallback(.invalidItems)`（新增的 case）——
和「类型不符」「key 缺失」区分开，报告里标成错误（❌）而不是警告。

**别名路径的明细怎么传回来**：别名函数只返回「解出来的值」，没有位置放明细，
所以挂到作用域里（`JCDecodeScope.pendingDetail`），属性级记录时取走。

### 6.5.7.5 报告里的路径用 Foundation 的 codingPath

字段路径要能定位到**具体是哪个** —— 一个集合里有三个同类型元素时，
「`House.city`」这种路径分不清是哪个元素的。

Foundation 自己的 `codingPath` 就带下标（JSONDecoder 内部本来就在维护）：

```
House 的 decoder.codingPath = ["houses[idx:-]", "Index 0[idx:0]"]
House 的 decoder.codingPath = ["houses[idx:-]", "Index 1[idx:1]"]
```

所以报告的路径**不再自己拼**（以前是用 `JCDecodeScope.modelStack` 拼模型名，
下标就丢了），改成取容器的 `codingPath`：

| 数据 | 路径 |
|---|---|
| 顶层字段 | `name` |
| 嵌套模型 | `customer.address.city` |
| 集合元素 | `houses[0].city` |
| 字典条目 | `map.a` |
| 别名命中 | `user_id`（命中的 key，不是标准 key） |
| 嵌套别名 | `address_info.city` |
| `atPath` 解子树 | `data.order.id`（子树在文档里的位置也带上了） |

**别名命中的 key 怎么传回来**：别名函数只返回「解出来的值」，没有位置放命中的 key，
所以挂到作用域里（`JCDecodeScope.pendingAlias`），属性级记录时取走。
挂的时候记下模型栈深度 —— 别名命中的是**嵌套模型**时，那个模型自己的字段记录
不该被这个 key 带走（它们的路径本来就对）。

模型名还在 `FieldReport.modelName` 里（报告抬头、「归属模型」用），
路径则是**JSON 里的实际路径** —— 比模型名更能定位问题。

### 6.5.8 性能

**成本模型**：≈ `每个 Any 字段 3.7 µs + 每个嵌套值 1 µs`

| 场景 | 耗时 | 相对无 Any |
|---|---|---|
| 无 Any 字段（3 字段） | 1.03 µs | 1.0× |
| 1 个 Any 字典（2 键） | 3.77 µs | 3.7× |
| 3 个 Any 字段（含嵌套，约 20 个值） | 20.70 µs | 20× |

**成本来源**：`Decoder` API 没有"取原始值"的能力，判定 JSON 值是什么类型只能靠**试探 + 抛异常**，而 Foundation 构造 `DecodingError` 时要做字符串插值。

**已做的优化**：试探顺序改为 **String → Int64 → Double → Bool**（JSON 里字符串最常见），小 Any 字段快 21%（4.75 → 3.77 µs）。

### 6.5.9 访问边界

| | 谁能访问 |
|---|---|
| `JCAny` 的 case | 只有框架内部（`storage` 是 internal，`JCValue` 也是 internal） |
| `JCAny` 的访问器 | 用户（public） |
| `JCAny.storage` | 框架内部（internal） |

**值转换器**是框架内的一部分，可以直接拿 `JCValue`（如需穷尽判断）；
但它实现给用户时，输入类型是 `JCAny`，对外只能用访问器。

**用户侧**永远看不到 `JCValue`，也看不到 `JCAny` 的 case —— 只用访问器。


---

## 六·六、编码侧与双向转换

### 6.6.1 需求

> **保证 JSON ↔ 对象的相互转换。**

拆成两个方向：

| 方向 | 现状 | 目标 |
|---|---|---|
| JSON → 对象 | 宏 + 容错规则 | ✅ 已覆盖 |
| 对象 → JSON | 宏生成 `encode(to:)` + `JCEncoder` 入口 | ✅ 已覆盖（key 名对称、值转换器的写方向都有） |

两个方向都要能用；**值的具体内容由转换器定义，框架不干预**。

### 6.6.2 编码侧的 API

**入口层** —— 解码侧是 `JCDecoder`，编码侧对应 `JCEncoder`：

```swift
public struct JCEncoder {
    public var encoder: JSONEncoder                  // 策略在它上面配
    public var outputFormatting: JSONEncoder.OutputFormatting?   // nil = 沿用 encoder 的设置

    public func encode<T: Encodable>(_ value: T) throws -> Data
    public func encodeToString<T: Encodable>(_ value: T) throws -> String
}
```

**便捷方法** —— 内部都走 `JCEncoder`：

```swift
extension Encodable {
    func toJSONData(options: JSONEncoder.OutputFormatting? = nil,
                    encoder: JSONEncoder = JSONEncoder()) throws -> Data
    func toJSONString(options: JSONEncoder.OutputFormatting? = nil,
                      encoder: JSONEncoder = JSONEncoder()) throws -> String
    func toDictionary(encoder: JSONEncoder = JSONEncoder()) throws -> [String: Any]
}
extension Array where Element: Encodable {
    func toArray(encoder: JSONEncoder = JSONEncoder()) throws -> [Any]
}
```

**`encoder` 参数**：日期、key 等策略都在 `JSONEncoder` 上配 —— 要让便捷方法也带上策略，
就把配好的 encoder 传进来。`options` 不传就沿用 encoder 上的 `outputFormatting`；
传了就覆盖（传 `[]` 也能显式清掉 encoder 上的格式）。

**用户自己声明的 witness**：类型体里写了 `init(from:)` / `encode(to:)` 时，
宏**不再生成那一份**（否则同名重复定义，编译报 `invalid redeclaration`），
并给出警告说明容错语义对这个方法不生效。
⚠️ 宏只能看类型体 —— 写在别的 `extension` 里的声明看不到，仍会重复定义。

`toDictionary()` / `toArray()` 的实现：`JSONEncoder` → `Data` → `JSONSerialization` → Foundation 容器。
两遍序列化换来零额外代码；语义与 `toJSONString()` 一致（同一份 `JSONEncoder` 配置）。

### 6.6.3 编码侧必须与解码侧对称的三件事

| 解码侧能力 | 编码侧对应 | 怎么做 |
|---|---|---|
| **Key 别名** | 写标准名 | 解码时先试标准名，再试 `@JCAlias` 别名；编码只写标准名（`CodingKeys`） |
| **值转换器** | `transformToJSON` | 宏在检测到转换器时生成 `encode(to:)` |
| **`JCValue`** | 原样写出 | `JCValue: Encodable` ✅ 已支持 |

#### ① Key 别名：不需要在编码侧实现

- 解码：先试标准名（属性名，或用户显式 `CodingKeys` 映射后的名字），失败再依次试别名
- 编码：写标准名

这样**天然对称**，且编码侧完全用标准 `CodingKeys`，零额外机制。

#### ② 值转换器：宏需要生成 `encode(to:)`

转换器是唯一需要编码侧特殊处理的机制。宏的生成条件：

| 模型情况 | 宏生成 `init(from:)` | 宏生成 `encode(to:)` |
|---|---|---|
| 普通模型（无 `@JCFormat`、没有可选属性） | ✅ | ❌（用编译器合成） |
| 有 `@JCFormat` 注解 | ✅ | ✅ |
| 有可选属性（`T?`） | ✅ | ✅（编译器合成会把 nil 省略，约定是写 null） |

> 宏能读取类型的继承列表，因此可以判断是否需要生成 `encode(to:)`（见 §8.9.7）。

生成的代码形如：

```swift
extension Order {
    private static let jcFmtUrl: JCFormat = .custom(JCURLTransformer(prefix: "https://"))
    private static let jcFmtCreatedAt: JCFormat = .iso8601

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(self.id, forKey: .id)
        try c.jcEncodeFormatted(self.url, forKey: .url, format: Self.jcFmtUrl)
        try c.jcEncodeFormatted(self.createdAt, forKey: .createdAt, format: Self.jcFmtCreatedAt)
    }
}
```

**可选字段的 `nil` 写 `null`**（不是省略 —— 编译器合成的 `encode(to:)` 会省略）：

| 字段 | 生成 |
|---|---|
| 非可选 | `try c.encode(self.x, forKey: .x)` |
| 可选 | `try c.encode(self.x, forKey: .x)`（`Optional` 的 nil 会写成 null） |
| 非可选 + `@JCFormat` | `try c.jcEncodeFormatted(self.x, forKey: .x, format: ...)` |
| 可选 + `@JCFormat` | `try c.jcEncodeFormattedOptional(self.x, forKey: .x, format: ...)`（nil → `encodeNil`） |

两条相关决定：

1. **可选 + 格式直接走 `jcEncodeFormatted` 会抛错** —— `nil` 被喂给转换器，
   `transformToJSON` 的 `value as? Date` 失败返回 `nil` → 被当成编码失败。
2. **编译器合成的 `encode(to:)` 对可选字段用 `encodeIfPresent`（省略）** ——
   跟「写 null」的约定不一致。所以**有可选属性**（或有 `@JCFormat`）时，
   宏自己生成 `encode(to:)`；两者都没有才交给编译器合成。

#### ③ `JCValue`：直接支持

`JCValue: Encodable` → 编译器合成 `Encodable` 时自动处理，无需宏介入。

### 6.6.4 双向转换契约

框架保证的是**两个方向都能转**：

| 方向 | 保证 |
|---|---|
| **JSON → 对象** | 缺 key / null / 类型不符 / 结构不符，**都不丢模型**，走容错降级 |
| **对象 → JSON** | 所有属性都能编码出去；编码失败（`NaN` 等）返回 `nil` 并记录诊断 |

**框架不保证、也不关心的是"值的具体内容"。**

值在转换过程中怎么变，是**转换器的定义**。框架只是忠实地调用
`transformFromJSON` / `transformToJSON`，不比较、不校验、不承诺值保持不变。

举例（这些都是合理的、框架接受的行为）：

| 转换器 | 读 | 写 | 值变了？ |
|---|---|---|---|
| `.iso8601`（内置格式） | `"2023-11-14T22:13:20Z"` → `Date` | `Date` → `"2023-11-14T22:13:20Z"` | 格式变了，语义没变 |
| `JCURLTransformer(prefix:)` | `"example.com/x"` → `URL("https://example.com/x")` | → `"https://example.com/x"` | **前缀被补上了**（转换器的意图） |
| 自定义转换器 | 统一转成枚举 | 统一转成 code | **完全改变了表示** |

> 因此框架**不提供**"往返后值相等"的校验，也不该提供 ——
> 那样会把转换器的自由度误当成 bug。

### 6.6.5 编码失败的处理

| 情况 | 行为 |
|---|---|
| 值无法被 JSON 表达（如 `Double.nan`） | `JSONEncoder` 抛 `EncodingError.invalidValue` |
| `toJSONString()` / `toJSONData()` | **抛错**（原因交给调用方） |
| `toDictionary()` | **抛错** |

> 编码没有"降级"这回事（要么成功要么失败），所以直接抛错最简单。

### 6.6.6 实测

```
=== 编码侧：值转换器双向生效 ===
  toJSONString = {"id":"A1","payload":{"k":1},"url":"example.com/x","createdAt":"2023-11-14T22:13:20Z","items":[1,2]}

=== toDictionary ===
  url 的类型 = __NSCFString

=== JCAny 往返 ===
  payload = {"a": [1, 2]}
  map     = ["k": "v"]
  list    = [1, 2]
  往返    = {"list":[1,2],"map":{"k":"v"},"payload":{"a":[1,2]}}
```

---

## 七、能力二：Key 映射

### 7.1 三个机制，先说清谁管什么

| 机制 | 方向 | 粒度 | 能做什么 | 谁提供 |
|---|---|---|---|---|
| `JSONDecoder.keyDecodingStrategy` | 解 / 编 | **全局** | snake_case 转换、任意函数 | Foundation |
| `CodingKeys` | 解 / 编 | **每属性** | 精确改名（属性名 → JSON key） | Swift 标准 |
| `@JCAlias` | **只解** | **每属性** | **多个候选名 + 嵌套路径** | 本库 |

三者能力有重叠，下面用实测把边界钉死。

### 7.2 事实一：Foundation 的策略对宏生成的代码完全生效

`@JCCodable` 只是往 extension 里塞 `init(from:)` / `encode(to:)`。
**解码仍然走用户自己的 `JSONDecoder`** —— Foundation 的 key 策略在容器创建时生效，
与被谁写的 `init(from:)` 无关。

实测（宏风格的 `init(from:)` + `CodingKeys` 用 camelCase）：

```
JSON: {"user_name":"Tom","created_at":123}

.convertFromSnakeCase + CodingKeys(camelCase) -> userName="Tom" createdAt=123  ✅
默认策略                                       -> userName=""    createdAt=0    ❌ 取不到
```

编码侧同样：

```
宏 encode(to:) + .convertToSnakeCase -> {"user_name":"Tom","created_at":123}  ✅
宏 encode(to:) + 默认策略             -> {"createdAt":123,"userName":"Tom"}
```

**含义：`JCOptions.keyDecodingStrategy` 是完全多余的。**

用户本来就有 `JSONDecoder`，在上面设一行就行 —— 我们再包一层只是重复。

### 7.3 事实二：`CodingKeys` 和全局策略不能混用

```
CodingKeys 显式 raw = "user_name" + 默认策略                  -> "Tom"  ✅
CodingKeys 显式 raw = "user_name" + .convertFromSnakeCase     -> ""     ❌ 被二次转换
```

原因：策略把 JSON 的 `user_name` 转成 `userName` 后才建容器，而 CodingKeys 要找 `user_name`。

这是 Foundation 的经典坑。**但如果我们在 `JCOptions` 里再包一层，这个坑就变成「库的坑」**，
排查难度更高。→ 不要在库这一层再加一次转换。

### 7.4 事实三：全局策略让解码慢一倍

```
默认策略                0.850 µs/次
.convertFromSnakeCase   1.736 µs/次      ← 慢 2.0×
```

**含义：不能默认开启。** 这是用户按自己接口约定做的取舍，不该由库替他决定。

### 7.5 事实四：别名的实现有坑

`CodingKeys` 一个属性只能一个名字。后端历史遗留可能同时发 `user_id` / `userId` / `id`，
这需要**别名列表** —— Foundation 没有这个能力，只能自己做。

实现时踩到三个坑：

#### 坑 1：不能用 `CodingKeys` 容器遍历 `allKeys`

```
默认策略下  CodingKeys 容器 allKeys = []            ← "user_name" 不是 CodingKeys 的 raw value，被过滤
            动态 key 容器   allKeys = ["user_name"]  ← 只有这个能拿到真实 key
```

→ 别名查找**必须另建一个动态 key 容器**。

#### 坑 1b：`KeyedDecodingContainer.superDecoder()` 拿不到当前层级（实现时踩到）

第一版实现想从已有的容器上开一个动态视图：

```swift
// ❌ 错误
func nestedAliasContainer() throws -> KeyedDecodingContainer<JCDynamicKey> {
    // ← 返回的是【父层级】的 Decoder
    let d = try superDecoder()
    return try d.container(keyedBy: JCDynamicKey.self)
}
```

实测结果：**所有别名都取不到**（`user_id`、嵌套路径全部返回空）。

正确做法：直接用**传进来的 `Decoder`** 建第二个容器。

```swift
// ✅ 正确
init(from decoder: Decoder) throws {
    // 标准名
    let c   = try decoder.container(keyedBy: CodingKeys.self)
    // 别名（同一层级）
    let dyn = try? decoder.container(keyedBy: JCDynamicKey.self)
}
```

> `superDecoder(forKey:)` 是**对**的（用于往子层级下钻），
> 不带参数的 `superDecoder()` 是**错的**（那是往父层级走）。

#### 坑 2：全局策略会污染别名匹配

```
别名写成 "user_name" + 默认策略               -> ✅ 命中
别名写成 "user_name" + .convertFromSnakeCase  -> ❌ 不命中
```

原因：策略把 JSON key 转成 camelCase 后才建容器，别名得写**转换后**的形态。

→ **别名机制与全局 key 策略同时使用时行为反直觉**，文档必须写清楚。

#### 坑 3：性能（可接受）

```
整个模型（含动态容器 + 2 个别名查找）  0.805 µs/次
```

### 7.6 结论

**删掉 `JCOptions`。** 各能力的归属重新划分：

| 需求 | 用什么 |
|---|---|
| camelCase ↔ snake_case | **Foundation 的 `keyDecodingStrategy` / `keyEncodingStrategy`** |
| 单个属性改名 | **`CodingKeys`** |
| 一个属性多个候选名 | **`@JCAlias`**（本库） |

`@JCAlias` 保留的唯一理由：**这是 Foundation 做不到、而真实接口又需要的**。

> **key 匹配是精确的**：除了 `@JCAlias`，库**不做任何隐式多 key 匹配** ——
> 不自动转 snake_case、不做大小写不敏感。
> 命名风格转换交给 Foundation 的策略（用户自己配）；需要多个候选 key 就用 `@JCAlias` 显式声明。
> 原因：隐式多 key 匹配会引入二义性（`createdAt` 和 `created_at` 同时存在时谁优先？），
> 还会「猜」错命名风格。精确匹配 + 显式声明，行为可预期。

### 7.7 `@JCAlias` 设计

```swift
@JCCodable
struct User: Codable {
    @JCAlias("user_id", "userId")
    var id: String = ""

    // 支持嵌套路径
    @JCAlias("data.user.name")
    var name: String = ""

    // 没有别名就不写
    var age: Int = 0
}
```

**语义**：

1. 先试**标准名**（`CodingKeys` 决定的名字）
2. 取不到 → 依次试别名，**首个非 null 命中**
3. 别名支持嵌套路径（`"data.user.name"` 逐层下钻）
4. 全都不中 → 走默认值
5. **编码只写标准名**，别名不参与编码 → 天然对称

别名写在属性注解上：**宏直接读取属性上的 attribute 语法**，不需要解析任何方法体。

#### 宏生成的代码

```swift
extension User {
    init(from decoder: Decoder) throws {
        JCDecodeScope.pushModel("User")
        defer { JCDecodeScope.popModel() }
        let c = try decoder.container(keyedBy: CodingKeys.self)

        self.id = c.jcDecodeString(forKey: .id)
            ?? decoder.jcDecodeAliasString(aliases: ["user_id", "userId"])
            ?? ""

        self.name = c.jcDecodeString(forKey: .name)
            ?? decoder.jcDecodeAliasString(aliases: ["data.user.name"])
            ?? ""

        self.age = c.jcDecodeInt(forKey: .age) ?? 0
    }
}
```

`??` 的右操作数是**惰性求值** —— 标准名命中时别名查找根本不会执行。

#### 别名查找也走强转

别名命中后先按目标类型直接解；解不出来再按 `@JCCoerce` 的规则强转 ——
所以标了 `@JCCoerce` 时 `"42"` → `Int` 42、`1` → `Bool` true 在别名上同样生效。

**枚举也一样**：`RawRepresentable` 的别名走的是 `jcDecodeAlias` 的重载特化，
原始值类型不匹配时会按 `RawValue` 强转（`"1"` → Int 枚举 1）。

```swift
@JCAlias("pay_type")
var payChannel: PayChannel = .none   // JSON: "pay_type": "1" -> .alipay
```

#### 实测（9 个场景，全过）

```
✅ user_id           -> id="A1"        （第一个别名）
✅ userId            -> id="B2"        （第二个别名）
✅ data.user.name    -> name="Nested"  （嵌套路径）
✅ 标准名优先         -> id="STD"
✅ 都缺              -> id=""           （走默认值）
✅ 别名 + 强转        -> count=42（"42"）、enabled=true（1）、score=3.5（"3.5"）
✅ 编码只写标准名      -> {"id":"X", ...}，不含 "user_id"
✅ 全局策略陷阱      -> snake_case 别名在 .convertFromSnakeCase 下失效（见 §7.5 坑 2）
```

### 7.8 与 `CodingKeys` 的关系

| | 作用 |
|---|---|
| `CodingKeys` | **标准名**的映射（属性名 → JSON key），编码与解码都用，标准机制 |
| `@JCAlias` | **别名**的容错（同一个属性的其它可能 key），**只在解码生效** |

优先级：`CodingKeys` 定义的标准名 → 别名列表。

---

## 八、能力三：值转换器

### 8.1 目标

处理 Date / URL / 自定义类型 / 十六进制颜色等需要特殊解析**和**特殊写出的字段。

### 8.2 协议（双向）

```swift
public protocol JCValueTransformer: Sendable {
    /// JSON 值 -> 对象值（类型擦除）
    func transformFromJSON(_ value: JCAny) -> Any?
    /// 对象值 -> JSON 值
    func transformToJSON(_ value: Any) -> JCAny?
}

/// 类型安全的便捷实现
public struct JCFastTransformer<Object>: JCValueTransformer {
    public init(fromJSON: @escaping (JCAny) -> Object?,
                toJSON: @escaping (Object) -> JCAny?)
    public func transformFromJSON(_ value: JCAny) -> Any? { fromJSON(value) }
    public func transformToJSON(_ value: Any) -> JCAny? { (value as? Object).flatMap(to) }
}
```

**为什么输入用 `JCAny` 而不是 `Any`**：

实测 `Any` 会被 NSNumber 污染 —— 后端发 `true`，转换器里 `value as? Int` 拿到 **1** 而不是 nil：

```
收到 true，转成 Int = Optional(1)   <== true 被当成了 1
收到 1，  转到 Int = Optional(1)
```

用 `JCAny` 就能明确区分 —— 内部已精确区分 int/double/bool，访问器不会串味：

```swift
public func transformFromJSON(_ value: JCAny) -> Any? {
    // int/double 都走这里
    if let ts = value.doubleValue { return Date(timeIntervalSince1970: ts) }
    if let s = value.stringValue { return formatter.date(from: s) }
    // 布尔不会被当成数字
    if let b = value.boolValue { return nil }
    return nil
}
```

> 注：转换器的对外签名收 `JCAny`（用户可读），实现时它属于框架内部，
> 可直接访问 `JCAny.storage`（internal）拿到 `JCValue` 做穷尽判断。

### 8.3 声明方式

转换器直接挂在属性上，用 `@JCFormat(.custom(...))`：

```swift
@JCCodable
struct Order: Codable {
    var id: String = ""

    @JCFormat(.custom(JCURLTransformer(prefix: "https://")))
    var url: URL = .init(string: "about:blank")!

    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    /// 金额也用同一个入口
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}
```

> 转换器是普通的 Swift 表达式，宏把它内联到生成的代码里。

### 8.4 内置转换器（首批）

| 转换器 | Object | JSON | 说明 |
|---|---|---|---|
| `JCURLTransformer` | `URL` | `String` | 可选前缀 |
| `JCDataTransformer` | `Data` | `String`(base64) | 双向 |
| `JCClosureTransformer` | 任意 | 任意 | 闭包对，写 struct 太啰嗦时用 |

> **没有 `JCDateTransformer`** —— 日期由 `@JCFormat` 的 9 个内置格式覆盖（§8.9），
> 不需要单独写转换器。

### 8.5 优先级

```
自定义 transformer  >  类型强转  >  属性默认值
```

（用户显式声明的转换优先于通用强转）

### 8.6 编码方向：宏需生成 `encode(to:)`

详见 §6.6.3。宏的生成条件：

| 模型情况 | 生成 `init(from:)` | 生成 `encode(to:)` |
|---|---|---|
| 普通模型（无 `@JCFormat`） | ✅ | ❌（编译器合成） |
| 有 `@JCFormat` + `Codable`/`Encodable` | ✅ | ✅ |

> `@JCFormat` 注解既可能是内置格式（`.iso8601`），也可能是自定义转换器（`.custom(...)`）——
> 两者在编码方向的处理完全一样。

### 8.7 值的变化由转换器定义

转换器对值做什么，框架不干预：

```swift
// 读时补前缀、写时不还原 —— 这是转换器的自由，框架接受
struct JCURLTransformer: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        guard let s = value.stringValue else { return nil }
        return URL(string: prefix.map { s.hasPrefix($0) ? s : $0 + s } ?? s)
    }
    func transformToJSON(_ value: Any) -> JCAny? {
        guard let u = value as? URL else { return nil }
        return JCAny(.string(u.absoluteString))
    }
}
```

框架的契约只有一条：**两个方向都能转，转换器在两个方向上都生效。**

> 转换器作者若希望"编码回去和读进来一致"，那是他自己的实现目标，
> 框架不为此提供校验 —— 值的表示方式本来就该由业务决定。

---

## 八·五、枚举支持

### 8.8.1 支持矩阵

| 枚举类型 | 正常值 | 非法原始值 | 原始值**类型**不匹配 | 缺失 / null | 关联值 |
|---|---|---|---|---|---|
| `enum X: String, Codable` | ✅ | ✅ 兜底 | ✅ **自动转换** | ✅ 兜底 | — |
| `enum X: Int, Codable` | ✅ | ✅ 兜底 | ✅ **自动转换** | ✅ 兜底 | — |
| `struct X: RawRepresentable, Codable` | ✅ | ✅ 兜底 | ✅ **自动转换** | ✅ 兜底 | — |
| 关联值枚举 | ⚠️ 仅 Swift 合成形态 | ✅ 兜底 | — | ✅ 兜底 | **需转换器** |

全部**零配置**，用户不需要给枚举写任何额外代码。

### 8.8.2 实现关键：靠重载解析，宏不需要知道类型

**这是本设计里最巧的一处。**

宏是**语法级**的 —— 它看到 `var status: Status = .pending` 只知道类型叫 `Status`，
**无法判断它是不是枚举**。所以宏不能生成 `jcDecodeEnum(...)`。

解法：宏统一生成一句 `c.jcDecodeValue(T.self, forKey: .x)`，
让**编译器**根据 `T` 的静态类型做重载解析：

```swift
extension KeyedDecodingContainer {

    /// 通用：任意 Decodable（String / Int / 嵌套模型 …）
    @inlinable
    public func jcDecodeValue<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? {
        try? decodeIfPresent(type, forKey: key)
    }

    /// 枚举 / RawRepresentable —— 更特化，编译期优先选中
    @inlinable
    public func jcDecodeValue<T>(_ type: T.Type, forKey key: Key) -> T?
    where T: RawRepresentable & Decodable, T.RawValue: Codable {

        // ① 原始值类型匹配 -> 直接解
        if let v = try? decodeIfPresent(type, forKey: key) { return v }

        // ② 类型不匹配 -> 拿到原始 JSON 值，转成 RawValue 的类型再重建
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key),
              let any = raw.foundationValue else { return nil }
        if let r = any as? T.RawValue { return T(rawValue: r) }
        if let conv = JCCoerce.to(any, target: T.RawValue.self),
           let r = conv as? T.RawValue { return T(rawValue: r) }

        // ③ 非法原始值 -> nil（调用方用属性默认值兜底）
        return nil
    }
}
```

**编译器的类型信息补上了宏的短板** —— 宏只负责"生成调用"，"选哪个实现"交给编译器。

### 8.8.3 实测

默认值：`gender = .unknown`、`status = .pending`、`grade = .two`

```
String 枚举，正常值                  -> gender=male        ✅
String 枚举，非法值                  -> gender=unknown     ✅ 兜底
Int 枚举，正常值                     -> status=paid        ✅
Int 枚举，收到字符串 "1"              -> status=paid        ✅ 自动转换
Int 枚举，收到布尔 true               -> status=paid        ✅ 自动转换
String 枚举(数字case "1")收数字 1     -> grade=one          ✅ 自动转换（默认是 two）
嵌套模型                             -> inner.x=9          ✅
RawRepresentable struct 收到 "1"     -> workState="1"      ✅
RawRepresentable struct 收到 -1      -> workState="-1"     ✅ 自动转换
```

### 8.8.4 意外收获：`RawRepresentable` 的 struct

原 `iOSSample` 里有这样一个类型：

```swift
struct WorkState: RawRepresentable, Codable {
    var rawValue: String
    static let working = WorkState(rawValue: "1")
    static let nowork  = WorkState(rawValue: "-1")
}
```

它的 `Codable` 合成期望 `{"workState":{"rawValue":"1"}}` 这种形态，
**JSON 给 `"1"` 时直接失败**（旧实现的真实缺陷）。

新设计里它走同一个 `RawRepresentable` 重载 → **自动修好**，无需任何额外处理。

### 8.8.5 关联值枚举：用值转换器

Swift 为关联值枚举自动合成的 JSON 形态很别扭：

```swift
enum Payload: Codable { case text(String), count(Int) }

Payload.text("hi")  编码 = {"text":{"_0":"hi"}}
Payload.count(3)    编码 = {"count":{"_0":3}}
```

这个形态能解，但用户通常想要 `{"text":"hi"}`。这时用值转换器：

```swift
struct PayloadTransformer: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        guard let obj = value.objectValue, let key = obj.keys.first else { return nil }
        switch key {
        case "text":  return obj[key].flatMap { $0.stringValue }.map(Payload.text)
        case "count": return obj[key].flatMap { $0.intValue }.map(Payload.count)
        default:      return nil
        }
    }
    func transformToJSON(_ value: Any) -> JCAny? {
        guard let p = value as? Payload else { return nil }
        switch p {
        case .text(let s):  return JCAny(["text": s])
        case .count(let n): return JCAny(["count": n])
        }
    }
}

// 挂到模型上
@JCCodable
struct Envelope: Codable {
    @JCFormat(.custom(PayloadTransformer()))
    var payload: Payload = .text("")
}
```

实测：`{"p":{"text":"hi"}}` → `text("hi")` ✅、`{"p":{"count":7}}` → `count(7)` ✅

> 框架**不为关联值枚举做内置支持** —— 每种关联值枚举的 JSON 形态都不一样，
> 只能由用户定义。

---

## 八·六、格式化支持（日期 / 数值）

### 8.9.1 为什么需要单独一层

两个原因：

| | 问题 |
|---|---|
| **易用性** | `Date` / 金额等字段每个都要写一个转换器，还要注册，太啰嗦 |
| **性能** | Foundation 的 `DateFormatter` 解析一个日期要 **35~45 µs**，见 §8.9.8 |

框架用「`@JCFormat` 内联 + 手写快速解析器」一起解决。

- **内置格式**（日期 / Base64 / 数值精度）→ 框架提供，一行搞定
- **任意自定义**（金额 / 特殊类型）→ `.custom(你的转换器)` 直接内联，不需要注册表

### 8.9.2 属性注解

```swift
@JCCodable
struct Order: Codable {
    var id: String = ""

    // 内置格式
    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    @JCFormat(.date("yyyy-MM-dd"))
    var birthday: Date = .init()

    @JCFormat(.timestampMillis)
    var updatedAt: Date = .init()

    @JCFormat(.base64)
    var avatar: Data = .init()

    // 自定义转换器（直接内联，不用注册）
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}
```

> ⚠️ **`@JCFormat` 必须配合 `@JCCodable` 使用。**
> `@JCFormat` 本身是空宏（只为让编译器接受这个 attribute），真正的处理发生在
> `@JCCodable` 展开时 —— 它会扫描属性上的注解并内联格式逻辑。
> 只写 `@JCFormat` 不写 `@JCCodable`，注解会被忽略（此时模型也没有容错解码能力）。

**已实测验证**：`@JCCodable` 的展开确实能读到属性上的 `@JCFormat` 注解（见附录 A.4）。

### 8.9.3 `JCFormat` 与值转换器的关系

**`JCFormat` 本身就是 `JCValueTransformer` 的一个实现** —— 同一个协议、同一个入口、同一条链路。

```swift
public protocol JCValueTransformer: Sendable {
    func transformFromJSON(_ value: JCAny) -> Any?
    func transformToJSON(_ value: Any) -> JCAny?
}

// JCFormat 实现它
extension JCFormat: JCValueTransformer { ... }
```

#### 内置格式 & 自定义转换器：一个入口

```swift
@JCCodable
struct Order: Codable {
    // 内置：日期
    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    // 用户：任意逻辑
    @JCFormat(.custom(JCURLTransformer()))
    var url: URL = .init(string: "about:blank")!

    // 用户：金额（自定义转换器）
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}
```

宏把它们都变成同一个东西：

```
@JCFormat(任意格式)
        │
        ├─ 内置格式（.iso8601 / .base64 / .number …）→ 框架实现
        └─ .custom(转换器)                          → 用户实现
        │
        ▼
   静态常量 static let jcFmtXxx: JCFormat = ...
        │
        ▼
   jcDecode(_:forKey:transformer:)  →  transformFromJSON / transformToJSON
```

**编码方向对称**，同样走 `transformToJSON`。

#### 两条路的定位

| | 内置格式 | 自定义转换器 |
|---|---|---|
| 适合 | **日期 / Base64 / 数值精度** | **任意逻辑**（金额 / 特殊类型 / 关联值枚举） |
| 写法 | `.iso8601`、`.date("...")` | `.custom(你的转换器)` |
| 谁提供 | 框架 | 用户 |
| 数量 | 9 个 | 无限 |

**用户不需要为日期写 struct** —— 这就是内置格式存在的意义。

#### 性能：`static let` 常驻

宏把每个 `@JCFormat(...)` 提升成 `static let`，构造只发生一次：

```swift
extension Order {
    static let jcFmtPrice: JCFormat = .custom(FenToYuan())
}
```

存在性转发开销实测（20 万次）：

```
直调转换器          1.309 µs/次
经 JCFormat 转发    1.323 µs/次      ← +1%，可忽略
```

> ⚠️ `JCValueTransformer: Sendable` —— 转换器必须无状态（或自己加锁），
> 否则 `static let` 编译不过。这是有意为之。

#### 实测

```swift
@JCCodable
struct Order: Codable {
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0

    @JCFormat(.custom(FenToYuan()))
    var cost: Decimal = 0
}
```
```
price 1990 分 -> 19.9 元
cost  500  分 -> 5 元

编码: {"price":1990,"cost":500}
往返一致: true true
```

### 8.9.5 `JCFormat` 完整定义

```swift
public struct JCFormat: JCValueTransformer, Sendable {

    enum Kind: Sendable {
        // ── 日期 ──
        // "2023-11-14T22:13:20Z"
        case iso8601
        // "2023-11-14T22:13:20.123Z"
        case iso8601WithMillis
        // "2023-11-14"
        case dateOnly
        // "2023-11-14 22:13:20"
        case dateTime
        // 任意 DateFormatter 格式
        case customDate(String)
        // 1700000000
        case timestampSeconds
        // 1700000000123
        case timestampMillis
        // ── 其它 ──
        // Data <-> base64 字符串
        case base64
        // 保留 N 位小数
        case number(digits: Int)
        // 用户自定义转换器
        case custom(any JCValueTransformer)
    }

    // 日期
    public static var iso8601 / iso8601WithMillis / dateOnly / dateTime
    public static var timestampSeconds / timestampMillis
    public static func date(_ format: String) -> JCFormat

    // 其它
    public static var base64
    public static func number(digits: Int) -> JCFormat

    // 用户自定义转换器
    public static func custom<T: JCValueTransformer>(_ transformer: T) -> JCFormat
}
```

**9 个内置入口 + 1 个自定义入口**：

| 分类 | 入口 | 说明 |
|---|---|---|
| 日期 | `.iso8601` | `"2023-11-14T22:13:20Z"` |
| | `.iso8601WithMillis` | 带毫秒 |
| | `.dateOnly` | `"2023-11-14"` |
| | `.dateTime` | `"2023-11-14 22:13:20"` |
| | `.date("yyyy-MM-dd")` | 任意格式 |
| | `.timestampSeconds` | `1700000000` |
| | `.timestampMillis` | `1700000000123` |
| 其它 | `.base64` | `Data` ↔ 字符串 |
| | `.number(digits: 2)` | 保留 2 位小数 |
| **自定义** | **`.custom(转换器)`** | 任意 `JCValueTransformer` |

`Sendable` 是必须的 —— 宏会把它提升为 `static let`（避免每次解码重新构造）。
`DateFormatter` 由框架内部按格式**缓存**（线程安全）。

### 8.9.6 宏展开

格式常量提升成 `static let`，解码/编码调用内联：

```swift
extension Order {
    private static let jcFmtCreatedAt: JCFormat = .iso8601

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.createdAt = try c.jcDecodeFormatted(Date.self, forKey: .createdAt,
                                                 Self.jcFmtCreatedAt) ?? .init()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(JCFormatCodec.encode(createdAt, with: Self.jcFmtCreatedAt)!,
                     forKey: .createdAt)
    }
}
```

**零运行时查表** —— 格式直接内联进代码。

### 8.9.7 三个宏 + 三个协议

#### 坑

原来：模型要自己写 `: Codable`，宏靠读**继承列表的文本**判断要不要生成
`encode(to:)` / `init(from:)`。

问题：继承列表里写的是别的协议（协议间接遵循 `Codable`）时，宏看不到那一层：

```swift
protocol MyModel: Codable {}
@JCCodable
struct Order: MyModel { ... }    // 继承列表是 ["MyModel"] -> 宏不认识 -> 不生成任何代码
```

→ 解码退回编译器合成，**容错整个失效**（只给一条警告）。

#### 解法：宏自己加一致性

库里定义三个协议（`Sources/JSONCodable/Protocols.swift`）：

```swift
public protocol JCDecodable: Decodable { init(from decoder: Decoder) throws }
public protocol JCEncodable: Encodable { func encode(to encoder: Encoder) throws }

/// 跟 Swift 的 `Codable` 一样，是组合出来的
public typealias JCCodable = JCDecodable & JCEncodable
```

宏声明里加 `conformances:`，展开的 extension 里也写明一致性 ——
**一致性是「加上去的」，不是「读出来的」**，用户写没写 `: Codable` 都不影响。

| 宏 | 生成 | 类型自动遵循 |
|---|---|---|
| `@JCCodable` | `init(from:)` + `encode(to:)` + `CodingKeys` | `JCCodable` |
| `@JCDecodable` | `init(from:)` + `CodingKeys` | `JCDecodable` |
| `@JCEncodable` | `encode(to:)` + `CodingKeys` | `JCEncodable` |

#### 实测过的坑

| 做法 | 结果 |
|---|---|
| 只在宏声明里写 `conformances:` | **一致性静默不生效**（类型仍然不是 Decodable） |
| 只在展开的 extension 里写一致性 | 编译报错 `conformance to 'X' is not covered by macro` |
| **两个都写** | ✅ 一致性加上，容错生效 |
| 用户显式写了我们的协议 | 宏不能再加 → 否则 `redundant conformance`（所以宏要检测继承列表里有没有我们的协议） |
| `public` 类型 | 一致性要**单独一个 extension** —— 带访问级别的 extension 不能声明协议一致性 |
| 用户自己写了 `init(from:)` / `encode(to:)` | 宏不生成那一份，给警告（防止 `invalid redeclaration`） |

> 访问级别：成员（`init(from:)` 等）按类型走 —— `public` 类型要 `public extension`，
> 否则报 `init(from:) must be declared public`。

### 8.9.8 快速日期解析（关键性能点）

Foundation 的日期解析**极慢**：

| 操作 | 耗时 |
|---|---|
| `ISO8601DateFormatter.date(from:)` | **42~45 µs** |
| `DateFormatter.date(from:)` | **35~38 µs** |
| **手写固定布局解析** | **0.12~0.13 µs** |
| `Date(timeIntervalSince1970:)` | ~0 µs |

对 4 字段模型（含 2 个日期字段）的影响：

| 实现 | 耗时 | 相对基准 |
|---|---|---|
| 基准（无日期字段） | 1.42 µs | 1.0× |
| 天真实现（每次新建 formatter） | **225.85 µs** | **159×** |
| **手写解析 + 缓存格式化** | **1.80 µs** | **1.27×** |

**结论：日期解析必须走手写快速路径**，否则一个日期字段就能让模型慢 100 倍。

**写方向相反** —— Foundation 的 `string(from:)` 只要 0.43~0.66 µs，
手写实现（`String(format:)` + `Calendar.dateComponents`）反而 1.45~2.11 µs。

→ **解析手写，格式化用 Foundation。**

#### 快速路径的覆盖范围

| 格式 | 解析 | 回退 |
|---|---|---|
| `.iso8601` | 手写（固定位置取数） | Foundation |
| `.iso8601WithMillis` | 手写（含小数秒） | Foundation |
| `.date("yyyy-MM-dd")` | 手写 | `DateFormatter` |
| `.date("yyyy-MM-dd HH:mm:ss")` | 手写 | `DateFormatter` |
| `.timestampSeconds` / `.timestampMillis` | 纯算术 | — |
| `.number` | 纯算术 | — |
| `.base64` | Foundation | — |
| 任意其它格式 | — | `DateFormatter`（慢但通用） |

**解析失败自动回退 Foundation** —— 快速路径不是"必须精确匹配"，
是"能加速就加速，不能就退回安全的实现"。

#### 正确性实测

```
iso8601 与 Foundation 一致?              true
dateOnly 与 Foundation 一致?             true
dateTime 与 Foundation 一致?             true
iso8601WithMillis 差值: 1.19e-07 秒      （浮点噪声，可接受）
```

---

## 八·七、字段排除

### 8.10.1 三种"不参与"的属性

不是所有属性都该进 JSON。下面三类必须被宏跳过：

| 类型 | 处理 | 理由 |
|---|---|---|
| **`@JCIgnored` 标注的属性** | 跳过 | 显式声明不参与 |
| **`lazy var`** | 自动跳过 | 无法在 `init` 里赋值；且读取需要 mutating 访问 |
| **计算属性 / `let` 常量** | 自动跳过 | 没有存储，或不可赋值 |

宏只处理**存储属性**（`var x: T`），其它一律跳过。

### 8.10.2 `@JCIgnored`

```swift
@JCCodable
struct Model: Codable {
    var name: String = ""

    // Any 不是 Codable
    @JCIgnored
    var cache: [String: Any] = [:]

    // NSLock 不是 Codable
    @JCIgnored
    var uiState: NSLock? = nil
}
```

**关键收益**：`@JCIgnored` 的属性**不需要是 `Codable`** —— 因为宏手写的
`init(from:)` / `encode(to:)` 完全不碰它，编译器也就不要求它满足协议。

实测：

```swift
@JCCodable
struct WithCache: Codable {
    var name: String = ""

    @JCIgnored
    var cache: [String: Any] = [:]

    @JCIgnored
    var uiState: NSLock? = nil

    enum CodingKeys: String, CodingKey { case name }
}
```
```
解码 {"name":"X","cache":{"k":1}} -> name=X cache=[:]    ← cache 被忽略
编码                              -> {"name":"X"}
```

### 8.10.3 声明形式

`@JCIgnored` 是**空宏**（和 `@JCFormat` 一样），只为让编译器接受这个 attribute；
真正的跳过发生在 `@JCCodable` 展开时。

```swift
// expansion 返回 []
@attached(peer)
public macro JCIgnored() = #externalMacro(...)
```

> ⚠️ 与 `@JCFormat` 相同的注意事项：**必须配合 `@JCCodable` 使用**，
> 单独写 `@JCIgnored` 不生效也不报错。

### 8.10.4 为什么推荐 `@JCIgnored` 而不是「从 CodingKeys 里删掉」

两种方式**都能用**（见 §5.3），但推荐前者：

| | 从 `CodingKeys` 删掉 | `@JCIgnored` |
|---|---|---|
| 用户不写 `CodingKeys` 时 | 宏自动生成全部存储属性，**没有"删掉"的入口** | 可用 |
| 可读性 | 隐式 —— 要发现"少了一个"得逐条比对 | 显式，一眼看到 |
| 可搜索性 | 搜 `@JCIgnored` 找得到，搜"漏写"找不到 | ✅ |
| 非 `Codable` 类型 | 支持（宏不生成该字段的代码即可） | 支持 |

结论：`CodingKeys` 漏写仍然生效（兼容标准 Swift 直觉），但推荐 `@JCIgnored`。

### 8.10.5 实测：四种属性

```swift
@JCCodable
struct Person: Codable {
    var first: String = ""
    var last: String = ""
    var fullName: String = ""

    @JCIgnored
    var cache: [String: Any] = [:]

    // lazy，自动跳过
    lazy var expensive: [Int] = []
    // 计算属性，自动跳过
    var full: String { "\(first) \(last)" }

    mutating func didFinishMapping() { fullName = "\(first) \(last)" }
}
```

```
first=Tom last=Lee fullName=Tom Lee   ← didFinishMapping 生效
cache=[:]                             ← @JCIgnored 跳过
expensive=[]                          ← lazy 跳过
full="A B"                            ← 计算属性跳过
```

---

## 八·八、解码后回调 `didFinishMapping()`

### 8.11.1 需求

很多模型需要"解码完再算一遍派生字段"：

```swift
@JCCodable
struct Person: Codable {
    var first: String = ""
    var last: String = ""
    var fullName: String = ""

    mutating func didFinishMapping() {
        fullName = "\(first) \(last)"
    }
}
```

### 8.11.2 机制

宏在扫描成员时，如果发现类型体里声明了 `didFinishMapping`，
就在生成的 `init(from:)` **末尾**追加一次调用：

```swift
extension Person {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.first    = try c.jcDecodeValue(String.self, forKey: .first) ?? ""
        self.last     = try c.jcDecodeValue(String.self, forKey: .last) ?? ""
        self.fullName = try c.jcDecodeValue(String.self, forKey: .fullName) ?? ""
        // ← 追加
        didFinishMapping()
    }
}
```

- **struct**：`mutating func didFinishMapping()`
- **class**：普通 `func didFinishMapping()`
- **没有声明** → 不调用，零开销
- **只能在类型体内声明**（extension 里声明宏看不到）

### 8.11.3 与容错的关系

`didFinishMapping()` 在**所有字段兜底完成后**调用，所以它看到的是最终值：

```
JSON 缺 last  -> last = ""（默认值）
              -> didFinishMapping() 看到 first="Tom" last=""
              -> fullName = "Tom "
```

这是期望行为：派生字段总是基于兜底后的值计算。

### 8.11.4 编码方向不调用

`didFinishMapping` 是**解码后**的钩子，`encode(to:)` 不调用它。
派生字段在编码时已经是解码后算好的值。

### 8.11.5 实测

```
first=Tom last=Lee fullName=Tom Lee   ← 解码后自动派生 ✅
```

---

## 八·九、`designatedPath`（嵌套路径提取）

### 8.12.1 需求

后端几乎都套一层包装：

```json
{"code": 0, "message": "ok", "data": {"user": {"name": "Tom", "age": 18}}}
```

用户只想要 `data.user` 里的东西，不想为此写一个包装模型。

### 8.12.2 API

```swift
let user  = User.decode(atPath: "data.user", from: data)
let users = [User].decode(atPath: "data.list", from: data)
```

### 8.12.3 实现：`superDecoder` 逐层下钻

**单次解析，不重新序列化** —— 关键是 `KeyedDecodingContainer.superDecoder(forKey:)`
能拿到子位置的 `Decoder`：

```swift
extension JSONDecoder {
    func decode<T: Decodable>(_ type: T.Type, from data: Data, atPath path: String, collector: ReportCollector? = nil) throws -> T {
        try JCDecodeScope.with(self, collector: collector) {
            try decodeAtPath(type, from: data, atPath: path)
        }
    }

    /// 按路径取子树的实际实现（不套报告作用域）
    private func decodeAtPath<T: Decodable>(_ type: T.Type, from data: Data, atPath path: String) throws -> T {
        let comps = path.split(separator: ".").map(String.init)
        guard !comps.isEmpty else { throw ... }

        // 1) 先把根 Decoder 捞出来
        let root = try decode(JCRootProbe.self, from: data).decoder

        // 2) 逐层下钻
        var current = root
        for comp in comps.dropLast() {
            let c = try current.container(keyedBy: JCPathKey.self)
            current = try c.superDecoder(forKey: JCPathKey(stringValue: comp)!)
        }

        // 3) 在最后一层解码
        let c = try current.container(keyedBy: JCPathKey.self)
        return try c.decode(T.self, forKey: JCPathKey(stringValue: comps.last!)!)
    }
}

/// 只为把根 Decoder 取出来
private struct JCRootProbe: Decodable {
    let decoder: Decoder
    init(from decoder: Decoder) throws { self.decoder = decoder }
}
```

**解码作用域**：整个下钻过程套在 `JCDecodeScope.with(self, collector: collector)` 里 ——
包装层场景（`{"code":0,"data":{...}}`）也能拿到逐字段报告，和普通解码一致。
不传 `collector` 时行为与没有报告功能时完全一致。

**为什么不用"先转成字典再取"**：

| 方案 | 代价 |
|---|---|
| `JSONSerialization` 转字典 → 取子树 → 再编码成 Data → 解码 | **三次解析**，且引入 `NSNumber` 污染 |
| **`superDecoder` 下钻**（本方案） | **单次解析**，只多几次容器创建 |

### 8.12.4 保留 decoder 配置

因为整个下钻用的是**用户传进来的那个 `JSONDecoder`**，所有配置都生效：

```swift
let dec = JSONDecoder()
dec.keyDecodingStrategy = .convertFromSnakeCase

// ✅ 策略仍生效
U2.decode(atPath: "data.user", from: snake, using: dec)
```

### 8.12.5 与容错的关系

路径下钻用的是标准 `superDecoder` + `decode`，所以**目标模型的容错完全生效**：

```
data.user  -> name=Tom   （字段缺失 / 类型漂移 / 默认值 都照旧）
data.list  -> ["A/0", "B/2"]
```

### 8.12.6 实测

```
=== designatedPath ===
  data.user      -> name=Tom
  data.missing   -> nil（路径不存在）
  data.list      -> ["A/0", "B/2"]（数组）
  user           -> "X"（单层路径）
  data.user + .convertFromSnakeCase -> "Tom"（配置保留）

=== 性能 ===
  直接解码（无路径）   1.123 µs/次
  designatedPath 两层  2.736 µs/次    ← +1.6 µs（两次 superDecoder + 容器创建）
```

> 开销说明：+1.6 µs 是**固定的路径下钻成本**，与模型大小无关。
> 模型越大，占比越小。只在"确实有包装层"时使用；不需要就别传 path。

### 8.12.7 编码方向

**不提供** `designatedPath` 的编码版本。

理由：把 `User` 包成 `{"data":{"user":{...}}}` 是**接口契约**，应该由用户显式构造，
不该由库偷偷改输出结构（否则同一模型换个接口就编出不同形状，极难排查）。

需要时用户自己包一层：

```swift
struct UserWrapper: Encodable {
    let data: Inner
    struct Inner: Encodable { let user: User }
}
```

---

## 九、工程结构与依赖策略

### 9.1 工程结构

**只有一个库。** 宏是这个库的核心能力 —— 没有宏，容错解码就不存在，
所以不做「运行时单独可用」的拆分。

```
JSONCodable/
├── Package.swift
├── Sources/
│   ├── JSONCodable/                    # 运行时 + 宏声明（用户 import 的就是它）
│   │   ├── JCValue/
│   │   │   ├── JCValue.swift           # 内部表示（internal）
│   │   │   ├── JCAny.swift             # 公开类型
│   │   │   └── JCDynamicKey.swift      # 别名的动态 Key
│   │   ├── Decoding/
│   │   │   ├── JCCoerce.swift          # 类型强转链
│   │   │   ├── JCCoercion.swift        # 强转方式（none / builtin / 自定义规则）
│   │   │   ├── JCDecode.swift          # KeyedDecodingContainer 扩展（含诊断记录）
│   │   │   ├── JCPath.swift            # designatedPath（superDecoder 下钻）
│   │   │   ├── JCString.swift          # 顶层字符串自动展开 + 字符串化 JSON 二次解析
│   │   │   ├── JCElements.swift        # 集合 / 字典里有内容坏掉就整体降级
│   │   │   └── JCDecodeScope.swift     # 解码作用域（报告收集 + 沿用调用方 decoder 的策略）
│   │   ├── Format/
│   │   │   ├── JCFormat.swift          # 格式描述 + .custom
│   │   │   └── JCFastDate.swift        # 手写日期解析（快 300×）
│   │   ├── Diagnostics/
│   │   │   └── Report.swift              # 解码报告（收集器 / 字段报告）
│   │   ├── Transform/
│   │   │   ├── JCValueTransformer.swift
│   │   │   └── JCAlias.swift
│   │   ├── Encoding/
│   │   │   └── JCEncodable.swift
│   │   └── Macros.swift                # 四个宏的声明
│   └── JSONCodableMacros/              # 宏插件（host-only，纯语法变换）
│       ├── Plugin.swift
│       ├── JCCodableMacro.swift        # 核心：属性分类 + 代码生成
│       ├── PropertyClassifier.swift    # 属性分类（纯函数，可单测）
│       └── EmptyMacros.swift           # @JCFormat / @JCIgnored / @JCAlias 空宏
└── Tests/
    └── JSONCodableTests/
        └── JSONCodableTests.swift
```

**为什么必须是两个 target（不是设计选择，是 Swift 的硬约束）**

#### 事实 1：宏实现必须是 `.macro` target

把 `.macro` 改成普通 `.target` 的实测结果：

```
error: external macro implementation type 'MTMacros.JCCodableMacro'
       could not be found for macro 'JCCodable';
       plugin for module 'MTMacros' not found
```

`#externalMacro` 查的是**编译器加载的插件**，不是链接进来的模块。
只有 `.macro` target 会被 SwiftPM 用 `-load-plugin-executable` 传给 `swiftc`。

#### 事实 2：插件是**构建期工具**，不进 App

实际构建产物：

```
JSONCodableMacros    30 MB    Mach-O 64-bit executable arm64   ← 构建期被 swiftc 加载
libJSONCodable.a    451 KB    ar archive                       ← 真正打进 App 的
```

插件是**宿主（macOS）可执行文件**，无法链接进 iOS App。

#### 事实 3：运行时不能放 `.macro` target

插件为宿主编译，里面的 `JCAny` / `JCDecode` / `JCFormat` 在 iOS 上不存在。

**结论：最少两个 target，没有第三条路。**

> 任何基于宏的 Swift 库都是这个结构（`swift-syntax`、`Observation` 同理）。

**那为什么把宏声明放在运行时 target？**

两种分法都可行，target 数都是 2：

| 分法 | 用户写法 |
|---|---|
| **A（当前）** 声明在运行时模块 | `import JSONCodable` |
| B 声明在插件模块 | `import JSONCodable` + `import JCCodableMacros` |

选 A：**一个 import 一步到位**。

**用户为这个拆分付出的代价**：

| 项 | 代价 |
|---|---|
| `import` | 无（还是一个） |
| App 体积 | 无（插件不进包） |
| 构建时间 | 编译一次 swift-syntax（约 13 s，可缓存） |
| 心智负担 | 无（用户看不到这个 target） |

> 唯一的实际成本是首次构建时编译 swift-syntax 的耗时。

**为什么这样分**：

| | 说明 |
|---|---|
| 宏声明放运行时模块 | 用户 `import JSONCodable` 一步到位 |
| 插件独立 target | 插件只做语法变换，**不依赖运行时** → 避免循环依赖；swift-syntax 只在这里用到 |
| 只有一个 product | `.library(name: "JSONCodable", targets: ["JSONCodable"])` |

```swift
products: [
    .library(name: "JSONCodable", targets: ["JSONCodable"]),
],
targets: [
    .target(name: "JSONCodable", dependencies: ["JSONCodableMacros"]),
    .macro(name: "JSONCodableMacros", dependencies: [swift-syntax...]),
]
```

### 9.2 分发方式：SPM

```swift
.package(url: "https://github.com/<org>/JSONCodable.git", from: "0.1.0")
```

消费者零配置：宏插件由 SwiftPM 自动编译，不需要任何 flag。

| | 说明 |
|---|---|
| 产物 | `Package.swift` + 源码 |
| 消费者要做什么 | 加一行 `.package(...)` |
| swift-syntax | 消费者首次构建会编一次（release 实测约 146 s，之后走缓存） |
| 平台 | iOS 13+ / macOS 10.15+ |

### 9.3 平台与工具链

| 项 | 值 |
|---|---|
| 平台 | iOS 13+ / macOS 10.15+ |
| tools-version | 6.1 |
| Swift | 6.1+ |

---

## 十、风险与取舍

| 风险 | 等级 | 缓解 |
|---|---|---|
| **swift-syntax 编译期依赖** | 高 | 宏插件独立成 target，仅构建期使用、不进 App；README 说明首次构建成本 |
| **宏展开后报错信息可读性下降** | 中 | 诊断信息带 `macro expansion @JCCodable` 前缀属正常；关键诊断用 `Diagnostic` 定制 |
| **宏是编译期插件，调试体验下降** | 中 | 展开后是普通 Swift 代码，可下断点；提供 `#if DEBUG` 打印展开结果的方法 |
| **宏实现复杂度较高** | 中 | 宏实现约 180 行，可单测；把"属性分类"逻辑抽成纯函数便于测试 |
| **诊断系统的线程安全** | 中 | 全局开关用原子量；collector 实例级，不共享 |
| **值转换器只实现了一个方向** | 中 | 协议要求两个方向都实现；框架在写方向未提供转换结果时兜底走标准编码 |
| **编码侧宏生成 `encode(to:)` 增加宏复杂度** | 中 | 只在检测到 `@JCFormat` 且模型声明 `Codable` 时才生成；普通模型仍用编译器合成 |

### 明确的取舍

**接受编译期依赖**：换取性能与能力；swift-syntax 只在构建宏插件时使用，不进入 App。

---

## 附录 A：实测数据

### A.1 运行时性能

`swift build -c release`，M 系列 Mac，4 字段 × 5 万次：

| 实现 | 干净数据 | 脏数据 |
|---|---|---|
| 原生 Codable | 1.50 µs | 1.75 µs（抛错） |
| 宏方案（类型特化） | 1.48 µs | 3.78 µs |
| 宏方案（泛型） | 1.73 µs | 4.21 µs |

### A.2 App 二进制体积

| 方案 | 体积 | 增量 |
|---|---|---|
| 原生 Codable | 72,448 B | — |
| 宏方案 | 97,744 B | +25 KB |

### A.3 编译期成本

| 项 | 数值 |
|---|---|
| swift-syntax 首次编译 | ~13 s（SwiftPM 全局缓存，后续项目共享） |
| 宏展开（200 模型 × 8 属性） | ~3.9 s ≈ **19 ms/模型** |
| 消费者首次构建（用宏） | 16.59 s |
| 消费者增量构建 | ~0.9 s |

### A.3b `Any` 支持的性能成本

| 场景 | 耗时 | 相对无 Any |
|---|---|---|
| 无 Any 字段（3 字段） | 1.03 µs | 1.0× |
| 1 个 Any 字典（2 键） | 3.77 µs | 3.7× |
| 1 个 `JCValue`（同一 payload） | 3.75 µs | 3.6× |
| 3 个 Any 字段（含嵌套，约 20 个值） | 20.70 µs | 20× |

试探顺序优化（Bool 优先 → String 优先）对小 Any 字段的实测收益：

| 试探顺序 | 1 个 Any 字典 | 3 个 Any 字段 |
|---|---|---|
| Bool → Int64 → Double → String | 4.75 µs | 22.39 µs |
| **String → Int64 → Double → Bool** | **3.77 µs（-21%）** | **21.27 µs（-5%）** |

### A.3c 编码侧实测

```
=== 编码侧：值转换器双向生效 ===
  toJSONString = {"id":"A1","payload":{"k":1},"url":"example.com/x","createdAt":"2023-11-14T22:13:20Z","items":[1,2]}

=== toDictionary ===
  url 的类型 = __NSCFString

=== JCAny 往返 ===
  往返 = {"list":[1,2],"map":{"k":"v"},"payload":{"a":[1,2]}}
```

### A.3d 格式化支持实测

日期解析（含 formatter 缓存）：

| 操作 | Foundation | 手写快速路径 |
|---|---|---|
| ISO8601 解析 | 42.26 µs | **0.12 µs（352×）** |
| `yyyy-MM-dd` 解析 | 35.37 µs | **0.13 µs（272×）** |
| `yyyy-MM-dd HH:mm:ss` 解析 | 38.03 µs | **0.13 µs（292×）** |
| ISO8601 格式化 | **0.66 µs** | 2.11 µs（更慢） |
| `yyyy-MM-dd` 格式化 | **0.43 µs** | 1.45 µs（更慢） |

4 字段模型（含 2 个日期字段）：

| 实现 | 耗时 |
|---|---|
| 基准（无日期字段） | 1.42 µs |
| 每次新建 formatter | **225.85 µs（159×）** |
| 手写解析 + 缓存格式化 | **1.80 µs（1.27×）** |

### A.4 宏能否读取属性注解（已验证）

```
@__swiftmacro_4Demo5Order9JCCodablefMe_.swift
------------------------------
extension Order {
// 发现 @JCFormat 于 createdAt -> ".iso8601"
// 发现 @JCFormat 于 birthday -> ".date(\"yyyy-MM-dd\")"
// 发现 @JCFormat 于 amount -> ".number(digits: 2)"
}
------------------------------
```

→ `@JCCodable` 展开时能看到属性上的 `@JCFormat`。

同时验证：宏也能读到类型的**继承列表**：

```
extension A                        extension B                       extension C
// 继承列表: Decodable               // 继承列表: Codable               // 继承列表: Codable
// 需要生成 encode? false            // 需要生成 encode? true            // 需要生成 encode? true
// 需要生成 init?   true             // 需要生成 init?   true            // 需要生成 init?   true
// 发现 @JCFormat 于 createdAt       // 发现 @JCFormat 于 createdAt
```

→ 宏可以据此判断是否需要生成 `encode(to:)`（见 §8.9.7）。

---

## 附录 B：实现踩坑记录

以下都是实现过程中实际踩到并验证过的问题。

### B.1 必须用 extension 宏，不能用 member 宏

member 宏把 `init(from:)` 加进**类型体** → 编译器**抑制成员初始化器** → `Person()` 消失 → 嵌套模型的默认值写不出来。

```swift
// ❌ @attached(member, names: named(init(from:)))
// ✅ @attached(extension, names: named(init(from:)), named(encode(to:)), named(CodingKeys))
```

### B.2 必须自己生成 `CodingKeys`

编译器**只为它自己合成的 `init(from:)` 生成 `CodingKeys`**。手写 `init(from:)` → `CodingKeys` 不存在 → 编译报错 `cannot find 'CodingKeys' in scope`。

→ 宏必须一并生成 `enum CodingKeys`。

### B.3 `names:` 必须声明全

```swift
@attached(extension, names: named(init(from:)), named(encode(to:)), named(CodingKeys))
public macro JCCodable() = #externalMacro(module: "JSONCodableMacros", type: "JCCodableMacro")
```

少写一个就是 `error: declaration name 'X' is not covered by macro 'JCCodable'`。

### B.4 局部类型不能用依附宏

```swift
func f() {
    // ❌
    @JCCodable
    struct X: Decodable { ... }
}
```

```
error: local type cannot have attached extension macro
```

**原因**：依附宏生成的是 `extension X`，而函数内的局部类型不能有 extension。
→ 模型必须声明在**文件作用域**（顶层或嵌套类型内可以）。

### B.5 依附宏用 `@`，独立宏用 `#`（编译器强制）

| 调用 | 结果 |
|---|---|
| `@JCCodable`（依附宏） | ✅ |
| `#JCCodable` | ❌ `error: no macro named 'JCCodable'` |
| `#freestandingMacro(7)`（独立宏） | ✅ |
| `@freestandingMacro(7)` | ❌ `error: expected type` |

依附宏作用于**声明** → 必须 `@`；独立宏作用于**表达式** → 必须 `#`。

> 本库**只用依附宏**（`@JCCodable` / `@JCFormat` / `@JCIgnored` / `@JCAlias`），没有独立宏。

### B.6 `@inlinable` 对性能无帮助

给运行时 helper 加 `@inlinable` 消除跨模块调用开销：实测 5.12 → 5.23 µs（噪声范围内，**无收益**）。跨模块内联不是瓶颈，不必为此增加 API 约束。

### B.7 数字转 String 要先试 Int

```swift
if let d = try? decodeIfPresent(Double.self, forKey: key) { return String(d) }
// 123 → "123.0"  ❌
if let i = try? decodeIfPresent(Int.self, forKey: key) { return String(i) }
// 123 → "123"    ✅
```

---

*（文档结束）*
