//
//  JCDecode.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 宏生成的代码调用的解码入口
// ============================================================================

import Foundation

/// 探测一个 key 的原始 JSON 值，用于区分「没有这个 key」和「值是 null」
enum JCProbe {
    case missing
    case null
    case value(JCValue)
}

// MARK: - 类型特化（热路径）
extension KeyedDecodingContainer {

    public func jcDecodeInt(forKey key: Key, default def: @autoclosure () -> Int, alias: (() -> Int?)? = nil, coercion: JCCoercion? = nil) -> Int {
        if let v = try? decodeIfPresent(Int.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Int.self) as? Int {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Int.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }

    public func jcDecodeDouble(forKey key: Key, default def: @autoclosure () -> Double, alias: (() -> Double?)? = nil, coercion: JCCoercion? = nil) -> Double {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Double.self) as? Double {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Double.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }

    public func jcDecodeFloat(forKey key: Key, default def: @autoclosure () -> Float, alias: (() -> Float?)? = nil, coercion: JCCoercion? = nil) -> Float {
        if let v = try? decodeIfPresent(Float.self, forKey: key), v.isFinite {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Float.self) as? Float {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Float.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }

    public func jcDecodeBool(forKey key: Key, default def: @autoclosure () -> Bool, alias: (() -> Bool?)? = nil, coercion: JCCoercion? = nil) -> Bool {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Bool.self) as? Bool {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Bool.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }

    public func jcDecodeString(forKey key: Key, default def: @autoclosure () -> String, alias: (() -> String?)? = nil, coercion: JCCoercion? = nil) -> String {
        if let v = try? decodeIfPresent(String.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: String.self) as? String {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(String.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }

    /// 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    ///
    /// 走 `Int` 快路径再精确转换：**越界视为类型不符**（用默认值兜底），不截断。
    public func jcDecodeInteger<T: BinaryInteger>(forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) -> T {
        if let v = try? decodeIfPresent(Int.self, forKey: key), let t = T(exactly: v) {
            jcRecord(propertyName: key.stringValue, value: t, type: .origin)
            return t
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe {
            if let i = jcCoercedValue(coercion, raw, to: Int.self) as? Int, let t = T(exactly: i) {
                jcRecord(propertyName: key.stringValue, value: t, type: .coerced(from: raw.typeName))
                return t
            }
        }
        if let c = jcDecodeStringifiedIfAllowed(Int.self, forKey: key, coercion: coercion),
           let t = T(exactly: c.value) {
            jcRecord(propertyName: key.stringValue, value: t, type: .coerced(from: c.sourceTypeName))
            return t
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }
}

// MARK: - 解析JCAny
extension KeyedDecodingContainer {

    public func jcDecodeAny(forKey key: Key, default def: @autoclosure () -> JCAny, alias: (() -> JCAny?)? = nil) -> JCAny {
        if let v = try? decodeIfPresent(JCAny.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        let probe = jcProbe(key)
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }

    public func jcDecodeAnyObject(forKey key: Key, default def: @autoclosure () -> [String: JCAny], alias: (() -> [String: JCAny]?)? = nil) -> [String: JCAny] {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            let v = def()
            let probe = jcProbe(key)
            jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
            return v
        }
        let unwrapped = raw.storage.unwrapped
        // 严格匹配：值必须是对象
        guard unwrapped.isObjectLike else {
            if let alias, let v = alias() {
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            let v = def()
            jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch), detail: jcRawDetail(.value(raw.storage)))
            return v
        }
        let o = unwrapped.asObject
        let result = o.isEmpty ? def() : o.mapValues(JCAny.init)
        jcRecord(propertyName: key.stringValue, value: result, type: .origin)
        return result
    }

    public func jcDecodeAnyArray(forKey key: Key, default def: @autoclosure () -> [JCAny], alias: (() -> [JCAny]?)? = nil) -> [JCAny] {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            let v = def()
            let probe = jcProbe(key)
            jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
            return v
        }
        let unwrapped = raw.storage.unwrapped
        // 严格匹配：值必须是数组
        guard unwrapped.isArrayLike else {
            if let alias, let v = alias() {
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            let v = def()
            jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch), detail: jcRawDetail(.value(raw.storage)))
            return v
        }
        let a = unwrapped.asArray
        let result = a.isEmpty ? def() : a.map(JCAny.init)
        jcRecord(propertyName: key.stringValue, value: result, type: .origin)
        return result
    }
}

// MARK: - 带 @JCFormat
extension KeyedDecodingContainer {

    public func jcDecodeFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, format: JCFormat, alias: (() -> T?)? = nil) -> T {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            let v = def()
            let probe = jcProbe(key)
            jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
            return v
        }

        if let v = format.transformFromJSON(raw) as? T {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 格式处理不了 -> 退回标准解码
        if let v = try? decodeIfPresent(type, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.storage.typeName))
            return v
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch), detail: jcRawDetail(.value(raw.storage)))
        return v
    }
}

