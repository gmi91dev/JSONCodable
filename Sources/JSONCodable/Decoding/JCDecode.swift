//
//  JCDecode.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 这里是宏生成的代码调用的解码入口
//
// 每个入口的流程：
//   1. 先按目标类型直接解（快路径）
//   2. 解不到 -> 探测原始值，能强转就强转
//   3. 仍然不行 -> 试别名（`@JCAlias`）
//   4. 都没有 -> 用默认值兜底
//
// 记录：每次取值都会把「拿到什么值、怎么处理的」记进报告收集器
//      （收集器是**单次解码**的，通过作用域上下文传递，详见 Report.swift）。
//
// ⚠️ 默认值是 `@autoclosure`：只有真的用得上才会构造。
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
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toInt(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeDouble(forKey key: Key, default def: @autoclosure () -> Double, alias: (() -> Double?)? = nil) -> Double {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toDouble(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeFloat(forKey key: Key, default def: @autoclosure () -> Float, alias: (() -> Float?)? = nil) -> Float {
        if let v = try? decodeIfPresent(Float.self, forKey: key), v.isFinite {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toDouble(raw).map(Float.init) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeBool(forKey key: Key, default def: @autoclosure () -> Bool, alias: (() -> Bool?)? = nil) -> Bool {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toBool(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    public func jcDecodeString(forKey key: Key, default def: @autoclosure () -> String, alias: (() -> String?)? = nil) -> String {
        if let v = try? decodeIfPresent(String.self, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toString(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }

    /// 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    ///
    /// 走 `Int` 快路径再精确转换：**越界视为类型不符**（用默认值兜底），不截断。
    public func jcDecodeInteger<T: BinaryInteger>(forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil) -> T {
        if let v = try? decodeIfPresent(Int.self, forKey: key), let t = T(exactly: v) {
            ReportScope.record(propertyName: key.stringValue, value: t, type: .origin)
            return t
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let i = JCCoerce.toInt(raw), let t = T(exactly: i) {
            ReportScope.record(propertyName: key.stringValue, value: t, type: .coerced(from: raw.typeName))
            return t
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(probe))
        return v
    }
}

// MARK: - 解析JCAny
extension KeyedDecodingContainer {

    public func jcDecodeAny(forKey key: Key, default def: @autoclosure () -> JCAny, alias: (() -> JCAny?)? = nil) -> JCAny {
        if let v = try? decodeIfPresent(JCAny.self, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
        return v
    }

    public func jcDecodeAnyObject(forKey key: Key, default def: @autoclosure () -> [String: JCAny], alias: (() -> [String: JCAny]?)? = nil) -> [String: JCAny] {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }
        let unwrapped = raw.storage.unwrapped
        let o = unwrapped.asObject
        let result = o.isEmpty ? def() : o.mapValues(JCAny.init)
        ReportScope.record(propertyName: key.stringValue, value: result,
                          type: unwrapped.isObjectLike ? .origin : .coerced(from: unwrapped.typeName))
        return result
    }

    public func jcDecodeAnyArray(forKey key: Key, default def: @autoclosure () -> [JCAny], alias: (() -> [JCAny]?)? = nil) -> [JCAny] {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }
        let unwrapped = raw.storage.unwrapped
        let a = unwrapped.asArray
        let result = a.isEmpty ? def() : a.map(JCAny.init)
        ReportScope.record(propertyName: key.stringValue, value: result,
                          type: unwrapped.isArrayLike ? .origin : .coerced(from: unwrapped.typeName))
        return result
    }
}

// MARK: - 带 @JCFormat
extension KeyedDecodingContainer {

    public func jcDecodeFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, format: JCFormat, alias: (() -> T?)? = nil) -> T {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }

        if let v = format.transformFromJSON(raw) as? T {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        // 格式处理不了 -> 退回标准解码
        if let v = try? decodeIfPresent(type, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.storage.typeName))
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch))
        return v
    }
}

// MARK: - 统一入口：泛型
extension KeyedDecodingContainer {

    public func jcDecodeValue<T: Decodable>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil) -> T {
        if let v = try? decodeIfPresent(type, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
        return v
    }
}

// MARK: - 统一入口：RawRepresentable 特化（枚举）
extension KeyedDecodingContainer {

    public func jcDecodeValue<T>(_ type: T.Type, forKey key: Key, default def: @autoclosure () -> T, alias: (() -> T?)? = nil) -> T
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = try? decodeIfPresent(type, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }

        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if let alias, let v = alias() {
                ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            ReportScope.record(propertyName: key.stringValue, value: v, type: jcFallbackType(jcProbe(key)))
            return v
        }

        let rawType = raw.storage.typeName

        // 原始值是 String
        if T.RawValue.self == String.self,
           let s = JCCoerce.toString(raw.storage),
           let rv = s as? T.RawValue {
            if let v = T(rawValue: rv) {
                ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            ReportScope.record(propertyName: key.stringValue, value: v, type: .fallback(.invalidEnum))
            return v
        }

        // 原始值是 Int
        if T.RawValue.self == Int.self,
           let i = JCCoerce.toInt(raw.storage),
           let rv = i as? T.RawValue {
            if let v = T(rawValue: rv) {
                ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
                return v
            }
            let v = def()
            ReportScope.record(propertyName: key.stringValue, value: v, type: .fallback(.invalidEnum))
            return v
        }

        if let alias, let v = alias() {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let v = def()
        ReportScope.record(propertyName: key.stringValue, value: v, type: .fallback(.typeMismatch))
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
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toInt(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: Int.self)
    }

    public func jcDecodeRequiredString(forKey key: Key) throws -> String {
        if let v = try? decodeIfPresent(String.self, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toString(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: String.self)
    }

    public func jcDecodeRequiredDouble(forKey key: Key) throws -> Double {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toDouble(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: Double.self)
    }

    public func jcDecodeRequiredBool(forKey key: Key) throws -> Bool {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let v = JCCoerce.toBool(raw) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.typeName))
            return v
        }
        throw jcRequiredError(forKey: key, expected: Bool.self)
    }

    /// 泛型必填版本（嵌套模型 / 集合等）
    public func jcDecodeRequired<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        if let v = try? decodeIfPresent(type, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        throw jcRequiredError(forKey: key, expected: type)
    }

    /// 其它整型的必填版本
    public func jcDecodeRequiredInteger<T: BinaryInteger>(forKey key: Key) throws -> T {
        if let v = try? decodeIfPresent(Int.self, forKey: key), let t = T(exactly: v) {
            ReportScope.record(propertyName: key.stringValue, value: t, type: .origin)
            return t
        }
        let probe = jcProbe(key)
        if case .value(let raw) = probe, let i = JCCoerce.toInt(raw), let t = T(exactly: i) {
            ReportScope.record(propertyName: key.stringValue, value: t, type: .coerced(from: raw.typeName))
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
            ReportScope.record(propertyName: key.stringValue, value: v, type: .origin)
            return v
        }
        if let v = try? decodeIfPresent(type, forKey: key) {
            ReportScope.record(propertyName: key.stringValue, value: v, type: .coerced(from: raw.storage.typeName))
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
