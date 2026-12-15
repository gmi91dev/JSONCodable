//
//  JCDecode.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 这里是宏生成的代码调用的解码入口
//
// 全部返回 Optional：解不出来就返回 nil，由宏生成的 `?? 属性初始值` 兜底。
// 只有「无初始值 = 必填」的字段才走会抛错的 `jcDecodeRequired*`。
//
// 诊断：每个入口在「没直接解成功」时都会记录原因（missingKey / nullValue /
// coerced / typeMismatch / invalidEnum），关闭诊断时只是一次 Bool 读。
// ============================================================================

import Foundation

/// 探测一个 key 的原始 JSON 值，用于区分「没有这个 key」和「值是 null」
enum JCProbe {
    case missing
    case null
    case value(JCValue)
}

// MARK: - 解码
extension KeyedDecodingContainer {

    /// 记录一条诊断（会带上当前模型名）
    ///
    /// ⚠️ `expected` / `detail` 都是**惰性**的：诊断关闭时不会构造字符串
    ///    （`detail` 里往往有插值和 `debugText`，不是免费的）。
    @inline(__always)
    func jcRecord(_ kind: JCDiagnostics.Diagnostic.Kind,
                  key: Key,
                  expected: @autoclosure () -> String,
                  actual: String? = nil,
                  detail: @autoclosure () -> String) {
        guard JCDiagnostics.isEnabled else { return }
        JCDiagnostics.record(kind,
                             model: JCDiagnostics.currentModel(),
                             property: key.stringValue,
                             expected: expected(),
                             actual: actual,
                             detail: detail())
    }

    /// 探测原始值
    @inline(__always)
    fileprivate func jcProbe(_ key: Key) -> JCProbe {
        if let raw = try? decodeIfPresent(JCAny.self, forKey: key) {
            return .value(raw.storage)
        }
        return contains(key) ? .null : .missing
    }
}

// MARK: - 类型特化（热路径）
extension KeyedDecodingContainer {

    public func jcDecodeInt(forKey key: Key) -> Int? {
        if let v = try? decodeIfPresent(Int.self, forKey: key) { return v }
        switch jcProbe(key) {
        case .missing:
            jcRecord(.missingKey, key: key, expected: "Int", detail: "Key not found → using default value")
            return nil
        case .null:
            jcRecord(.nullValue, key: key, expected: "Int", detail: "Value is null → using default value")
            return nil
        case .value(let raw):
            if let v = JCCoerce.toInt(raw) {
                jcRecord(.coerced, key: key, expected: "Int", actual: raw.typeName,
                         detail: "Expected Int, got \(raw.typeName)(\(raw.debugText)) → coerced")
                return v
            }
            jcRecord(.typeMismatch, key: key, expected: "Int", actual: raw.typeName,
                     detail: "Expected Int, got \(raw.typeName)(\(raw.debugText)) → using default value")
            return nil
        }
    }

    public func jcDecodeDouble(forKey key: Key) -> Double? {
        if let v = try? decodeIfPresent(Double.self, forKey: key), v.isFinite { return v }
        switch jcProbe(key) {
        case .missing:
            jcRecord(.missingKey, key: key, expected: "Double", detail: "Key not found → using default value")
            return nil
        case .null:
            jcRecord(.nullValue, key: key, expected: "Double", detail: "Value is null → using default value")
            return nil
        case .value(let raw):
            if let v = JCCoerce.toDouble(raw) {
                jcRecord(.coerced, key: key, expected: "Double", actual: raw.typeName,
                         detail: "Expected Double, got \(raw.typeName)(\(raw.debugText)) → coerced")
                return v
            }
            jcRecord(.typeMismatch, key: key, expected: "Double", actual: raw.typeName,
                     detail: "Expected Double, got \(raw.typeName)(\(raw.debugText)) → using default value")
            return nil
        }
    }

    public func jcDecodeFloat(forKey key: Key) -> Float? {
        jcDecodeDouble(forKey: key).map(Float.init)
    }

    /// 其它整型（Int8 / Int16 / Int32 / Int64 / UInt …）
    ///
    /// 走 `Int` 快路径再精确转换：**越界视为类型不符**（交给默认值兜底），不截断。
    public func jcDecodeInteger<T: BinaryInteger>(forKey key: Key) -> T? {
        guard let v = jcDecodeInt(forKey: key) else { return nil }
        if let t = T(exactly: v) { return t }
        jcRecord(.typeMismatch, key: key, expected: "\(T.self)", actual: "Int",
                 detail: "Expected \(T.self), got \(v) (out of range) → using default value")
        return nil
    }

