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

// ============================================================================
// 编码入口 JCEncoder
// ============================================================================

@Test func JCEncoder能编码成数据() throws {
    let data = try JCEncoder().encode(EncModel())
    let text = String(data: data, encoding: .utf8)
    #expect(text?.contains("\"name\"") == true)
}

@Test func JCEncoder能编码成字符串() throws {
    let text = try JCEncoder().encodeToString(EncModel())
    #expect(text.contains("\"name\""))
}

@Test func JCEncoder能带自定义encoder策略() throws {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .iso8601
    let text = try JCEncoder(encoder: encoder).encodeToString(EncModel())
    #expect(text.contains("1970-01-01T00:00:00Z"))
}

@Test func JCEncoder能带输出格式() throws {
    let text = try JCEncoder(outputFormatting: [.prettyPrinted]).encodeToString(EncModel())
    #expect(text.contains("\n"))
}

@Test func JCEncoder的输出格式不传就沿用encoder上的() throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted]
    let text = try JCEncoder(encoder: encoder).encodeToString(EncModel())
    #expect(text.contains("\n"))
}

// ============================================================================
// 用户自己声明了 init(from:) / encode(to:)
// ============================================================================

@JCCodable
struct CustomEncodedModel: Codable {
    var name: String = ""
    var nick: String? = nil

    // 自己写的编码：nil 的可选字段省略（跟宏的语义不一样，用自己的）
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(nick, forKey: .nick)
    }
}

@Test func 用户自己写的encode生效() throws {
    let json = try CustomEncodedModel(name: "a").toJSONString()
    #expect(json == "{\"name\":\"a\"}")
}

@JCCodable
struct CustomDecodedModel: Codable {
    var name: String = ""
    var nick: String? = nil

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decode(String.self, forKey: .name)
        self.nick = try c.decodeIfPresent(String.self, forKey: .nick)
    }
}

@Test func 用户自己写的init生效() throws {
    let m = try JSONDecoder().decode(CustomDecodedModel.self, from: Data(#"{"name":"x"}"#.utf8))
    #expect(m.name == "x")
    #expect(m.nick == nil)
}

// ============================================================================
// 编码失败路径
// ============================================================================

struct NilTransformer: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? { nil }
    func transformToJSON(_ value: Any) -> JCAny? { nil }
}

@JCCodable
struct NilFormatEncodeModel: Codable {
    @JCFormat(.custom(NilTransformer()))
    var x: Int = 0
}

struct NaNModel: Codable {
    var d: Double = .nan
}

@Test func 转换器返回nil时编码抛错() {
    #expect(throws: EncodingError.self) {
        _ = try NilFormatEncodeModel().toJSONString()
    }
}

@Test func NaN编码抛错() {
    #expect(throws: EncodingError.self) {
        _ = try NaNModel().toJSONString()
    }
}

@Test func 编码失败也有明确错误_不是静默成功() {
    #expect(throws: EncodingError.self) {
        _ = try NaNModel().toJSONData()
    }
    #expect(throws: EncodingError.self) {
        _ = try NaNModel().toDictionary()
    }
}

@Test func toDictionary顶层不是字典时抛错() {
    #expect(throws: EncodingError.self) {
        _ = try [1, 2].toDictionary()
    }
}
