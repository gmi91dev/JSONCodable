//
//  JCPath.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// designatedPath：从包装层里直接取子树解码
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
    ///
    /// - Parameter collector: 传 `nil` 时行为与没有报告功能时**完全一致**
    ///   （容错兜底、不记录、不中断）；传收集器时会把每个字段的取值记进报告
    public func decode<T: Decodable>(_ type: T.Type, from data: Data, atPath path: String, collector: ReportCollector? = nil) throws -> T {
        try JCDecodeScope.with(self, collector: collector) {
            try decodeAtPath(type, from: data, atPath: path)
        }
    }

    /// 按路径取子树解码
    private func decodeAtPath<T: Decodable>(_ type: T.Type, from data: Data, atPath path: String) throws -> T {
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
        try JCDecodeScope.with(self, collector: collector) {
            try decode(type, from: data)
        }
    }
}

// MARK: - Decodable 扩展，提供便捷方法和 path 字段
/* 注：`[User].decode(from:)` 不需要额外扩展 —— Array: Decodable 已提供。*/
extension Decodable {
    /// 从 JSON 解码
    ///
    /// 失败返回 `nil`。
    public static func decode(from data: Data, using decoder: JSONDecoder = .init()) -> Self? {
        try? decoder.decode(Self.self, from: data, collector: nil)
    }

    /// 从 JSON 解码，并把「每个字段拿到了什么值」记进收集器
    ///
    /// - Parameter collector: 传 `nil` 时行为与没有报告功能时**完全一致**
    public static func decode(from data: Data, using decoder: JSONDecoder = .init(),
                               collector: ReportCollector? = nil) -> Self? {
        try? decoder.decode(Self.self, from: data, collector: collector)
    }

    /// 从深层路径取子树解码
    ///
    /// - Parameter collector: 传 `nil` 时行为与没有报告功能时**完全一致**
    public static func decode(atPath path: String, from data: Data, using decoder: JSONDecoder = .init(), collector: ReportCollector? = nil) -> Self? {
        try? decoder.decode(Self.self, from: data, atPath: path, collector: collector)
    }
}
