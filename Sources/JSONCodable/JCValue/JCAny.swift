//
//  JCAny.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//
// ============================================================================
// 任意 JSON 值（系统 Any 的替代）
// ============================================================================

import Foundation

/// 替代系统的Any类型来使用
public struct JCAny: Hashable, Equatable, Sendable {
    /// 内部存储（internal，框架内可直接穷尽判断）
    var storage: JCValue
    
    init(_ storage: JCValue) {
        self.storage = storage
    }
}

extension JCAny: Codable {
    
    public init(from decoder: Decoder) throws {
        self.init(try JCValue(from: decoder))
    }
    
    public func encode(to encoder: Encoder) throws {
        try storage.encode(to: encoder)
    }
}

extension JCAny: CustomStringConvertible {
    
    public var description: String {
        switch storage {
        case .null:
            return "null"
        case .bool(let v):
            return String(v)
        case .int(let v):
            return String(v)
        case .double(let v):
            return JCValue.formatDouble(v)
        case .string(let v):
            return "\"\(v)\""
        case .array(let v):
            return "[" + v.map { JCAny($0).description }.joined(separator: ",") + "]"
        case .object(let v):
            let body = v.sorted { $0.key < $1.key }
                .map { "\"\($0.key)\":\(JCAny($0.value).description)" }
                .joined(separator: ",")
            return "{" + body + "}"
        }
    }
}

// MARK: - 构造函数
extension JCAny {
    
    public static let null = JCAny(.null)
    
    public init(_ value: Bool) {
        self.init(.bool(value))
    }
    
    public init(_ value: Int) {
        self.init(.int(Int64(value)))
    }
    
    public init(_ value: Int64) {
        self.init(.int(value))
    }
    
    public init(_ value: Double) {
        self.init(.double(value))
    }
    
    public init(_ value: String) {
        self.init(.string(value))
    }
    
    public init(_ value: [JCAny]) {
        self.init(.array(value.map(\.storage)))
    }
    
    public init(_ value: [String: JCAny]) {
        self.init(.object(value.mapValues(\.storage)))
    }
}

// MARK: - 全部处理，不抛出错误
extension JCAny {
    
    public var isNull: Bool {
        storage.isNull
    }
    
    public var boolValue: Bool? {
        storage.boolValue
    }
    
    public var stringValue: String? {
        storage.stringValue
    }
    
    /// 整数取值
    public var intValue: Int? {
        guard let v = storage.intValue else { return nil }
        return Int(v)
    }
    
    public var doubleValue: Double? {
        storage.doubleValue
    }
    
    /// 数组；不是数组时返回 nil
    public var arrayValue: [JCAny]? {
        let unwrapped = storage.unwrapped
        guard case .array = unwrapped else { return nil }
        return unwrapped.asArray.map(JCAny.init)
    }
    
    /// 对象；不是对象时返回 nil
    public var objectValue: [String: JCAny]? {
        let unwrapped = storage.unwrapped
        guard case .object = unwrapped else { return nil }
        return unwrapped.asObject.mapValues(JCAny.init)
    }
    
    /// 原始数据类型：提供 Foundation 原生类型
    public var rawValue: Any {
        switch storage {
        case .null:
            return NSNull()
        case .bool(let v):
            return v
        case .int(let v):
            return Int(v)
        case .double(let v):
            return v
        case .string(let v):
            return v
        case .array(let v):
            return v.map { JCAny($0).rawValue }
        case .object(let v):
            return v.mapValues { JCAny($0).rawValue }
        }
    }
    
}
