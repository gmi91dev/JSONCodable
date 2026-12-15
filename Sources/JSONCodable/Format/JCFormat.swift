//
//  JCFormat.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 格式化
//
// 三类：
//   1. 内置日期格式（7 个）
//   2. 数值 / Base64（2 个）
//   3. `.custom(转换器)` —— 任意自定义（金额等）
//
// `Sendable` 是必须的：宏会把它提升成 `static let`。
// ============================================================================

import Foundation

public struct JCFormat: Sendable {
    
    public enum FormatType: Sendable {
        // 日期
        case iso8601
        case iso8601WithMillis
        case dateOnly
        case dateTime
        case customDate(String)
        case timestampSeconds
        case timestampMillis
        // 数值
        case number(digits: Int)
        // 其它
        case base64
        // 自定义
        case custom(any JCValueTransformer)
    }
    
    public let type: FormatType
    
    private init(_ type: FormatType) {
        self.type = type
    }
    
}

extension JCFormat {
    
    // 日期
    public static var iso8601: JCFormat {
        JCFormat(.iso8601)
    }
    
    public static var iso8601WithMillis: JCFormat {
        JCFormat(.iso8601WithMillis)
    }
    
    public static var dateOnly: JCFormat {
        JCFormat(.dateOnly)
    }
    
    public static var dateTime: JCFormat {
        JCFormat(.dateTime)
    }
    
    public static var timestampSeconds: JCFormat {
        JCFormat(.timestampSeconds)
    }
    
    public static var timestampMillis: JCFormat {
        JCFormat(.timestampMillis)
    }
    
    /// 任意 DateFormatter 格式；常见布局会自动走手写快速解析
    public static func date(_ format: String) -> JCFormat {
        switch format {
        case "yyyy-MM-dd":
            return .dateOnly
        case "yyyy-MM-dd HH:mm:ss":
            return .dateTime
        default:
            return JCFormat(.customDate(format))
        }
    }
    
    // 数值 / 其它
    public static func number(digits: Int) -> JCFormat {
        JCFormat(.number(digits: digits))
    }
    
    public static var base64: JCFormat {
        JCFormat(.base64)
    }
    
    // 自定义转换器
    public static func custom<T: JCValueTransformer>(_ transformer: T) -> JCFormat {
        JCFormat(.custom(transformer))
    }
}

extension JCFormat: JCValueTransformer {
    
    public func transformFromJSON(_ value: JCAny) -> Any? {
        switch type {
        case .iso8601:
            guard let s = value.stringValue else { return nil }
            return JCFastDate.parseWithFallback(s, layout: .iso8601)
            
        case .iso8601WithMillis:
            guard let s = value.stringValue else { return nil }
            return JCFastDate.parseWithFallback(s, layout: .iso8601WithMillis)
            
        case .dateOnly:
            guard let s = value.stringValue else { return nil }
            return JCFastDate.parseWithFallback(s, layout: .dateOnly)
            
        case .dateTime:
            guard let s = value.stringValue else { return nil }
            return JCFastDate.parseWithFallback(s, layout: .dateTime)
            
        case .customDate(let fmt):
            guard let s = value.stringValue else { return nil }
            return JCFastDate.parseWithFallback(s, layout: .custom(fmt))
            
        case .timestampSeconds:
            guard let d = value.doubleValue else { return nil }
            return Date(timeIntervalSince1970: d)
            
        case .timestampMillis:
            guard let d = value.doubleValue else { return nil }
            return Date(timeIntervalSince1970: d / 1000)
            
        case .number(let digits):
            guard let n = value.doubleValue else { return nil }
            let scale = pow(10, Double(digits))
            return (n * scale).rounded() / scale
            
        case .base64:
            guard let s = value.stringValue, let d = Data(base64Encoded: s) else { return nil }
            return d
            
        case .custom(let t):
            return t.transformFromJSON(value)
        }
    }
    
    public func transformToJSON(_ value: Any) -> JCAny? {
        switch type {
        case .iso8601:
            guard let d = value as? Date else { return nil }
            return JCAny(JCFastDate.format(d, layout: .iso8601))
            
        case .iso8601WithMillis:
            guard let d = value as? Date else { return nil }
            return JCAny(JCFastDate.format(d, layout: .iso8601WithMillis))
            
        case .dateOnly:
            guard let d = value as? Date else { return nil }
            return JCAny(JCFastDate.format(d, layout: .dateOnly))
            
        case .dateTime:
            guard let d = value as? Date else { return nil }
            return JCAny(JCFastDate.format(d, layout: .dateTime))
            
        case .customDate(let fmt):
            guard let d = value as? Date else { return nil }
            return JCAny(JCFastDate.format(d, layout: .custom(fmt)))
            
        case .timestampSeconds:
            guard let d = value as? Date else { return nil }
            return JCAny(Int64(d.timeIntervalSince1970))
            
        case .timestampMillis:
            guard let d = value as? Date else { return nil }
            return JCAny(Int64((d.timeIntervalSince1970 * 1000).rounded()))
            
        case .number(let digits):
            guard let n = value as? Double else { return nil }
            let scale = pow(10, Double(digits))
            return JCAny((n * scale).rounded() / scale)
            
        case .base64:
            guard let d = value as? Data else { return nil }
            return JCAny(d.base64EncodedString())
            
        case .custom(let t):
            return t.transformToJSON(value)
        }
    }
}
