//
//  JCValueTransformer.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 值转换器协议
//
// `Sendable` 是必须的：宏会把转换器提升成 `static let`，
// 这要求转换器**无状态**（或自己加锁）。故意保留这个约束。
// ============================================================================

import Foundation

public protocol JCValueTransformer: Sendable {
    /// JSON 值 -> 对象值
    func transformFromJSON(_ value: JCAny) -> Any?
    /// 对象值 -> JSON 值
    func transformToJSON(_ value: Any) -> JCAny?
}

// MARK: - 内置转换器

/// URL：读时可补前缀，写时原样输出
public struct JCURLTransformer: JCValueTransformer {
    public let prefix: String?

    public init(prefix: String? = nil) {
        self.prefix = prefix
    }

    public func transformFromJSON(_ value: JCAny) -> Any? {
        guard let s = value.stringValue, !s.isEmpty else { return nil }
        if let prefix, !s.hasPrefix(prefix) {
            return URL(string: prefix + s)
        }
        return URL(string: s)
    }

    public func transformToJSON(_ value: Any) -> JCAny? {
        guard let u = value as? URL else { return nil }
        return JCAny(u.absoluteString)
    }
    
}

/// Data <-> base64 字符串
public struct JCDataTransformer: JCValueTransformer {
    public init() {}

    public func transformFromJSON(_ value: JCAny) -> Any? {
        guard let s = value.stringValue else { return nil }
        return Data(base64Encoded: s)
    }

    public func transformToJSON(_ value: Any) -> JCAny? {
        guard let d = value as? Data else { return nil }
        return JCAny(d.base64EncodedString())
    }
}

/// 自定义闭包对（转换器写成 struct 太啰嗦时用）
public struct JCClosureTransformer<From, To>: JCValueTransformer, @unchecked Sendable {
    private let fromJSON: @Sendable (JCAny) -> From?
    private let toJSON: @Sendable (From) -> JCAny?

    public init(fromJSON: @escaping @Sendable (JCAny) -> From?,
                toJSON: @escaping @Sendable (From) -> JCAny?) {
        self.fromJSON = fromJSON
        self.toJSON = toJSON
    }

    public func transformFromJSON(_ value: JCAny) -> Any? {
        fromJSON(value)
    }
    
    public func transformToJSON(_ value: Any) -> JCAny? {
        guard let v = value as? From else { return nil }
        return toJSON(v)
    }
}
