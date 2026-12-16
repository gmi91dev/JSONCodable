//
//  JCDecoder.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 库的聚合入口：decoder + 收集器 + 路径 + 字符串输入 收在一处
// ============================================================================

import Foundation

/// 库的聚合入口
///
/// 把 `JSONDecoder`（策略）、报告收集器、路径提取、字符串输入收在一处。
/// 内部仍然用 Foundation 的 `JSONDecoder` 解码，这里只是把入口收拢。
///
/// ```swift
/// let decoder = JSONDecoder()
/// decoder.keyDecodingStrategy = .convertFromSnakeCase
/// let reader = JCDecoder(decoder: decoder)
/// let page = try reader.decode(Page.self, from: data)
/// ```
public struct JCDecoder {

    /// 底层的 decoder（策略在它上面配）
    public var decoder: JSONDecoder

    /// 解码报告收集器（`nil` = 不记录）
    public var collector: ReportCollector?

    public init(decoder: JSONDecoder = JSONDecoder(), collector: ReportCollector? = nil) {
        self.decoder = decoder
        self.collector = collector
    }

    // MARK: - JSON 文本（Data / String）

    /// 从 JSON 文本解码
    ///
    /// - Parameter path: 按 "a.b.c" 路径取子树；空串 = 解整棵文档
    public func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from data: Data) throws -> T {
        try JCDecodeScope.with(decoder, collector: collector) {
            if path.isEmpty {
                try jcDecodeUnwrappingIfString(decoder, type, from: data)
            } else {
                try jcDecodeAtPath(decoder, type, from: data, atPath: path)
            }
        }
    }

    /// 从 JSON 字符串解码
    ///
    /// - Parameter path: 按 "a.b.c" 路径取子树；空串 = 解整棵文档
    public func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from jsonString: String) throws -> T {
        try decode(type, atPath: path, from: Data(jsonString.utf8))
    }
}

// MARK: - 一次性默认配置

extension JCDecoder {

    /// 用默认配置解一次（Data）
    public static func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from data: Data) throws -> T {
        try JCDecoder().decode(type, atPath: path, from: data)
    }

    /// 用默认配置解一次（String）
    public static func decode<T: Decodable>(_ type: T.Type, atPath path: String = "", from jsonString: String) throws -> T {
        try JCDecoder().decode(type, atPath: path, from: jsonString)
    }
}
