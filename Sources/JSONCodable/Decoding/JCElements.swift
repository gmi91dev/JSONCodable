//
//  JCElements.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 集合与字典的容错：找出解不出来的内容，而不是悄悄跳过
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

// MARK: - 结果与原因

/// 集合 / 字典解码的结果
enum JCDecodeOutcome<Value> {

    /// 解出来了
    case success(value: Value, type: FieldReport.HandlingType, detail: String?)

    /// 没解出来
    case failure(JCDecodeFailure)
}

/// 集合 / 字典没解出来的原因
enum JCDecodeFailure {

    /// 解不出来（key 缺失 / 值为 null / 类型不对）
    case notDecoded

    /// 有内容解不出来 —— 集合的元素或字典的条目
    ///
    /// - detail: 具体是哪些、为什么
    case invalidItems(detail: String)
}

/// 解码错误里的 codingPath
func jcErrorCodingPath(_ error: Error) -> [CodingKey] {
    guard let e = error as? DecodingError else { return [] }
    switch e {
    case .typeMismatch(_, let ctx), .valueNotFound(_, let ctx), .keyNotFound(_, let ctx), .dataCorrupted(let ctx):
        return ctx.codingPath
    @unknown default:
        return []
    }
}

/// 错误里比元素自身更深的路径 —— 内层是哪个元素、哪个 key
///
/// 例：`{"map": {"a": [1, "x"]}}` -> `["a"]` 是外层 key，`第 2 个元素` 是内层位置。
func jcInnerPath(_ error: Error, after base: [CodingKey]) -> [String] {
    let path = jcErrorCodingPath(error)
    guard path.count > base.count else { return [] }
    return path.dropFirst(base.count).map { key in
        if let index = key.intValue { return "第 \(index + 1) 个元素" }
        return "key \(key.stringValue)"
    }
}

/// 把解码错误转成一句人话
func jcErrorReason(_ error: Error) -> String {
    guard let e = error as? DecodingError else { return "解不出来" }
    switch e {
    case .typeMismatch(let type, _):
        return "类型不对，期望 \(type)"
    case .valueNotFound(let type, _):
        return "值为 null，期望 \(type)"
    case .keyNotFound(let key, _):
        return "缺 key \"\(key.stringValue)\""
    case .dataCorrupted(let ctx):
        return "数据不对：\(ctx.debugDescription)"
    @unknown default:
        return "解不出来"
    }
}

// MARK: - 集合：找出解不出来的元素
extension KeyedDecodingContainer {

    /// 集合解码：快路径 -> 逐元素查错 -> 转换
    ///
    /// - Parameters:
    ///   - type: 集合类型
    ///   - key: 目标 key
    ///   - coercion: 转换方式（`.none` = 不转换）
    /// - Returns: 解出来的值 + 处理方式；解不出来时带原因
    func jcDecodeArrayValue<Element: Decodable>(_ type: [Element].Type, forKey key: Key, coercion: JCCoercion?) -> JCDecodeOutcome<[Element]> {
        // 快路径
        let mark = JCDecodeScope.recordCount
        if let v = try? decodeIfPresent([Element].self, forKey: key) {
            return .success(value: v, type: .origin, detail: nil)
        }
        // 快路径整组解失败时，它可能已经解出了一部分元素并记了下来 —— 那些记录不算数
        JCDecodeScope.rollbackRecords(to: mark)

        // 逐元素查错：找出解不出来的元素
        //
        // 这里只查错、不取值 —— 有内容解不出来就是有问题，不该悄悄丢掉一部分。
        let detail = jcInspectElements([Element].self, forKey: key)

        // 转换：字符串化 JSON 二次解析 / 规则转换
        if let rule = coercion {
            if rule.allowsStringified, let c = jcDecodeStringified([Element].self, forKey: key) {
                return .success(value: c.value, type: .coerced(from: c.sourceTypeName), detail: nil)
            }
            if case .value(let raw) = jcProbe(key), let v = rule.coerced(raw, to: [Element].self) as? [Element] {
                return .success(value: v, type: .coerced(from: raw.typeName), detail: nil)
            }
        }

        if let detail {
            return .failure(.invalidItems(detail: detail))
        }
        return .failure(.notDecoded)
    }

