//
//  Macros.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 宏的声明
//
// 放在运行时模块里，这样用户 `import JSONCodable` 就同时拿到运行时和宏，
//
// 插件实现在独立 target `JSONCodableMacros`：
//   · 它只做语法变换，**不依赖运行时**（避免循环依赖）
//   · `#externalMacro(module:type:)` 的 module 名 = 插件 target 名
//   · swift-syntax 只在编译插件时用到，最终以编译产物分发
// ============================================================================

import Foundation

/// 核心宏：为类型生成容错的 `init(from:)` / `encode(to:)` / `CodingKeys`
///
/// - `names: arbitrary`：生成的成员名取决于用户的属性名（`CodingKeys` / `jcFmt*`），
///   无法穷举，所以用 `arbitrary`（swift-syntax 官方示例也是这么写的）。
@attached(extension, names: arbitrary)
public macro JCCodable() = #externalMacro(module: "JSONCodableMacros", type: "JCCodableMacro")

/// 给属性声明格式。**空展开**，真正的处理在 `@JCCodable` 里。
/// - 必须配合 `@JCCodable` 使用，否则不生效（也不报错）。
@attached(peer)
public macro JCFormat(_ format: JCFormat) = #externalMacro(module: "JSONCodableMacros", type: "JCFormatMacro")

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
