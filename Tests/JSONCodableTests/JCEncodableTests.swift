import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 编码便捷方法：encoder 参数 / toArray
// ============================================================================

struct EncModel: Codable {
    var name: String = ""
    var date: Date = Date(timeIntervalSince1970: 0)
}

@Test func 编码便捷方法能带自定义encoder策略() throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let json = try EncModel().toJSONString(encoder: encoder)
    #expect(json.contains("1970-01-01T00:00:00Z"))
}

@Test func 编码便捷方法不传encoder用默认配置() throws {
    // 默认 .deferredToDate -> 数字时间戳
    let json = try EncModel().toJSONString()
    #expect(!json.contains("1970-01-01T00:00:00Z"))
}

@Test func options按需覆盖encoder上的格式() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted]

    // 不传 options -> 沿用 encoder 的格式
    let pretty = try EncModel().toJSONString(encoder: encoder)
    #expect(pretty.contains("\n"))

    // 传 options -> 覆盖 encoder 上的设置
    let compact = try EncModel().toJSONString(options: [], encoder: encoder)
    #expect(!compact.contains("\n"))
}

@Test func 数组能编码成Foundation数组() throws {
    let out = try [EncModel(name: "a"), EncModel(name: "b")].toArray()
    #expect(out.count == 2)
    #expect((out[0] as? [String: Any])?["name"] as? String == "a")
}

@Test func toArray也能带encoder策略() throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let out = try [EncModel()].toArray(encoder: encoder)
    #expect((out[0] as? [String: Any])?["date"] as? String == "1970-01-01T00:00:00Z")
}

@Test func toDictionary也能带encoder策略() throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let dict = try EncModel().toDictionary(encoder: encoder)
    #expect(dict["date"] as? String == "1970-01-01T00:00:00Z")
}

@Test func toJSONData也能带encoder策略() throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let data = try EncModel().toJSONData(encoder: encoder)
    let text = String(data: data, encoding: .utf8)
    #expect(text?.contains("1970-01-01T00:00:00Z") == true)
}
