//
//  Protocols.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/18.
//
// ============================================================================
// 编解码协议
// ============================================================================

import Foundation

public typealias JCCodable = JCDecodable & JCEncodable

/// 类型用 `@JCDecodable` / `@JCCodable` 宏时**自动遵循**本协议
///
/// ```swift
/// @JCDecodable
/// struct Order {                 // 不用再写 : Codable
///     var id: String = ""
///     var age: Int = 0
/// }
/// ```
public protocol JCDecodable: Decodable {
    init(from decoder: Decoder) throws
}

/// 类型用 `@JCEncodable` / `@JCCodable` 宏时自动遵循本协议
/// `encode(to:)`：可选字段为 `nil` 时写 `null`（不是省略），`@JCFormat` 的字段按格式写出。
public protocol JCEncodable: Encodable {
    func encode(to encoder: Encoder) throws
}