/// 枚举兜底原因：原始值类型对得上、但没有这个 case -> `invalidEnum`，否则 `typeMismatch`
fileprivate func jcEnumFallbackReason<T: RawRepresentable>(_ type: T.Type, raw: JCValue) -> FieldReport.HandlingType.FallbackType {
    let name = raw.typeName
    if T.RawValue.self == String.self, name == "String" { return .invalidEnum }
    if T.RawValue.self == Int.self, name == "Int" { return .invalidEnum }
    if T.RawValue.self == Double.self, name == "Double" { return .invalidEnum }
    if T.RawValue.self == Float.self, name == "Double" { return .invalidEnum }
    return .typeMismatch
}

// MARK: - 统一入口：泛型
extension KeyedDecodingContainer {

    @_disfavoredOverload
    public func jcDecodeValue<T: Decodable>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) -> T {
        let mark = JCDecodeScope.recordCount
        if let v = try? decodeIfPresent(type, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 解失败时它可能已经记下了一部分字段 —— 那些记录不算数
        JCDecodeScope.rollbackRecords(to: mark)
        // 转换：字符串化 JSON 二次解析 / 规则转换
        if let rule = coercion {
            if rule.allowsStringified, let c = jcDecodeStringified(type, forKey: key) {
                jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
                return c.value
            }
            if case .value(let raw) = jcProbe(key), let v = rule.coerced(raw, to: type) as? T {
                jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
                return v
            }
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        let probe = jcProbe(key)
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }
}

// MARK: - 统一入口：集合特化（数组）
extension KeyedDecodingContainer {

    /// 集合特化：元素为任意 Decodable 类型的数组
    public func jcDecodeValue<Element: Decodable>(_ type: [Element].Type, forKey key: Key, default def: @autoclosure () -> [Element], alias: (() -> [Element]?)? = nil, coercion: JCCoercion? = nil) -> [Element] {
        jcFinishCollection(jcDecodeArrayValue([Element].self, forKey: key, coercion: coercion),
                           forKey: key, default: def(), alias: alias)
    }

}

// MARK: - 统一入口：集合特化（可选数组）
extension KeyedDecodingContainer {

    /// 集合特化：可选数组（`[Element]?`）
    public func jcDecodeValue<Element: Decodable>(_ type: Optional<[Element]>.Type, forKey key: Key, default def: @autoclosure () -> [Element]?, alias: (() -> [Element]?)? = nil, coercion: JCCoercion? = nil) -> [Element]? {
        jcFinishOptionalCollection(jcDecodeArrayValue([Element].self, forKey: key, coercion: coercion),
                                   forKey: key, default: def(), alias: alias)
    }

}

// MARK: - 统一入口：字典特化
extension KeyedDecodingContainer {

    /// 字典特化：值为任意 Decodable 类型
    public func jcDecodeValue<Value: Decodable>(_ type: [String: Value].Type, forKey key: Key, default def: @autoclosure () -> [String: Value], alias: (() -> [String: Value]?)? = nil, coercion: JCCoercion? = nil) -> [String: Value] {
        jcFinishCollection(jcDecodeDictionaryValue([String: Value].self, forKey: key, coercion: coercion, keyConverter: { $0 }),
                           forKey: key, default: def(), alias: alias)
    }

}

// MARK: - 统一入口：字典特化（可选字典）
extension KeyedDecodingContainer {

    /// 字典特化：可选字典（`[String: Value]?`）
    public func jcDecodeValue<Value: Decodable>(_ type: Optional<[String: Value]>.Type, forKey key: Key, default def: @autoclosure () -> [String: Value]?, alias: (() -> [String: Value]?)? = nil, coercion: JCCoercion? = nil) -> [String: Value]? {
        jcFinishOptionalCollection(jcDecodeDictionaryValue([String: Value].self, forKey: key, coercion: coercion, keyConverter: { $0 }),
                                   forKey: key, default: def(), alias: alias)
    }
}

// MARK: - 统一入口：RawRepresentable 特化（枚举）
extension KeyedDecodingContainer {

    public func jcDecodeValue<T>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) -> T
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = try? decodeIfPresent(type, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }

        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            let v = def()
            let probe = jcProbe(key)
            jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
            return v
        }

        // 字符串化 JSON
        if let rule = coercion, rule.allowsStringified, let c = jcDecodeStringified(T.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        // 转换：按规则把原始值转成 RawValue，再重建
        if let rule = coercion,
           let rv = rule.coerced(raw.storage, to: T.RawValue.self) as? T.RawValue,
           let v = T(rawValue: rv) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        jcRecord(propertyName: key.stringValue, value: v, type: .fallback(jcEnumFallbackReason(T.self, raw: raw.storage)), detail: jcRawDetail(.value(raw.storage)))
        return v
    }

    /// 枚举特化：可选枚举（`E?`）
    public func jcDecodeValue<T>(_ type: Optional<T>.Type, forKey key: Key, default def: @autoclosure () -> T?, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) -> T?
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = try? decodeIfPresent(T.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 字符串化 JSON
        if let rule = coercion, rule.allowsStringified, let c = jcDecodeStringified(T?.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        // 转换：按规则把原始值转成 RawValue，再重建
        if let rule = coercion,
           let raw = try? decodeIfPresent(JCAny.self, forKey: key),
           let rv = rule.coerced(raw.storage, to: T.RawValue.self) as? T.RawValue,
           let v = T(rawValue: rv) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let alias, let v = alias() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        let v = def()
        let probe = jcProbe(key)
        jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
        return v
    }
}

