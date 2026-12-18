import Foundation
import Testing
@testable import JSONCodable

// ============================================================================
// 库的聚合入口：JCDecoder
// ============================================================================

@JCCodable
struct AggPage: Codable {
    @JCCoerce(.stringifiedJSON)
    var orders: [AggOrder] = []
}

@JCCodable
struct AggOrder: Codable {
    var id: String = ""
    var createdAt: Date = Date(timeIntervalSince1970: 0)
}

@Test func 聚合入口_JSON文本_Data和String() throws {
    let json = #"{"orders":[{"id":"A"}]}"#
    let fromData = try JCDecoder().decode(AggPage.self, from: Data(json.utf8))
    let fromText = try JCDecoder().decode(AggPage.self, from: json)
    #expect(fromData.orders.first?.id == "A")
    #expect(fromText.orders.first?.id == "A")
}

@Test func 聚合入口_顶层字符串() throws {
    let json = #""{\"orders\":[{\"id\":\"A\"}]}""#
    let fromText = try JCDecoder().decode(AggPage.self, from: json)
    let fromData = try JCDecoder().decode(AggPage.self, from: Data(json.utf8))
    #expect(fromText.orders.first?.id == "A")
    #expect(fromData.orders.first?.id == "A")
}

@Test func 聚合入口_路径() throws {
    let json = #"{"code":0,"data":{"orders":[{"id":"A"}]}}"#
    let fromData = try JCDecoder().decode(AggPage.self, atPath: "data", from: Data(json.utf8))
    let fromText = try JCDecoder().decode(AggPage.self, atPath: "data", from: json)
    #expect(fromData.orders.first?.id == "A")
    #expect(fromText.orders.first?.id == "A")
}

@Test func 聚合入口_带收集器() throws {
    let c = ReportCollector(level: .info)
    let json = #"{"orders":[{"id":"A"}]}"#
    _ = try JCDecoder(collector: c).decode(AggPage.self, from: json)
    #expect(c.fields.contains { $0.propertyName == "orders" })
}

@Test func 聚合入口_二次解析保住策略() throws {
    let decoder = JSONDecoder()
    decoder.keyDecodingStrategy = .convertFromSnakeCase
    decoder.dateDecodingStrategy = .iso8601
    let json = #"{"orders":"[{\"id\":\"A\",\"created_at\":\"2026-01-01T00:00:00Z\"}]"}"#
    let page = try JCDecoder(decoder: decoder).decode(AggPage.self, from: json)
    #expect(page.orders.first?.createdAt == Date(timeIntervalSince1970: 1767225600))
}

@Test func 静态便捷入口_一次性默认配置() throws {
    let json = #"{"orders":[{"id":"A"}]}"#
    let fromData = try JCDecoder.decode(AggPage.self, from: Data(json.utf8))
    let fromString = try JCDecoder.decode(AggPage.self, from: json)
    #expect(fromData.orders.first?.id == "A")
    #expect(fromString.orders.first?.id == "A")

    let wrapped = #"{"data":{"orders":[{"id":"A"}]}}"#
    let atPath = try JCDecoder.decode(AggPage.self, atPath: "data", from: wrapped)
    #expect(atPath.orders.first?.id == "A")
}

// ============================================================================
// 错误路径
// ============================================================================

@Test func 非法JSON抛错() {
    #expect(throws: DecodingError.self) {
        _ = try JCDecoder().decode(AggPage.self, from: Data("not json".utf8))
    }
}

@Test func 非法JSON字符串也抛错() {
    #expect(throws: DecodingError.self) {
        _ = try JCDecoder().decode(AggPage.self, from: "not json")
    }
}

@Test func atPath路径不存在抛错() {
    #expect(throws: DecodingError.self) {
        _ = try JCDecoder().decode(AggPage.self, atPath: "data.notThere", from: Data("{}".utf8))
    }
}
