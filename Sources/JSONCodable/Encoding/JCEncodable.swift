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
    /// - 失败返回 nil，原因通过 `JCDiagnostics.encodingFailureHandler` 拿。
    public func toJSONString(options: JSONEncoder.OutputFormatting = []) -> String? {
        guard let data = toJSONData(options: options) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    /// 编码成 JSON 数据
    ///
    /// - 失败返回 nil，原因通过 `JCDiagnostics.encodingFailureHandler` 拿。
    public func toJSONData(options: JSONEncoder.OutputFormatting = []) -> Data? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = options
        do {
            return try encoder.encode(self)
        } catch {
            JCDiagnostics.encodingFailureHandler?(error)
            return nil
        }
    }

    /// 编码成 Foundation 字典（调试 / 旧接口兼容用）
    ///
    /// - 注意：会经过 JSON 中转，数值会变成 `NSNumber`。
    ///   需要精确类型时用 `toJSONData` + `JSONSerialization` 自己处理。
    public func toDictionary() -> [String: Any]? {
        guard let data = toJSONData(),
              let obj = try? JSONSerialization.jsonObject(with: data),
              let dict = obj as? [String: Any] else { return nil }
        return dict
    }
}

// MARK: - encod 带格式的字段
extension KeyedEncodingContainer {

    /// 用 `@JCFormat` 写字段。
    /// 转换器返回 nil 时抛错 —— 编码结果不能静默丢字段。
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
