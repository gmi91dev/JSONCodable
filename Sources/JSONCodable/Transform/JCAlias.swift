//
//  JCAlias.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 处理字段别名
//
// 语义：`CodingKeys` 管「标准名」，别名管「后端历史遗留的其它 key」。
//       解码时先试标准名，取不到依次试别名（首个非 null 命中）；
//       编码永远写标准名 → 天然对称。
//
// ⚠️ 实现要点（踩过的坑）：
//   `KeyedDecodingContainer.superDecoder()`（不带参数）返回的是**父层级**的
//   Decoder，拿不到当前层级 —— 必须用传进来的 `Decoder` 再建一个动态容器。
// ============================================================================

import Foundation

extension Decoder {

    /// 当前层级的动态 key 视图
    fileprivate func jcDynamic() -> KeyedDecodingContainer<JCDynamicKey>? {
        try? container(keyedBy: JCDynamicKey.self)
    }

    /// 逐个别名尝试，返回**第一个非 null 命中**
    ///
    /// - 支持 `"a.b.c"` 嵌套路径：逐层 `superDecoder(forKey:)` 下钻
    /// - 下钻逻辑只此一份，`jcFirstAliasRaw` 与泛型版本都走这里
    fileprivate func jcFirstAlias<T>(
        _ aliases: [String],
        _ body: (KeyedDecodingContainer<JCDynamicKey>, JCDynamicKey) throws -> T?
    ) -> T? {
        guard !aliases.isEmpty, let root = jcDynamic() else { return nil }

        for alias in aliases {
            let parts = alias.split(separator: ".").map(String.init)
            guard !parts.isEmpty else { continue }

            var current: KeyedDecodingContainer<JCDynamicKey>? = root
            var reached = true

            for part in parts.dropLast() {
                guard let c = current,
                      let k = JCDynamicKey(stringValue: part),
                      let sub = try? c.superDecoder(forKey: k),
                      let next = try? sub.container(keyedBy: JCDynamicKey.self) else {
                    reached = false
                    break
                }
                current = next
            }

            guard reached, let c = current, let last = parts.last,
                  let k = JCDynamicKey(stringValue: last) else { continue }

            // 值是 null 时 decodeIfPresent 返回 nil -> 继续试下一个别名
            if let v = try? body(c, k) { return v }
        }
        return nil
    }

    /// 第一个非 null 别名的原始值
    fileprivate func jcFirstAliasRaw(_ aliases: [String]) -> JCValue? {
        jcFirstAlias(aliases) { c, k in
            (try? c.decodeIfPresent(JCAny.self, forKey: k))?.storage
        }
    }
    
}

// MARK: - 类型特化的别名入口（宏生成的代码调用）
extension Decoder {

    public func jcDecodeAliasInt(aliases: [String]) -> Int? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return JCCoerce.toInt(raw)
    }

    /// 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    ///
    /// 越界视为类型不符（返回 nil），不截断。
    public func jcDecodeAliasInteger<T: BinaryInteger>(aliases: [String]) -> T? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        guard let v = JCCoerce.toInt(raw) else { return nil }
        return T(exactly: v)
    }

    public func jcDecodeAliasDouble(aliases: [String]) -> Double? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return JCCoerce.toDouble(raw)
    }

    public func jcDecodeAliasFloat(aliases: [String]) -> Float? {
        jcDecodeAliasDouble(aliases: aliases).map(Float.init)
    }

    public func jcDecodeAliasBool(aliases: [String]) -> Bool? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return JCCoerce.toBool(raw)
    }

    public func jcDecodeAliasString(aliases: [String]) -> String? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return JCCoerce.toString(raw)
    }

    public func jcDecodeAliasAny(aliases: [String]) -> JCAny? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return JCAny(raw)
    }

    public func jcDecodeAliasAnyObject(aliases: [String]) -> [String: JCAny]? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        let o = raw.unwrapped.asObject
        return o.isEmpty ? nil : o.mapValues(JCAny.init)
    }

    public func jcDecodeAliasAnyArray(aliases: [String]) -> [JCAny]? {
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        let a = raw.unwrapped.asArray
        return a.isEmpty ? nil : a.map(JCAny.init)
    }

    /// 泛型（模型 / 集合 / 枚举等）
    public func jcDecodeAlias<T: Decodable>(_ type: T.Type, aliases: [String]) -> T? {
        jcFirstAlias(aliases) { c, k in
            try? c.decodeIfPresent(type, forKey: k)
        }
    }
}
