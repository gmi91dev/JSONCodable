//
//  JCCoercion.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/16.
//
// ============================================================================
// 类型强转：默认关闭，由属性上的 @JCCoerce 开启
// ============================================================================

import Foundation

/// 强转规则：把原始 JSON 值转成目标类型的值
///
/// 由属性上的 `@JCCoerce(.custom(规则))` 指定。
public protocol JCCoercionRule: Sendable {

    /// 原始 JSON 值 -> 目标类型的值；转不了返回 `nil`
    ///
    /// - Parameters:
    ///   - value: 原始 JSON 值
    ///   - type: 目标类型（枚举属性这里给的是 `RawValue` 的类型）
    func coerce(_ value: JCAny, to type: Any.Type) -> Any?
}

/// 强转方式 —— `@JCCoerce` 的参数
///
/// ```swift
/// @JCCoerce(.scalar)            // 标量互转
/// @JCCoerce(.stringifiedJSON)   // 字符串化 JSON 二次解析
/// @JCCoerce(.custom(MyRule()))  // 自己的规则
/// ```
public enum JCCoercion: Sendable {

    /// 标量互转：`String` ↔ `Int` / `Double` / `Bool`、`Int` ↔ `Double`、
    /// `Bool` → `Int`、数字 → `String`
    case scalar

    /// 字符串化 JSON 二次解析：值是「字符串化的 JSON」时再解一次
    case stringifiedJSON

    /// 标量互转 + 字符串化 JSON 二次解析
    case scalarAndStringifiedJSON

    /// 自定义规则
    case custom(any JCCoercionRule)
}

/// 闭包版强转规则
public struct JCClosureCoercionRule: JCCoercionRule {

    private let closure: @Sendable (JCAny, Any.Type) -> Any?

    public init(_ closure: @escaping @Sendable (JCAny, Any.Type) -> Any?) {
        self.closure = closure
    }

    public func coerce(_ value: JCAny, to type: Any.Type) -> Any? {
        closure(value, type)
    }
}

// MARK: - 内部
extension JCCoercion {

    /// 按规则把原始值转成目标类型；转不了返回 `nil`
    func coerced(_ raw: JCValue, to type: Any.Type) -> Any? {
        switch self {
        case .scalar, .scalarAndStringifiedJSON:
            return JCScalarCoerce.value(raw, to: type)
        case .stringifiedJSON:
            // 二次解析由解码流程做（要用调用方的 decoder），这里不转换
            return nil
        case .custom(let rule):
            return rule.coerce(JCAny(raw), to: type)
        }
    }

    /// 要不要做字符串化 JSON 二次解析
    var allowsStringified: Bool {
        switch self {
        case .stringifiedJSON, .scalarAndStringifiedJSON:
            return true
        case .scalar, .custom:
            return false
        }
    }
}

/// 按规则把原始值转成目标类型；没有规则或转不了返回 `nil`
func jcCoercedValue(_ rule: JCCoercion?, _ raw: JCValue, to type: Any.Type) -> Any? {
    guard let rule else { return nil }
    return rule.coerced(raw, to: type)
}

extension JCScalarCoerce {

    /// 按目标类型做标量转换（目标是 `Optional` 时取里面的类型）
    static func value(_ raw: JCValue, to type: Any.Type) -> Any? {
        let t = jcUnwrappedType(type)
        if t == Int.self { return toInt(raw) }
        if t == Double.self { return toDouble(raw) }
        if t == Float.self { return toDouble(raw).map { Float($0) } }
        if t == Bool.self { return toBool(raw) }
        if t == String.self { return toString(raw) }
        if t == CGFloat.self { return toDouble(raw).map { CGFloat($0) } }
        return nil
    }
}

/// 取 `Optional` 里面的类型（不是 Optional 就原样返回）
protocol JCOptionalType {
    static var jcWrappedType: Any.Type { get }
}

extension Optional: JCOptionalType {
    static var jcWrappedType: Any.Type { Wrapped.self }
}

func jcUnwrappedType(_ type: Any.Type) -> Any.Type {
    if let t = type as? any JCOptionalType.Type { return t.jcWrappedType }
    return type
}