    public func jcDecodeBool(forKey key: Key) -> Bool? {
        if let v = try? decodeIfPresent(Bool.self, forKey: key) { return v }
        switch jcProbe(key) {
        case .missing:
            jcRecord(.missingKey, key: key, expected: "Bool", detail: "Key not found → using default value")
            return nil
        case .null:
            jcRecord(.nullValue, key: key, expected: "Bool", detail: "Value is null → using default value")
            return nil
        case .value(let raw):
            if let v = JCCoerce.toBool(raw) {
                jcRecord(.coerced, key: key, expected: "Bool", actual: raw.typeName,
                         detail: "Expected Bool, got \(raw.typeName)(\(raw.debugText)) → coerced")
                return v
            }
            jcRecord(.typeMismatch, key: key, expected: "Bool", actual: raw.typeName,
                     detail: "Expected Bool, got \(raw.typeName)(\(raw.debugText)) → using default value")
            return nil
        }
    }

    public func jcDecodeString(forKey key: Key) -> String? {
        if let v = try? decodeIfPresent(String.self, forKey: key) { return v }
        switch jcProbe(key) {
        case .missing:
            jcRecord(.missingKey, key: key, expected: "String", detail: "Key not found → using default value")
            return nil
        case .null:
            jcRecord(.nullValue, key: key, expected: "String", detail: "Value is null → using default value")
            return nil
        case .value(let raw):
            if let v = JCCoerce.toString(raw) {
                jcRecord(.coerced, key: key, expected: "String", actual: raw.typeName,
                         detail: "Expected String, got \(raw.typeName)(\(raw.debugText)) → coerced")
                return v
            }
            jcRecord(.typeMismatch, key: key, expected: "String", actual: raw.typeName,
                     detail: "Expected String, got \(raw.typeName)(\(raw.debugText)) → using default value")
            return nil
        }
    }
}

// MARK: - 解析JCAny
extension KeyedDecodingContainer {

    public func jcDecodeAny(forKey key: Key) -> JCAny? {
        if let v = try? decodeIfPresent(JCAny.self, forKey: key) { return v }
        if !contains(key) {
            jcRecord(.missingKey, key: key, expected: "JCAny", detail: "Key not found → using default value")
        } else {
            jcRecord(.nullValue, key: key, expected: "JCAny", detail: "Value is null → using default value")
        }
        return nil
    }

    public func jcDecodeAnyObject(forKey key: Key) -> [String: JCAny]? {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            jcRecord(.missingKey, key: key, expected: "[String: JCAny]", detail: "Key not found → using default value")
            return nil
        }
        let unwrapped = raw.storage.unwrapped
        if !unwrapped.isObjectLike {
            jcRecord(.coerced, key: key, expected: "[String: JCAny]", actual: unwrapped.typeName,
                     detail: "Expected Object, got \(unwrapped.typeName) → took first object")
        }
        let o = unwrapped.asObject
        return o.isEmpty ? nil : o.mapValues(JCAny.init)
    }

    public func jcDecodeAnyArray(forKey key: Key) -> [JCAny]? {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            jcRecord(.missingKey, key: key, expected: "[JCAny]", detail: "Key not found → using default value")
            return nil
        }
        let unwrapped = raw.storage.unwrapped
        if !unwrapped.isArrayLike {
            jcRecord(.coerced, key: key, expected: "[JCAny]", actual: unwrapped.typeName,
                     detail: "Expected Array, got \(unwrapped.typeName) → wrapped as single-element array")
        }
        let a = unwrapped.asArray
        return a.isEmpty ? nil : a.map(JCAny.init)
    }
}

// MARK: - 带 @JCFormat
extension KeyedDecodingContainer {

    public func jcDecodeFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, _ format: JCFormat) -> T? {
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if !contains(key) {
                jcRecord(.missingKey, key: key, expected: "\(type)", detail: "Key not found → using default value")
            } else {
                jcRecord(.nullValue, key: key, expected: "\(type)", detail: "Value is null → using default value")
            }
            return nil
        }
        
        if let v = format.transformFromJSON(raw) as? T { return v }
        // 格式处理不了 -> 退回标准解码
        if let v = try? decodeIfPresent(type, forKey: key) { return v }
        
        jcRecord(.typeMismatch, key: key, expected: "\(type)", actual: raw.storage.typeName,
                 detail: "Format could not handle \(raw.storage.typeName)(\(raw.storage.debugText)) → using default value")
        return nil
    }
}

// MARK: - 统一入口：泛型
extension KeyedDecodingContainer {

