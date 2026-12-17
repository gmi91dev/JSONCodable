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
        // 上一次残留的命中 key 先清掉
        JCDecodeScope.setPendingAliasKey(nil)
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
            if let v = try? body(c, k) {
                // 记下命中的是哪个别名 —— 报告路径用它，不用标准 key
                JCDecodeScope.setPendingAliasKey(alias)
                return v
            }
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

    /// 别名值里装着字符串化的 JSON 时，再解一次
    private func jcAliasStringified<T: Decodable>(_ type: T.Type, aliases: [String]) -> T? {
        jcFirstAlias(aliases) { c, k in
            guard let sub = try? c.superDecoder(forKey: k) else { return nil }
            return sub.jcDecodeStringified(type)?.value
        }
    }

    public func jcDecodeAliasInt(aliases: [String], coercion: JCCoercion? = nil) -> Int? {
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(Int.self, forKey: k) }) { return v }
        if coercion?.allowsStringified == true, let v = jcAliasStringified(Int.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return jcCoercedValue(coercion, raw, to: Int.self) as? Int
    }

    /// 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    ///
    /// 越界视为类型不符（返回 nil），不截断。
    public func jcDecodeAliasInteger<T: BinaryInteger>(aliases: [String], coercion: JCCoercion? = nil) -> T? {
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(Int.self, forKey: k) }), let t = T(exactly: v) { return t }
        if coercion?.allowsStringified == true, let i: Int = jcAliasStringified(Int.self, aliases: aliases), let t = T(exactly: i) { return t }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        guard let i = jcCoercedValue(coercion, raw, to: Int.self) as? Int else { return nil }
        return T(exactly: i)
    }

    public func jcDecodeAliasDouble(aliases: [String], coercion: JCCoercion? = nil) -> Double? {
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(Double.self, forKey: k) }) { return v }
        if coercion?.allowsStringified == true, let v = jcAliasStringified(Double.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return jcCoercedValue(coercion, raw, to: Double.self) as? Double
    }

    public func jcDecodeAliasFloat(aliases: [String], coercion: JCCoercion? = nil) -> Float? {
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(Float.self, forKey: k) }) { return v }
        if coercion?.allowsStringified == true, let v = jcAliasStringified(Float.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return jcCoercedValue(coercion, raw, to: Float.self) as? Float
    }

    public func jcDecodeAliasBool(aliases: [String], coercion: JCCoercion? = nil) -> Bool? {
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(Bool.self, forKey: k) }) { return v }
        if coercion?.allowsStringified == true, let v = jcAliasStringified(Bool.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return jcCoercedValue(coercion, raw, to: Bool.self) as? Bool
    }

    public func jcDecodeAliasString(aliases: [String], coercion: JCCoercion? = nil) -> String? {
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(String.self, forKey: k) }) { return v }
        if coercion?.allowsStringified == true, let v = jcAliasStringified(String.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        return jcCoercedValue(coercion, raw, to: String.self) as? String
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
    /// 命中后按 `coercion` 决定要不要转换：内置规则是字符串化 JSON 二次解析，
    /// 自定义规则由用户给。
    @_disfavoredOverload
    public func jcDecodeAlias<T: Decodable>(_ type: T.Type, aliases: [String], coercion: JCCoercion? = nil) -> T? {
        jcFirstAlias(aliases) { c, k in
            let mark = JCDecodeScope.recordCount
            if let v = try? c.decodeIfPresent(type, forKey: k) { return v }
            // 解失败时它可能已经记下了一部分字段 —— 那些记录不算数
            JCDecodeScope.rollbackRecords(to: mark)
            guard let rule = coercion else { return nil }
            if rule.allowsStringified {
                guard let sub = try? c.superDecoder(forKey: k) else { return nil }
                if let v = sub.jcDecodeStringified(type)?.value { return v }
            }
            guard let raw = try? c.decodeIfPresent(JCAny.self, forKey: k) else { return nil }
            return rule.coerced(raw.storage, to: type) as? T
        }
    }

    /// 集合特化：元素为任意 Decodable 类型的数组
    public func jcDecodeAlias<Element: Decodable>(_ type: [Element].Type, aliases: [String], coercion: JCCoercion? = nil) -> [Element]? {
        jcAliasOutcome(type, aliases: aliases) { c, k in
            c.jcDecodeArrayValue([Element].self, forKey: k, coercion: coercion)
        }
    }

    /// 集合特化：可选数组（`[Element]?`）
    public func jcDecodeAlias<Element: Decodable>(_ type: Optional<[Element]>.Type, aliases: [String], coercion: JCCoercion? = nil) -> [Element]? {
        jcAliasOutcome([Element].self, aliases: aliases) { c, k in
            c.jcDecodeArrayValue([Element].self, forKey: k, coercion: coercion)
        }
    }

    /// 字典特化：值为任意 Decodable 类型
    public func jcDecodeAlias<Value: Decodable>(_ type: [String: Value].Type, aliases: [String], coercion: JCCoercion? = nil) -> [String: Value]? {
        jcAliasOutcome(type, aliases: aliases) { c, k in
            c.jcDecodeDictionaryValue([String: Value].self, forKey: k, coercion: coercion, keyConverter: { $0 })
        }
    }

    /// 字典特化：可选字典（`[String: Value]?`）
    public func jcDecodeAlias<Value: Decodable>(_ type: Optional<[String: Value]>.Type, aliases: [String], coercion: JCCoercion? = nil) -> [String: Value]? {
        jcAliasOutcome([String: Value].self, aliases: aliases) { c, k in
            c.jcDecodeDictionaryValue([String: Value].self, forKey: k, coercion: coercion, keyConverter: { $0 })
        }
    }

    /// 字典特化：key 是 Int
    public func jcDecodeAlias<Value: Decodable>(_ type: [Int: Value].Type, aliases: [String], coercion: JCCoercion? = nil) -> [Int: Value]? {
        jcAliasOutcome(type, aliases: aliases) { c, k in
            c.jcDecodeDictionaryValue([Int: Value].self, forKey: k, coercion: coercion, keyConverter: { Int($0) })
        }
    }

    /// 字典特化：可选字典，key 是 Int
    public func jcDecodeAlias<Value: Decodable>(_ type: Optional<[Int: Value]>.Type, aliases: [String], coercion: JCCoercion? = nil) -> [Int: Value]? {
        jcAliasOutcome([Int: Value].self, aliases: aliases) { c, k in
            c.jcDecodeDictionaryValue([Int: Value].self, forKey: k, coercion: coercion, keyConverter: { Int($0) })
        }
    }

    /// 别名路径的集合 / 字典解码
    ///
    /// - Parameters:
    ///   - type: 目标类型
    ///   - aliases: 候选 key
    ///   - decode: 用候选 key 解一次
    /// - Returns: 解出来的值；内容有问题时返回 `nil`，原因挂在明细里（属性级记录时取走）
    private func jcAliasOutcome<T>(
        _ type: T.Type,
        aliases: [String],
        decode: (KeyedDecodingContainer<JCDynamicKey>, JCDynamicKey) -> JCDecodeOutcome<T>
    ) -> T? {
        var invalidDetail: String?
        let result = jcFirstAlias(aliases) { c, k in
            switch decode(c, k) {
            case .success(let value, _, _):
                invalidDetail = nil
                return value
            case .failure(.invalidItems(let detail)):
                // 别名命中了，但内容有问题 —— 记下原因，属性级记录时用
                invalidDetail = detail
                return nil
            case .failure(.notDecoded):
                return nil
            }
        }
        JCDecodeScope.setPendingDetail(invalidDetail)
        return result
    }

    /// 枚举特化：可选枚举（`E?`）
    public func jcDecodeAlias<T>(_ type: Optional<T>.Type, aliases: [String], coercion: JCCoercion? = nil) -> T?
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(T.self, forKey: k) }) {
            return v
        }
        guard let rule = coercion else { return nil }
        if rule.allowsStringified, let v: T = jcAliasStringified(T.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        guard let rv = rule.coerced(raw, to: T.RawValue.self) as? T.RawValue else { return nil }
        return T(rawValue: rv)
    }

    /// 别名 + 格式：先按格式转换，转不了再退回标准解码
    public func jcDecodeAliasFormatted<T: Decodable>(_ type: T.Type, format: JCFormat, aliases: [String]) -> T? {
        jcFirstAlias(aliases) { c, k in
            guard let raw = try? c.decodeIfPresent(JCAny.self, forKey: k) else { return nil }
            if let v = format.transformFromJSON(raw) as? T { return v }
            return try? c.decodeIfPresent(type, forKey: k)
        }
    }

    /// 枚举 / `RawRepresentable` 版本：别名命中后按规则把原始值转成 RawValue 再重建
    public func jcDecodeAlias<T>(_ type: T.Type, aliases: [String], coercion: JCCoercion? = nil) -> T?
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        // ① 原始值类型匹配 -> 直接解
        if let v = jcFirstAlias(aliases, { c, k in try? c.decodeIfPresent(type, forKey: k) }) {
            return v
        }

        // ② 类型不匹配 -> 按规则转
        guard let rule = coercion else { return nil }
        if rule.allowsStringified, let v: T = jcAliasStringified(T.self, aliases: aliases) { return v }
        guard let raw = jcFirstAliasRaw(aliases) else { return nil }
        guard let rv = rule.coerced(raw, to: T.RawValue.self) as? T.RawValue else { return nil }
        return T(rawValue: rv)
    }
}