    /// 逐个解集合元素：找出解不出来的元素
    ///
    /// - Returns: 有元素解不出来时返回原因描述；值不是数组、全部解得出来时返回 `nil`
    func jcInspectElements<Element: Decodable>(_ type: [Element].Type, forKey key: Key) -> String? {
        let mark = JCDecodeScope.recordCount
        defer { JCDecodeScope.rollbackRecords(to: mark) }

        guard let sub = try? superDecoder(forKey: key) else { return nil }
        guard var unkeyed = try? sub.unkeyedContainer() else { return nil }

        var problems: [String] = []
        var index = 0
        while !unkeyed.isAtEnd {
            // `superDecoder()` 会把当前位置推到下一个元素 —— 取不到就停
            guard let elementDecoder = try? unkeyed.superDecoder() else { break }
            do {
                _ = try Element(from: elementDecoder)
            } catch {
                let path = ["第 \(index + 1) 个元素"] + jcInnerPath(error, after: elementDecoder.codingPath)
                problems.append(path.joined(separator: " → ") + "：\(jcErrorReason(error))")
            }
            index += 1
        }
        return problems.isEmpty ? nil : problems.joined(separator: "\n")
    }
}

// MARK: - 字典：找出解不出来的条目
extension KeyedDecodingContainer {

    /// 字典解码：快路径 -> 逐项查错 -> 转换
    ///
    /// - Parameters:
    ///   - type: 字典类型（key 与 value 类型）
    ///   - key: 目标 key
    ///   - coercion: 转换方式（`.none` = 不转换）
    ///   - keyConverter: JSON 里的字符串 key -> 目标 key 类型；转不了返回 `nil`（该条目有问题）
    /// - Returns: 解出来的值 + 处理方式；解不出来时带原因
    func jcDecodeDictionaryValue<DictKey: Hashable & Decodable, Value: Decodable>(
        _ type: [DictKey: Value].Type,
        forKey key: Key,
        coercion: JCCoercion?,
        keyConverter: (String) -> DictKey?
    ) -> JCDecodeOutcome<[DictKey: Value]> {
        // 快路径
        let mark = JCDecodeScope.recordCount
        if let v = try? decodeIfPresent(type, forKey: key) {
            return .success(value: v, type: .origin, detail: nil)
        }
        // 快路径整组解失败时，它可能已经解出了一部分条目并记了下来 —— 那些记录不算数
        JCDecodeScope.rollbackRecords(to: mark)

        // 逐项查错：找出解不出来的条目
        let detail = jcInspectEntries(type, forKey: key, keyConverter: keyConverter)

        // 转换：字符串化 JSON 二次解析 / 规则转换
        if let rule = coercion {
            if rule.allowsStringified, let c = jcDecodeStringified(type, forKey: key) {
                return .success(value: c.value, type: .coerced(from: c.sourceTypeName), detail: nil)
            }
            if case .value(let raw) = jcProbe(key), let v = rule.coerced(raw, to: type) as? [DictKey: Value] {
                return .success(value: v, type: .coerced(from: raw.typeName), detail: nil)
            }
        }

        if let detail {
            return .failure(.invalidItems(detail: detail))
        }
        return .failure(.notDecoded)
    }

    /// 逐个解字典条目：找出解不出来的条目
    ///
    /// - Parameters:
    ///   - type: 字典类型（只为拿到 key 与 value 类型）
    ///   - key: 目标 key
    ///   - keyConverter: JSON 里的字符串 key -> 目标 key 类型；转不了返回 `nil`（该条目有问题）
    /// - Returns: 有条目解不出来时返回原因描述；值不是对象、全部解得出来时返回 `nil`
    func jcInspectEntries<DictKey: Hashable, Value: Decodable>(
        _ type: [DictKey: Value].Type,
        forKey key: Key,
        keyConverter: (String) -> DictKey?
    ) -> String? {
        let mark = JCDecodeScope.recordCount
        defer { JCDecodeScope.rollbackRecords(to: mark) }

        guard let sub = try? superDecoder(forKey: key) else { return nil }
        guard let container = try? sub.container(keyedBy: JCDynamicKey.self) else { return nil }

        var problems: [String] = []
        for k in container.allKeys {
            // key 转不成目标类型 -> 这一项有问题
            guard let targetKey = keyConverter(k.stringValue) else {
                problems.append("key \"\(k.stringValue)\"：转不成 \(DictKey.self)")
                continue
            }
            guard let valueDecoder = try? container.superDecoder(forKey: k) else { continue }
            do {
                _ = try Value(from: valueDecoder)
            } catch {
                let path = ["key \(targetKey)"] + jcInnerPath(error, after: valueDecoder.codingPath)
                problems.append(path.joined(separator: " → ") + "：\(jcErrorReason(error))")
            }
        }
        return problems.isEmpty ? nil : problems.joined(separator: "\n")
    }
}
