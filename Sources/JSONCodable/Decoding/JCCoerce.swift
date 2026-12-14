//
//  JCCoerce.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 类型强转链
//
// 目标：`"18"` -> 18、`18.0` -> 18、`1` -> true、`123` -> "123"
// 原则：只在"无损"或"显然"的情况下转，转不了返回 nil（交给默认值兜底）
// ============================================================================

import Foundation

/// 类型强转
enum JCCoerce {
    
    // JSON 值 -> Int
    static func toInt(_ v: JCValue) -> Int? {
        switch v {
        case .int(let x):
            return Int(exactly: x)
        case .double(let x):
            // 只接受整数值（18.0 -> 18，18.7 -> nil）
            guard x == x.rounded(), x.isFinite, let i = Int(exactly: x) else { return nil }
            return i
        case .bool(let b):
            return b ? 1 : 0
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            if let i = Int(t) { return i }
            if let d = Double(t), d == d.rounded(), let i = Int(exactly: d) { return i }
            if t.lowercased() == "true" { return 1 }
            if t.lowercased() == "false" { return 0 }
            return nil
        default:
            return nil
        }
    }
    
    // JSON 值 -> Double
    static func toDouble(_ v: JCValue) -> Double? {
        switch v {
        case .double(let x):
            return x.isFinite ? x : nil
        case .int(let x):
            return Double(x)
        case .bool(let b):
            return b ? 1 : 0
        case .string(let s):
            let t = s.trimmingCharacters(in: .whitespaces)
            if let d = Double(t), d.isFinite { return d }
            if t.lowercased() == "true" { return 1 }
            if t.lowercased() == "false" { return 0 }
            return nil
        default:
            return nil
        }
    }
    
    // JSON 值 -> Bool
    static func toBool(_ v: JCValue) -> Bool? {
        switch v {
        case .bool(let b):
            return b
        case .int(let i):
            return i != 0
        case .double(let d):
            guard d == d.rounded() else { return nil }
            return d != 0
        case .string(let s):
            switch s.trimmingCharacters(in: .whitespaces).lowercased() {
            case "true", "1", "yes":
                return true
            case "false", "0", "no":
                return false
            default:
                if let d = Double(s) { return d != 0 }
                return nil
            }
        default: return nil
        }
    }
    
    // JSON 值 -> String
    static func toString(_ v: JCValue) -> String? {
        switch v {
        case .string(let s):
            return s
        case .int(let i):
            return String(i)
        case .double(let d):
            return JCValue.formatDouble(d)
        case .bool(let b):
            return b ? "true" : "false"
        default:
            return nil
        }
    }
    
}
