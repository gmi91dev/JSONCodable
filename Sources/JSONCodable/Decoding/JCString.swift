//
//  JCString.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 字符串输入的解码入口（jsonText / jsonString）
//
// 包含字符串化 JSON 的二次解析：值是字符串、里面装着真正的 JSON 时，
// 取出来再用同一个 decoder 解一次。
// ============================================================================

import Foundation

// MARK: - JSONDecoder：从字符串解码

extension JSONDecoder {

    /// 从 JSON 字符串解码（顶层是 JSON 字符串）
    ///
    /// - Parameter jsonString: JSON 字符串的文本
    public func decode<T: Decodable>(_ type: T.Type, fromJSONString jsonString: String) throws -> T {
        try decode(type, fromJSONStringData: Data(jsonString.utf8))
    }

    /// 从 JSON 字符串解码（顶层是 JSON 字符串）
    ///
    /// - Parameter jsonStringData: JSON 字符串的 Data
    public func decode<T: Decodable>(_ type: T.Type, fromJSONStringData jsonStringData: Data) throws -> T {
        try JCDecodeScope.with(self, collector: nil) {
            // 顶层必须是字符串 —— 不是的话把真实的 typeMismatch 抛给调用方
            let text = try decode(String.self, from: jsonStringData)
            return try decode(type, from: Data(text.utf8))
        }
    }
    
}

// MARK: - Decodable：从字符串解码的便捷方法

extension Decodable {

    /// 从 JSON 文本解码
    ///
    /// - Parameter jsonText: JSON 文本
    public static func decode(from jsonText: String, using decoder: JSONDecoder = .init()) -> Self? {
        guard let data = jsonText.data(using: .utf8) else { return nil }
        return decode(from: data, using: decoder)
    }

    /// 从 JSON 字符串解码（顶层是 JSON 字符串）
    ///
    /// - Parameter jsonString: JSON 字符串的文本
    public static func decode(fromJSONString jsonString: String, using decoder: JSONDecoder = .init()) -> Self? {
        try? decoder.decode(Self.self, fromJSONString: jsonString)
    }

    /// 从 JSON 字符串解码（顶层是 JSON 字符串）
    ///
    /// - Parameter jsonStringData: JSON 字符串的 Data
    public static func decode(fromJSONStringData jsonStringData: Data, using decoder: JSONDecoder = .init()) -> Self? {
        try? decoder.decode(Self.self, fromJSONStringData: jsonStringData)
    }

    /// 按路径取子树解码（JSON 文本以 String 给出）
    ///
    /// - Parameter jsonText: JSON 文本
    public static func decode(atPath path: String, from jsonText: String, using decoder: JSONDecoder = .init(), collector: ReportCollector? = nil) -> Self? {
        guard let data = jsonText.data(using: .utf8) else { return nil }
        return decode(atPath: path, from: data, using: decoder, collector: collector)
    }
}

// MARK: - 字符串化 JSON 的二次解析

/// 二次解析的结果
///
/// - `value`：解出来的值
/// - `sourceTypeName`：原始 JSON 的类型名（报告里显示「从 X 强转」）
struct JCStringCoercion<T> {
    let value: T
    let sourceTypeName: String
}

extension Decoder {

    /// 值是「字符串化的 JSON」时，二次解析后再解
    ///
    /// - Returns: 强转结果；值不是字符串化的 JSON、或二次解析后仍解不出来时返回 `nil`
    func jcDecodeStringified<T: Decodable>(_ type: T.Type) -> JCStringCoercion<T>? {
        guard let single = try? singleValueContainer(),
              let text = try? single.decode(String.self),
              let data = text.data(using: .utf8),
              let v = try? jcStringifiedDecoder().decode(T.self, from: data) else { return nil }
        return JCStringCoercion(value: v, sourceTypeName: "String")
    }
}

extension KeyedDecodingContainer {

    /// 值是「字符串化的 JSON」时，二次解析后再解
    ///
    /// - Returns: 强转结果；key 不存在、或值不是字符串化的 JSON 时返回 `nil`
    func jcDecodeStringified<T: Decodable>(_ type: T.Type, forKey key: Key) -> JCStringCoercion<T>? {
        guard let sub = try? superDecoder(forKey: key) else { return nil }
        return sub.jcDecodeStringified(type)
    }
}

/// 字符串化 JSON 二次解析用的 decoder
///
/// 优先用解码作用域里那个（调用方的 decoder 策略）；没有作用域时用默认配置。
func jcStringifiedDecoder() -> JSONDecoder {
    JCDecodeScope.currentStringifiedDecoder ?? JCStringDecoder.shared
}

/// 字符串化 JSON 二次解析用的默认 decoder
enum JCStringDecoder {

    static let shared = JSONDecoder()
}
