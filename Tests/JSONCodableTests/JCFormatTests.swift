import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 格式化：解码 + 编码双向对称
// ============================================================================

@JCCodable
struct Order: Codable {
    @JCFormat(.iso8601)
    var createdAt: Date = .init()

    @JCFormat(.timestampMillis)
    var updatedAt: Date = .init()

    @JCFormat(.number(digits: 2))
    var price: Double = 0

    @JCFormat(.base64)
    var avatar: Data = .init()

    var id: String = ""
}

@Test func 格式字段能解码() throws {
    let o = try JSONDecoder().decode(Order.self, from: Data("""
    {"createdAt":"2023-11-14T22:13:20Z","updatedAt":1700000000123,"price":19.987,"avatar":"aGk=","id":"A1"}
    """.utf8))
    #expect(o.createdAt == Date(timeIntervalSince1970: 1700000000))
    #expect(o.updatedAt == Date(timeIntervalSince1970: 1700000000.123))
    #expect(o.price == 19.99)
    #expect(o.avatar == Data("hi".utf8))
}

@Test func 格式字段编码与解码对称() throws {
    let o = Order(createdAt: Date(timeIntervalSince1970: 1700000000),
                  updatedAt: Date(timeIntervalSince1970: 1700000000.123),
                  price: 19.99,
                  avatar: Data("hi".utf8),
                  id: "A1")
    let json = try o.toJSONString()
    #expect(json.contains("\"createdAt\":\"2023-11-14T22:13:20Z\""))
    #expect(json.contains("\"updatedAt\":1700000000123"))
    #expect(json.contains("\"price\":19.99"))
    #expect(json.contains("\"avatar\":\"aGk=\""))

    // 往返一致
    let back = try JSONDecoder().decode(Order.self, from: Data(json.utf8))
    #expect(back.createdAt == o.createdAt)
    #expect(back.updatedAt == o.updatedAt)
    #expect(back.price == o.price)
    #expect(back.avatar == o.avatar)
}

// ============================================================================
// 自定义转换器
// ============================================================================

struct FenToYuan: JCValueTransformer {
    func transformFromJSON(_ value: JCAny) -> Any? {
        value.intValue.map { Decimal($0) / 100 }
    }
    func transformToJSON(_ value: Any) -> JCAny? {
        (value as? Decimal).map { JCAny(NSDecimalNumber(decimal: $0 * 100).intValue) }
    }
}

@JCCodable
struct PriceModel: Codable {
    @JCFormat(.custom(FenToYuan()))
    var price: Decimal = 0
}

@Test func 自定义转换器双向生效() throws {
    let m = try JSONDecoder().decode(PriceModel.self, from: Data("{\"price\":1990}".utf8))
    #expect(m.price == Decimal(string: "19.9"))
    #expect(try m.toJSONString() == "{\"price\":1990}")
}

// ============================================================================
// 必填 + 格式
// ============================================================================

@JCCodable
struct RequiredFormatModel: Codable {
    @JCFormat(.iso8601)
    var createdAt: Date
}

@Test func 必填的格式字段缺失抛错() {
    let error = #expect(throws: DecodingError.self) {
        try JSONDecoder().decode(RequiredFormatModel.self, from: Data("{}".utf8))
    }
    guard let error, case .keyNotFound = error else {
        Issue.record("期望 keyNotFound，实际 \(String(describing: error))")
        return
    }
}

// ============================================================================
// 可选 + 格式 / 可选字段的编码
// ============================================================================

@JCCodable
struct OptionalFormatModel: Codable {
    var name: String = ""
    var nick: String? = nil
    @JCFormat(.iso8601)
    var birthday: Date? = nil
}

@Test func 可选格式字段为nil时写null_不抛错() throws {
    let json = try OptionalFormatModel().toJSONString()
    #expect(json.contains("\"birthday\":null"))
    #expect(json.contains("\"name\":\"\""))
}

