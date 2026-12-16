//
//  JCAlias.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 字段别名（@JCAlias）
// ============================================================================

import Foundation

extension Decoder {

    /// 当前层级的动态 key 视图
    fileprivate func jcDynamic() -> KeyedDecodingContainer<JCDynamicKey>? {
        try? container(keyedBy: JCDynamicKey.self)
    }

    /// 逐个别名尝试，返回**第一个非 null 命中**
    ///
    /// - 支持 `"a.b.c"` 嵌套路径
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

    /// 泛型（模型 / 集合等）
    ///
    /// 与标量别名一样，命中后也做**形变强转**：
    /// 目标是对象、实际是数组时取第一个对象元素；值是字符串化的 JSON 时二次解析。
    public func jcDecodeAlias<T: Decodable>(_ type: T.Type, aliases: [String]) -> T? {
        jcFirstAlias(aliases) { c, k in
            if let v = try? c.decodeIfPresent(type, forKey: k) { return v }
            // 形状不符 -> 强转
            guard let sub = try? c.superDecoder(forKey: k) else { return nil }
            return sub.jcDecodeStringified(type)?.value
        }
    }

    /// 集合特化：元素为任意 Decodable 类型的数组
    public func jcDecodeAlias<Element: Decodable>(_ type: [Element].Type, aliases: [String]) -> [Element]? {
        jcFirstAlias(aliases) { c, k in
            c.jcDecodeArrayValue([Element].self, forKey: k, coerce: { $0.jcDecodeCoercedElement(Element.self) })?.value
        }
    }

    /// 集合特化：元素为枚举（`RawRepresentable`）的数组
    public func jcDecodeAlias<Element: RawRepresentable & Decodable>(_ type: [Element].Type, aliases: [String]) -> [Element]? where Element.RawValue: Codable {
        jcFirstAlias(aliases) { c, k in
            let coerce: (Decoder) -> Element? = { $0.jcDecodeCoercedEnumElement(Element.self) }
            return c.jcDecodeArrayValue([Element].self, forKey: k, coerce: coerce)?.value
        }
    }

    /// 枚举 / `RawRepresentable` 版本：别名命中后也做原始值强转
    public func jcDecodeAlias<T>(_ type: T.Type, aliases: [String]) -> T?
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        // ① 原始值类型匹配 -> 直接解
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(type, forKey: k) }) {
            return v
        }

        // ② 类型不匹配 -> 拿到原始 JSON 值，按 RawValue 的类型重建
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }

        // 原始值是 String
        if T.RawValue.self == String.self,
           let s = JCCoerce.toString(raw),
           let rv = s as? T.RawValue,
           let v = T(rawValue: rv) {
            return v
        }

        // 原始值是 Int
        if T.RawValue.self == Int.self,
           let i = JCCoerce.toInt(raw),
           let rv = i as? T.RawValue,
           let v = T(rawValue: rv) {
            return v
        }

        // ③ 非法原始值 -> nil（调用方用属性默认值兜底）
        return nil
    }
}