// MARK: - 必填字段
extension KeyedDecodingContainer {

    /// 必填字段解不到时的错误：**按原因区分**
    ///
    /// - key 不存在 -> `keyNotFound`
    /// - 值为 null -> `valueNotFound`
    /// - 值在但类型不对 -> `typeMismatch`
    fileprivate func jcRequiredError(forKey key: Key, expected: Any.Type) -> DecodingError {
        if !contains(key) {
            return .keyNotFound(key, .init(codingPath: codingPath,
                debugDescription: "Required field \"\(key.stringValue)\" is missing"))
        }
        if (try? decodeNil(forKey: key)) == true {
            return .valueNotFound(expected, .init(codingPath: codingPath,
                debugDescription: "Required field \"\(key.stringValue)\" is null"))
        }
        return .typeMismatch(expected, .init(codingPath: codingPath,
            debugDescription: "Required field \"\(key.stringValue)\" is not \(expected)"))
    }

    public func jcDecodeRequiredInt(forKey key: Key, alias: (() -> Int?)? = nil, coercion: JCCoercion? = nil) throws -> Int {
        if let v = try? decodeIfPresent(Int.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Int.self) as? Int {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Int.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: Int.self)
    }

    public func jcDecodeRequiredString(forKey key: Key, alias: (() -> String?)? = nil, coercion: JCCoercion? = nil) throws -> String {
        if let v = try? decodeIfPresent(String.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: String.self) as? String {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(String.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: String.self)
    }

    public func jcDecodeRequiredDouble(forKey key: Key, alias: (() -> Double?)? = nil, coercion: JCCoercion? = nil) throws -> Double {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Double.self) as? Double {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Double.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: Double.self)
    }