@Test func 可选格式字段有值时正常编码() throws {
    var m = OptionalFormatModel()
    m.birthday = Date(timeIntervalSince1970: 0)
    let json = try m.toJSONString()
    #expect(json.contains("\"birthday\":\"1970-01-01T00:00:00Z\""))
}

@Test func 可选非格式字段为nil时写null() throws {
    let json = try OptionalFormatModel().toJSONString()
    #expect(json.contains("\"nick\":null"))
}

@JCCodable
struct OptionalOnlyModel: Codable {
    var name: String = ""
    var nick: String? = nil
}

@Test func 没有格式但有可选字段_也把nil写成null() throws {
    // 编译器合成的 encode 会省略 nil 的可选字段 —— 有可选属性时宏自己生成 encode(to:)
    let json = try OptionalOnlyModel().toJSONString()
    #expect(json.contains("\"nick\":null"))
}

// ============================================================================
// 其余内置格式
// ============================================================================

@JCCodable
struct FormatVariantsModel: Codable {
    @JCFormat(.iso8601WithMillis)
    var withMillis: Date = Date(timeIntervalSince1970: 0)
    @JCFormat(.dateOnly)
    var day: Date = Date(timeIntervalSince1970: 0)
    @JCFormat(.dateTime)
    var dateTime: Date = Date(timeIntervalSince1970: 0)
    @JCFormat(.date("yyyy/MM/dd"))
    var custom: Date = Date(timeIntervalSince1970: 0)
    @JCFormat(.timestampSeconds)
    var seconds: Date = Date(timeIntervalSince1970: 0)
}

@Test func 其余内置格式能编码() throws {
    let json = try FormatVariantsModel().toJSONString()
    let obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    #expect(obj?["withMillis"] as? String == "1970-01-01T00:00:00.000Z")
    #expect(obj?["day"] as? String == "1970-01-01")
    #expect(obj?["dateTime"] as? String == "1970-01-01 00:00:00")
    #expect(obj?["custom"] as? String == "1970/01/01")
    #expect(obj?["seconds"] as? Int == 0)
}

@Test func 其余内置格式能解码() throws {
    let json = #"{"withMillis":"1970-01-01T00:00:00.000Z","day":"1970-01-01","dateTime":"1970-01-01 00:00:00","custom":"1970/01/01","seconds":0}"#
    let m = try JSONDecoder().decode(FormatVariantsModel.self, from: Data(json.utf8))
    let epoch = Date(timeIntervalSince1970: 0)
    #expect(m.withMillis == epoch)
    #expect(m.day == epoch)
    #expect(m.dateTime == epoch)
    #expect(m.custom == epoch)
    #expect(m.seconds == epoch)
}

// ============================================================================
// 内置转换器
// ============================================================================

@JCCodable
struct URLDataModel: Codable {
    @JCFormat(.custom(JCURLTransformer(prefix: "https://")))
    var url: URL = URL(string: "https://example.com")!
    @JCFormat(.custom(JCDataTransformer()))
    var data: Data = Data()
}

@Test func URL和Data转换器能解码() throws {
    let m = try JSONDecoder().decode(URLDataModel.self, from: Data(#"{"url":"example.com/x","data":"aGk="}"#.utf8))
    #expect(m.url == URL(string: "https://example.com/x"))
    #expect(m.data == Data("hi".utf8))
}

@Test func URL和Data转换器能编码() throws {
    let json = try URLDataModel().toJSONString()
    let obj = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any]
    #expect(obj?["url"] as? String == "https://example.com")
    #expect(obj?["data"] as? String == "")
}

@JCCodable
struct ClosureModel: Codable {
    @JCFormat(.custom(JCClosureTransformer(fromJSON: { $0.intValue.map(String.init) },
                                            toJSON: { (s: String) in JCAny(Int(s) ?? 0) })))
    var num: String = ""
}

@Test func 闭包转换器双向生效() throws {
    let m = try JSONDecoder().decode(ClosureModel.self, from: Data(#"{"num":5}"#.utf8))
    #expect(m.num == "5")
    #expect(try m.toJSONString() == #"{"num":5}"#)
}
