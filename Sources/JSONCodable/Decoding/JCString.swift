//
//  JCString.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 顶层字符串自动展开 + 字符串化 JSON 的二次解析
// ============================================================================

import Foundation

// MARK: - 顶层是 JSON 字符串：自动展开

/// `data` 的第一个非空白字节像不像 JSON 字符串的起点
func jcLooksLikeJSONString(_ data: Data) -> Bool {
    for byte in data {
        switch byte {
        case 0x20, 0x09, 0x0A, 0x0D:   // 空白
            continue
        default:
            return byte == 0x22 || byte == 0x27   // `"` 或 `'`（JSON5）
        }
    }
    return false
}

/// 顶层是 JSON 字符串时取出里面的文本；不是则返回 `nil`
func jcUnwrappedData(_ data: Data, decoder: JSONDecoder) -> Data? {
    guard jcLooksLikeJSONString(data) else { return nil }
    guard let text = try? decoder.decode(String.self, from: data) else { return nil }
    return Data(text.utf8)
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
