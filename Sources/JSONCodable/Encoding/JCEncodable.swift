//
//  JCEncodable.swift
//  JSONCodable
//
//  Created by gmi91 on 2026/12/14.
//

import Foundation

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
        let data = try toJSONData(options: options, encoder: encoder)
        guard let text = String(data: data, encoding: .utf8) else {
            throw EncodingError.invalidValue(self, .init(
                codingPath: [], debugDescription: "不是合法的 UTF-8 字符串"))
        }
        return text
    }

    /// 编码成 JSON 数据
    ///
    /// - Parameters:
    ///   - options: 输出格式；不传就沿用 `encoder` 上的设置
    ///   - encoder: 用哪个 encoder（日期、key 等策略在它上面配）；不传就用默认配置
    /// - Throws: 编码失败直接抛错（原因交给调用方处理）
    public func toJSONData(options: JSONEncoder.OutputFormatting? = nil,
                           encoder: JSONEncoder = JSONEncoder()) throws -> Data {
        if let options { encoder.outputFormatting = options }
        return try encoder.encode(self)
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
    
}