    public func jcDecodeValue<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? {
        if let v = try? decodeIfPresent(type, forKey: key) { return v }
        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if !contains(key) {
                jcRecord(.missingKey, key: key, expected: "\(type)", detail: "Key not found → using default value")
            } else {
                jcRecord(.nullValue, key: key, expected: "\(type)", detail: "Value is null → using default value")
            }
            return nil
        }
        jcRecord(.typeMismatch, key: key, expected: "\(type)", actual: raw.storage.typeName,
                 detail: "Expected \(type), got \(raw.storage.typeName)(\(raw)) → using default value")
        return nil
    }
}

// MARK: - 统一入口：RawRepresentable 特化（枚举）
extension KeyedDecodingContainer {

    public func jcDecodeValue<T>(_ type: T.Type, forKey key: Key) -> T?
        where T: RawRepresentable & Decodable, T.RawValue: Codable {

        if let v = try? decodeIfPresent(type, forKey: key) { return v }

        guard let raw = try? decodeIfPresent(JCAny.self, forKey: key) else {
            if !contains(key) {
                jcRecord(.missingKey, key: key, expected: "\(type)", detail: "Key not found → using default value")
            } else {
                jcRecord(.nullValue, key: key, expected: "\(type)", detail: "Value is null → using default value")
            }
            return nil
        }

        let rawType = raw.storage.typeName

        // 原始值是 String
        if T.RawValue.self == String.self,
           let s = JCCoerce.toString(raw.storage),
           let rv = s as? T.RawValue {
            if let v = T(rawValue: rv) { return v }
            jcRecord(.invalidEnum, key: key, expected: "\(type)", actual: rawType,
                     detail: "No case for \"\(s)\" → using default value")
            return nil
        }

        // 原始值是 Int
        if T.RawValue.self == Int.self,
           let i = JCCoerce.toInt(raw.storage),
           let rv = i as? T.RawValue {
            if let v = T(rawValue: rv) { return v }
            jcRecord(.invalidEnum, key: key, expected: "\(type)", actual: rawType,
                     detail: "No case for \(i) → using default value")
            return nil
        }

        jcRecord(.typeMismatch, key: key, expected: "\(type)", actual: rawType,
                 detail: "Expected \(type) raw value, got \(rawType)(\(raw.storage.debugText)) → using default value")
        return nil
    }
}

// MARK: - 必填字段
extension KeyedDecodingContainer {

    /// 必填字段解不到时的错误：**按原因区分**，不要一律报 keyNotFound
    ///
    /// - key 不存在  -> `keyNotFound`
    /// - 值为 null  -> `valueNotFound`
    /// - 值在但类型不对 -> `typeMismatch`
    ///
    /// ⚠️ 一律抛 keyNotFound 会把排查方向带偏：后端把字段类型改掉时，
    /// 用户看到的是"key 不存在"，会去查后端是不是没发这个字段。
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

    public func jcDecodeRequired<T: Decodable>(_ type: T.Type, forKey key: Key) throws -> T {
        guard let v = jcDecodeValue(type, forKey: key) else {
            throw jcRequiredError(forKey: key, expected: type)
        }
        return v
    }

    public func jcDecodeRequiredInt(forKey key: Key) throws -> Int {
        guard let v = jcDecodeInt(forKey: key) else {
            throw jcRequiredError(forKey: key, expected: Int.self)
        }
        return v
    }

    public func jcDecodeRequiredString(forKey key: Key) throws -> String {
        guard let v = jcDecodeString(forKey: key) else {
            throw jcRequiredError(forKey: key, expected: String.self)
        }
        return v
    }

    public func jcDecodeRequiredDouble(forKey key: Key) throws -> Double {
        guard let v = jcDecodeDouble(forKey: key) else {
            throw jcRequiredError(forKey: key, expected: Double.self)
        }
        return v
    }

    public func jcDecodeRequiredBool(forKey key: Key) throws -> Bool {
        guard let v = jcDecodeBool(forKey: key) else {
            throw jcRequiredError(forKey: key, expected: Bool.self)
        }
        return v
    }

    /// 其它整型的必填版本
    public func jcDecodeRequiredInteger<T: BinaryInteger>(forKey key: Key) throws -> T {
        guard let v: T = jcDecodeInteger(forKey: key) else {
            throw jcRequiredError(forKey: key, expected: T.self)
        }
        return v
    }

    /// 带 `@JCFormat` 的必填版本：解不到就抛，不留 nil
    public func jcDecodeRequiredFormatted<T: Decodable>(_ type: T.Type, forKey key: Key, _ format: JCFormat) throws -> T {
        guard let v = jcDecodeFormatted(type, forKey: key, format) else {
            throw jcRequiredError(forKey: key, expected: type)
        }
        return v
    }
}
