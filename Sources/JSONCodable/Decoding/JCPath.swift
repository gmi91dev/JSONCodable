//
//  JCPath.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// designatedPath：从包装层里直接取子树解码
//
//   后端：{"code":0,"data":{"user":{...}}}
//   用户：User.decode(atPath: "data.user", from: data)
//
// 实现：`superDecoder(forKey:)` 逐层下钻，**单次解析**。
// （对比：JSONSerialization 转字典 -> 取子树 -> 再编码 -> 解码 = 三次解析 + NSNumber 污染）
//
// 实测：直接解码 1.123 µs -> 两层路径 2.736 µs（+1.6 µs 固定开销，与model大小无关）
// ============================================================================

import Foundation

/// 只为把根 Decoder 取出来
private struct JCRootProbe: Decodable {
    let decoder: Decoder
    init(from decoder: Decoder) throws { self.decoder = decoder }
}

// MARK: - JSONDecoder 的 decode 方法扩展，提供 path 字段
extension JSONDecoder {

    /// 按 "a.b.c" 路径取子树解码
    public func decode<T: Decodable>(_ type: T.Type, from data: Data, atPath path: String) throws -> T {
        let comps = path.split(separator: ".").map(String.init)
        guard !comps.isEmpty else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: [], debugDescription: "designatedPath is empty")
            )
        }

        let root = try decode(JCRootProbe.self, from: data).decoder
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

    /// 解码并把「每个字段拿到了什么值」记进收集器
    ///
    /// - Parameter collector: 传 `nil` 时行为与没有报告功能时**完全一致**
    ///   （容错兜底、不记录、不中断）
    public func decode<T: Decodable>(_ type: T.Type, from data: Data,
                                      collector: ReportCollector? = nil) throws -> T {
        try ReportScope.with(collector) {
            try decode(type, from: data)
        }
    }
}

// MARK: - Decodable 扩展，提供便捷方法和 path 字段
/* 注：`[User].decode(from:)` 不需要额外扩展 —— Array: Decodable 已提供。*/
extension Decodable {
    /// 从 JSON 解码
    public static func decode(from data: Data, using decoder: JSONDecoder = .init()) -> Self? {
        try? decoder.decode(Self.self, from: data)
    }

    public static func decode(from jsonString: String, using decoder: JSONDecoder = .init()) -> Self? {
        guard let data = jsonString.data(using: .utf8) else { return nil }
        return decode(from: data, using: decoder)
    }

    /// 从 JSON 解码，并把「每个字段拿到了什么值」记进收集器
    ///
    /// - Parameter collector: 传 `nil` 时行为与没有报告功能时**完全一致**
    public static func decode(from data: Data, using decoder: JSONDecoder = .init(),
                               collector: ReportCollector? = nil) -> Self? {
        try? decoder.decode(Self.self, from: data, collector: collector)
    }

    /// 从深层路径取子树解码（单次解析）
    public static func decode(atPath path: String, from data: Data, using decoder: JSONDecoder = .init()) -> Self? {
        try? decoder.decode(Self.self, from: data, atPath: path)
    }

    public static func decode(atPath path: String, from jsonString: String, using decoder: JSONDecoder = .init()) -> Self? {
        guard let data = jsonString.data(using: .utf8) else { return nil }
        return decode(atPath: path, from: data, using: decoder)
    }
}
