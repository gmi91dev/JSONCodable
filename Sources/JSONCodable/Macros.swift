//
//  Macros.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 宏的声明
// ============================================================================

import Foundation

/// 核心宏：为类型生成容错的 `init(from:)` / `encode(to:)` / `CodingKeys`
///
/// 类型**自动遵循 `JCCodable`** —— 不用自己写 `: Codable`，宏也不需要去猜
/// 你的继承列表里写的是什么（协议间接遵循也能正常工作）。
///
/// ```swift
/// @JCCodable
/// struct Order {
///     var id: String = ""
///     var age: Int = 0
/// }
/// ```
@attached(extension, names: arbitrary, conformances: JCCodable)
public macro JCCodable() = #externalMacro(module: "JSONCodableMacros", type: "JCCodableMacro")

/// 只解码：为类型生成容错的 `init(from:)` / `CodingKeys`，类型自动遵循 `JCDecodable`
@attached(extension, names: arbitrary, conformances: JCDecodable)
public macro JCDecodable() = #externalMacro(module: "JSONCodableMacros", type: "JCDecodableMacro")

/// 只编码：为类型生成 `encode(to:)` / `CodingKeys`，类型自动遵循 `JCEncodable`
@attached(extension, names: arbitrary, conformances: JCEncodable)
public macro JCEncodable() = #externalMacro(module: "JSONCodableMacros", type: "JCEncodableMacro")

/// 给属性声明格式。**空展开**，真正的处理在 `@JCCodable` 里。
/// - 必须配合 `@JCCodable` 使用，否则不生效（也不报错）。
@attached(peer)
public macro JCFormat(_ format: JCFormat) = #externalMacro(module: "JSONCodableMacros", type: "JCFormatMacro")

/// 标记属性参与类型强转。
///
/// 默认**不**强转：类型不符按类型不符处理（用属性初始值 / 必填抛错）。
/// 标了这个注解才转，**规则必传**：
///
/// ```swift
/// @JCCoerce(.scalar)            // 标量互转："18" -> 18、5 -> "5" …
/// var age: Int = 0
///
/// @JCCoerce(.stringifiedJSON)   // 字符串化 JSON 二次解析
/// var address: Address = Address()
///
/// @JCCoerce(.custom(MyRule()))  // 自己的规则
/// var score: Double = 0
/// ```
///
/// - **空展开**，处理在 `@JCCodable` 里；必须配合 `@JCCodable` 使用
@attached(peer)
public macro JCCoerce(_ rule: JCCoercion) = #externalMacro(module: "JSONCodableMacros", type: "JCCoerceMacro")

/// 声明属性不参与编解码。**空展开**，处理在 `@JCCodable` 里。
/// - 必须配合 `@JCCodable` 使用。
@attached(peer)
public macro JCIgnored() = #externalMacro(module: "JSONCodableMacros", type: "JCIgnoredMacro")

/// 给属性声明 Key 别名（后端历史遗留的多套 key）。
///
/// ```swift
/// @JCAlias("user_id", "userId")
/// var id: String = ""
/// ```
///
/// 语义：先试标准名（属性名 / `CodingKeys`），取不到再依次试别名，首个非 null 命中。
/// 别名**只在解码生效**，编码永远写标准名。
///
/// - 支持嵌套路径：`@JCAlias("data.user.name")`
/// - **空展开**，处理在 `@JCCodable` 里；必须配合 `@JCCodable` 使用
@attached(peer)
public macro JCAlias(_ aliases: String...) = #externalMacro(module: "JSONCodableMacros", type: "JCAliasMacro")
