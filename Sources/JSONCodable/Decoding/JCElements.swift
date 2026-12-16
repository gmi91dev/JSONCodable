//
//  JCElements.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 集合元素的逐个解码
// ============================================================================

import Foundation

// MARK: - 字符串化 JSON（受规则控制）

extension KeyedDecodingContainer {

    /// 规则允许时，尝试把值当「字符串化的 JSON」再解一次
    func jcDecodeStringifiedIfAllowed<T: Decodable>(_ type: T.Type, forKey key: Key, coercion: JCCoercion?) -> JCStringCoercion<T>? {
        guard let rule = coercion, rule.allowsStringified else { return nil }
        return jcDecodeStringified(type, forKey: key)
    }
}

// MARK: - 逐个解集合元素
extension KeyedDecodingContainer {

    /// 集合解码：快路径 -> 逐元素解 -> 转换
    ///
    /// - Parameters:
    ///   - type: 集合类型
    ///   - key: 目标 key
    ///   - coercion: 转换方式（`.none` = 不转换）
    /// - Returns: 解出来的值 + 处理方式（报告用）；全都解不出来时返回 `nil`
    func jcDecodeArrayValue<Element: Decodable>(_ type: [Element].Type, forKey key: Key, coercion: JCCoercion?) -> (value: [Element], type: FieldReport.HandlingType)? {
        // 快路径
        if let v = try? decodeIfPresent([Element].self, forKey: key) {
            return (v, .origin)
        }
        // 逐个解：坏的跳过
        if let v = jcDecodeElements([Element].self, forKey: key) {
            return (v, .coerced(from: "Array"))
        }
        // 转换：字符串化 JSON 二次解析 / 规则转换
        if let rule = coercion {
            if rule.allowsStringified, let c = jcDecodeStringified([Element].self, forKey: key) {
                return (c.value, .coerced(from: c.sourceTypeName))
            }
            if case .value(let raw) = jcProbe(key), let v = rule.coerced(raw, to: [Element].self) as? [Element] {
                return (v, .coerced(from: raw.typeName))
            }
        }
        return nil
    }

    /// 逐个解集合元素：单个元素解不出来时跳过它，不让整组报废
    ///
    /// - Parameters:
    ///   - type: 集合类型（只为拿到元素类型）
    ///   - key: 目标 key
    /// - Returns: 解出来的元素；key 不存在、值不是数组、或一个都没解出来时返回 `nil`
    func jcDecodeElements<Element: Decodable>(_ type: [Element].Type, forKey key: Key) -> [Element]? {
        guard let sub = try? superDecoder(forKey: key) else { return nil }
        guard var unkeyed = try? sub.unkeyedContainer() else { return nil }

        var out: [Element] = []
        var count = 0
        while !unkeyed.isAtEnd {
            // `superDecoder()` 会把当前位置推到下一个元素 —— 取不到就停
            guard let elementDecoder = try? unkeyed.superDecoder() else { break }
            count += 1
            if let element = try? Element(from: elementDecoder) {
                out.append(element)
            }
            // 解不出来 -> 跳过这个元素（整组不报废）
        }
        // 数组非空却一个都没解出来 -> 交给上层走默认值兜底
        if out.isEmpty && count > 0 { return nil }
        return out
    }
}

// MARK: - 字典：逐项解
extension KeyedDecodingContainer {

    /// 字典解码：快路径 -> 逐项解 -> 转换
    ///
    /// - Returns: 解出来的值 + 处理方式；全都解不出来时返回 `nil`
    func jcDecodeDictionaryValue<Value: Decodable>(_ type: [String: Value].Type, forKey key: Key, coercion: JCCoercion?) -> (value: [String: Value], type: FieldReport.HandlingType)? {
        // 快路径
        if let v = try? decodeIfPresent([String: Value].self, forKey: key) {
            return (v, .origin)
        }
        // 逐项解：坏的值跳过
        if let v = jcDecodeEntries([String: Value].self, forKey: key) {
            return (v, .coerced(from: "Object"))
        }
        // 转换：字符串化 JSON 二次解析 / 规则转换
        if let rule = coercion {
            if rule.allowsStringified, let c = jcDecodeStringified([String: Value].self, forKey: key) {
                return (c.value, .coerced(from: c.sourceTypeName))
            }
            if case .value(let raw) = jcProbe(key), let v = rule.coerced(raw, to: [String: Value].self) as? [String: Value] {
                return (v, .coerced(from: raw.typeName))
            }
        }
        return nil
    }

    /// 逐个解字典条目：单个值解不出来时跳过它
    ///
    /// - Returns: 解出来的字典；key 不存在、值不是对象、或一个都没解出来时返回 `nil`
    func jcDecodeEntries<Value: Decodable>(_ type: [String: Value].Type, forKey key: Key) -> [String: Value]? {
        guard let sub = try? superDecoder(forKey: key) else { return nil }
        guard let container = try? sub.container(keyedBy: JCDynamicKey.self) else { return nil }

        var out: [String: Value] = [:]
        var count = 0
        for k in container.allKeys {
            guard let valueDecoder = try? container.superDecoder(forKey: k) else { continue }
            count += 1
            if let v = try? Value(from: valueDecoder) {
                out[k.stringValue] = v
            }
            // 解不出来 -> 跳过这一项
        }
        // 非空对象却一个都没解出来 -> 交给上层走默认值兜底
        if out.isEmpty && count > 0 { return nil }
        return out
    }
}
