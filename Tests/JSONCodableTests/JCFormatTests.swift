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
