//
//  JCEncodable.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//

import Foundation

// MARK: - 编码入口
/// 编码侧的聚合入口
///
/// 解码侧是 `JCDecoder`（decoder + 收集器 + 路径），编码侧对应这个：
/// 策略（日期、key、浮点）在 `encoder` 上配，输出格式用 `outputFormatting`。
///
/// 编码失败**直接抛错** —— 编码没有「降级」这回事。
///
/// ```swift
/// let encoder = JSONEncoder()
/// encoder.dateEncodingStrategy = .iso8601
///
/// let data = try JCEncoder(encoder: encoder).encode(order)
/// let text = try JCEncoder(encoder: encoder).encodeToString(order)
/// ```
public struct JCEncoder {

    /// 底层的 encoder（日期、key 等策略在它上面配）
    public var encoder: JSONEncoder

    /// 输出格式；`nil` = 沿用 `encoder` 上的设置
    public var outputFormatting: JSONEncoder.OutputFormatting?

    public init(encoder: JSONEncoder = JSONEncoder(), outputFormatting: JSONEncoder.OutputFormatting? = nil) {
        self.encoder = encoder
        self.outputFormatting = outputFormatting
    }

    /// 编码成 JSON 数据
    ///
    /// - Throws: 编码失败直接抛错（原因交给调用方处理）
    public func encode<T: Encodable>(_ value: T) throws -> Data {
        if let outputFormatting { encoder.outputFormatting = outputFormatting }
        return try encoder.encode(value)
    }

    /// 编码成 JSON 字符串
    ///
    /// - Throws: 编码失败直接抛错（原因交给调用方处理）
    public func encodeToString<T: Encodable>(_ value: T) throws -> String {
        let data = try encode(value)
        guard let text = String(data: data, encoding: .utf8) else {
            throw EncodingError.invalidValue(value, .init(
                codingPath: [], debugDescription: "不是合法的 UTF-8 字符串"))
        }
        return text
    }
}

// MARK: - encode 便捷方法
extension Encodable {

    /// 编码成 JSON 字符串
    ///
    /// - Parameters:
    ///   - options: 输出格式；不传就沿用 `encoder` 上的设置
    ///   - encoder: 用哪个 encoder（日期、key 等策略在它上面配）；不传就用默认配置
    /// - Throws: 编码失败直接抛错（原因交给调用方处理）
    public func toJSONString(options: JSONEncoder.OutputFormatting? = nil,
                             encoder: JSONEncoder = JSONEncoder()) throws -> String {
        try JCEncoder(encoder: encoder, outputFormatting: options).encodeToString(self)
    }

    /// 编码成 JSON 数据
    ///
    /// - Parameters:
    ///   - options: 输出格式；不传就沿用 `encoder` 上的设置
    ///   - encoder: 用哪个 encoder（日期、key 等策略在它上面配）；不传就用默认配置
    /// - Throws: 编码失败直接抛错（原因交给调用方处理）
    public func toJSONData(options: JSONEncoder.OutputFormatting? = nil,
                           encoder: JSONEncoder = JSONEncoder()) throws -> Data {
        try JCEncoder(encoder: encoder, outputFormatting: options).encode(self)
    }

    /// 编码成 Foundation 字典
    ///
    /// - Parameter encoder: 用哪个 encoder（日期、key 等策略在它上面配）；不传就用默认配置
    /// - Throws: 编码失败、或顶层不是字典时抛错
    public func toDictionary(encoder: JSONEncoder = JSONEncoder()) throws -> [String: Any] {
        let data = try toJSONData(encoder: encoder)
        let object = try JSONSerialization.jsonObject(with: data)
        guard let dict = object as? [String: Any] else {
            throw EncodingError.invalidValue(self, .init(
                codingPath: [], debugDescription: "顶层不是字典"))
        }
        return dict
    }
}

// MARK: - encode 便捷方法（数组）
extension Array where Element: Encodable {

    /// 编码成 Foundation 数组
    ///
    /// - Parameter encoder: 用哪个 encoder（日期、key 等策略在它上面配）；不传就用默认配置
    /// - Throws: 编码失败时抛错
    public func toArray(encoder: JSONEncoder = JSONEncoder()) throws -> [Any] {
        let data = try toJSONData(encoder: encoder)
        let object = try JSONSerialization.jsonObject(with: data)
        guard let array = object as? [Any] else {
            throw EncodingError.invalidValue(self, .init(
                codingPath: [], debugDescription: "顶层不是数组"))
        }
        return array
    }
}

// MARK: - encod 带格式的字段
extension KeyedEncodingContainer {

    /// 用 `@JCFormat` 写字段
    ///
    /// 转换器返回 nil 时抛错。
    public mutating func jcEncodeFormatted<T>(_ value: T, forKey key: Key, format: JCFormat) throws {
        guard let jc = format.transformToJSON(value) else {
            throw EncodingError.invalidValue(value, .init(
                codingPath: codingPath + [key],
                debugDescription: "JCFormat could not encode \(T.self) at \"\(key.stringValue)\""
            ))
        }
        try encode(jc, forKey: key)
    }

    /// 用 `@JCFormat` 写可选字段；`nil` 时写 `null`
    ///
    /// 直接走 `jcEncodeFormatted` 的话，转换器收到 `nil` 会返回 `nil`，被当成编码失败抛错。
    public mutating func jcEncodeFormattedOptional<T>(_ value: T?, forKey key: Key, format: JCFormat) throws {
        guard let value else {
            try encodeNil(forKey: key)
            return
        }
        try jcEncodeFormatted(value, forKey: key, format: format)
    }
    
}