    public func jcDecodeRequiredBool(forKey key: Key, alias: (() -> Bool?)? = nil, coercion: JCCoercion? = nil) throws -> Bool {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = jcCoercedValue(coercion, raw, to: Bool.self) as? Bool {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let c = jcDecodeStringifiedIfAllowed(Bool.self, forKey: key, coercion: coercion) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: Bool.self)
    }

    /// 枚举的必填版本
    public func jcDecodeRequired<T>(_ type: T.Type, forKey key: Key, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) throws -> T
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = try? decodeIfPresent(T.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 字符串化 JSON
        if let rule = coercion, rule.allowsStringified, let c = jcDecodeStringified(T.self, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
            return c.value
        }
        // 转换：按规则把原始值转成 RawValue，再重建
        if let rule = coercion,
           let raw = try? decodeIfPresent(JCAny.self, forKey: key),
           let rv = rule.coerced(raw.storage, to: T.RawValue.self) as? T.RawValue,
           let v = T(rawValue: rv) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .alias)
            return v
        }
        throw jcRequiredError(forKey: key, expected: type)
    }

    /// 泛型必填版本（嵌套模型 / 集合等）
    public func jcDecodeRequired<T: Decodable>(_ type: T.Type, forKey key: Key, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) throws -> T {
        if let v = try? decodeIfPresent(type, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 转换：字符串化 JSON 二次解析 / 规则转换；解不出来再试别名
        if let rule = coercion {
            if rule.allowsStringified, let c = jcDecodeStringified(type, forKey: key) {
                jcRecord(propertyName: key.stringValue, value: c.value, type: .coerced(from: c.sourceTypeName))
                return c.value
            }
            if case .value(let raw) = jcProbe(key), let v = rule.coerced(raw, to: type) as? T {
                jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
                return v
            }
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: type)
    }

    /// 集合特化的必填版本
    public func jcDecodeRequired<Element: Decodable>(_ type: [Element].Type, forKey key: Key, alias: (() -> [Element]?)? = nil, coercion: JCCoercion? = nil) throws -> [Element] {
        try jcFinishRequiredCollection(jcDecodeArrayValue([Element].self, forKey: key, coercion: coercion),
                                       forKey: key, expected: type, alias: alias, empty: [Element]())
    }

    /// 其它整型的必填版本
    public func jcDecodeRequiredInteger<T: BinaryInteger>(forKey key: Key, alias: (() -> T?)? = nil, coercion: JCCoercion? = nil) throws -> T {
        if let v = try? decodeIfPresent(Int.self, forKey: key), let t = T(exactly: v) {
            jcRecord(propertyName: key.stringValue, value: t, type: .origin)
            return t
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe {
            if let i = jcCoercedValue(coercion, raw, to: Int.self) as? Int, let t = T(exactly: i) {
                jcRecord(propertyName: key.stringValue, value: t, type: .coerced(from: raw.typeName))
                return t
            }
        }
        if let c = jcDecodeStringifiedIfAllowed(Int.self, forKey: key, coercion: coercion),
           let t = T(exactly: c.value) {
            jcRecord(propertyName: key.stringValue, value: t, type: .coerced(from: c.sourceTypeName))
            return t
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: T.self)
    }

    /// 带 `@JCFormat` 的必填版本：解不到就抛，不留默认值
    public func jcDecodeRequiredFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, format: JCFormat, alias: (() -> T?)? = nil) throws -> T {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let v = alias?() {
                jcRecord(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            throw jcRequiredError(forKey: key, expected: type)
        }
        if let v = format.transformFromJSON(raw) as? T {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let v = try? decodeIfPresent(type, forKey: key) {
            jcRecord(propertyName: key.stringValue, value: v, type: .coerced(from: raw.storage.typeName))
            return v
        }
        if let v = alias?() {
            jcRecord(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: type)
    }
    /// 字典特化的必填版本
    public func jcDecodeRequired<Value: Decodable>(_ type: [String: Value].Type, forKey key: Key, alias: (() -> [String: Value]?)? = nil, coercion: JCCoercion? = nil) throws -> [String: Value] {
        try jcFinishRequiredCollection(jcDecodeDictionaryValue([String: Value].self, forKey: key, coercion: coercion, keyConverter: { $0 }),
                                       forKey: key, expected: type, alias: alias, empty: [String: Value]())
    }

    /// 字典特化（Int key）的必填版本
    public func jcDecodeRequired<Value: Decodable>(_ type: [Int: Value].Type, forKey key: Key, alias: (() -> [Int: Value]?)? = nil, coercion: JCCoercion? = nil) throws -> [Int: Value] {
        try jcFinishRequiredCollection(jcDecodeDictionaryValue([Int: Value].self, forKey: key, coercion: coercion, keyConverter: { Int($0) }),
                                       forKey: key, expected: type, alias: alias, empty: [Int: Value]())
    }

}

// MARK: - 统一入口：字典特化（Int key）
extension KeyedDecodingContainer {

    /// 字典特化：key 是 Int
    public func jcDecodeValue<Value: Decodable>(_ type: [Int: Value].Type, forKey key: Key, default def: @autoclosure () -> [Int: Value], alias: (() -> [Int: Value]?)? = nil, coercion: JCCoercion? = nil) -> [Int: Value] {
        jcFinishCollection(jcDecodeDictionaryValue([Int: Value].self, forKey: key, coercion: coercion, keyConverter: { Int($0) }),
                           forKey: key, default: def(), alias: alias)
    }

    /// 字典特化：可选字典（`[Int: Value]?`）
    public func jcDecodeValue<Value: Decodable>(_ type: Optional<[Int: Value]>.Type, forKey key: Key, default def: @autoclosure () -> [Int: Value]?, alias: (() -> [Int: Value]?)? = nil, coercion: JCCoercion? = nil) -> [Int: Value]? {
        jcFinishOptionalCollection(jcDecodeDictionaryValue([Int: Value].self, forKey: key, coercion: coercion, keyConverter: { Int($0) }),
                                   forKey: key, default: def(), alias: alias)
    }

}

// MARK: - 集合 / 字典的兜底
extension KeyedDecodingContainer {

    /// 集合 / 字典的兜底
    ///
    /// - Parameters:
    ///   - outcome: 解码结果
    ///   - key: 目标 key
    ///   - def: 默认值（用户选的兜底）
    ///   - alias: 别名兜底
    /// - Returns: 最终的值
    func jcFinishCollection<T>(
        _ outcome: JCDecodeOutcome<T>,
        forKey key: Key,
        default def: @autoclosure () -> T,
        alias: (() -> T?)?
    ) -> T {
        switch outcome {
        case .success(let value, let type, let detail):
            jcRecord(propertyName: key.stringValue, value: value, type: type, detail: detail)
            return value
        case .failure(.invalidItems(let detail)):
            if let alias, let v = alias() {
                _ = JCDecodeScope.takePendingDetail()
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            _ = JCDecodeScope.takePendingDetail()
            let v = def()
            jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.invalidItems), detail: detail)
            return v
        case .failure(.notDecoded):
            if let alias, let v = alias() {
                _ = JCDecodeScope.takePendingDetail()
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            // 别名路径可能挂了明细（别名命中了，但内容有问题）
            if let pending = JCDecodeScope.takePendingDetail() {
                let v = def()
                jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.invalidItems), detail: pending)
                return v
            }
            let v = def()
            let probe = jcProbe(key)
            jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
            return v
        }
    }

    /// 可选集合 / 可选字典的兜底
    ///
    /// - Parameters:
    ///   - outcome: 解码结果
    ///   - key: 目标 key
    ///   - def: 默认值（用户选的兜底；没有就是 nil）
    ///   - alias: 别名兜底
    /// - Returns: 最终的值
    func jcFinishOptionalCollection<T>(
        _ outcome: JCDecodeOutcome<T>,
        forKey key: Key,
        default def: @autoclosure () -> T?,
        alias: (() -> T?)?
    ) -> T? {
        switch outcome {
        case .success(let value, let type, let detail):
            jcRecord(propertyName: key.stringValue, value: value, type: type, detail: detail)
            return value
        case .failure(.invalidItems(let detail)):
            if let alias, let v = alias() {
                _ = JCDecodeScope.takePendingDetail()
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            _ = JCDecodeScope.takePendingDetail()
            let v = def()
            jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.invalidItems), detail: detail)
            return v
        case .failure(.notDecoded):
            if let alias, let v = alias() {
                _ = JCDecodeScope.takePendingDetail()
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            // 别名路径可能挂了明细（别名命中了，但内容有问题）
            if let pending = JCDecodeScope.takePendingDetail() {
                let v = def()
                jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.invalidItems), detail: pending)
                return v
            }
            let v = def()
            let probe = jcProbe(key)
            jcRecord(propertyName: key.stringValue, value: v, type: jcFallbackType(probe), detail: jcRawDetail(probe))
            return v
        }
    }

    /// 集合 / 字典的必填兜底
    ///
    /// - 有内容解不出来 -> 没有默认值就用空值，报告里记下原因
    /// - 字段缺失 / 为 null -> 抛错（必填字段不能没有）
    func jcFinishRequiredCollection<T>(
        _ outcome: JCDecodeOutcome<T>,
        forKey key: Key,
        expected: Any.Type,
        alias: (() -> T?)?,
        empty: @autoclosure () -> T
    ) throws -> T {
        switch outcome {
        case .success(let value, let type, let detail):
            jcRecord(propertyName: key.stringValue, value: value, type: type, detail: detail)
            return value
        case .failure(.invalidItems(let detail)):
            if let alias, let v = alias() {
                _ = JCDecodeScope.takePendingDetail()
                jcRecord(propertyName: key.stringValue, value: v, type: .alias)
                return v
            }
            _ = JCDecodeScope.takePendingDetail()
            let v = empty()
            jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.invalidItems), detail: detail)
            return v
        case .failure(.notDecoded):
            if let v = alias?() {
                _ = JCDecodeScope.takePendingDetail()
                jcRecord(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            if let pending = JCDecodeScope.takePendingDetail() {
                let v = empty()
                jcRecord(propertyName: key.stringValue, value: v, type: .fallback(.invalidItems), detail: pending)
                return v
            }
            throw jcRequiredError(forKey: key, expected: expected)
        }
    }
}

