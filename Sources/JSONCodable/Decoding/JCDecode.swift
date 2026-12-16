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

    public func jcDecodeInt(forKey key: Key, default def: @autoclosure () -> Int, alias: (() -> Int?)? = nil) -> Int {
        if let v = try? decodeIfPresent(Int.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toInt(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeDouble(forKey key: Key, default def: @autoclosure () -> Double, alias: (() -> Double?)? = nil) -> Double {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toDouble(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeFloat(forKey key: Key, default def: @autoclosure () -> Float, alias: (() -> Float?)? = nil) -> Float {
        if let v = try? decodeIfPresent(Float.self, forKey: key), v.isFinite {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toDouble(raw).map(Float.init) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeBool(forKey key: Key, default def: @autoclosure () -> Bool, alias: (() -> Bool?)? = nil) -> Bool {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toBool(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeString(forKey key: Key, default def: @autoclosure () -> String, alias: (() -> String?)? = nil) -> String {
        if let v = try? decodeIfPresent(String.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toString(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    /// 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    ///
    /// 走 `Int` 快路径再精确转换：**越界视为类型不符**（用默认值兜底），不截断。
    public func jcDecodeInteger<T: BinaryInteger>(forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil) -> T {
        if let v = try? decodeIfPresent(Int.self, forKey: key), let t = T(exactly: v) {
            JCDecodeScope.record(propertyName: key.stringValue, value: t, type: .origin)
            return t
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let i = JCCoerce.toInt(raw), let t = T(exactly: i) {
            JCDecodeScope.record(propertyName: key.stringValue, value: t, type: .coerced(from: raw.typeName))
            return t
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }
}

// MARK: - 解析JCAny
extension KeyedDecodingContainer {

    public func jcDecodeAny(forKey key: Key, default def: @autoclosure () -> JCAny, alias: (() -> JCAny?)? = nil) -> JCAny {
        if let v = try? decodeIfPresent(JCAny.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
        return v
    }

    public func jcDecodeAnyObject(forKey key: Key, default def: @autoclosure () -> [String: JCAny], alias: (() -> [String: JCAny]?)? = nil) -> [String: JCAny] {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }
        let unwrapped = raw.storage.unwrapped
        // 严格匹配：值必须是对象
        guard unwrapped.isObjectLike else {
            if let alias, let v = alias() {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch))
            return v
        }
        let o = unwrapped.asObject
        let result = o.isEmpty ? def() : o.mapValues(JCAny.init)
        JCDecodeScope.record(propertyName: key.stringValue, value: result, type: .origin)
        return result
    }

    public func jcDecodeAnyArray(forKey key: Key, default def: @autoclosure () -> [JCAny], alias: (() -> [JCAny]?)? = nil) -> [JCAny] {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }
        let unwrapped = raw.storage.unwrapped
        // 严格匹配：值必须是数组
        guard unwrapped.isArrayLike else {
            if let alias, let v = alias() {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch))
            return v
        }
        let a = unwrapped.asArray
        let result = a.isEmpty ? def() : a.map(JCAny.init)
        JCDecodeScope.record(propertyName: key.stringValue, value: result, type: .origin)
        return result
    }
}

// MARK: - 带 @JCFormat
extension KeyedDecodingContainer {

    public func jcDecodeFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, format: JCFormat, alias: (() -> T?)? = nil) -> T {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }

        if let v = format.transformFromJSON(raw) as? T {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 格式处理不了 -> 退回标准解码
        if let v = try? decodeIfPresent(type, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.storage.typeName))
            return v
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch))
        return v
    }
}

// MARK: - 统一入口：泛型
extension KeyedDecodingContainer {

    public func jcDecodeValue<T: Decodable>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil) -> T {
        if let v = try? decodeIfPresent(type, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 形状不符（目标是对象实际是数组 / 值是字符串化 JSON）-> 强转后再解
        if let coercion = jcDecodeStringified(type, forKey: key) {
            let value = coercion.value
            let handling: FieldReport.HandlingType = .coerced(from: coercion.sourceTypeName)
            JCDecodeScope.record(propertyName: key.stringValue, value: value, type: handling)
            return value
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
        return v
    }
}

// MARK: - 统一入口：集合特化（数组）
extension KeyedDecodingContainer {

    /// 集合特化：元素为任意 Decodable 类型的数组
    public func jcDecodeValue<Element: Decodable>(_ type: [Element].Type, forKey key: Key, default def: @autoclosure () -> [Element], alias: (() -> [Element]?)? = nil) -> [Element] {
        let coerce: (Decoder) -> Element? = { $0.jcDecodeCoercedElement(Element.self) }
        if let result = jcDecodeArrayValue([Element].self, forKey: key, coerce: coerce) {
            JCDecodeScope.record(propertyName: key.stringValue, value: result.value, type: result.type)
            return result.value
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
        return v
    }

    /// 集合特化：元素为枚举（`RawRepresentable`）的数组
    public func jcDecodeValue<Element: RawRepresentable & Decodable>(_ type: [Element].Type, forKey key: Key, default def: @autoclosure () -> [Element], alias: (() -> [Element]?)? = nil) -> [Element] where Element.RawValue: Codable {
        let coerce: (Decoder) -> Element? = { $0.jcDecodeCoercedEnumElement(Element.self) }
        if let result = jcDecodeArrayValue([Element].self, forKey: key, coerce: coerce) {
            JCDecodeScope.record(propertyName: key.stringValue, value: result.value, type: result.type)
            return result.value
        }
        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
        return v
    }
}

// MARK: - 统一入口：RawRepresentable 特化（枚举）
extension KeyedDecodingContainer {

    public func jcDecodeValue<T>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil) -> T
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = try? decodeIfPresent(type, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }

        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }

        // 原始值是 String
        if T.RawValue.self == String.self,
           let s = JCCoerce.toString(raw.storage),
           let rv = s as? T.RawValue {
            if let v = T(rawValue: rv) {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .fallback(.invalidEnum))
            return v
        }

        // 原始值是 Int
        if T.RawValue.self == Int.self,
           let i = JCCoerce.toInt(raw.storage),
           let rv = i as? T.RawValue {
            if let v = T(rawValue: rv) {
                JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .fallback(.invalidEnum))
            return v
        }

        if let alias, let v = alias() {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch))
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

    public func jcDecodeRequiredInt(forKey key: Key) throws -> Int {
        if let v = try? decodeIfPresent(Int.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toInt(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: Int.self)
    }

    public func jcDecodeRequiredString(forKey key: Key) throws -> String {
        if let v = try? decodeIfPresent(String.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toString(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: String.self)
    }

    public func jcDecodeRequiredDouble(forKey key: Key) throws -> Double {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toDouble(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: Double.self)
    }

    public func jcDecodeRequiredBool(forKey key: Key) throws -> Bool {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toBool(raw) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: Bool.self)
    }

    /// 泛型必填版本（嵌套模型 / 集合等）
    public func jcDecodeRequired<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        if let v = try? decodeIfPresent(type, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 形状不符 -> 强转后再解；强转也失败才算必填字段缺失
        if let coercion = jcDecodeStringified(type, forKey: key) {
            let value = coercion.value
            let handling: FieldReport.HandlingType = .coerced(from: coercion.sourceTypeName)
            JCDecodeScope.record(propertyName: key.stringValue, value: value, type: handling)
            return value
        }
        throw jcRequiredError(forKey: key, expected: type)
    }

    /// 集合特化的必填版本
    public func jcDecodeRequired<Element: Decodable>(_ type: [Element].Type, forKey key: Key) throws -> [Element] {
        let coerce: (Decoder) -> Element? = { $0.jcDecodeCoercedElement(Element.self) }
        if let result = jcDecodeArrayValue([Element].self, forKey: key, coerce: coerce) {
            JCDecodeScope.record(propertyName: key.stringValue, value: result.value, type: result.type)
            return result.value
        }
        throw jcRequiredError(forKey: key, expected: type)
    }

    /// 集合特化的必填版本：元素为枚举（`RawRepresentable`）的数组
    public func jcDecodeRequired<Element: RawRepresentable & Decodable>(_ type: [Element].Type, forKey key: Key) throws -> [Element] where Element.RawValue: Codable {
        let coerce: (Decoder) -> Element? = { $0.jcDecodeCoercedEnumElement(Element.self) }
        if let result = jcDecodeArrayValue([Element].self, forKey: key, coerce: coerce) {
            JCDecodeScope.record(propertyName: key.stringValue, value: result.value, type: result.type)
            return result.value
        }
        throw jcRequiredError(forKey: key, expected: type)
    }

    /// 其它整型的必填版本
    public func jcDecodeRequiredInteger<T: BinaryInteger>(forKey key: Key) throws -> T {
        if let v = try? decodeIfPresent(Int.self, forKey: key), let t = T(exactly: v) {
            JCDecodeScope.record(propertyName: key.stringValue, value: t, type: .origin)
            return t
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let i = JCCoerce.toInt(raw), let t = T(exactly: i) {
            JCDecodeScope.record(propertyName: key.stringValue, value: t, type: .coerced(from: raw.typeName))
            return t
        }
        throw jcRequiredError(forKey: key, expected: T.self)
    }

    /// 带 `@JCFormat` 的必填版本：解不到就抛，不留默认值
    public func jcDecodeRequiredFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, format: JCFormat) throws -> T {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            throw jcRequiredError(forKey: key, expected: type)
        }
        if let v = format.transformFromJSON(raw) as? T {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let v = try? decodeIfPresent(type, forKey: key) {
            JCDecodeScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.storage.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: type)
    }
}

// MARK: - 内部工具
extension KeyedDecodingContainer {

    /// 探测原始值（区分「没有这个 key」和「值是 null」）
    @inline(__always)
    fileprivate func jcProbe(_ key: Key) -> JCProbe {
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
}
