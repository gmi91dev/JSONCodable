//
//  JCPath.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 路径提取 + 顶层字符串展开（库内部）
// ============================================================================

import Foundation

/// 只为把根 Decoder 取出来
private struct JCRootProbe: Decodable {
    let decoder: Decoder
    init(from decoder: Decoder) throws { self.decoder = decoder }
}

// MARK: - 库内部：路径 / 顶层字符串

/// 按 "a.b.c" 路径取子树解码（库内部用）
func jcDecodeAtPath<T: Decodable>(_ decoder: JSONDecoder, _ type: T.Type, from data: Data, atPath path: String) throws -> T {
    let data = jcUnwrappedData(data, decoder: decoder) ?? data
    let comps = path.split(separator: ".").map(String.init)
    guard !comps.isEmpty else {
        throw DecodingError.dataCorrupted(
            .init(codingPath: [], debugDescription: "designatedPath is empty")
        )
    }

    let root = try decoder.decode(JCRootProbe.self, from: data).decoder
    var current = root

    for comp in comps.dropLast() {
        guard let key = JCDynamicKey(stringValue: comp) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "bad path component: \(comp)")
            )
        }
        let c = try current.container(keyedBy: JCDynamicKey.self)
        current = try c.superDecoder(forKey: key)
    }

    guard let last = comps.last, let key = JCDynamicKey(stringValue: last) else {
        throw DecodingError.dataCorrupted(
            .init(codingPath: [], debugDescription: "bad designatedPath")
        )
    }
    let c = try current.container(keyedBy: JCDynamicKey.self)
    return try c.decode(T.self, forKey: key)
}

/// 顶层是 JSON 字符串时先展开一层，再解（库内部用）
///
/// 目标类型是 `String` 时不展开 —— 顶层字符串本身就是要的值。
func jcDecodeUnwrappingIfString<T: Decodable>(_ decoder: JSONDecoder, _ type: T.Type, from data: Data) throws -> T {
    if jcUnwrappedType(T.self) != String.self, let inner = jcUnwrappedData(data, decoder: decoder) {
        if let v = try? decoder.decode(type, from: inner) { return v }
    }
    return try decoder.decode(type, from: data)
}
