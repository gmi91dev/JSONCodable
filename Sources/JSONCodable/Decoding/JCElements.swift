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

// MARK: - 标量强转能力
/// 能从原始 JSON 值强转出来的标量类型（internal）
protocol JCCoercible {

    /// 从原始 JSON 值强转；转不了返回 nil
    static func jcCoerce(from raw: JCValue) -> Self?
}

extension String: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> String? { JCCoerce.toString(raw) }
}

extension Int: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Int? { JCCoerce.toInt(raw) }
}

extension Double: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Double? { JCCoerce.toDouble(raw) }
}

extension Float: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Float? { JCCoerce.toDouble(raw).map(Float.init) }
}

extension Bool: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Bool? { JCCoerce.toBool(raw) }
}

/// `CGFloat`：语义按 `Double` 走
extension CGFloat: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> CGFloat? {
        guard let d = JCCoerce.toDouble(raw) else { return nil }
        // 不能写成 `.map(CGFloat.init)` —— 重载太多会 ambiguous
        return CGFloat(d)
    }
}

/// 其它整型：走 Int 快路径再精确转换（越界 -> nil，不截断）
private func jcCoerceInteger<T: BinaryInteger>(_ raw: JCValue) -> T? {
    guard let i = JCCoerce.toInt(raw) else { return nil }
    return T(exactly: i)
}

extension Int8: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Int8? { jcCoerceInteger(raw) }
}

extension Int16: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Int16? { jcCoerceInteger(raw) }
}

extension Int32: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Int32? { jcCoerceInteger(raw) }
}

extension Int64: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> Int64? { jcCoerceInteger(raw) }
}

extension UInt: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> UInt? { jcCoerceInteger(raw) }
}

extension UInt8: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> UInt8? { jcCoerceInteger(raw) }
}

extension UInt16: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> UInt16? { jcCoerceInteger(raw) }
}

extension UInt32: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> UInt32? { jcCoerceInteger(raw) }
}

extension UInt64: JCCoercible {
    static func jcCoerce(from raw: JCValue) -> UInt64? { jcCoerceInteger(raw) }
}

// MARK: - 逐个解集合元素
extension KeyedDecodingContainer {

    /// 集合解码：快路径 -> 逐元素解 -> 字符串化 JSON
    ///
    /// - Parameters:
    ///   - type: 集合类型
    ///   - key: 目标 key
    ///   - coerce: 元素解不出来时的强转兜底
    /// - Returns: 解出来的值 + 处理方式（报告用）；全都解不出来时返回 `nil`
    func jcDecodeArrayValue<Element: Decodable>(_ type: [Element].Type, forKey key: Key, coerce: (Decoder) -> Element?) -> (value: [Element], type: FieldReport.HandlingType)? {
        // 快路径
        if let v = try? decodeIfPresent([Element].self, forKey: key) {
            return (v, .origin)
        }
        // 逐个解：坏的跳过
        if let v = jcDecodeElements([Element].self, forKey: key, coerce: coerce) {
            return (v, .coerced(from: "Array"))
        }
        // 值是字符串化的 JSON
        if let coercion = jcDecodeStringified([Element].self, forKey: key) {
            return (coercion.value, .coerced(from: coercion.sourceTypeName))
        }
        return nil
    }

    /// 逐个解集合元素：单个元素解不出来时跳过它，不让整组报废
    ///
    /// - Parameters:
    ///   - type: 集合类型（只为拿到元素类型）
    ///   - key: 目标 key
    ///   - coerce: 元素解不出来时的强转兜底
    /// - Returns: 解出来的元素；key 不存在、值不是数组、或一个都没解出来时返回 `nil`
    func jcDecodeElements<Element: Decodable>(_ type: [Element].Type, forKey key: Key, coerce: (Decoder) -> Element?) -> [Element]? {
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
            } else if let element = coerce(elementDecoder) {
                out.append(element)
            }
            // 还是不行 -> 跳过这个元素（整组不报废）
        }
        // 数组非空却一个都没解出来 -> 交给上层走默认值兜底
        if out.isEmpty && count > 0 { return nil }
        return out
    }
}

// MARK: - 元素的强转兜底
extension Decoder {

    /// 集合元素的强转兜底（标量与模型通用）
    ///
    /// - Parameter type: 元素类型
    /// - Returns: 强转出来的元素；转不了返回 `nil`
    func jcDecodeCoercedElement<T: Decodable>(_ type: T.Type) -> T? {
        // 形状强转：目标是对象实际是数组 / 值是字符串化的 JSON
        if let v = jcDecodeStringified(type)?.value { return v }
        // 标量强转：数字 -> String、String -> Int …
        //
        // 元素类型是泛型参数，编译期拿不到具体类型 —— 只能运行时判定。
        guard let raw = jcRawScalar,
              let coercible = T.self as? any JCCoercible.Type,
              let value = coercible.jcCoerce(from: raw) else { return nil }
        return value as? T
    }

    /// 枚举元素的强转兜底：按原始值重建
    func jcDecodeCoercedEnumElement<T: RawRepresentable>(_ type: T.Type) -> T? where T.RawValue: Codable {
        guard let raw = jcRawScalar else { return nil }
        // 原始值是 String
        if T.RawValue.self == String.self,
           let s = JCCoerce.toString(raw),
           let rv = s as? T.RawValue {
            return T(rawValue: rv)
        }
        // 原始值是 Int
        if T.RawValue.self == Int.self,
           let i = JCCoerce.toInt(raw),
           let rv = i as? T.RawValue {
            return T(rawValue: rv)
        }
        return nil
    }

    /// 取当前值的原始 JSON（只有标量拿得到；对象 / 数组返回 nil）
    private var jcRawScalar: JCValue? {
        guard let single = try? singleValueContainer() else { return nil }
        return (try? single.decode(JCAny.self))?.storage
    }
}
