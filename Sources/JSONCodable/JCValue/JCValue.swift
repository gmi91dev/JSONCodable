//
//  JCValue.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 任意 JSON 值的内部表示
// ============================================================================

import Foundation

/// JSON 值的表示，用于库内部使用
enum JCValue: Hashable, Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JCValue])
    case object([String: JCValue])
    
    var typeName: String {
        switch self {
        case .null:
            return "null"
        case .bool:
            return "Bool"
        case .int:
            return "Int"
        case .double:
            return "Double"
        case .string:
            return "String"
        case .array:
            return "Array"
        case .object:
            return "Object"
        }
    }

    /// 值的简短文本（报告里显示「原始值是什么」用）
    ///
    /// 数组 / 对象只给规模，不展开 —— 报告要的是「原始值是什么类型、大概多大」，
    /// 整份 JSON 展开来没有意义。
    var displayText: String {
        switch self {
        case .null:
            return "null"
        case .bool(let v):
            return v ? "true" : "false"
        case .int(let v):
            return String(v)
        case .double(let v):
            return Self.formatDouble(v)
        case .string(let v):
            return "\"\(v)\""
        case .array(let v):
            return "[\(v.count) 项]"
        case .object(let v):
            return "{\(v.count) 个字段}"
        }
    }
}

// MARK: - Encodable & Decodable
extension JCValue: Decodable, Encodable {
    
    /// 跳过一个解不了的元素
    struct JCAnySkip: Decodable {
        init(from decoder: Decoder) throws {}
    }
    
    // ── 解码：三层容器试探 ──
    //
    // 顺序：String 优先，随后 Int64 / Double / Bool。
    init(from decoder: any Decoder) throws {
        // 1) 单值：String / Int64 / Double / Bool
        if let c = try? decoder.singleValueContainer() {
            if c.decodeNil() {
                self = .null
                return
            }
            if let v = try? c.decode(String.self) {
                self = .string(v)
                return
            }
            if let v = try? c.decode(Int64.self) {
                self = .int(v)
                return
            }
            if let v = try? c.decode(Double.self) {
                self = .double(v)
                return
            }
            if let v = try? c.decode(Bool.self) {
                self = .bool(v)
                return
            }
        }
        
        // 2) 数组
        if var c = try? decoder.unkeyedContainer() {
            var out: [JCValue] = []
            out.reserveCapacity(c.count ?? 8)
            while !c.isAtEnd {
                if let v = try? c.decode(JCValue.self) {
                    out.append(v)
                } else {
                    // 单个元素解不了 —— 跳过，不影响其它元素
                    _ = try? c.decode(JCAnySkip.self)
                }
            }
            self = .array(out)
            return
        }
        
        // 3) 对象
        if let c = try? decoder.container(keyedBy: JCDynamicKey.self) {
            var out: [String: JCValue] = [:]
            out.reserveCapacity(c.allKeys.count)
            for key in c.allKeys {
                if let v = try? c.decode(JCValue.self, forKey: key) {
                    out[key.stringValue] = v
                }
            }
            self = .object(out)
            return
        }
        
        // 4) 都不是 —— 当 null 处理（不丢模型）
        self = .null
    }
    
    func encode(to encoder: Encoder) throws {
            switch self {
            case .null:
                var c = encoder.singleValueContainer()
                try c.encodeNil()
            case .bool(let v):
                var c = encoder.singleValueContainer()
                try c.encode(v)
            case .int(let v):
                var c = encoder.singleValueContainer()
                try c.encode(v)
            case .double(let v):
                var c = encoder.singleValueContainer()
                try c.encode(v)
            case .string(let v):
                var c = encoder.singleValueContainer()
                try c.encode(v)
            case .array(let v):
                var c = encoder.unkeyedContainer()
                for e in v { try c.encode(e) }
            case .object(let v):
                var c = encoder.container(keyedBy: JCDynamicKey.self)
                for (k, e) in v {
                    guard let key = JCDynamicKey(stringValue: k) else { continue }
                    try c.encode(e, forKey: key)
                }
            }
        }
}

// MARK: - 便捷访问(库内部用)
extension JCValue {
    
    var isNull: Bool {
        if case .null = self { return true }
        return false
    }
    
    var boolValue: Bool? {
        switch self {
        case .bool(let v): return v
        case .int(let v): return v != 0
        case .double(let v): return v != 0
        case .string(let s):
            switch s.lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no", "": return false
            default: return nil
            }
        default: return nil
        }
    }
    
    var intValue: Int64? {
        switch self {
        case .int(let v): return v
            // 注意：Double -> Int64 取整（截断）。金额等不能丢精度的场景请直接用 storage。
        case .double(let v): return Int64(v)
        case .bool(let v): return v ? 1 : 0
        case .string(let s): return Int64(s)
        default: return nil
        }
    }
    
    var doubleValue: Double? {
        switch self {
        case .double(let v): return v
        case .int(let v): return Double(v)
        case .bool(let v): return v ? 1 : 0
        case .string(let s): return Double(s)
        default: return nil
        }
    }
    
    var stringValue: String? {
        switch self {
        case .string(let v): return v
        case .int(let v): return String(v)
        case .double(let v): return Self.formatDouble(v)
        case .bool(let v): return v ? "true" : "false"
        default: return nil
        }
    }
    
    /// Double -> String：整数就不要 ".0"
    static func formatDouble(_ v: Double) -> String {
        if v == v.rounded(), abs(v) < 1e15 {
            return String(Int64(v))
        }
        return String(v)
    }
}

// MARK: - 容错和诊断
extension JCValue {
    /// 数组值；不是数组时返回空数组
    var asArray: [JCValue] {
        if case .array(let v) = self { return v }
        return []
    }
    
    var isObjectLike: Bool {
        if case .object = self { return true }
        return false
    }
    
    var isArrayLike: Bool {
        if case .array = self { return true }
        return false
    }
    
    /// 对象值；不是对象时返回空字典
    var asObject: [String: JCValue] {
        if case .object(let v) = self { return v }
        return [:]
    }
    
    /// 字符串化的 JSON -> 二次解析
    var unwrapped: JCValue {
        guard case .string(let s) = self else { return self }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.hasPrefix("{") || t.hasPrefix("[") else { return self }
        guard let data = t.data(using: .utf8) else { return self }
        return (try? JCStringDecoder.shared.decode(JCValue.self, from: data)) ?? self
    }

    /// 二次解析用的 decoder
}