// MARK: - 内部工具
extension KeyedDecodingContainer {

    /// 记录一个字段的结果
    ///
    /// 路径取容器自己的 `codingPath` —— 那是 Foundation 维护的，**自带数组下标**
    /// （`["houses", Index 0]` -> `houses[0]`）。
    func jcRecord(propertyName: String, value: Any?, type: FieldReport.HandlingType, detail: String? = nil) {
        JCDecodeScope.record(propertyName: propertyName, value: value, type: type, detail: detail) { codingPath }
    }

    /// 探测原始值（区分「没有这个 key」和「值是 null」）
    @inline(__always)
    func jcProbe(_ key: Key) -> JCProbe {
        if let raw = try? decodeIfPresent(JCAny.self, forKey: key) {
            return .value(raw.storage)
        }
        return contains(key) ? .null : .missing
    }

    /// 探测结果 -> 兜底原因
    @inline(__always)
    fileprivate func jcFallbackType(_ probe: JCProbe) -> FieldReport.HandlingType {
        switch probe {
        case .missing: return .fallback(.missingKey)
        case .null: return .fallback(.nullValue)
        case .value: return .fallback(.typeMismatch)
        }
    }

    /// 探测结果 -> 原始值描述（报告用）
    ///
    /// 「类型不对」光说类型不够 —— 还要说清楚原始值是什么。
    /// key 缺失 / 值为 null 时没有原始值，返回 `nil`。
    fileprivate func jcRawDetail(_ probe: JCProbe) -> String? {
        guard case .value(let raw) = probe else { return nil }
        return "原值 \(raw.displayText)（\(raw.typeName)）"
    }
}
